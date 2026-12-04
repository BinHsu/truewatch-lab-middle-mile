# Same three tags on everything through default_tags (the module/resources also set them explicitly, because
# default_tags do not reach what EKS launches from the launch template). Local state only, outside git: scripts/tf/tf.sh
# initialises it at .tools/run/tf-<trainee>/<chapter>.tfstate. allowed_account_ids is the Terraform form of
# EXPECT_ACCOUNT: a plan against any other account stops before reading anything.
terraform {
  required_version = "~> 1.15"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "6.75.0"
    }
  }
  backend "local" {}
}

provider "aws" {
  region              = var.region
  allowed_account_ids = var.expect_account == "" ? null : [var.expect_account]
  default_tags {
    tags = {
      Owner    = var.trainee
      Purpose  = "truewatch-lab-middle-mile"
      "tw-poc" = "mile-week4"
    }
  }
}

variable "trainee" {
  type        = string
  description = "Lowercase letters and digits (TF_VAR_trainee, set by scripts/tf/tf.sh from TRAINEE)."
  validation {
    condition     = can(regex("^[a-z0-9]+$", var.trainee))
    error_message = "trainee must be lowercase letters and digits."
  }
}

variable "region" {
  type    = string
  default = "us-east-1"
}

variable "expect_account" {
  type        = string
  description = "12-digit AWS account id the run must use (EXPECT_ACCOUNT); empty = no check."
  default     = ""
  validation {
    condition     = var.expect_account == "" || can(regex("^[0-9]{12}$", var.expect_account))
    error_message = "expect_account must be empty or a 12-digit account id."
  }
}
