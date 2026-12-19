# Checks the values ADR-004 and the state backend rely on. The mock provider
# needs no AWS credentials; apply runs against it, so every value is known.

mock_provider "aws" {
  # The provider checks that a bucket policy is JSON; a mocked document would
  # be a random string.
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

variables {
  budget_alert_email = "budget-owner@formula-insights.test"
}

run "budget" {
  assert {
    condition = (
      aws_budgets_budget.monthly.budget_type == "COST" &&
      aws_budgets_budget.monthly.limit_amount == "20" &&
      aws_budgets_budget.monthly.limit_unit == "USD" &&
      aws_budgets_budget.monthly.time_unit == "MONTHLY"
    )
    error_message = "The budget is not a USD 20 monthly cost budget."
  }

  assert {
    condition     = aws_budgets_budget.monthly.cost_types[0].include_credit == false
    error_message = "The budget counts cost after credits, so it stays at zero on the Free plan."
  }

  # notification is a set: compare its contents, not its positions.
  assert {
    condition = toset([
      for n in aws_budgets_budget.monthly.notification : n.threshold
      if n.notification_type == "ACTUAL" && n.comparison_operator == "GREATER_THAN" && n.threshold_type == "PERCENTAGE"
    ]) == toset([50, 80, 100])
    error_message = "The alerts are not at 50, 80 and 100% of actual cost."
  }

  assert {
    condition     = length(aws_budgets_budget.monthly.notification) == 3
    error_message = "The budget has alerts other than 50, 80 and 100% of actual cost."
  }

  assert {
    condition = alltrue([
      for n in aws_budgets_budget.monthly.notification :
      n.subscriber_email_addresses == toset([var.budget_alert_email])
    ])
    error_message = "An alert does not go to budget_alert_email."
  }
}

run "state_bucket" {
  assert {
    condition     = aws_s3_bucket_versioning.state.versioning_configuration[0].status == "Enabled"
    error_message = "Versioning is not enabled on the state bucket."
  }

  # rule is a set: look for the encryption in every rule.
  assert {
    condition = anytrue([
      for rule in aws_s3_bucket_server_side_encryption_configuration.state.rule : anytrue([
        for sse in rule.apply_server_side_encryption_by_default : sse.sse_algorithm == "AES256"
      ])
    ])
    error_message = "The state bucket is not encrypted with SSE-S3."
  }

  assert {
    condition = (
      aws_s3_bucket_public_access_block.state.block_public_acls &&
      aws_s3_bucket_public_access_block.state.block_public_policy &&
      aws_s3_bucket_public_access_block.state.ignore_public_acls &&
      aws_s3_bucket_public_access_block.state.restrict_public_buckets
    )
    error_message = "Public access to the state bucket is not fully blocked."
  }

  assert {
    condition = (
      aws_s3_bucket_versioning.state.bucket == aws_s3_bucket.state.id &&
      aws_s3_bucket_server_side_encryption_configuration.state.bucket == aws_s3_bucket.state.id &&
      aws_s3_bucket_public_access_block.state.bucket == aws_s3_bucket.state.id &&
      aws_s3_bucket_policy.state.bucket == aws_s3_bucket.state.id
    )
    error_message = "A state bucket setting is attached to another bucket."
  }
}

run "tls_only_policy" {
  assert {
    condition     = aws_s3_bucket_policy.state.policy == data.aws_iam_policy_document.state_tls_only.json
    error_message = "The state bucket policy is not the TLS-only policy."
  }

  assert {
    condition = anytrue([
      for s in data.aws_iam_policy_document.state_tls_only.statement :
      s.effect == "Deny" && contains(s.actions, "s3:*") &&
      toset(s.resources) == toset([aws_s3_bucket.state.arn, "${aws_s3_bucket.state.arn}/*"]) &&
      anytrue([
        for c in s.condition :
        c.test == "Bool" && c.variable == "aws:SecureTransport" && contains(c.values, "false")
      ])
    ])
    error_message = "The policy does not deny every S3 request without TLS on the bucket and its objects."
  }
}

run "rejects_an_invalid_alert_email" {
  command = plan

  variables {
    budget_alert_email = "not-an-e-mail"
  }

  expect_failures = [var.budget_alert_email]
}

run "rejects_the_example_alert_email" {
  command = plan

  variables {
    budget_alert_email = "budget-owner@example.com"
  }

  expect_failures = [var.budget_alert_email]
}
