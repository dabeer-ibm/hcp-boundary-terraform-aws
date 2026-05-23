# -----------------------------------------------------------------------------
# Boundary provider — talks to your HCP Boundary cluster.
#
# Auth uses the cluster's initial admin login (password auth method) created
# when you spun up the cluster in the HCP portal.
#
# Required env vars:
#   BOUNDARY_ADDR                  e.g. https://<id>.boundary.hashicorp.cloud
#   TF_VAR_boundary_admin_login    initial admin login name
#   TF_VAR_boundary_admin_password initial admin password
#   TF_VAR_boundary_auth_method_id ampw_xxxxxxxxxx  (Global → Auth Methods)
# -----------------------------------------------------------------------------
provider "boundary" {
  addr                            = var.boundary_addr
  auth_method_id                  = var.boundary_auth_method_id
  password_auth_method_login_name = var.boundary_admin_login
  password_auth_method_password   = var.boundary_admin_password
}

# -----------------------------------------------------------------------------
# AWS provider — used to launch the self-managed Boundary worker EC2.
# Uses AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY from env (sandbox admin), NOT
# the limited host-catalog IAM user.
# -----------------------------------------------------------------------------
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = "hcp-boundary-demo"
      ManagedBy = "terraform"
    }
  }
}
