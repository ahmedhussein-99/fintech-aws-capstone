terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# تحديد المنطقة (Region) والتاجز اللي هتمشي على كل الموارد
provider "aws" {
  region = "us-east-1"

  default_tags {
    tags = {
      Project           = "FinTechGlobal"
      Environment       = "Production"
      Owner             = "Ahmed hussein"
      ManagedBy         = "Terraform"
      CostCenter        = "CC-12345"
      DataClassification = "Confidential"
    }
  }
}