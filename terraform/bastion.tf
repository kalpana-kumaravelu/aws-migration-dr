data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

resource "aws_security_group" "bastion" {
  count = var.enable_bastion ? 1 : 0

  name        = "tf-bastion-sg"
  description = "Temporary jump host for loading the database"
  vpc_id      = aws_vpc.tf_vpc.id

  tags = {
    Name = "tf-bastion-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "bastion_ssh_from_my_ip" {
  count = var.enable_bastion ? 1 : 0

  security_group_id = aws_security_group.bastion[0].id
  description       = "SSH from my IP"
  cidr_ipv4         = var.my_ip_cidr
  ip_protocol       = "tcp"
  from_port         = 22
  to_port           = 22
}

resource "aws_vpc_security_group_egress_rule" "bastion_to_db" {
  count = var.enable_bastion ? 1 : 0

  security_group_id            = aws_security_group.bastion[0].id
  description                  = "Postgres to the database group"
  referenced_security_group_id = aws_security_group.db.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

resource "aws_vpc_security_group_ingress_rule" "db_from_bastion" {
  count = var.enable_bastion ? 1 : 0

  security_group_id            = aws_security_group.db.id
  description                  = "Postgres from the bastion group"
  referenced_security_group_id = aws_security_group.bastion[0].id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

resource "aws_instance" "bastion" {
  count = var.enable_bastion ? 1 : 0

  ami                         = data.aws_ami.ubuntu.id
  instance_type               = "t3.micro"
  subnet_id                   = aws_subnet.public_app.id
  vpc_security_group_ids      = [aws_security_group.bastion[0].id]
  key_name                    = var.key_name
  associate_public_ip_address = true

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    encrypted   = true
    volume_type = "gp3"
    volume_size = 8
  }

  tags = {
    Name = "tf-bastion"
  }
}