ephemeral "random_password" "app_db" {
  length  = 32
  special = false
}

resource "aws_secretsmanager_secret" "app_db" {
  name                    = "tf-asset-app-db-password"
  description             = "Password for the appuser database role"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "app_db" {
  secret_id                = aws_secretsmanager_secret.app_db.id
  secret_string_wo         = var.app_db_password != null ? var.app_db_password : ephemeral.random_password.app_db.result
  secret_string_wo_version = 1
}