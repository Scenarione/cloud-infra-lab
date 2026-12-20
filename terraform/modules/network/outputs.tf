output "vpc_id" {
  value = aws_vpc.main.id
}

output "edge_subnet_id" {
  value = aws_subnet.edge.id
}

output "data_subnet_id" {
  value = aws_subnet.data.id
}
