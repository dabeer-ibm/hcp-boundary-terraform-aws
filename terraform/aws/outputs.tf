output "aws_region" {
  value = var.aws_region
}

output "target_instance_ids" {
  value = aws_instance.target[*].id
}

output "target_public_ips" {
  value = aws_instance.target[*].public_ip
}

output "discovery_tag_key" {
  value = var.discovery_tag_key
}

output "discovery_tag_value" {
  value = var.discovery_tag_value
}

output "private_key_path" {
  value = local_sensitive_file.private_key.filename
}

output "boundary_aws_access_key_id" {
  description = "Feed this into terraform/boundary as TF_VAR_aws_access_key_id"
  value       = aws_iam_access_key.boundary.id
}

output "boundary_aws_secret_access_key" {
  description = "Feed this into terraform/boundary as TF_VAR_aws_secret_access_key"
  value       = aws_iam_access_key.boundary.secret
  sensitive   = true
}
