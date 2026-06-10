
### Quick Start
#### Prerequisites (前提条件)
- **AWS CLI** (v2) configured with Administrator privileges
- **Terraform** (>= 1.5.0)
- **Ansible** (>= 2.15)
- **kubectl** & **Helm**

#### Step 1: Provision Infrastructure (インフラのプロビジョニング)
Deploy the underlying AWS network, EKS cluster, RDS, and Bastion host using Terraform.

```
# Terraformディレクトリに移動
cd terraform

# プロバイダーとモジュールの初期化
terraform init

# 変更内容の確認 (Dry-run)
terraform plan -var="db_password=YourStrongPassword123!"

# インフラストラクチャの作成 (約15〜20分かかります)
terraform apply -var="db_password=YourStrongPassword123!" -auto-approve
```

**Note:** 実行完了後、ターミナルに出力される `bastion_public_ip` と `vpc_id` をメモしてください。

#### Step 2: Configure Bastion Host (踏み台サーバーの初期設定)
Harden the Bastion host and install necessary operational tools (kubectl, helm) via Ansible.

```
# Ansibleディレクトリに移動
cd ../ansible

# inventory.ini ファイル内のIPアドレスを、先ほどメモした bastion_public_ip に書き換えてください。
# 例: YOUR_BASTION_IP -> 100.2x.xxx.xxx

# プレイブックの実行 (SSHホストキーの厳密なチェックを一時的に無効化)
ANSIBLE_HOST_KEY_CHECKING=False ansible-playbook -i inventory.ini playbook.yml
```

#### Step 3: Deploy Application & ALB (アプリとロードバランサーの展開)
Log into the Bastion host to deploy the AWS Load Balancer Controller and your Kubernetes workloads.

```
# 生成された秘密鍵を使用して踏み台サーバーにSSH接続
ssh -i ../terraform/sre-bastion-key.pem ec2-user@<bastion_public_ip>

# EKSクラスターへの接続資格情報(Kubeconfig)を更新
aws eks update-kubeconfig --region us-east-1 --name interview-eks-cluster

# AWS Load Balancer Controller のインストール
# 注意: <YOUR_VPC_ID> を実際の VPC ID に置き換えてください
helm repo add eks https://aws.github.io/eks-charts
helm repo update
helm install aws-load-balancer-controller eks/aws-load-balancer-controller \
  -n kube-system \
  --set clusterName=interview-eks-cluster \
  --set serviceAccount.create=true \
  --set serviceAccount.name=aws-load-balancer-controller \
  --set serviceAccount.annotations."eks\.amazonaws\.com/role-arn"=$(aws iam get-role --role-name sre-alb-controller-role --query 'Role.Arn' --output text) \
  --set region=us-east-1 \
  --set vpcId=<YOUR_VPC_ID>

# WebアプリケーションとIngressリソースのデプロイ
kubectl apply -f app.yaml

# ALBのプロビジョニング状態を確認 (ADDRESS列にURLが表示されるまで待機)
kubectl get ingress webapp-ingress -w
```

#### Step 4: Clean Up (リソースの削除)

To avoid unexpected AWS charges, destroy all resources when you are done.

```
# 踏み台サーバーからログアウト
exit

# K8s上のロードバランサー(ALB)を削除するためにIngressを削除
ssh -i sre-bastion-key.pem ec2-user@<bastion_public_ip> "kubectl delete -f app.yaml"

# Terraformで作成したすべてのAWSリソースを完全に破棄
cd terraform
terraform destroy -var="db_password=YourStrongPassword123!" -auto-approve
```


### Architecture Trade-offs
**Q1: EKSワーカーノードとRDSを両方ともプライベートサブネットに配置した理由は？** 
**A: アタックサーフェス（攻撃対象領域）の最小化。** コンピューティングノードとデータノードからパブリックIPを排除し、インターネットからの直接的なスキャンや攻撃を完全に遮断しています。コンテナからのアウトバウンド通信はすべてNAT Gatewayを経由し、外部からのインバウンド通信はApplication Load Balancer (ALB) による厳格なリバースプロキシのみに制限しています。これは、クラウドネイティブにおける標準的な多層防御（Defense in Depth）設計です。

