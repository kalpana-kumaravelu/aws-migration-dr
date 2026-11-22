output "plan_role_arn" {
  description = "Role the pull request workflow assumes"
  value       = aws_iam_role.github_plan.arn
}

output "push_role_arn" {
  description = "Role the build-and-push workflow assumes"
  value       = aws_iam_role.github_push.arn
}
output "state_bucket_name" {
  description = "S3 bucket that stores Terraform state"
  value       = aws_s3_bucket.tf_state.bucket
}
output "deploy_role_arn" {
  description = "Role the deploy workflow assumes"
  value       = aws_iam_role.github_deploy.arn
}