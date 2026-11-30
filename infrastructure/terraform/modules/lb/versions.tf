terraform {
  required_version = ">= 1.17"

  required_providers {
    # 版はルートの versions.tf と .terraform.lock.hcl が決める。ここは tflint (terraform_required_providers) のための範囲だけ
    google = {
      source  = "hashicorp/google"
      version = "~> 8.12"
    }
    google-beta = {
      source  = "hashicorp/google-beta"
      version = "~> 8.12"
    }
  }
}
