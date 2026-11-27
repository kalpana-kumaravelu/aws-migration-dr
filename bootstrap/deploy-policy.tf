locals {
  dp_account = data.aws_caller_identity.current.account_id
  dp_regions = ["us-west-2", "us-east-2"]
  dp_bucket  = "kalpana-aws-migration-dr-tfstate"
}

resource "aws_iam_policy" "deploy_scoped" {
  name        = "github-actions-deploy-scoped"
  description = "Scoped permissions for the Deploy and Recover workflows"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "NetworkAndEc2"
        Effect = "Allow"
        Action = [
          "ec2:CreateTags", "ec2:CreateVpc", "ec2:ModifyVpcAttribute",
          "ec2:CreateSubnet", "ec2:ModifySubnetAttribute",
          "ec2:CreateInternetGateway", "ec2:AttachInternetGateway",
          "ec2:CreateRouteTable", "ec2:CreateRoute", "ec2:AssociateRouteTable",
          "ec2:CreateSecurityGroup",
          "ec2:AuthorizeSecurityGroupIngress", "ec2:AuthorizeSecurityGroupEgress",
          "ec2:RevokeSecurityGroupIngress", "ec2:RevokeSecurityGroupEgress",
          "ec2:DescribeAvailabilityZones", "ec2:DescribeImages",
          "ec2:DescribeInternetGateways", "ec2:DescribeNetworkAcls",
          "ec2:DescribeNetworkInterfaces", "ec2:DescribeRouteTables",
          "ec2:DescribeSecurityGroupRules", "ec2:DescribeSecurityGroups",
          "ec2:DescribeSubnets", "ec2:DescribeVpcs", "ec2:DescribeVpcAttribute",
          "ec2:GetInstanceUefiData"
        ]
        Resource  = "*"
        Condition = { StringEquals = { "aws:RequestedRegion" = local.dp_regions } }
      },
      {
        Sid       = "EcsTaskDefinitions"
        Effect    = "Allow"
        Action    = ["ecs:RegisterTaskDefinition", "ecs:DeregisterTaskDefinition", "ecs:DescribeTaskDefinition"]
        Resource  = "*"
        Condition = { StringEquals = { "aws:RequestedRegion" = local.dp_regions } }
      },
      {
        Sid    = "EcsClusterAndTasks"
        Effect = "Allow"
        Action = [
          "ecs:CreateCluster", "ecs:DescribeClusters", "ecs:TagResource",
          "ecs:ListTagsForResource", "ecs:RunTask", "ecs:DescribeTasks"
        ]
        Resource = [
          "arn:aws:ecs:*:${local.dp_account}:cluster/tf-*",
          "arn:aws:ecs:*:${local.dp_account}:task-definition/tf-*:*",
          "arn:aws:ecs:*:${local.dp_account}:task/tf-*/*"
        ]
      },
      {
        Sid      = "EcrReadOnly"
        Effect   = "Allow"
        Action   = ["ecr:DescribeImages", "ecr:DescribeRepositories", "ecr:ListTagsForResource"]
        Resource = "arn:aws:ecr:*:${local.dp_account}:repository/tf-asset-app"
      },
      {
        Sid    = "Rds"
        Effect = "Allow"
        Action = [
          "rds:CreateDBInstance", "rds:RestoreDBInstanceFromDBSnapshot",
          "rds:CreateDBSubnetGroup", "rds:AddTagsToResource", "rds:ListTagsForResource",
          "rds:DescribeDBInstances", "rds:DescribeDBSubnetGroups", "rds:ModifyDBInstance", "rds:DescribeDBSnapshots"
        ]
        Resource  = "*"
        Condition = { StringEquals = { "aws:RequestedRegion" = local.dp_regions } }
      },
      {
        Sid      = "KmsOnlyThroughRdsAndSecrets"
        Effect   = "Allow"
        Action   = ["kms:CreateGrant", "kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"]
        Resource = "*"
        Condition = {
          StringEquals = {
            "kms:ViaService" = [
              "rds.us-west-2.amazonaws.com", "rds.us-east-2.amazonaws.com",
              "secretsmanager.us-west-2.amazonaws.com", "secretsmanager.us-east-2.amazonaws.com"
            ]
          }
        }
      },
      {
        Sid    = "SecretsForTheStack"
        Effect = "Allow"
        Action = [
          "secretsmanager:CreateSecret", "secretsmanager:DescribeSecret",
          "secretsmanager:GetResourcePolicy", "secretsmanager:ListSecretVersionIds",
          "secretsmanager:PutResourcePolicy", "secretsmanager:PutSecretValue",
          "secretsmanager:TagResource"
        ]
        Resource = [
          "arn:aws:secretsmanager:*:${local.dp_account}:secret:tf-*",
          "arn:aws:secretsmanager:*:${local.dp_account}:secret:rds!db-*"
        ]
      },
      {
        Sid      = "LogGroupsRead"
        Effect   = "Allow"
        Action   = ["logs:DescribeLogGroups", "logs:ListTagsForResource"]
        Resource = "arn:aws:logs:*:${local.dp_account}:log-group:*"
      },
      {
        Sid      = "LogGroupsManage"
        Effect   = "Allow"
        Action   = ["logs:CreateLogGroup", "logs:PutRetentionPolicy", "logs:TagResource"]
        Resource = "arn:aws:logs:*:${local.dp_account}:log-group:/ecs/tf-*"
      },
      {
        Sid      = "ReadTheTaskRole"
        Effect   = "Allow"
        Action   = "iam:GetRole"
        Resource = "arn:aws:iam::${local.dp_account}:role/tf-asset-task-execution-role"
      },
      {
        Sid      = "PassTheTaskRoleOnlyToEcs"
        Effect   = "Allow"
        Action   = "iam:PassRole"
        Resource = "arn:aws:iam::${local.dp_account}:role/tf-asset-task-execution-role"
        Condition = {
          StringEquals = { "iam:PassedToService" = "ecs-tasks.amazonaws.com" }
        }
      },
      {
        Sid      = "StateBucketList"
        Effect   = "Allow"
        Action   = "s3:ListBucket"
        Resource = "arn:aws:s3:::${local.dp_bucket}"
      },
      {
        Sid    = "StateFilesAndLocks"
        Effect = "Allow"
        Action = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
        Resource = [
          "arn:aws:s3:::${local.dp_bucket}/terraform/terraform.tfstate",
          "arn:aws:s3:::${local.dp_bucket}/terraform/terraform.tfstate.tflock",
          "arn:aws:s3:::${local.dp_bucket}/env:/*/terraform/terraform.tfstate",
          "arn:aws:s3:::${local.dp_bucket}/env:/*/terraform/terraform.tfstate.tflock"
        ]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "deploy_scoped" {
  role       = aws_iam_role.github_deploy.name
  policy_arn = aws_iam_policy.deploy_scoped.arn
}