output "repository_id" {
  description = "リポジトリ ID (adgrams)"
  value       = google_artifact_registry_repository.this.repository_id
}

output "repository_url" {
  description = "イメージの置き場の接頭辞 ({region}-docker.pkg.dev/{project}/adgrams)"
  value       = "${var.location}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.this.repository_id}"
}
