terraform {
  required_version = ">= 1.6.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  backend "s3" {
    key            = "devops-challenge/terraform.tfstate"
    encrypt        = true
  }
}

provider "aws" {
  region = var.aws_region
}

module "ec2" {
  source        = "./modules/ec2"
  project_name  = var.project_name
  instance_type = var.instance_type
  key_name      = var.key_name
}
