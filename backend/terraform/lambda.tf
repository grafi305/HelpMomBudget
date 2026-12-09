# The save_month Lambda: receives a month's total from API Gateway and
# writes it to the DynamoDB table.

locals {
  save_month_name = "${local.name_prefix}-save-month"
}

# Zip just the handler file (not the tests or the local .venv).
# Terraform re-zips and redeploys automatically whenever app.py changes.
data "archive_file" "save_month" {
  type        = "zip"
  source_file = "${path.module}/../lambda/save_month/app.py"
  output_path = "${path.module}/build/save_month.zip"

  # Same file permissions in the zip on every OS, so Windows, macOS and the
  # CI runner all produce an identical zip and nobody redeploys needlessly.
  output_file_mode = "0644"
}

resource "aws_lambda_function" "save_month" {
  function_name = local.save_month_name
  role          = aws_iam_role.save_month.arn

  runtime       = "python3.13"
  architectures = ["arm64"] # Graviton: about 20% cheaper than x86
  handler       = "app.handler"
  memory_size   = 256 # Lambda CPU scales with memory; 128 MB is too slow for boto3
  timeout       = 10

  filename         = data.archive_file.save_month.output_path
  source_code_hash = data.archive_file.save_month.output_base64sha256

  environment {
    variables = {
      TABLE_NAME = aws_dynamodb_table.monthly_totals.name
      USER_ID    = "mom"
    }
  }

  # Create the log group first, so Lambda uses ours (with retention)
  # instead of making one that keeps logs forever.
  depends_on = [aws_cloudwatch_log_group.save_month]
}

resource "aws_cloudwatch_log_group" "save_month" {
  name              = "/aws/lambda/${local.save_month_name}"
  retention_in_days = 14
}

# ---------------------------------------------------------------------------
# Permissions (least privilege): the function may write rows to this one
# table and write its own logs. Nothing else.
# ---------------------------------------------------------------------------

resource "aws_iam_role" "save_month" {
  name = "${local.save_month_name}-role"

  # Who may use this role: only the Lambda service.
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "save_month" {
  name = "save-month-permissions"
  role = aws_iam_role.save_month.id

  # What the role may do.
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "WriteMonthlyTotals"
        Effect   = "Allow"
        Action   = ["dynamodb:PutItem"]
        Resource = aws_dynamodb_table.monthly_totals.arn
      },
      {
        Sid      = "WriteOwnLogs"
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.save_month.arn}:*"
      },
    ]
  })
}
