# -----------------------------------------------------------------------------
# AWS provider — reads AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY / AWS_REGION
# from env, or your default profile. Sandbox account only.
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
