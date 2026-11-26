resource "aws_cloudwatch_log_group" "app" {
  name              = "/ecs/tf-asset-app"
  retention_in_days = 7
}

resource "aws_ecs_cluster" "main" {
  name = "tf-asset-cluster"
}

resource "aws_ecs_task_definition" "app" {
  family                   = "tf-asset-app-task"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = data.aws_iam_role.task_execution.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([
    {
      name         = "app"
      image        = "${aws_ecr_repository.app.repository_url}:${var.image_tag}"
      essential    = true
      portMappings = [{ containerPort = 5000, protocol = "tcp" }]

      environment = [
        { name = "DB_HOST", value = aws_db_instance.db.address }
      ]

      secrets = [
        { name = "DB_PASSWORD", valueFrom = aws_secretsmanager_secret.app_db.arn }
      ]

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.app.name
          "awslogs-region"        = var.region
          "awslogs-stream-prefix" = "app"
        }
      }
    }
  ])
}