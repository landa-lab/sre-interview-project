# 1. 获取当前区域可用的可用区列表
data "aws_availability_zones" "available" {
  state = "available"
}

# 2. 创建 VPC
resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name = "sre-project-vpc"
  }
}

# 3. 创建互联网网关 (IGW) - 公有子网流量出口
resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "sre-project-igw"
  }
}

# 4. 创建公有子网 (2个，分布在不同 AZ)
resource "aws_subnet" "public" {
  count                   = length(var.public_subnet_cidrs)
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.public_subnet_cidrs[count.index]
  availability_zone       = data.aws_availability_zones.available.names[count.index]
  map_public_ip_on_launch = true # 启动时自动分配公网 IP

  tags = {
    Name                                        = "sre-public-subnet-${count.index + 1}"
    "kubernetes.io/cluster/${var.cluster_name}" = "shared"
    "kubernetes.io/role/elb"                    = "1" # 关键标签：允许 AWS ALB Controller 在此创建公网负载均衡器
  }
}

# 5. 创建私有子网 (2个，分布在不同 AZ)
resource "aws_subnet" "private" {
  count             = length(var.private_subnet_cidrs)
  vpc_id            = aws_vpc.main.id
  cidr_block        = var.private_subnet_cidrs[count.index]
  availability_zone = data.aws_availability_zones.available.names[count.index]

  tags = {
    Name                                        = "sre-private-subnet-${count.index + 1}"
    "kubernetes.io/cluster/${var.cluster_name}" = "shared"
    "kubernetes.io/role/internal-elb"           = "1" # 关键标签：允许创建内部负载均衡器
  }
}

# 6. 创建 Elastic IP (EIP) 用于 NAT 网关
resource "aws_eip" "nat" {
  domain     = "vpc"
  depends_on = [aws_internet_gateway.igw]

  tags = {
    Name = "sre-nat-eip"
  }
}

# 7. 创建 NAT 网关 (部署在第一个公有子网中)
# 生产环境中为了高可用，通常每个 AZ 放一个 NAT。面试项目中放一个可以节省成本。
resource "aws_nat_gateway" "nat" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public[0].id

  tags = {
    Name = "sre-nat-gateway"
  }
}

# 8. 公有路由表及路由规则 (指向 IGW)
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = {
    Name = "sre-public-rt"
  }
}

# 9. 私有路由表及路由规则 (指向 NAT 网关)
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat.id
  }

  tags = {
    Name = "sre-private-rt"
  }
}

# 10. 绑定公有子网到公有路由表
resource "aws_route_table_association" "public" {
  count          = length(var.public_subnet_cidrs)
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# 11. 绑定私有子网到私有路由表
resource "aws_route_table_association" "private" {
  count          = length(var.private_subnet_cidrs)
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private.id
}