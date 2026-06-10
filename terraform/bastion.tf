# 1. 堡垒机安全组
resource "aws_security_group" "bastion_sg" {
  name        = "sre-bastion-sg"
  description = "Allow SSH from my IP"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "SSH from local IP"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["183.180.183.99/32"] # 动态绑定你当前的本地 IP
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"] # 允许堡垒机出海安装软件
  }
}

# 3. 获取最新的 Amazon Linux 2023 AMI
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]
  filter {
    name   = "name"
    values = ["al2023-ami-2023*-x86_64"]
  }
}

# 4. 创建本地 SSH 密钥对（用于登录堡垒机）
resource "tls_private_key" "bastion_key" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "aws_key_pair" "bastion_key_pair" {
  key_name   = "sre-bastion-key"
  public_key = tls_private_key.bastion_key.public_key_openssh
}

# 将私钥保存到本地文件
resource "local_file" "private_key" {
  content         = tls_private_key.bastion_key.private_key_pem
  filename        = "${path.module}/sre-bastion-key.pem"
  file_permission = "0400" # 严格控制权限，否则 SSH 会报错
}

# 5. 堡垒机 EC2 实例
resource "aws_instance" "bastion" {
  ami                         = data.aws_ami.amazon_linux.id
  instance_type               = "t3.micro"              # 免费套餐适用
  subnet_id                   = aws_subnet.public[0].id # 必须部署在公有子网
  vpc_security_group_ids      = [aws_security_group.bastion_sg.id]
  key_name                    = aws_key_pair.bastion_key_pair.key_name
  associate_public_ip_address = true

  tags = {
    Name = "sre-bastion-host"
  }
}

# 输出堡垒机的公网 IP
output "bastion_public_ip" {
  value       = aws_instance.bastion.public_ip
  description = "堡垒机公网 IP"
}

# 允许堡垒机访问 EKS 控制平面 (API Server)
resource "aws_security_group_rule" "bastion_to_eks_api" {
  type      = "ingress"
  from_port = 443
  to_port   = 443
  protocol  = "tcp"
  # 目标安全组：EKS 自动创建的集群安全组
  security_group_id = aws_eks_cluster.main.vpc_config[0].cluster_security_group_id
  # 来源安全组：我们的堡垒机安全组
  source_security_group_id = aws_security_group.bastion_sg.id
  description              = "Allow Bastion host to access EKS Control Plane"
}
