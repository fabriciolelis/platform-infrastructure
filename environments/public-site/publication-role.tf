# GitHub Actions exchanges its OIDC token for short-lived credentials of the
# publication role; no AWS key is stored in GitHub. AWS checks GitHub's
# certificate against its own trusted CAs, so no thumbprint is pinned.
resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

# Only a job of the publication repository that runs in the public-site
# environment can assume the role. The environment accepts only main, so
# another repository, another branch, a pull request or a job without the
# environment is refused.
data "aws_iam_policy_document" "publication_trust" {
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
      values   = ["repo:${local.github_repository}:environment:${local.github_environment}"]
    }
  }
}

resource "aws_iam_role" "publication" {
  name                 = "formula-insights-publication"
  description          = "Uploads the public site and invalidates its distribution, from the publication workflow."
  assume_role_policy   = data.aws_iam_policy_document.publication_trust.json
  max_session_duration = 3600
}

# Sync the rendered site into the bucket, deleting pages no longer rendered,
# then invalidate the distribution and wait for the invalidation.
data "aws_iam_policy_document" "publication" {
  statement {
    sid       = "ListSite"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.site.arn]
  }

  statement {
    sid       = "WriteSite"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.site.arn}/*"]
  }

  statement {
    sid       = "InvalidateSite"
    actions   = ["cloudfront:CreateInvalidation", "cloudfront:GetInvalidation"]
    resources = [aws_cloudfront_distribution.site.arn]
  }
}

resource "aws_iam_role_policy" "publication" {
  name   = "publish-site"
  role   = aws_iam_role.publication.id
  policy = data.aws_iam_policy_document.publication.json
}
