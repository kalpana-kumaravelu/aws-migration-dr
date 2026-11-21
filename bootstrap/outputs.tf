output "plan_role_arn" {
  description = "Role the pull request workflow assumes"
  value       = aws_iam_role.github_plan.arn
}