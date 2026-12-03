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

run "general_write_added_watches_loosening_of_general_list" {
  command = plan

  module {
    source = "./modules/logging"
  }

  assert {
    condition = google_logging_metric.watch["adgrams-general-write-added"].filter == join("\nAND ", [
      "logName=\"projects/adgrams-test/logs/run.googleapis.com%2Fstdout\"",
      "labels.adgrams_audit=\"v1\"",
      "resource.type=\"cloud_run_revision\"",
      "resource.labels.service_name=(\"adgrams-api\" OR \"adgrams-mcp\")",
      "jsonPayload.audit.event=\"api.admin_change\"",
      "jsonPayload.audit.change.action=\"general_write.added\"",
    ])
    error_message = "adgrams-general-write-added は、api.admin_change の change.action=\"general_write.added\" だけで拾ってください。"
  }

  assert {
    condition     = contains(keys(google_monitoring_alert_policy.watch), "adgrams-general-write-added")
    error_message = "adgrams-general-write-added のアラートを作ってください。"
  }
}

run "alerts_point_to_install_guide" {
  command = plan

  module {
    source = "./modules/logging"
  }

  assert {
    condition = alltrue([
      for policy in values(google_monitoring_alert_policy.watch) :
      strcontains(policy.documentation[0].content, "docs/install/troubleshooting.md の「アラートごとの意味と対応」")
    ])
    error_message = "すべてのアラートの案内 (documentation.content) は、手順書の「アラートごとの意味と対応」を指してください。"
  }

  assert {
    condition = alltrue([
      for policy in values(google_monitoring_alert_policy.watch) : !strcontains(policy.documentation[0].content, "docs/design")
    ]) && !strcontains(google_logging_project_bucket_config.audit.description, "docs/design") && strcontains(google_logging_project_bucket_config.audit.description, "docs/install/troubleshooting.md")
    error_message = "アラートの案内と監査バケットの説明は、消した設計書 (docs/design) を指さず、手順書を指してください。"
  }
}

run "no_alerts_without_notification_channels" {
  command = plan

  module {
    source = "./modules/logging"
  }

  variables {
    alert_notification_channels = []
  }

  assert {
    condition     = length(google_logging_metric.watch) == 0 && length(google_monitoring_alert_policy.watch) == 0
    error_message = "alert_notification_channels が空なら、指標とアラートを作らないでください。"
  }
}
