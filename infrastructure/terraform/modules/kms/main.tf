locals {
  # 鍵の使い方 (トークンごとの鍵を KMS で包む・AAD) は docs/design/data-model.md
  data_keys = toset(["media-tokens", "media-app-credentials"])

  rotation_period            = "7776000s"
  destroy_scheduled_duration = "2592000s"
}

resource "google_kms_key_ring" "this" {
  project  = var.project_id
  name     = "adgrams"
  location = var.location
}

resource "google_kms_crypto_key" "data" {
  for_each = local.data_keys

  name                       = each.value
  key_ring                   = google_kms_key_ring.this.id
  purpose                    = "ENCRYPT_DECRYPT"
  rotation_period            = local.rotation_period
  destroy_scheduled_duration = local.destroy_scheduled_duration

  version_template {
    algorithm        = "GOOGLE_SYMMETRIC_ENCRYPTION"
    protection_level = var.protection_level
  }

  lifecycle {
    prevent_destroy = true
  }
}

# 暗号・復号できるのは API の SA だけ。MCP と Frontend の SA には付けない
resource "google_kms_crypto_key_iam_member" "api" {
  for_each = google_kms_crypto_key.data

  crypto_key_id = each.value.id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = "serviceAccount:${var.api_service_account_email}"
}

resource "google_kms_crypto_key" "firestore" {
  count = var.enable_firestore_cmek ? 1 : 0

  name                       = "firestore"
  key_ring                   = google_kms_key_ring.this.id
  purpose                    = "ENCRYPT_DECRYPT"
  rotation_period            = local.rotation_period
  destroy_scheduled_duration = local.destroy_scheduled_duration

  version_template {
    algorithm        = "GOOGLE_SYMMETRIC_ENCRYPTION"
    protection_level = var.protection_level
  }

  lifecycle {
    prevent_destroy = true
  }
}

# Firestore のサービスエージェント (初めて使うときに作られる。無ければ先に作る必要がある (要確認))
resource "google_kms_crypto_key_iam_member" "firestore_agent" {
  count = var.enable_firestore_cmek ? 1 : 0

  crypto_key_id = google_kms_crypto_key.firestore[0].id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = "serviceAccount:service-${var.project_number}@gcp-sa-firestore.iam.gserviceaccount.com"
}

resource "google_project_iam_audit_config" "kms" {
  project = var.project_id
  service = "cloudkms.googleapis.com"

  audit_log_config {
    log_type = "DATA_READ"
  }

  audit_log_config {
    log_type = "DATA_WRITE"
  }
}
