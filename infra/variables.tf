variable "image" {
  description = "app image tagged with a full commit sha"
  type        = string
  default     = "ghcr.io/qairatuly312/inf345-go-project:7e5117aab357cadab385f56475f7a562b3bfd354"
}

variable "internal_port" {
  description = "port the app listens on inside the container"
  type        = number
  default     = 8080
}

variable "host_port" {
  description = "port on the host"
  type        = number
  default     = 8080
}

variable "restart_policy" {
  description = "docker restart policy: no/on-failure/always/unless-stopped"
  type        = string
  default     = "no"
}
