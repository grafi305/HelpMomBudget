# One row per user per month, e.g.
#   userId = "mom", month = "2026-12", totalCents = 48500, updatedAt = "..."
#
# userId is the partition key and month is the sort key, so
# "get every month for this user, in order" is a single cheap query.
resource "aws_dynamodb_table" "monthly_totals" {
  name         = "${local.name_prefix}-monthly-totals"
  billing_mode = "PAY_PER_REQUEST" # pay per read/write, nothing when idle

  hash_key  = "userId"
  range_key = "month"

  # Only key attributes are declared here; other fields (totalCents,
  # updatedAt) are added freely by the Lambda.
  attribute {
    name = "userId"
    type = "S"
  }

  attribute {
    name = "month"
    type = "S"
  }

  # Lets you restore the table to any second in the last 35 days.
  point_in_time_recovery {
    enabled = true
  }

  # AWS refuses to delete the table until this is turned off first.
  deletion_protection_enabled = true
}
