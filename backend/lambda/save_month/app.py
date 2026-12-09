"""Lambda handler: save one month's grocery total to DynamoDB.

Called by API Gateway as:

    PUT /months/{month}        e.g. PUT /months/2026-12
    {"month": "2026-12", "year": 2026, "monthNumber": 12, "totalCents": 48500}

Writing the same month again overwrites it (an "upsert"), so the app can
safely retry and can send the running total every time it changes.
"""

import json
import logging
import os
import re
from datetime import datetime, timezone

import boto3  # included in the Lambda Python runtime

logger = logging.getLogger()
logger.setLevel(logging.INFO)

MONTH_PATTERN = re.compile(r"^\d{4}-(0[1-9]|1[0-2])$")  # "2026-12"
MAX_TOTAL_CENTS = 10_000_000_000  # $100 million: anything bigger is a bug

# Create the DynamoDB client once, outside the handler (AWS best practice).
# This runs during Lambda's "init" phase, which gets extra CPU and doesn't
# count against the timeout, and the client is reused by every request
# this Lambda instance serves. TABLE_NAME isn't set in local unit tests,
# which swap in a fake table instead.
_table = boto3.resource("dynamodb").Table(os.environ["TABLE_NAME"]) if "TABLE_NAME" in os.environ else None


def get_table():
    return _table


def handler(event, context):
    month = (event.get("pathParameters") or {}).get("month", "")
    if not MONTH_PATTERN.match(month):
        return _response(400, {"error": "month must look like YYYY-MM"})

    try:
        body = json.loads(event.get("body") or "")
    except json.JSONDecodeError:
        return _response(400, {"error": "body must be valid JSON"})
    if not isinstance(body, dict):
        return _response(400, {"error": "body must be a JSON object"})

    if body.get("month", month) != month:
        return _response(400, {"error": "month in body does not match the URL"})

    total_cents = body.get("totalCents")
    # bool is a subclass of int in Python, so rule it out explicitly.
    if (
        not isinstance(total_cents, int)
        or isinstance(total_cents, bool)
        or not 0 <= total_cents <= MAX_TOTAL_CENTS
    ):
        return _response(400, {"error": "totalCents must be a whole number of cents, 0 or more"})

    # Single user for now. When sign-in (Cognito) is added, this will come
    # from the signed-in user's identity instead of configuration.
    user_id = os.environ.get("USER_ID", "mom")

    item = {
        "userId": user_id,
        "month": month,
        "totalCents": total_cents,
        "updatedAt": datetime.now(timezone.utc).isoformat(timespec="seconds"),
    }
    get_table().put_item(Item=item)

    logger.info("Saved total: userId=%s month=%s totalCents=%d", user_id, month, total_cents)
    return _response(200, item)


def _response(status_code, body):
    return {
        "statusCode": status_code,
        "headers": {"Content-Type": "application/json"},
        "body": json.dumps(body),
    }
