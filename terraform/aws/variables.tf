variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "target_count" {
  description = "How many EC2 demo targets to launch"
  type        = number
  default     = 2
}

variable "name_prefix" {
  type    = string
  default = "boundary-demo"
}

variable "discovery_tag_key" {
  description = "Tag key Boundary's AWS host catalog will filter on"
  type        = string
  default     = "boundary-demo"
}

variable "discovery_tag_value" {
  type    = string
  default = "true"
}

variable "private_key_path" {
  description = "Local file path where the generated SSH private key is written"
  type        = string
  default     = "./boundary-demo.pem"
}

variable "boundary_iam_user_name" {
  description = "IAM user whose access key Boundary will use to discover hosts"
  type        = string
  default     = "boundary-host-catalog"
}
