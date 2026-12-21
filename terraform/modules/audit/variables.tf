variable "name_prefix" {
  type = string
}

variable "aws_region" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "log_retention_days" {
  type    = number
  default = 90
}

variable "audit_bucket_force_destroy" {
  type    = bool
  default = true
}

variable "enable_guardduty" {
  type    = bool
  default = false
}
