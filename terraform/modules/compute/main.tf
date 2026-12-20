data "aws_ami" "ubuntu_2404" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

resource "aws_key_pair" "operator" {
  key_name   = "kp-${var.name_prefix}"
  public_key = var.ssh_public_key
}

resource "aws_instance" "edge" {
  ami                         = data.aws_ami.ubuntu_2404.id
  instance_type               = var.instance_type
  subnet_id                   = var.edge_subnet_id
  vpc_security_group_ids      = [var.edge_sg_id]
  iam_instance_profile        = var.instance_profile_name
  key_name                    = aws_key_pair.operator.key_name
  associate_public_ip_address = false
  ebs_optimized               = true

  # Enforce IMDSv2 to mitigate SSRF credential theft
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 30
    encrypted             = true
    delete_on_termination = true
  }

  user_data = templatefile(var.cloud_init_template, {
    admin_username = "ubuntu"
    admin_ssh_cidr = var.admin_ssh_cidr
  })

  user_data_replace_on_change = true

  tags = {
    Name = "ec2-${var.name_prefix}-edge"
  }
}

resource "aws_eip" "edge" {
  domain   = "vpc"
  instance = aws_instance.edge.id

  tags = {
    Name = "eip-${var.name_prefix}-edge"
  }
}