**Q2: Ingressの設定で `target-type: ip` モードを採用した理由は？** 
**A: ネットワークオーバーヘッドの削減とクライアントIPの保持。** 従来の `instance` モードでは、トラフィックは一度 NodePort に到達後、iptables/IPVS を経由して Pod に転送されます。`ip` モードを採用することで、AWS ALB から Pod の IP アドレスへ直接トラフィックをルーティング可能になります。これにより、ネットワークホップが削減（レイテンシ低下）されるだけでなく、アプリケーション層でクライアントの送信元IPを直接取得できるため、ログ分析や WAF ルールの適用において非常に重要です。

**Q3: AWS SSM を使用せず、踏み台サーバー (Bastion Host) を構成した理由は？** 
**A: 技術デモと本番運用のベストプラクティスのトレードオフ。** 本プロジェクトでは、OSレベルのセキュリティ対策（Ansibleを用いた fail2ban の自動構成やSSHキー認証の強制など）を実証するため、従来の踏み台サーバーを採用しました。さらに、セキュリティグループにより特定のパブリックIP (`/32`) からのインバウンド通信のみを許可する厳格な制限を設けています。ただし、実際の本番環境においては、完全な「ポート非公開（Zero Port Exposure）」での運用を実現できる AWS Systems Manager (SSM) Session Manager の採用を強く推奨します。

**Q4: デプロイ時、データベースのパスワードを Terraform CLI 変数で一時的に渡している理由は？** 
**A: PoCの俊敏性とシークレット管理の複雑さのトレードオフ。** クイックスタートとしての「ワンクリック・デプロイ」体験を優先し、本プロジェクトでは変数による受け渡しを採用しています。当然ながら、実際の本番 CI/CD パイプラインにおいて平文パスワードの扱いは重大なセキュリティ違反となります。本番環境での標準的なアプローチは、AWS Secrets Manager や HashiCorp Vault と連携し、Terraform の Data Source を用いて動的にシークレットを読み込み、コードと認証情報を完全に分離することです。

**Q5: EKS コントロールプレーンのアクセスポリシーの設計思想は？** 
**A: 権限の最小化と内部ネットワークの隔離。** VPC内部であっても、すべてのリソースが Kubernetes API Server にアクセスできるわけではありません。EKS をプライベートエンドポイント (Private Endpoint) で構成し、クラスターのセキュリティグループを厳密に設定することで、踏み台サーバーのセキュリティグループからの HTTPS (443) 通信のみを許可しています。これにより、万が一 VPC 内の Web アプリケーションが侵害された場合でも、攻撃者による K8s クラスターへのラテラルムーブメント（横展開による乗っ取り）を防止できます。

### Next Steps

#### **CI/CDパイプライン化 (GitOps)**： 
現在はローカル端末から `terraform apply` および `kubectl apply` を手動実行しています。今後のフェーズとして、GitHub Actions や ArgoCD を導入し、コードがコミットされた時点でインフラとアプリケーションの変更が自動的に適用される GitOps ワークフローを実現します。

#### **モニタリングとアラート (Observability)**： 
現在はアプリケーションのヘルスチェック（Probe）のみ実施しています。次のステップとして、EKSクラスター内に Prometheus + Grafana スタックをデプロイし、ノードの CPU/メモリ使用率や Ingress の HTTP 5xx エラー率などを包括的に監視できる体制を構築します。

#### **シークレット管理のアップグレード (Secrets Management)**： 
現在 Terraform 内にある平文パスワードや、Kubernetes 上の機密性の高い設定を AWS Secrets Manager へ移行します。さらに、IAM Roles for Service Accounts (IRSA) を利用してこれらを動的にコンテナへ注入する仕組みを構築し、最高水準のセキュリティコンプライアンスを実現します。