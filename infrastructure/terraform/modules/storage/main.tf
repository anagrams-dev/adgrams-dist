# クリエイティブの一時置き場。キーは {sub}/{upload_id}/{name}。作ってから 1 日で消える
resource "google_storage_bucket" "uploads" {
  project  = var.project_id
  name     = "${var.project_id}-adgrams-uploads"
  location = var.location

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  # 一時置き場なので版を持たず、消したものを残さない (soft delete は 0 秒)
  versioning {
    enabled = false
  }

  soft_delete_policy {
    retention_duration_seconds = 0
  }

  lifecycle_rule {
    condition {
      age = 1
    }
    action {
      type = "Delete"
    }
  }

  cors {
    origin          = [var.app_origin]
    method          = ["PUT"]
    response_header = ["Content-Type", "x-goog-content-length-range", "x-goog-if-generation-match"]
    max_age_seconds = 3600
  }

  # 中身は 1 日で消える一時置き場なので、バケットは prevent_destroy にしない
  force_destroy = false
}

# API は書くだけ、MCP は読むだけ。どちらも消せない (消すのはバケットの決まり)
resource "google_storage_bucket_iam_member" "api_creator" {
  bucket = google_storage_bucket.uploads.name
  role   = "roles/storage.objectCreator"
  member = "serviceAccount:${var.api_service_account_email}"
}

resource "google_storage_bucket_iam_member" "mcp_viewer" {
  bucket = google_storage_bucket.uploads.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${var.mcp_service_account_email}"
}

# V4 の署名付き URL を作る signBlob のため、API の SA が自分に tokenCreator を持つ
resource "google_service_account_iam_member" "api_self_token_creator" {
  service_account_id = var.api_service_account_name
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = "serviceAccount:${var.api_service_account_email}"
}
