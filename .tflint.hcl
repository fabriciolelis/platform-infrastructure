# TFLint rules for every configuration (scripts/check.sh). The AWS ruleset
# checks values the provider would only reject at plan or apply time.
plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

plugin "aws" {
  enabled = true
  version = "0.50.0"
  source  = "github.com/terraform-linters/tflint-ruleset-aws"
}
