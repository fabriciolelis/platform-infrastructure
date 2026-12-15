resource "aws_cloudfront_origin_access_control" "site" {
  name                              = "formula-insights-public-site"
  description                       = "CloudFront reads the public site bucket."
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_cloudfront_function" "directory_index" {
  name    = "formula-insights-directory-index"
  runtime = "cloudfront-js-2.0"
  comment = "Serves index.html for directory paths."
  publish = true
  code    = file("${path.module}/index.js")
}

# The managed policy caches for a day at the edge and compresses with gzip and
# Brotli; the publication invalidates /* after every upload.
data "aws_cloudfront_cache_policy" "caching_optimized" {
  name = "Managed-CachingOptimized"
}

# Pay-as-you-go: the account is on the AWS Free plan, which cannot subscribe
# to a flat-rate plan (issue #8). The distribution uses a cache policy and
# Origin Access Control, so it stays eligible for the flat-rate Free plan once
# the account is upgraded.
#
# No WAF web ACL: it is billed outside a flat-rate plan, and the site is
# static files with no form or login to protect.
# No access logs: the console's CloudFront reports cover the site's needs.
#trivy:ignore:AWS-0011
resource "aws_cloudfront_distribution" "site" {
  enabled             = true
  comment             = "Formula Insights public site"
  is_ipv6_enabled     = true
  http_version        = "http2and3"
  price_class         = "PriceClass_100"
  default_root_object = "index.html"

  origin {
    origin_id                = "site-bucket"
    domain_name              = aws_s3_bucket.site.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.site.id
  }

  default_cache_behavior {
    target_origin_id       = "site-bucket"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true
    cache_policy_id        = data.aws_cloudfront_cache_policy.caching_optimized.id

    function_association {
      event_type   = "viewer-request"
      function_arn = aws_cloudfront_function.directory_index.arn
    }
  }

  # A missing page answers 404 with the site's own 404.html, as on GitHub
  # Pages.
  custom_error_response {
    error_code            = 404
    response_code         = 404
    response_page_path    = "/404.html"
    error_caching_min_ttl = 300
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }
}
