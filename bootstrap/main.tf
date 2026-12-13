# The Terraform state bucket and the AWS Budget of ADR-004, the first always-on
# resources of ADR-011 (platform-docs, architecture/
# aws-time-boxed-validation-environment.md, "Always-on public site resources").

provider "aws" {
  region = "eu-north-1"

  default_tags {
    tags = {
      project      = "formula-insights"
      environment  = "public-site"
      "managed-by" = "terraform"
      owner        = "fabricio"
    }
  }
}

# The name is public and global; the random suffix makes it unique without
# the account ID, which stays out of Git.
resource "aws_s3_bucket" "state" {
  bucket = "formula-insights-terraform-state-745d74"

  # Every Terraform state of the repository lives here. README.md, Teardown,
  # says when and how to remove it.
  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id

  versioning_configuration {
    status = "Enabled"
  }
}

# SSE-S3 (AES256): free and managed by AWS. A customer managed KMS key costs
# about USD 1 a month, more than the whole site's estimate, for key-level
# access control that one maintainer with AdministratorAccess does not use.
#trivy:ignore:AWS-0132
resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket = aws_s3_bucket.state.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Requests without TLS are refused, whatever the client (AWS Security Hub
# control S3.5).
data "aws_iam_policy_document" "state_tls_only" {
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.state.arn,
      "${aws_s3_bucket.state.arn}/*",
    ]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "state" {
  bucket = aws_s3_bucket.state.id
  policy = data.aws_iam_policy_document.state_tls_only.json

  # Public access is blocked before a bucket policy is attached.
  depends_on = [aws_s3_bucket_public_access_block.state]
}

# USD 20 a month on actual cost, with e-mail alerts at 50, 80 and 100%
# (runbooks/aws-cost-control.md). The budget watches the whole account.
resource "aws_budgets_budget" "monthly" {
  name         = "formula-insights-monthly"
  budget_type  = "COST"
  limit_amount = "20"
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  # The Free plan pays usage with credits; counted after credits, the cost
  # stays at zero and no alert fires. Before credits, the alerts follow the
  # usage that is billed once the account moves to the paid plan.
  cost_types {
    include_credit = false
  }

  dynamic "notification" {
    for_each = [50, 80, 100]

    content {
      notification_type          = "ACTUAL"
      comparison_operator        = "GREATER_THAN"
      threshold                  = notification.value
      threshold_type             = "PERCENTAGE"
      subscriber_email_addresses = [var.budget_alert_email]
    }
  }
}
