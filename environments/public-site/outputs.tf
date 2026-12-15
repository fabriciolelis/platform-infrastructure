output "site_bucket" {
  description = "Name of the bucket the publication uploads the site to."
  value       = aws_s3_bucket.site.id
}

output "distribution_id" {
  description = "ID of the CloudFront distribution the publication invalidates."
  value       = aws_cloudfront_distribution.site.id
}

output "distribution_domain" {
  description = "Address of the site, a *.cloudfront.net name."
  value       = aws_cloudfront_distribution.site.domain_name
}

# The ARN holds the account ID, which stays out of Git and public settings:
# keep it in a GitHub secret (README.md).
output "publication_role_arn" {
  description = "ARN of the role the publication assumes through GitHub OIDC."
  value       = aws_iam_role.publication.arn
}
