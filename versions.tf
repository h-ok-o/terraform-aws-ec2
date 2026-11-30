terraform {
  required_version = ">= 1.14.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.47" # aws_acm_certificate.private_key_wo
    }
  }
}
