# Public HTTPS API that the iPhone app calls:
#
#   PUT {api_url}/months/{month}     header: x-api-key: <key>
#
# API Gateway checks the API key, applies rate limits, then hands the
# request to the save_month Lambda.

resource "aws_api_gateway_rest_api" "budget" {
  name        = "${local.name_prefix}-api"
  description = "HelpMomBudget backend API"

  endpoint_configuration {
    types = ["REGIONAL"]
  }
}

# --- Routes: /months/{month} -------------------------------------------------

resource "aws_api_gateway_resource" "months" {
  rest_api_id = aws_api_gateway_rest_api.budget.id
  parent_id   = aws_api_gateway_rest_api.budget.root_resource_id
  path_part   = "months"
}

resource "aws_api_gateway_resource" "month" {
  rest_api_id = aws_api_gateway_rest_api.budget.id
  parent_id   = aws_api_gateway_resource.months.id
  path_part   = "{month}"
}

resource "aws_api_gateway_method" "put_month" {
  rest_api_id      = aws_api_gateway_rest_api.budget.id
  resource_id      = aws_api_gateway_resource.month.id
  http_method      = "PUT"
  authorization    = "NONE"
  api_key_required = true # requests without a valid x-api-key get 403

  request_parameters = {
    "method.request.path.month" = true
  }
}

# "Lambda proxy" integration: API Gateway passes the whole request to the
# Lambda and returns whatever statusCode/body the Lambda sends back.
resource "aws_api_gateway_integration" "put_month" {
  rest_api_id             = aws_api_gateway_rest_api.budget.id
  resource_id             = aws_api_gateway_resource.month.id
  http_method             = aws_api_gateway_method.put_month.http_method
  type                    = "AWS_PROXY"
  integration_http_method = "POST" # Lambda is always invoked with POST
  uri                     = aws_lambda_function.save_month.invoke_arn
}

# Allow this API (and only this API, on this route) to invoke the Lambda.
resource "aws_lambda_permission" "api_gateway" {
  statement_id  = "AllowApiGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.save_month.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_api_gateway_rest_api.budget.execution_arn}/*/PUT/months/*"
}

# --- Deployment and stage ----------------------------------------------------

# A deployment is a snapshot of the API. The triggers make Terraform take a
# new snapshot whenever a route, method or integration changes.
resource "aws_api_gateway_deployment" "budget" {
  rest_api_id = aws_api_gateway_rest_api.budget.id

  triggers = {
    redeployment = sha1(jsonencode([
      aws_api_gateway_resource.months.id,
      aws_api_gateway_resource.month.id,
      aws_api_gateway_method.put_month,
      aws_api_gateway_integration.put_month,
    ]))
  }

  lifecycle {
    create_before_destroy = true
  }

  depends_on = [aws_api_gateway_integration.put_month]
}

# The stage is the live, callable version of a deployment: .../dev/months/...
resource "aws_api_gateway_stage" "budget" {
  rest_api_id   = aws_api_gateway_rest_api.budget.id
  deployment_id = aws_api_gateway_deployment.budget.id
  stage_name    = var.environment
}

# --- API key and usage plan --------------------------------------------------

resource "aws_api_gateway_api_key" "ios_app" {
  name = "${local.name_prefix}-ios-app"
}

# Rate limits protect your bill: even if the key leaked, nobody could call
# the API more than this.
resource "aws_api_gateway_usage_plan" "ios_app" {
  name = "${local.name_prefix}-ios-app"

  api_stages {
    api_id = aws_api_gateway_rest_api.budget.id
    stage  = aws_api_gateway_stage.budget.stage_name
  }

  throttle_settings {
    rate_limit  = 5  # requests per second, on average
    burst_limit = 10 # short bursts allowed above that
  }

  quota_settings {
    limit  = 10000 # requests per month
    period = "MONTH"
  }
}

resource "aws_api_gateway_usage_plan_key" "ios_app" {
  key_id        = aws_api_gateway_api_key.ios_app.id
  key_type      = "API_KEY"
  usage_plan_id = aws_api_gateway_usage_plan.ios_app.id
}
