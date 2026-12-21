output "aws_region" {
  description = "AWS region deployed to."
  value       = var.aws_region
}

output "vpc_id" {
  description = "ID of the 2-tier AWS VPC."
  value       = module.network.vpc_id
}

output "edge_instance_id" {
  description = "EC2 instance ID of the hardened edge host (usable with AWS SSM Session Manager)."
  value       = module.compute.instance_id
}

output "edge_public_ip" {
  description = "Static Elastic IP address of the edge EC2 instance."
  value       = module.compute.edge_public_ip
}

output "edge_private_ip" {
  description = "Private IP address of the edge EC2 instance inside snet-edge."
  value       = module.compute.edge_private_ip
}

output "edge_iam_role_arn" {
  description = "ARN of the least-privilege EC2 IAM role (SSM-enabled)."
  value       = module.security.edge_iam_role_arn
}

output "ssh_command" {
  description = "SSH command to connect to the Ubuntu 24.04 edge EC2 instance."
  value       = "ssh ubuntu@${module.compute.edge_public_ip}"
}

output "ssm_session_command" {
  description = "Zero-SSH-port access via AWS Systems Manager Session Manager."
  value       = "aws ssm start-session --target ${module.compute.instance_id} --region ${var.aws_region}"
}

output "grafana_tunnel_command" {
  description = "SSH tunnel command to view private Grafana (3000) and Prometheus (9090) on localhost without exposing them publicly."
  value       = "ssh -N -L 3000:127.0.0.1:3000 -L 9090:127.0.0.1:9090 ubuntu@${module.compute.edge_public_ip}"
}

output "audit_bucket_name" {
  description = "Encrypted 90-day S3 bucket storing AWS CloudTrail and VPC Flow Logs."
  value       = module.audit.audit_bucket_name
}

output "cloudtrail_arn" {
  description = "ARN of the tamper-evident AWS CloudTrail audit trail."
  value       = module.audit.cloudtrail_arn
}

output "vpc_flow_log_id" {
  description = "ID of the VPC Flow Log capturing ALL accepted and rejected network traffic."
  value       = module.audit.vpc_flow_log_id
}
