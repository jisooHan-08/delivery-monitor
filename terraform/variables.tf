# CloudStack API configuration

variable "cloudstack_api_url" {
  description = "CloudStack API endpoint URL"
  type        = string
}

variable "cloudstack_api_key" {
  description = "CloudStack API key"
  type        = string
  sensitive   = true
}

variable "cloudstack_secret_key" {
  description = "CloudStack secret key"
  type        = string
  sensitive   = true
}

# Project configuration

variable "project_name" {
  description = "Project name"
  type        = string
  default     = "delivery-monitor"
}

# DKU CloudStack zone

variable "zone_id" {
  description = "DKU zone ID"
  type        = string
  default     = "7b9de49f-6879-4b4e-8c0c-13f7ff0a86d4"
}

# Shared Network

variable "network_id" {
  description = "DKU Shared Network ID"
  type        = string
  default     = "492737b8-5bc2-4e28-a6a7-8e29fa491587"
}

# Ubuntu 24.04 template

variable "template_id" {
  description = "Ubuntu 24.04 template ID"
  type        = string
  default     = "5e526193-3f7d-4929-bf6b-bc3360f2a3d8"
}

# Small compute offering

variable "small_offering_id" {
  description = "Small offering: 1 vCPU, 2 GiB RAM"
  type        = string
  default     = "aef579fb-925b-4ef3-afa4-1aa72a3903ba"
}

# Medium compute offering

variable "medium_offering_id" {
  description = "Medium offering: 2 vCPU, 4 GiB RAM"
  type        = string
  default     = "4ef06575-4528-437c-a104-1efafeac3766"
}

# SSH public key for automated deployment

variable "ssh_public_key_path" {
  description = "Path to the SSH public key used for automated deployment"
  type        = string
  default     = "~/.ssh/delivery-monitor-deploy.pub"
}