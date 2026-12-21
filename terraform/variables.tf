variable "project_name" {
  description = "Short project prefix used in AWS resource naming."
  type        = string
  default     = "cloud-infra-lab"

  validation {
    condition     = can(regex("^[a-z0-9-]{3,24}$", var.project_name))
    error_message = "project_name must be 3-24 lowercase alphanumeric characters or hyphens."
  }
}

variable "environment" {
  description = "Deployment environment label (dev, staging, prod)."
  type        = string
  default     = "prod"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of: dev, staging, prod."
  }
}

variable "aws_region" {
  description = "AWS region for deployment (ap-south-1 = Asia Pacific Mumbai, 3 AZs, AWS Free Plan compatible)."
  type        = string
  default     = "ap-south-1"
}

variable "vpc_cidr" {
  description = "CIDR block for the 2-tier VPC."
  type        = string
  default     = "10.20.0.0/16"
}

variable "edge_subnet_cidr" {
  description = "Public edge subnet CIDR hosting the hardened reverse-proxy EC2 instance."
  type        = string
  default     = "10.20.1.0/24"
}

variable "data_subnet_cidr" {
  description = "Private data subnet CIDR with zero public IP assignment or internet ingress."
  type        = string
  default     = "10.20.2.0/24"
}

variable "admin_ssh_cidr" {
  description = "Admin public IP in /32 CIDR notation allowed to SSH into the edge EC2 host (0.0.0.0/0 is explicitly rejected)."
  type        = string

  validation {
    condition     = can(cidrnetmask(var.admin_ssh_cidr)) && var.admin_ssh_cidr != "0.0.0.0/0" && var.admin_ssh_cidr != "*"
    error_message = "admin_ssh_cidr must be a valid restricted CIDR (e.g. 203.0.113.10/32). Wildcard 0.0.0.0/0 SSH is forbidden."
  }
}

variable "ssh_public_key_path" {
  description = "Local path to the SSH public key imported into AWS EC2 Key Pair."
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "instance_type" {
  description = "EC2 instance type (t3.small = 2 vCPU, 2 GiB RAM; ~$0.024/hr in Bangkok, comfortably runs Docker + monitoring stack)."
  type        = string
  default     = "t3.small"
}

variable "enable_budget_alert" {
  description = "Create a free AWS Budgets monthly cost alert at 80% of monthly_budget_usd."
  type        = bool
  default     = true
}

variable "monthly_budget_usd" {
  description = "Monthly AWS budget threshold in USD."
  type        = number
  default     = 15
}

variable "budget_alert_email" {
  description = "Email address notified when monthly AWS cost exceeds 80% of monthly_budget_usd."
  type        = string
  default     = ""
}

variable "log_retention_days" {
  description = "Audit log retention period in days for S3 lifecycle policy (90 days matches Thailand Computer Crime Act s.26)."
  type        = number
  default     = 90
}

variable "enable_guardduty" {
  description = "Enable AWS GuardDuty threat detection (30-day free trial; keep false if trial already used)."
  type        = bool
  default     = false
}
