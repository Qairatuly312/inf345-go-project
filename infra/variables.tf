variable "image" {
  description = "app image tagged with a full commit sha"
  type        = string
  default     = "ghcr.io/qairatuly312/inf345-go-project:40af5498fe663a516c4fdc76628f15da1afa1a13"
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
