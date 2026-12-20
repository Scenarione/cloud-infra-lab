terraform {
  required_version = ">= 1.7.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.80"
    }
  }

  # For team/remote state, uncomment after bootstrapping an S3 bucket + DynamoDB lock (or S3 native lock):
  # backend "s3" {
  #   bucket       = "tfstate-cloud-infra-lab-<account-id>"
  #   key          = "prod/terraform.tfstate"
  #   region       = "ap-south-1"
  #   encrypt      = true
  #   use_lockfile = true
  # }
}
