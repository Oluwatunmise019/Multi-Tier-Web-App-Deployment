# Lambda function for secret rotation
resource "aws_secretsmanager_secret_rotation" "db_password" {
  count = var.enable_monitoring ? 1 : 0

  secret_id           = aws_secretsmanager_secret.db_password.id
  rotation_lambda_arn = aws_lambda_function.rotate_secret[0].arn

  rotation_rules {
    automatically_after_days = 30
  }
}

# IAM Role for Lambda secret rotation
resource "aws_iam_role" "lambda_rotation" {
  count = var.enable_monitoring ? 1 : 0

  name = "${local.name_prefix}-lambda-rotation-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-lambda-rotation-role"
    Tier = "security"
  })
}

# IAM Policy for Lambda secret rotation
resource "aws_iam_role_policy" "lambda_rotation" {
  count = var.enable_monitoring ? 1 : 0

  name = "${local.name_prefix}-lambda-rotation-policy"
  role = aws_iam_role.lambda_rotation[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "arn:aws:logs:${var.aws_region}:*:log-group:/aws/lambda/${local.name_prefix}-rotate-secret*"
      },
      {
        Effect = "Allow"
        Action = [
          "secretsmanager:DescribeSecret",
          "secretsmanager:GetSecretValue",
          "secretsmanager:PutSecretValue",
          "secretsmanager:UpdateSecretVersionStage"
        ]
        Resource = aws_secretsmanager_secret.db_password.arn
      },
      {
        Effect = "Allow"
        Action = [
          "rds:ModifyDBInstance",
          "rds:DescribeDBInstances"
        ]
        Resource = aws_db_instance.main.arn
      }
    ]
  })
}

# Lambda function for secret rotation
resource "aws_lambda_function" "rotate_secret" {
  count = var.enable_monitoring ? 1 : 0

  filename         = "${path.module}/rotate_secret.zip"
  function_name    = "${local.name_prefix}-rotate-secret"
  role            = aws_iam_role.lambda_rotation[0].arn
  handler         = "lambda_function.lambda_handler"
  runtime         = "python3.9"
  timeout         = 30

  environment {
    variables = {
      SECRETS_MANAGER_ENDPOINT = "https://secretsmanager.${var.aws_region}.amazonaws.com"
    }
  }

  tags = merge(local.common_tags, {
    Name = "${local.name_prefix}-rotate-secret"
    Tier = "security"
  })
}

# Create a placeholder Lambda deployment package
data "archive_file" "lambda_rotation" {
  count = var.enable_monitoring ? 1 : 0

  type        = "zip"
  output_path = "${path.module}/rotate_secret.zip"
  source {
    content = <<EOF
import boto3
import json
import logging

logger = logging.getLogger()
logger.setLevel(logging.INFO)

def lambda_handler(event, context):
    """
    Placeholder for secret rotation function.
    In production, implement proper secret rotation logic.
    """
    logger.info("Secret rotation triggered")
    return {
        'statusCode': 200,
        'body': json.dumps('Secret rotation completed')
    }
EOF
    filename = "lambda_function.py"
  }
}

# Lambda permission for Secrets Manager
resource "aws_lambda_permission" "allow_secrets_manager" {
  count = var.enable_monitoring ? 1 : 0

  statement_id  = "AllowExecutionFromSecretsManager"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.rotate_secret[0].function_name
  principal     = "secretsmanager.amazonaws.com"
}