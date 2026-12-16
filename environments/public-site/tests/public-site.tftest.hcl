# Checks the values the site's privacy, delivery and publication rely on. The
# mock provider needs no AWS credentials; apply runs against it, so every
# value is known.

mock_provider "aws" {
  # The provider checks that a policy is JSON; a mocked document would be a
  # random string.
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }

  # The distribution checks that the function ARN is an ARN.
  mock_resource "aws_cloudfront_function" {
    defaults = {
      arn = "arn:aws:cloudfront::000000000000:function/formula-insights-directory-index"
    }
  }

  mock_data "aws_cloudfront_cache_policy" {
    defaults = {
      id = "658327ea-f89d-4fab-a63d-7e88639e58f6"
    }
  }
}

run "bucket_is_private" {
  assert {
    condition = (
      aws_s3_bucket_public_access_block.site.block_public_acls &&
      aws_s3_bucket_public_access_block.site.block_public_policy &&
      aws_s3_bucket_public_access_block.site.ignore_public_acls &&
      aws_s3_bucket_public_access_block.site.restrict_public_buckets
    )
    error_message = "Public access to the site bucket is not fully blocked."
  }

  # Only the cloudfront.amazonaws.com service reads the bucket, and only for
  # this distribution.
  assert {
    condition = alltrue([
      for s in data.aws_iam_policy_document.site_bucket.statement :
      anytrue([for c in s.condition : c.variable == "AWS:SourceArn" && c.values == tolist([aws_cloudfront_distribution.site.arn])])
      if s.effect != "Deny"
    ])
    error_message = "A bucket policy statement allows more than this distribution."
  }

  assert {
    condition = anytrue([
      for s in data.aws_iam_policy_document.site_bucket.statement :
      s.effect == "Deny" && anytrue([for c in s.condition : c.variable == "aws:SecureTransport" && c.values == tolist(["false"])])
    ])
    error_message = "The bucket policy does not refuse requests without TLS."
  }
}

run "distribution" {
  assert {
    condition     = aws_cloudfront_distribution.site.price_class == "PriceClass_100"
    error_message = "The distribution is not limited to PriceClass_100."
  }

  assert {
    condition     = aws_cloudfront_distribution.site.default_cache_behavior[0].viewer_protocol_policy == "redirect-to-https"
    error_message = "HTTP requests are not redirected to HTTPS."
  }

  assert {
    condition     = toset(aws_cloudfront_distribution.site.default_cache_behavior[0].allowed_methods) == toset(["GET", "HEAD"])
    error_message = "The distribution accepts methods other than GET and HEAD."
  }

  assert {
    condition     = aws_cloudfront_distribution.site.default_cache_behavior[0].cache_policy_id == data.aws_cloudfront_cache_policy.caching_optimized.id
    error_message = "The default behaviour does not use the CachingOptimized policy."
  }

  assert {
    condition = anytrue([
      for f in aws_cloudfront_distribution.site.default_cache_behavior[0].function_association :
      f.event_type == "viewer-request" && f.function_arn == aws_cloudfront_function.directory_index.arn
    ])
    error_message = "Directory paths do not go through the index.html function."
  }

  assert {
    condition = anytrue([
      for r in aws_cloudfront_distribution.site.custom_error_response :
      r.error_code == 404 && r.response_code == 404 && r.response_page_path == "/404.html"
    ])
    error_message = "A missing page does not answer 404 with 404.html."
  }

  assert {
    condition     = aws_cloudfront_function.directory_index.publish
    error_message = "The index.html function is not published, so the distribution would run an old version."
  }
}

run "publication_role" {
  assert {
    condition     = aws_iam_openid_connect_provider.github.url == "https://token.actions.githubusercontent.com"
    error_message = "The OIDC provider is not GitHub Actions."
  }

  # Only the public-site environment of the publication repository, for the
  # STS audience.
  assert {
    condition = alltrue([
      for s in data.aws_iam_policy_document.publication_trust.statement : (
        anytrue([for c in s.condition : c.test == "StringEquals" && c.variable == "token.actions.githubusercontent.com:sub" && c.values == tolist(["repo:fabriciolelis@8815495/formula-insights-api@1343952336:environment:public-site"])]) &&
        anytrue([for c in s.condition : c.test == "StringEquals" && c.variable == "token.actions.githubusercontent.com:aud" && c.values == tolist(["sts.amazonaws.com"])])
      )
    ])
    error_message = "The role trusts more than the public-site environment of formula-insights-api."
  }

  # Writes reach only the site bucket and its distribution.
  assert {
    condition = alltrue(flatten([
      for s in data.aws_iam_policy_document.publication.statement : [
        for r in s.resources : contains([
          aws_s3_bucket.site.arn,
          "${aws_s3_bucket.site.arn}/*",
          aws_cloudfront_distribution.site.arn,
        ], r)
      ]
    ]))
    error_message = "The publication role reaches resources other than the site bucket and distribution."
  }
}
