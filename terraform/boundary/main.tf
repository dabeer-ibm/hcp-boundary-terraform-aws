# =============================================================================
# Scopes: Global → Org → Project
# =============================================================================
resource "boundary_scope" "org" {
  scope_id                 = "global"
  name                     = "demo-org"
  description              = "Demo organisation"
  auto_create_admin_role   = true
  auto_create_default_role = true
}

resource "boundary_scope" "project" {
  scope_id                 = boundary_scope.org.id
  name                     = "aws-ec2"
  description              = "AWS EC2 targets discovered by tag"
  auto_create_admin_role   = true
  auto_create_default_role = true
}

# =============================================================================
# Self-managed worker — HCP Boundary needs an egress worker in your network.
# We register it controller-led: Boundary mints a single-use activation token
# which we bake into the worker's cloud-init.
# =============================================================================
resource "boundary_worker" "egress" {
  scope_id    = "global"
  name        = "aws-egress"
  description = "Self-managed egress worker in AWS"
}

data "aws_vpc" "default" {
  default = true
}

data "aws_ec2_instance_type_offerings" "worker" {
  filter {
    name   = "instance-type"
    values = [var.worker_instance_type]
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
    values = data.aws_ec2_instance_type_offerings.worker.locations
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

resource "aws_security_group" "worker" {
  name        = "boundary-worker-sg"
  description = "Boundary self-managed worker - egress all, ingress 9202 from anywhere"
  vpc_id      = data.aws_vpc.default.id

  # Worker listens on 9202 for session traffic proxied from HCP-managed ingress
  # workers. HCP egress IP range is wide, so we open it broadly for the demo.
  ingress {
    from_port   = 9202
    to_port     = 9202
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

resource "aws_instance" "worker" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.worker_instance_type
  subnet_id                   = data.aws_subnets.default.ids[0]
  vpc_security_group_ids      = [aws_security_group.worker.id]
  associate_public_ip_address = true

  user_data = templatefile("${path.module}/worker-init.sh.tftpl", {
    cluster_id       = var.hcp_boundary_cluster_id
    activation_token = boundary_worker.egress.controller_generated_activation_token
  })

  tags = {
    Name = "boundary-worker"
    Role = "boundary-egress-worker"
  }
}

# =============================================================================
# AWS dynamic host catalog — Boundary's built-in `aws` plugin uses
# ec2:DescribeInstances to find hosts matching the tag filter below.
# =============================================================================
resource "boundary_host_catalog_plugin" "aws" {
  name        = "aws-ec2"
  scope_id    = boundary_scope.project.id
  plugin_name = "aws"

  attributes_json = jsonencode({
    region                      = var.aws_region
    disable_credential_rotation = true
  })

  secrets_json = jsonencode({
    access_key_id     = var.aws_access_key_id
    secret_access_key = var.aws_secret_access_key
  })
}

resource "boundary_host_set_plugin" "tagged" {
  name            = "tagged-targets"
  host_catalog_id = boundary_host_catalog_plugin.aws.id

  attributes_json = jsonencode({
    filters = ["tag:${var.discovery_tag_key}=${var.discovery_tag_value}"]
  })
}

# =============================================================================
# Static credential store + SSH private-key credential
# =============================================================================
resource "boundary_credential_store_static" "ssh" {
  name     = "ssh-keys"
  scope_id = boundary_scope.project.id
}

resource "boundary_credential_ssh_private_key" "ubuntu" {
  name                = "ubuntu-key"
  credential_store_id = boundary_credential_store_static.ssh.id
  username            = var.ssh_username
  private_key         = file(var.ssh_private_key_path)
}

# =============================================================================
# Target — SSH on port 22, host source = AWS dynamic set, brokered SSH creds
# =============================================================================
resource "boundary_target" "ssh" {
  name                     = "ec2-ssh"
  description              = "SSH to AWS EC2 hosts via Boundary"
  type                     = "ssh"
  scope_id                 = boundary_scope.project.id
  default_port             = 22
  session_connection_limit = -1

  # Pin sessions to our self-managed AWS worker; HCP-managed workers cannot
  # reach customer networks and would otherwise be filtered out, yielding
  # "No egress workers can handle this session".
  egress_worker_filter = "\"aws\" in \"/tags/type\""

  host_source_ids = [
    boundary_host_set_plugin.tagged.id,
  ]

  injected_application_credential_source_ids = [
    boundary_credential_ssh_private_key.ubuntu.id,
  ]
}

# =============================================================================
# Demo end-user + role granting connect to the target
# =============================================================================
resource "boundary_auth_method_password" "org" {
  name     = "password"
  scope_id = boundary_scope.org.id
}

resource "boundary_account_password" "demo" {
  auth_method_id = boundary_auth_method_password.org.id
  login_name     = var.demo_user_login
  password       = var.demo_user_password
}

resource "boundary_user" "demo" {
  name        = var.demo_user_login
  scope_id    = boundary_scope.org.id
  account_ids = [boundary_account_password.demo.id]
}

resource "boundary_role" "connect" {
  name          = "ec2-connect"
  scope_id      = boundary_scope.project.id
  principal_ids = [boundary_user.demo.id]

  grant_strings = [
    "ids=*;type=target;actions=authorize-session,read,list",
    "ids=*;type=session;actions=read:self,cancel:self,list",
  ]
}
