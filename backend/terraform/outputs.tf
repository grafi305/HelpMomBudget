output "monthly_totals_table_name" {
  description = "Name of the DynamoDB table holding each month's total."
  value       = aws_dynamodb_table.monthly_totals.name
}
