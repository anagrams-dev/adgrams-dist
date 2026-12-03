locals {
  base_services = [
    "run.googleapis.com",
    "compute.googleapis.com",
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "cloudresourcemanager.googleapis.com",
    "serviceusage.googleapis.com",
    "firestore.googleapis.com",
    "firebaserules.googleapis.com",
    "cloudkms.googleapis.com",
    "logging.googleapis.com",
    "storage.googleapis.com",
    "artifactregistry.googleapis.com",
    "certificatemanager.googleapis.com",
    "dns.googleapis.com", # ゾーンは作らないが、FQDN ルールを本物で確かめたのはこの API を有効にした形だけなので残す (外せるかは要確認)
    "iap.googleapis.com",
  ]

  # 媒体連携用の Google OAuth クライアントがこのプロジェクトにあるので、運用者のトークンで呼ぶ API も有効にする
  media_services = [
    "googleads.googleapis.com",
    "tagmanager.googleapis.com",
    "analyticsadmin.googleapis.com",
    "analyticsdata.googleapis.com",
    "drive.googleapis.com",
  ]

  optional_services = concat(
    var.enable_binary_authorization ? ["binaryauthorization.googleapis.com"] : [],
    var.enable_monitoring ? ["monitoring.googleapis.com"] : [],
  )

  services = toset(concat(local.base_services, local.media_services, local.optional_services))
}

resource "google_project_service" "this" {
  for_each = local.services

  project = var.project_id
  service = each.value

  # 消しても API は止めない (ほかのものが使っているかもしれない)
  disable_on_destroy = false
}
