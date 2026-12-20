output "edge_sg_id" {
  value = aws_security_group.edge.id
}

output "data_sg_id" {
  value = aws_security_group.data.id
}

output "edge_iam_role_arn" {
  value = aws_iam_role.edge.arn
}

output "instance_profile_name" {
  value = aws_iam_instance_profile.edge.name
}
