terraform {
  required_version = ">= 1.17"

  required_providers {
    # 版は .terraform.lock.hcl が固定する。ここは範囲の指定 (Renovate が両方を更新する)
    google = {
      source  = "hashicorp/google"
      version = "~> 8.12"
    }
    # IAP のサービス エージェントを作るリソース (google_project_service_identity) が google-beta にしかない
    google-beta = {
      source  = "hashicorp/google-beta"
      version = "~> 8.12"
    }
  }
}
