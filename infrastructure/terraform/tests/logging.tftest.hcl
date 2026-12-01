mock_provider "google" {}

variables {
  project_id                  = "adgrams-test"
  location                    = "asia-northeast1"
  retention_days              = 400
  service_names               = ["adgrams-api", "adgrams-mcp"]
  api_service_account_email   = "adgrams-api@adgrams-test.iam.gserviceaccount.com"
  alert_notification_channels = ["projects/adgrams-test/notificationChannels/1"]
}

run "admin_granted_watches_every_change_to_admin" {
  command = plan

  module {
    source = "./modules/logging"
  }

  assert {
    condition = google_logging_metric.watch["adgrams-admin-granted"].filter == join("\nAND ", [
      "logName=\"projects/adgrams-test/logs/run.googleapis.com%2Fstdout\"",
      "labels.adgrams_audit=\"v1\"",
      "resource.type=\"cloud_run_revision\"",
      "resource.labels.service_name=(\"adgrams-api\" OR \"adgrams-mcp\")",
      "jsonPayload.audit.event=\"api.admin_change\"",
      "jsonPayload.audit.change.changes.is_admin.to=true",
    ])
    error_message = "adgrams-admin-granted は、api.admin_change の change.changes.is_admin.to=true だけで拾ってください (change.action で絞ると、管理者の招待の user.invited を落とします)。"
  }

  assert {
    condition = alltrue([
      for action in ["user.admin_granted", "user.invited", "user.invitation_changed", "user.registered"] :
      strcontains(google_logging_metric.watch["adgrams-admin-granted"].description, action)
    ])
    error_message = "adgrams-admin-granted の description に、拾う記録 (user.admin_granted・user.invited・user.invitation_changed・user.registered) を書いてください。"
  }

  assert {
    condition     = contains(keys(google_monitoring_alert_policy.watch), "adgrams-admin-granted")
    error_message = "adgrams-admin-granted のアラートを作ってください。"
  }
}
