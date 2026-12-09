output "monthly_totals_table_name" {
  description = "Name of the DynamoDB table holding each month's total."
  value       = aws_dynamodb_table.monthly_totals.name
}

output "save_month_function_name" {
  description = "Name of the Lambda that saves a month's total."
  value       = aws_lambda_function.save_month.function_name
}

output "api_url" {
  description = "Base URL for the iPhone app's HTTPBudgetAPI(baseURL:)."
  value       = aws_api_gateway_stage.budget.invoke_url
}

output "api_key" {
  description = "The iPhone app's API key. Show it with: terraform output -raw api_key"
  value       = aws_api_gateway_api_key.ios_app.value
  sensitive   = true
}
