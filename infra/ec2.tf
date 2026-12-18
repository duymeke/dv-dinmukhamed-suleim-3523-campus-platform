# Two k3s nodes in the private subnets (variant fallback: k3s-2-nodes, because
# AWS Academy Learner Lab has no EKS credits/permissions).
#   server (private-a): control plane + MySQL + ClickHouse (node-role=data)
#   agent  (private-b): app workloads (node-role=app)
# Both are bootstrapped by user data: no manual steps on the VMs.

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

resource "random_password" "k3s_token" {
  length  = 48
  special = false
}

locals {
  registry_host = split("/", aws_ecr_repository.app.repository_url)[0]
}

resource "aws_instance" "server" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.private[0].id
  vpc_security_group_ids = [aws_security_group.nodes.id]
  iam_instance_profile   = var.instance_profile # Learner Lab: existing profile, no IAM reads

  user_data = templatefile("${path.module}/templates/k3s-server.sh.tftpl", {
    k3s_channel = var.k3s_channel
    k3s_token   = random_password.k3s_token.result
    region      = var.region
    registry    = local.registry_host
    namespace   = var.namespace
  })

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required" # IMDSv2 only
    http_put_response_hop_limit = 2          # pods (ESO, Fluent Bit, backup) use the node role
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 40
    encrypted   = true
  }

  tags = {
    Name = "${var.prefix}-k3s-server"
    role = "k3s-server"
  }

  # Canonical publishes a new Ubuntu AMI every few weeks. Without this, every new AMI
  # would make "terraform plan" replace both nodes (and wipe the k3s cluster).
  # A new AMI is used when a node is created from zero (destroy/apply); running
  # nodes get security updates from Ubuntu unattended-upgrades.
  lifecycle {
    ignore_changes = [ami]
  }

  depends_on = [aws_nat_gateway.nat, aws_route_table_association.private]
}

resource "aws_instance" "agent" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.private[1].id
  vpc_security_group_ids = [aws_security_group.nodes.id]
  iam_instance_profile   = var.instance_profile # Learner Lab: existing profile, no IAM reads

  user_data = templatefile("${path.module}/templates/k3s-agent.sh.tftpl", {
    k3s_channel = var.k3s_channel
    k3s_token   = random_password.k3s_token.result
    server_ip   = aws_instance.server.private_ip
  })

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 30
    encrypted   = true
  }

  tags = {
    Name = "${var.prefix}-k3s-agent"
    role = "k3s-agent"
  }

  # Canonical publishes a new Ubuntu AMI every few weeks. Without this, every new AMI
  # would make "terraform plan" replace both nodes (and wipe the k3s cluster).
  # A new AMI is used when a node is created from zero (destroy/apply); running
  # nodes get security updates from Ubuntu unattended-upgrades.
  lifecycle {
    ignore_changes = [ami]
  }

  depends_on = [aws_nat_gateway.nat, aws_route_table_association.private]
}
