output "vpc_id" {
  value = aws_vpc.main.id
}

output "instance_id" {
  value = aws_instance.web.id
}

output "public_ip" {
  value = aws_eip.web.public_ip
}

output "iam_role_arn" {
  value = aws_iam_role.ec2.arn
}

output "logs_bucket_name" {
  value = aws_s3_bucket.logs.id
}

output "vpc_flow_log_id" {
  value = aws_flow_log.vpc.id
}

output "ssh_command" {
  value = "ssh ubuntu@${aws_eip.web.public_ip}"
}

output "ssm_session_command" {
  value = "aws ssm start-session --target ${aws_instance.web.id} --region ${var.aws_region}"
}

output "grafana_tunnel" {
  value = "ssh -N -L 3000:127.0.0.1:3000 -L 9090:127.0.0.1:9090 ubuntu@${aws_eip.web.public_ip}"
}
