resource "aws_db_subnet_group" "db" {
  name       = "tf-db-subnet-group"
  subnet_ids = [aws_subnet.private_db_a.id, aws_subnet.private_db_b.id]

  tags = {
    Name = "tf-db-subnet-group"
  }
}

resource "aws_db_instance" "db" {
  identifier        = "tf-asset-db"
  engine            = "postgres"
  engine_version    = var.db_snapshot_identifier == null ? "14" : null
  instance_class    = "db.t4g.micro"
  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true

  snapshot_identifier         = var.db_snapshot_identifier
  db_name                     = var.db_snapshot_identifier == null ? "assetdb" : null
  username                    = var.db_snapshot_identifier == null ? "dbadmin" : null
  manage_master_user_password = var.db_snapshot_identifier == null ? true : null

  db_subnet_group_name   = aws_db_subnet_group.db.name
  vpc_security_group_ids = [aws_security_group.db.id]
  publicly_accessible    = false
  multi_az               = false

  backup_retention_period = 1
  skip_final_snapshot     = true
  deletion_protection     = false

  tags = {
    Name = "tf-asset-db"
  }
}