# =============================================================================
# SSH keypair — generated locally, public key pushed to AWS, private key written
# to disk (and later loaded into Boundary's credential store).
# =============================================================================
resource "tls_private_key" "demo" {
  algorithm = "ED25519"
}

resource "local_sensitive_file" "private_key" {
  filename        = var.private_key_path
  content         = tls_private_key.demo.private_key_openssh
  file_permission = "0600"
}

resource "aws_key_pair" "demo" {
  key_name   = "${var.name_prefix}-key"
  public_key = tls_private_key.demo.public_key_openssh
}

# =============================================================================
# Networking — default VPC / subnets, plus a permissive demo security group.
# =============================================================================
data "aws_vpc" "default" {
  default = true
}

data "aws_ec2_instance_type_offerings" "supported" {
  filter {
    name   = "instance-type"
    values = [var.instance_type]
  }
  location_type = "availability-zone"
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
  filter {
    name   = "default-for-az"
    values = ["true"]
  }
  filter {
    name   = "availability-zone"
    values = data.aws_ec2_instance_type_offerings.supported.locations
  }
}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

resource "aws_security_group" "demo" {
  name        = "${var.name_prefix}-sg"
  description = "Allow SSH from anywhere - DEMO ONLY"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "SSH from HCP Boundary managed workers (and you)"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# =============================================================================
# EC2 targets — tagged so Boundary's AWS host catalog can discover them.
# =============================================================================
resource "aws_instance" "target" {
  count                       = var.target_count
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.instance_type
  key_name                    = aws_key_pair.demo.key_name
  subnet_id                   = data.aws_subnets.default.ids[count.index % length(data.aws_subnets.default.ids)]
  vpc_security_group_ids      = [aws_security_group.demo.id]
  associate_public_ip_address = true

  tags = {
    Name                      = "${var.name_prefix}-${count.index}"
    (var.discovery_tag_key)   = var.discovery_tag_value
  }
}

# =============================================================================
# IAM user for Boundary's AWS host catalog plugin.
# Boundary needs ec2:DescribeInstances to discover hosts by tag.
# =============================================================================
resource "aws_iam_user" "boundary" {
  name = var.boundary_iam_user_name
}

data "aws_iam_policy_document" "boundary_describe" {
  statement {
    sid       = "BoundaryDescribeInstances"
    effect    = "Allow"
    actions   = ["ec2:DescribeInstances"]
    resources = ["*"]
  }
}

resource "aws_iam_user_policy" "boundary" {
  name   = "describe-instances"
  user   = aws_iam_user.boundary.name
  policy = data.aws_iam_policy_document.boundary_describe.json
}

resource "aws_iam_access_key" "boundary" {
  user = aws_iam_user.boundary.name
}
