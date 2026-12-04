output "healthz_url" {
  description = "healthz url"
  value       = "http://localhost:${var.host_port}/healthz"
}

output "container_id" {
  description = "container id"
  value       = docker_container.app.id
}
