output "org_scope_id" {
  value = boundary_scope.org.id
}

output "project_scope_id" {
  value = boundary_scope.project.id
}

output "target_id" {
  value = boundary_target.ssh.id
}

output "demo_user_login" {
  value = var.demo_user_login
}

output "org_auth_method_id" {
  value = boundary_auth_method_password.org.id
}

output "worker_id" {
  value = boundary_worker.egress.id
}

output "worker_public_ip" {
  value = aws_instance.worker.public_ip
}

output "connect_command" {
  description = "Log in as the demo user, then connect"
  value = join("\n", [
    "boundary authenticate password \\",
    "  -addr='${var.boundary_addr}' \\",
    "  -auth-method-id='${boundary_auth_method_password.org.id}' \\",
    "  -login-name='${var.demo_user_login}'",
    "",
    "boundary connect ssh -addr='${var.boundary_addr}' -target-id='${boundary_target.ssh.id}'",
  ])
}
