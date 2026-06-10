output "vpc_id" {
  value       = aws_vpc.main.id
  description = "VPC ID"
}

output "public_subnet_ids" {
  value       = aws_subnet.public[*].id
  description = "公有子网 ID 列表"
}

output "private_subnet_ids" {
  value       = aws_subnet.private[*].id
  description = "私有子网 ID 列表"
}

output "eks_cluster_endpoint" {
  value       = aws_eks_cluster.main.endpoint
  description = "EKS 集群 API Server 地址"
}

output "eks_cluster_name" {
  value       = aws_eks_cluster.main.name
  description = "EKS 集群名称"
}

output "rds_endpoint" {
  value       = aws_db_instance.main.endpoint
  description = "RDS 数据库连接地址"
}