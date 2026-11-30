locals {
  ttl_collections = toset(["oauth_states", "rate_limits", "upload_quotas", "stored_events", "inbox"])

  # 単一項目の索引から外す項目 (暗号文・大きな項目を索引に入れない。docs/design/data-model.md の「索引」)
  # 入れ子の項目は、親の map の設定を引き継ぐ
  unindexed_fields = {
    "media_apps.client_secret"        = { collection = "media_apps", field = "client_secret" }
    "media_apps.developer_token"      = { collection = "media_apps", field = "developer_token" }
    "media_connections.refresh_token" = { collection = "media_connections", field = "refresh_token" }
    "media_connections.access_tokens" = { collection = "media_connections", field = "access_tokens" }
    "oauth_states.code_verifier"      = { collection = "oauth_states", field = "code_verifier" }
    "stored_events.event_body"        = { collection = "stored_events", field = "event_body" }
    "stored_events.context"           = { collection = "stored_events", field = "context" }
  }
}

# 専用のデータベース。(default) は使わない (削除保護と CMEK をこのデータベースにだけかける)
resource "google_firestore_database" "this" {
  project     = var.project_id
  name        = var.database_name
  location_id = var.location
  type        = "FIRESTORE_NATIVE"

  # 悲観的な排他: fastship-firestore の UnitOfWork が、読んだ文書をコミットまで握る前提
  concurrency_mode                  = "PESSIMISTIC"
  point_in_time_recovery_enablement = "POINT_IN_TIME_RECOVERY_ENABLED"
  delete_protection_state           = "DELETE_PROTECTION_ENABLED"

  # terraform destroy でも、データベースは消さずに state から外すだけにする
  deletion_policy = "ABANDON"

  dynamic "cmek_config" {
    for_each = var.kms_key_name == null ? [] : [var.kms_key_name]
    content {
      kms_key_name = cmek_config.value
    }
  }

  lifecycle {
    prevent_destroy = true
  }
}

# エミュレータは索引が無くても検索を通すので、検索を足したらここも直す

resource "google_firestore_index" "project_resources_media_project" {
  project     = var.project_id
  database    = google_firestore_database.this.name
  collection  = "project_resources"
  query_scope = "COLLECTION"

  fields {
    field_path = "media"
    order      = "ASCENDING"
  }

  fields {
    field_path = "project_id"
    order      = "ASCENDING"
  }
}

resource "google_firestore_index" "stored_events_unpublished" {
  project     = var.project_id
  database    = google_firestore_database.this.name
  collection  = "stored_events"
  query_scope = "COLLECTION"

  fields {
    field_path = "published_at"
    order      = "ASCENDING"
  }

  fields {
    field_path = "publish_failures"
    order      = "ASCENDING"
  }

  fields {
    field_path = "event_id"
    order      = "ASCENDING"
  }
}

# expire_at の単一項目の索引は外す (索引があると、期限の近い書き込みが偏るため)

resource "google_firestore_field" "ttl" {
  for_each = local.ttl_collections

  project    = var.project_id
  database   = google_firestore_database.this.name
  collection = each.value
  field      = "expire_at"

  ttl_config {}

  index_config {}
}

resource "google_firestore_field" "unindexed" {
  for_each = local.unindexed_fields

  project    = var.project_id
  database   = google_firestore_database.this.name
  collection = each.value.collection
  field      = each.value.field

  index_config {}
}

# クライアントの SDK からの道を閉じる (サーバーの IAM の呼び出しには効かない)

resource "google_firebaserules_ruleset" "deny_all" {
  project = var.project_id

  # ruleset は作り直しになる (中身を変えられない)。release が付け替わってから、古いものを消す
  lifecycle {
    create_before_destroy = true
  }

  source {
    files {
      name    = "firestore.rules"
      content = <<-EOT
        rules_version = '2';
        service cloud.firestore {
          match /databases/{database}/documents {
            match /{document=**} {
              allow read, write: if false;
            }
          }
        }
      EOT
    }
  }
}

# 名前付きのデータベースの release の名前は cloud.firestore/{データベース ID} (要確認)
resource "google_firebaserules_release" "firestore" {
  project      = var.project_id
  name         = "cloud.firestore/${google_firestore_database.this.name}"
  ruleset_name = google_firebaserules_ruleset.deny_all.name

  lifecycle {
    replace_triggered_by = [google_firebaserules_ruleset.deny_all]
  }
}

# API の SA だけに、データベース adgrams への読み書きを許す (IAM の条件で絞る。動作は PoC で確かめる)
resource "google_project_iam_member" "api_datastore_user" {
  project = var.project_id
  role    = "roles/datastore.user"
  member  = "serviceAccount:${var.api_service_account_email}"

  condition {
    title       = "adgrams-database-only"
    description = "データベース ${var.database_name} だけ"
    expression  = "resource.name == \"projects/${var.project_id}/databases/${var.database_name}\""
  }
}
