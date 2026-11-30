output "audit_bucket_id" {
  description = "監査ログバケットの ID (adgrams-audit)"
  value       = google_logging_project_bucket_config.audit.bucket_id
}

output "audit_bucket_path" {
  description = "監査ログバケットの完全な名前 (projects/{p}/locations/{l}/buckets/adgrams-audit)"
  value       = local.bucket_path
}

output "audit_log_view" {
  description = "監査ログのビューの完全な名前 (AUDIT_LOG_VIEW)"
  value       = local.view_path
}

