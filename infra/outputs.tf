output "app_url" {
  description = "Public URL of the app (the ALB)"
  value       = "http://${aws_lb.app.dns_name}"
}

output "server_instance_id" {
  value = aws_instance.server.id
}

output "agent_instance_id" {
  value = aws_instance.agent.id
}

output "ssm_shell" {
  description = "Shell on the k3s server without SSH"
  value       = "aws ssm start-session --region ${var.region} --target ${aws_instance.server.id}"
}

output "ecr_repository" {
  description = "Push as <ecr_repository>:<git-sha|vX.Y.Z>"
  value       = aws_ecr_repository.app.repository_url
}

output "backup_bucket" {
  value = terraform_data.bucket["backups"].input.name
}

output "files_bucket" {
  value = terraform_data.bucket["files"].input.name
}

output "log_group" {
  value = aws_cloudwatch_log_group.k8s.name
}

output "secret_names" {
  value = [for s in aws_secretsmanager_secret.this : s.name]
}
