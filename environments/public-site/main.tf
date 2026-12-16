# The public site of ADR-011: a private bucket served by one CloudFront
# distribution, and the role the publication assumes through GitHub OIDC to
# upload it (platform-docs, architecture/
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

locals {
  # The publication job of this repository deploys from this GitHub
  # environment, which only accepts the main branch (README.md). GitHub names
  # the repository in the token's `sub` claim with the owner and repository
  # IDs (the immutable subject format), so a repository deleted and created
  # again under the same name does not match. The IDs are GitHub's, not AWS's:
  # `gh api repos/fabriciolelis/formula-insights-api/actions/oidc/customization/sub`.
  github_repository  = "fabriciolelis@8815495/formula-insights-api@1343952336"
  github_environment = "public-site"
}

# The name is public and global; the random suffix makes it unique without
# the account ID, which stays out of Git.
resource "aws_s3_bucket" "site" {
  bucket = "formula-insights-public-site-660e9c"
}

# SSE-S3 (AES256), as for the state bucket: the site is public content, and a
# customer managed KMS key would cost more than the site itself.
#trivy:ignore:AWS-0132
resource "aws_s3_bucket_server_side_encryption_configuration" "site" {
  bucket = aws_s3_bucket.site.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "site" {
  bucket = aws_s3_bucket.site.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Only this distribution reads the bucket, through Origin Access Control.
# s3:ListBucket makes S3 answer 404 instead of 403 for a missing page, so the
# distribution can serve 404.html. Requests without TLS are refused (AWS
# Security Hub control S3.5).
data "aws_iam_policy_document" "site_bucket" {
  statement {
    sid       = "CloudFrontReadsObjects"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.site.arn}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = [aws_cloudfront_distribution.site.arn]
    }
  }

  statement {
    sid       = "CloudFrontListsObjects"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.site.arn]

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = [aws_cloudfront_distribution.site.arn]
    }
  }

  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.site.arn,
      "${aws_s3_bucket.site.arn}/*",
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

resource "aws_s3_bucket_policy" "site" {
  bucket = aws_s3_bucket.site.id
  policy = data.aws_iam_policy_document.site_bucket.json

  # Public access is blocked before a bucket policy is attached.
  depends_on = [aws_s3_bucket_public_access_block.site]
}
