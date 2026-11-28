# Security groups for the application and database tiers
resource "aws_security_group" "app" {
  name        = "tf-app-sg"
  description = "App (Fargate) security group"
  vpc_id      = aws_vpc.tf_vpc.id

  tags = {
    Name = "tf-app-sg"
  }
}

resource "aws_security_group" "db" {
  name        = "tf-db-sg"
  description = "Database security group"
  vpc_id      = aws_vpc.tf_vpc.id

  tags = {
    Name = "tf-db-sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "app_from_my_ip" {
  security_group_id = aws_security_group.app.id
  description       = "App port 5000 from my IP"
  cidr_ipv4         = var.my_ip_cidr
  ip_protocol       = "tcp"
  from_port         = 5000
  to_port           = 5000
}

resource "aws_vpc_security_group_egress_rule" "app_https_out" {
  security_group_id = aws_security_group.app.id
  description       = "HTTPS out for ECR image pull and CloudWatch logs"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_vpc_security_group_egress_rule" "app_to_db" {
  security_group_id            = aws_security_group.app.id
  description                  = "Postgres to the database group"
  referenced_security_group_id = aws_security_group.db.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

resource "aws_vpc_security_group_ingress_rule" "db_from_app" {
  security_group_id            = aws_security_group.db.id
  description                  = "Postgres from the app group only"
  referenced_security_group_id = aws_security_group.app.id
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
}

resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.tf_vpc.id

  tags = {
    Name = "tf-default-sg-locked"
  }
}