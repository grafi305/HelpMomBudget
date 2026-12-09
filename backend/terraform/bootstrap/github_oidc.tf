# Lets GitHub Actions sign in to AWS with short-lived credentials (OIDC)
# instead of storing access keys in GitHub.
#
# How it works: each workflow run gets a signed token from GitHub saying
# "I am repo X, running for event Y". AWS checks the signature and the
# conditions below, then hands out temporary credentials (valid ~1 hour)
# for one of these roles.
#
#   plan role  : pull requests      -> read-only, can run `terraform plan`
#   apply role : the "dev" GitHub   -> can change this project's resources
#                environment (main)    and nothing else

variable "github_repository" {
  description = "GitHub repository allowed to deploy, in GitHub's immutable OIDC form: owner@owner-id/repo@repo-id."
  type        = string
  # Repos created after July 2026 put numeric IDs in the token's subject.
  # The IDs never change, so a deleted-and-recreated repo (or someone who
  # later takes the same name) can't reuse this trust. Look them up with:
  #   https://api.github.com/repos/grafi305/HelpMomBudget  ("owner.id", "id")
  default = "grafi305@68798737/HelpMomBudget@1482820238"
}

locals {
  account_id   = data.aws_caller_identity.current.account_id
  state_bucket = aws_s3_bucket.tfstate.arn
  state_key    = "helpmombudget/dev/terraform.tfstate"
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

# Who may assume a role: GitHub's OIDC provider, for this repo only, and only
# for the given "subject" (which event or environment the run is for).
data "aws_iam_policy_document" "github_trust" {
  for_each = {
    plan  = "repo:${var.github_repository}:pull_request"
    apply = "repo:${var.github_repository}:environment:dev"
  }

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = [each.value]
    }
  }
}

# ---------------------------------------------------------------------------
# Plan role (pull requests): read everything, write only the state lock file.
# ---------------------------------------------------------------------------

resource "aws_iam_role" "github_plan" {
  name                 = "helpmombudget-github-plan"
  assume_role_policy   = data.aws_iam_policy_document.github_trust["plan"].json
  max_session_duration = 3600
}

resource "aws_iam_role_policy_attachment" "github_plan_readonly" {
  role       = aws_iam_role.github_plan.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

resource "aws_iam_role_policy" "github_plan_state_lock" {
  name = "terraform-state-lock"
  role = aws_iam_role.github_plan.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "StateLockFile"
      Effect   = "Allow"
      Action   = ["s3:PutObject", "s3:DeleteObject"]
      Resource = "${local.state_bucket}/${local.state_key}.tflock"
    }]
  })
}

# ---------------------------------------------------------------------------
# Apply role (main branch, "dev" environment): read everything, and change
# only resources whose names start with "helpmombudget-".
# ---------------------------------------------------------------------------

resource "aws_iam_role" "github_apply" {
  name                 = "helpmombudget-github-apply"
  assume_role_policy   = data.aws_iam_policy_document.github_trust["apply"].json
  max_session_duration = 3600
}

resource "aws_iam_role_policy_attachment" "github_apply_readonly" {
  role       = aws_iam_role.github_apply.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

resource "aws_iam_role_policy" "github_apply_deploy" {
  name = "deploy-helpmombudget"
  role = aws_iam_role.github_apply.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "TerraformState"
        Effect   = "Allow"
        Action   = ["s3:PutObject", "s3:DeleteObject"]
        Resource = ["${local.state_bucket}/${local.state_key}", "${local.state_bucket}/${local.state_key}.tflock"]
      },
      {
        Sid      = "DynamoDB"
        Effect   = "Allow"
        Action   = ["dynamodb:*"]
        Resource = "arn:aws:dynamodb:${var.region}:${local.account_id}:table/helpmombudget-*"
      },
      {
        Sid      = "Lambda"
        Effect   = "Allow"
        Action   = ["lambda:*"]
        Resource = "arn:aws:lambda:${var.region}:${local.account_id}:function:helpmombudget-*"
      },
      {
        Sid      = "Logs"
        Effect   = "Allow"
        Action   = ["logs:*"]
        Resource = "arn:aws:logs:${var.region}:${local.account_id}:log-group:/aws/lambda/helpmombudget-*"
      },
      {
        # API Gateway ARNs don't contain names, so this is scoped to the region.
        Sid      = "ApiGateway"
        Effect   = "Allow"
        Action   = ["apigateway:GET", "apigateway:POST", "apigateway:PUT", "apigateway:PATCH", "apigateway:DELETE"]
        Resource = "arn:aws:apigateway:${var.region}::/*"
      },
      {
        # Only the app's own roles (helpmombudget-dev-*), never these GitHub
        # roles (helpmombudget-github-*), so the pipeline can't grant itself
        # more permissions.
        Sid    = "LambdaExecutionRoles"
        Effect = "Allow"
        Action = [
          "iam:CreateRole", "iam:DeleteRole", "iam:UpdateRole", "iam:UpdateAssumeRolePolicy",
          "iam:TagRole", "iam:UntagRole",
          "iam:PutRolePolicy", "iam:DeleteRolePolicy",
        ]
        Resource = "arn:aws:iam::${local.account_id}:role/helpmombudget-dev-*"
      },
      {
        Sid      = "PassRoleToLambdaOnly"
        Effect   = "Allow"
        Action   = ["iam:PassRole"]
        Resource = "arn:aws:iam::${local.account_id}:role/helpmombudget-dev-*"
        Condition = {
          StringEquals = { "iam:PassedToService" = "lambda.amazonaws.com" }
        }
      },
    ]
  })
}

output "github_plan_role_arn" {
  value = aws_iam_role.github_plan.arn
}

output "github_apply_role_arn" {
  value = aws_iam_role.github_apply.arn
}
