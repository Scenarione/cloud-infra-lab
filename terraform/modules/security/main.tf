# Edge Security Group: public HTTP/HTTPS + SSH locked strictly to Admin /32 CIDR
resource "aws_security_group" "edge" {
  name        = "${var.name_prefix}-edge-sg"
  description = "Edge reverse-proxy SG: HTTPS/HTTP public, SSH restricted to operator /32"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.name_prefix}-edge-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "edge_https" {
  security_group_id = aws_security_group.edge.id
  description       = "Allow HTTPS from Internet"
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "edge_http" {
  security_group_id = aws_security_group.edge.id
  description       = "Allow HTTP for ACME and HTTPS redirect"
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "edge_ssh" {
  security_group_id = aws_security_group.edge.id
  description       = "Allow SSH strictly from Admin /32 IP"
  cidr_ipv4         = var.admin_ssh_cidr
  from_port         = 22
  to_port           = 22
  ip_protocol       = "tcp"
}

# trivy:ignore:AVD-AWS-0104 Outbound HTTPS (443) required for Ubuntu apt security updates, Docker registries, and AWS SSM endpoints.
resource "aws_vpc_security_group_egress_rule" "edge_https_out" {
  security_group_id = aws_security_group.edge.id
  description       = "Allow outbound HTTPS for apt, Docker registries, and AWS SSM"
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
}

# trivy:ignore:AVD-AWS-0104 Outbound HTTP (80) required for Ubuntu apt package mirrors during cloud-init.
resource "aws_vpc_security_group_egress_rule" "edge_http_out" {
  security_group_id = aws_security_group.edge.id
  description       = "Allow outbound HTTP for Ubuntu apt mirrors"
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
}

# trivy:ignore:AVD-AWS-0104 Outbound DNS (UDP 53) required for package and registry resolution.
resource "aws_vpc_security_group_egress_rule" "edge_dns_udp" {
  security_group_id = aws_security_group.edge.id
  description       = "Allow outbound DNS (UDP)"
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 53
  to_port           = 53
  ip_protocol       = "udp"
}

# trivy:ignore:AVD-AWS-0104 Outbound DNS (TCP 53) required for DNSSEC and large DNS responses.
resource "aws_vpc_security_group_egress_rule" "edge_dns_tcp" {
  security_group_id = aws_security_group.edge.id
  description       = "Allow outbound DNS (TCP)"
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 53
  to_port           = 53
  ip_protocol       = "tcp"
}

# trivy:ignore:AVD-AWS-0104 Outbound NTP (UDP 123) required for TLS/audit clock synchronization.
resource "aws_vpc_security_group_egress_rule" "edge_ntp" {
  security_group_id = aws_security_group.edge.id
  description       = "Allow outbound NTP time sync"
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 123
  to_port           = 123
  ip_protocol       = "udp"
}

# Private Data Tier Security Group: zero internet ingress, Postgres 5432 from sg-edge only
resource "aws_security_group" "data" {
  name        = "${var.name_prefix}-data-sg"
  description = "Private data tier SG: Postgres 5432 allowed strictly from edge SG"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.name_prefix}-data-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "data_postgres_from_edge" {
  security_group_id            = aws_security_group.data.id
  description                  = "Allow PostgreSQL strictly from edge security group"
  referenced_security_group_id = aws_security_group.edge.id
  from_port                    = 5432
  to_port                      = 5432
  ip_protocol                  = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "edge_to_data_postgres" {
  security_group_id            = aws_security_group.edge.id
  description                  = "Allow edge tier to reach private data tier PostgreSQL"
  referenced_security_group_id = aws_security_group.data.id
  from_port                    = 5432
  to_port                      = 5432
  ip_protocol                  = "tcp"
}

# Least-privilege IAM Role + Instance Profile for EC2 (enables AWS SSM Session Manager)
data "aws_iam_policy_document" "ec2_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "edge" {
  name               = "role-${var.name_prefix}-edge"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy_attachment" "edge_ssm" {
  role       = aws_iam_role.edge.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "edge" {
  name = "profile-${var.name_prefix}-edge"
  role = aws_iam_role.edge.name
}
