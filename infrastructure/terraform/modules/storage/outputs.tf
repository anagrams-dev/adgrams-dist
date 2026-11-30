output "uploads_bucket" {
  description = "一時置き場のバケットの名前 (UPLOAD_BUCKET)"
  value       = google_storage_bucket.uploads.name
}
