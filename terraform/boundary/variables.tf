variable "boundary_addr" {
  description = "HCP Boundary cluster URL (https://<id>.boundary.hashicorp.cloud)"
  type        = string
}

variable "hcp_boundary_cluster_id" {
  description = "UUID portion of the HCP Boundary cluster URL — required by the self-managed worker config"
  type        = string
}

variable "worker_instance_type" {
  type    = string
  default = "t3.small"
}

variable "boundary_auth_method_id" {
  description = "Initial password auth method id (ampw_...) at the Global scope"
  type        = string
}

variable "boundary_admin_login" {
  type      = string
  sensitive = true
}

variable "boundary_admin_password" {
  type      = string
  sensitive = true
}

# ---------- AWS host catalog plugin inputs ----------

variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "aws_access_key_id" {
  description = "IAM key for the boundary-host-catalog user (from AWS stack output)"
  type        = string
  sensitive   = true
}

variable "aws_secret_access_key" {
  type      = string
  sensitive = true
}

variable "discovery_tag_key" {
  type    = string
  default = "boundary-demo"
}

variable "discovery_tag_value" {
  type    = string
  default = "true"
}

# ---------- SSH credentials brokered to the user ----------

variable "ssh_username" {
  type    = string
  default = "ubuntu"
}

variable "ssh_private_key_path" {
  description = "Path to the SSH private key produced by the AWS stack"
  type        = string
  default     = "../aws/boundary-demo.pem"
}

# ---------- Demo end-user ----------

variable "demo_user_login" {
  type    = string
  default = "demo"
}

variable "demo_user_password" {
  type      = string
  sensitive = true
  default   = "ChangeMe-Demo-1!"
}
