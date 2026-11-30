output "service_names" {
  description = "Cloud Run のサービスの名前 (キーは api・mcp・frontend)"
  value       = { for k, s in google_cloud_run_v2_service.this : k => s.name }
}

output "service_ids" {
  description = "Cloud Run のサービスの ID (キーは api・mcp・frontend)"
  value       = { for k, s in google_cloud_run_v2_service.this : k => s.id }
}

output "api_uri" {
  description = "API の run.app の URL (Cloud Run が返す値。locals の api_url と同じになるはず)"
  value       = google_cloud_run_v2_service.this["api"].uri
}
