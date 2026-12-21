variable "project_name" {
  description = "Short prefix for AWS resource names."
  type        = string
  default     = "cloud-infra-lab"
}

variable "aws_region" {
  description = "AWS region (e.g. ap-south-1, ap-southeast-1)."
  type        = string
  default     = "ap-south-1"
}

variable "admin_ssh_cidr" {
  description = "Your public IP in /32 CIDR notation allowed to SSH (never use 0.0.0.0/0)."
  type        = string

  validation {
    condition     = can(cidrnetmask(var.admin_ssh_cidr)) && var.admin_ssh_cidr != "0.0.0.0/0"
    error_message = "admin_ssh_cidr must be a specific IP CIDR like 203.0.113.10/32."
  }
}

variable "ssh_public_key_path" {
  description = "Path to your local SSH public key."
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "instance_type" {
  description = "EC2 instance size (t3.small = 2 vCPU, 2 GiB RAM)."
  type        = string
  default     = "t3.small"
}
