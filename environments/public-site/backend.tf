# The state lives in the bucket that bootstrap/ creates, under its own key.
terraform {
  backend "s3" {
    bucket       = "formula-insights-terraform-state-745d74"
    key          = "environments/public-site/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }
}
