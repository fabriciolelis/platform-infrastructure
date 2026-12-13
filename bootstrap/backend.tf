# The state of this configuration lives in the bucket it creates. The first
# apply runs without this file, with local state; README.md has the steps.
terraform {
  backend "s3" {
    bucket       = "formula-insights-terraform-state-745d74"
    key          = "bootstrap/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }
}
