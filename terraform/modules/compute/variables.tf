variable "name_prefix" {
  type = string
}

variable "edge_subnet_id" {
  type = string
}

variable "edge_sg_id" {
  type = string
}

variable "instance_profile_name" {
  type = string
}

variable "instance_type" {
  type = string
}

variable "ssh_public_key" {
  type      = string
  sensitive = true
}

variable "admin_ssh_cidr" {
  type = string
}

variable "cloud_init_template" {
  type = string
}
