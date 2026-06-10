variable "aws_region" {
  description = "AWS 部署区域"
  type        = string
  default     = "us-east-1"
}

variable "cluster_name" {
  description = "EKS 集群名称（标签联动需要）"
  type        = string
  default     = "interview-eks-cluster"
}

variable "vpc_cidr" {
  description = "VPC 主网段"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "公有子网网段（必须分布在不同可用区）"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "private_subnet_cidrs" {
  description = "私有子网网段（用于 EKS 节点和 RDS）"
  type        = list(string)
  default     = ["10.0.11.0/24", "10.0.12.0/24"]
}

variable "db_name" {
  description = "数据库名称"
  type        = string
  default     = "webappdb"
}

variable "db_username" {
  description = "数据库管理员用户名"
  type        = string
  default     = "dbadmin"
}

variable "db_password" {
  description = "数据库密码"
  type        = string
  sensitive   = true # 标记为敏感信息，防止在终端输出中明文打印
}