# 1. 数据库子网组 (指定 RDS 只能部署在我们的私有子网中)
resource "aws_db_subnet_group" "main" {
  name       = "sre-project-db-subnet-group"
  subnet_ids = aws_subnet.private[*].id

  tags = {
    Name = "sre-project-db-subnet-group"
  }
}

# 2. RDS 安全组 (防火墙规则)
resource "aws_security_group" "rds_sg" {
  name        = "sre-project-rds-sg"
  description = "Allow EKS nodes to access RDS"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "PostgreSQL access from VPC"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr] # 允许 VPC 内的所有资源访问数据库
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# 3. RDS 实例
resource "aws_db_instance" "main" {
  identifier             = "sre-project-db"
  engine                 = "postgres"
  engine_version         = "15"
  instance_class         = "db.t3.micro" # 免费套餐适用
  allocated_storage      = 20
  db_name                = var.db_name
  username               = var.db_username
  password               = var.db_password
  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.rds_sg.id]
  publicly_accessible    = false # 绝对禁止公网访问
  skip_final_snapshot    = true  # 允许直接销毁而不用等快照，省钱省时

  tags = {
    Name = "sre-project-db"
  }
}