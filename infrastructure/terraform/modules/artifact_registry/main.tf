# インストーラが、アナグラムのレジストリから digest で複製する
resource "google_artifact_registry_repository" "this" {
  project       = var.project_id
  location      = var.location
  repository_id = "adgrams"
  description   = "ADgrams のコンテナイメージ (api・mcp・frontend)"
  format        = "DOCKER"

  docker_config {
    immutable_tags = true
  }

  cleanup_policy_dry_run = false

  cleanup_policies {
    id     = "keep-recent-versions"
    action = "KEEP"

    most_recent_versions {
      keep_count = 20
    }
  }

  cleanup_policies {
    id     = "delete-old-versions"
    action = "DELETE"

    condition {
      older_than = "15552000s"
    }
  }

  lifecycle {
    prevent_destroy = true
  }
}
