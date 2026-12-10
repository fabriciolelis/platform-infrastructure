terraform {
  required_version = ">= 1.17"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

# An SNS topic without encryption is a HIGH misconfiguration (AWS-0095).
resource "aws_sns_topic" "alerts" {
  name = "alerts"
}
