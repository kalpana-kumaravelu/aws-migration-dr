resource "aws_ecr_repository" "app" {
  name                 = "tf-asset-app"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = true
  }

  tags = {
    Name = "tf-asset-app"
  }
}