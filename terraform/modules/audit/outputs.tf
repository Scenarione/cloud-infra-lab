output "audit_bucket_name" {
  value = aws_s3_bucket.audit.id
}

output "cloudtrail_arn" {
  value = aws_cloudtrail.main.arn
}

output "vpc_flow_log_id" {
  value = aws_flow_log.vpc.id
}
