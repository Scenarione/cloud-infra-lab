output "instance_id" {
  value = aws_instance.edge.id
}

output "edge_public_ip" {
  value = aws_eip.edge.public_ip
}

output "edge_private_ip" {
  value = aws_instance.edge.private_ip
}
