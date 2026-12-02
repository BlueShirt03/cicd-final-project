variable "image_url" {
  description = "Docker image repo hosted on GHCR"
  type        = string
  default     = "ghcr.io/blueshirt03/cicd-final-project"
}

variable "image_tag" {
  description = "Git commit SHA of the published Docker image"
  type        = string
}

variable "image_digest" {
  description = "Immutable digest of the published Docker image"
  type        = string
}

variable "service_plan" {
  description = "Render instance plan for staging"
  type        = string
  default     = "free"
}

variable "app_version" {
  description = "Application version"
  type        = string
  default     = "1.0.0"
}