output "enabled_services" {
  description = "有効にした API の一覧。ほかのモジュールの依存を作るために使う"
  value       = [for s in google_project_service.this : s.service]
}
