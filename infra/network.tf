# VPC 10.43.0.0/16 (variant), two AZs.
#
#   10.43.0.0/24   public-a   ALB, NAT gateway
#   10.43.1.0/24   public-b   ALB (an ALB needs two AZs)
#   10.43.16.0/20  private-a  k3s server node (MySQL, ClickHouse live here)
#   10.43.32.0/20  private-b  k3s agent node
#
# Nodes have NO public IPs. Only the ALB is reachable from the internet (port 80).
# Nodes reach the internet (packages, images) outbound through the NAT gateway.
# Admin access to nodes is AWS SSM Session Manager: no SSH port is open anywhere.

data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, 2)
  public_cidrs = [
    cidrsubnet(var.vpc_cidr, 8, 0), # 10.43.0.0/24
    cidrsubnet(var.vpc_cidr, 8, 1), # 10.43.1.0/24
  ]
  private_cidrs = [
    cidrsubnet(var.vpc_cidr, 4, 1), # 10.43.16.0/20
    cidrsubnet(var.vpc_cidr, 4, 2), # 10.43.32.0/20
  ]
}

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${var.prefix}-vpc"
  }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id
  tags = {
    Name = "${var.prefix}-igw"
  }
}

resource "aws_subnet" "public" {
  count                   = 2
  vpc_id                  = aws_vpc.main.id
  cidr_block              = local.public_cidrs[count.index]
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = false # nothing in here gets a public IP by accident

  tags = {
    Name = "${var.prefix}-public-${substr(local.azs[count.index], -1, 1)}"
    tier = "public"
  }
}

resource "aws_subnet" "private" {
  count             = 2
  vpc_id            = aws_vpc.main.id
  cidr_block        = local.private_cidrs[count.index]
  availability_zone = local.azs[count.index]

  tags = {
    Name = "${var.prefix}-private-${substr(local.azs[count.index], -1, 1)}"
    tier = "private"
  }
}

resource "aws_eip" "nat" {
  domain = "vpc"
  tags = {
    Name = "${var.prefix}-nat-eip"
  }
}

resource "aws_nat_gateway" "nat" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public[0].id
  depends_on    = [aws_internet_gateway.igw]

  tags = {
    Name = "${var.prefix}-nat"
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = {
    Name = "${var.prefix}-rt-public"
  }
}

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat.id
  }

  tags = {
    Name = "${var.prefix}-rt-private"
  }
}

resource "aws_route_table_association" "public" {
  count          = 2
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "private" {
  count          = 2
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private.id
}

# --- security groups (least privilege) -------------------------------------------
resource "aws_security_group" "alb" {
  name        = "${var.prefix}-alb-sg"
  description = "ALB: HTTP from the internet, forwards only to the nodes"
  vpc_id      = aws_vpc.main.id
  tags = {
    Name = "${var.prefix}-alb-sg"
  }
}

#trivy:ignore:AVD-AWS-0107 The ALB is the one public entry point of the app (port 80)
resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  security_group_id = aws_security_group.alb.id
  description       = "HTTP from the internet"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
}

resource "aws_vpc_security_group_egress_rule" "alb_to_nodes" {
  security_group_id            = aws_security_group.alb.id
  description                  = "To the ingress controller on the nodes"
  referenced_security_group_id = aws_security_group.nodes.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

resource "aws_security_group" "nodes" {
  name        = "${var.prefix}-nodes-sg"
  description = "k3s nodes: HTTP only from the ALB, cluster traffic only between nodes, no SSH"
  vpc_id      = aws_vpc.main.id
  tags = {
    Name = "${var.prefix}-nodes-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "nodes_from_alb" {
  security_group_id            = aws_security_group.nodes.id
  description                  = "HTTP from the ALB to Traefik"
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

resource "aws_vpc_security_group_ingress_rule" "nodes_self" {
  security_group_id            = aws_security_group.nodes.id
  description                  = "k3s API 6443, kubelet 10250, flannel VXLAN 8472 between nodes"
  referenced_security_group_id = aws_security_group.nodes.id
  ip_protocol                  = "-1"
}

#trivy:ignore:AVD-AWS-0104 Nodes need outbound internet (via NAT) for packages, images and AWS APIs
resource "aws_vpc_security_group_egress_rule" "nodes_out" {
  security_group_id = aws_security_group.nodes.id
  description       = "Outbound through the NAT gateway"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}
