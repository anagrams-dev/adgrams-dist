locals {
  bucket_id   = "adgrams-audit"
  bucket_path = "projects/${var.project_id}/locations/${var.location}/buckets/${local.bucket_id}"
  view_path   = "${local.bucket_path}/views/_AllLogs"

  # ほかのサービスが書いた記録や、entries.write で直に書いた偽の記録を入れない
  audit_filter = join("\nAND ", [
    "logName=\"projects/${var.project_id}/logs/run.googleapis.com%2Fstdout\"",
    "labels.adgrams_audit=\"v1\"",
    "resource.type=\"cloud_run_revision\"",
    "resource.labels.service_name=(${join(" OR ", [for s in var.service_names : "\"${s}\""])})",
  ])

  enable_alerts = length(var.alert_notification_channels) > 0

  # _Default から外す監査の記録は、ラベルだけの広い条件にする (シンクの細かい条件だと、entries.write で書いた偽の記録が _Default に残り、
  # プロジェクトのログを読める人に読まれる)
  audit_label_filter = "labels.adgrams_audit=\"v1\""

  # アラートの条件の filter は resource.type が要る (Monitoring の API の MetricThreshold.filter: "must specify the metric type and the resource type")
  audit_types = ["cloud_run_revision"]

  # 設定の変更の記録 (管理アクティビティの監査ログ) の、Monitoring での resource.type (要確認)。
  # cloudkms_* や project は Logging だけの型で、ログベースの指標では Monitoring の global に写される (Cloud Logging の文書の「Mappings for Logging-only resources」)。
  # ビューとリンクの記録の型は確かめていない (要確認)。audited_resource と global で拾う
  config_change_types = ["audited_resource", "global", "logging_sink", "logging_bucket", "logging_exclusion"]
  admin_filter = join("\nAND ", [
    local.audit_filter,
    "jsonPayload.audit.event=\"api.admin_change\"",
  ])
  metrics = {
    "adgrams-audit-config-changes" = {
      description    = "監査の守り (ログのシンク・除外・バケット・ビュー・リンク、KMS の IAM・鍵の版) を変える操作"
      resource_types = local.config_change_types
      filter = join("\nAND ", [
        "logName:\"cloudaudit.googleapis.com%2Factivity\"",
        "((protoPayload.serviceName=\"logging.googleapis.com\" AND protoPayload.methodName=~\"ConfigServiceV2\\.(CreateSink|UpdateSink|DeleteSink|CreateExclusion|UpdateExclusion|DeleteExclusion|CreateBucket|CreateBucketAsync|UpdateBucket|UpdateBucketAsync|DeleteBucket|UndeleteBucket|CreateView|UpdateView|DeleteView|CreateLink|DeleteLink)$\")",
        "OR (protoPayload.serviceName=\"cloudkms.googleapis.com\" AND protoPayload.methodName=~\"(SetIamPolicy|UpdateCryptoKeyVersion|DestroyCryptoKeyVersion)$\"))",
      ])
    }
    "adgrams-admin-self-membership" = {
      description    = "管理者が自分を案件に足した・自分のロールを変えた・自分に管理者の印を付けた (api.admin_change の change.self)"
      resource_types = local.audit_types
      filter = join("\nAND ", [
        local.admin_filter,
        "jsonPayload.audit.change.self=true",
        "jsonPayload.audit.change.action=(\"membership.granted\" OR \"membership.role_changed\" OR \"user.admin_granted\")",
      ])
    }
    "adgrams-admin-granted" = {
      description    = "管理者になりうる変更 (api.admin_change の change.changes.is_admin.to=true。管理者の印の user.admin_granted、管理者の招待の user.invited・user.invitation_changed、管理者の招待から来た user.registered。オンボーディングを含む)"
      resource_types = local.audit_types
      filter = join("\nAND ", [
        local.admin_filter,
        "jsonPayload.audit.change.changes.is_admin.to=true",
      ])
    }
    "adgrams-general-write-added" = {
      description    = "一般に許す一覧に行が足された (api.admin_change の change.action=\"general_write.added\")。一般が配信中の物を変えられるようになる"
      resource_types = local.audit_types
      filter = join("\nAND ", [
        local.admin_filter,
        "jsonPayload.audit.change.action=\"general_write.added\"",
      ])
    }
    "adgrams-audit-gaps-high" = {
      description    = "欠落の検知で「高」が見つかった (api.audit_access の gaps.high > 0)"
      resource_types = local.audit_types
      filter = join("\nAND ", [
        local.audit_filter,
        "jsonPayload.audit.event=\"api.audit_access\"",
        "jsonPayload.audit.access.action=\"gaps\"",
        "jsonPayload.audit.access.gaps.high>0",
      ])
    }
  }
}

# 監査ログバケット。守りは prevent_destroy と保持期間 (ロックは変数で切り替える)
resource "google_logging_project_bucket_config" "audit" {
  project        = var.project_id
  location       = var.location
  bucket_id      = local.bucket_id
  description    = "ADgrams の監査ログ (docs/install/troubleshooting.md の「アラートごとの意味と対応」)"
  retention_days = var.retention_days
  locked         = var.bucket_locked

  enable_analytics = true

  lifecycle {
    prevent_destroy = true
  }
}

resource "google_logging_project_sink" "audit" {
  project                = var.project_id
  name                   = "adgrams-audit"
  destination            = "logging.googleapis.com/${local.bucket_path}"
  filter                 = local.audit_filter
  unique_writer_identity = true

  depends_on = [google_logging_project_bucket_config.audit]

  lifecycle {
    prevent_destroy = true
  }
}

# 同じプロジェクトのログバケットに送るシンクには書き手の ID が付かず、バケットへの権限も要らない (Logging API の仕様)

resource "google_logging_project_exclusion" "audit_records" {
  project     = var.project_id
  name        = "adgrams-audit-records"
  description = "監査のラベルが付いた記録 (メールと本文の抜粋を含む) を、見られる人の多い _Default に置かない。シンクより広いラベルだけの条件にする"
  filter      = local.audit_label_filter

  depends_on = [google_logging_project_sink.audit]
}

resource "google_logging_project_exclusion" "oauth_callback_requests" {
  project     = var.project_id
  name        = "adgrams-oauth-callback-requests"
  description = "媒体連携のコールバックの URL (code と state) をリクエストのログに残さない"
  filter      = "httpRequest.requestUrl=~\"/connections/[a-z]+/callback\""
}

# API の SA は、監査ログのビュー _AllLogs の読み取りだけ (entries:list)。人に直接の権限は付けない
resource "google_project_iam_member" "api_view_accessor" {
  project = var.project_id
  role    = "roles/logging.viewAccessor"
  member  = "serviceAccount:${var.api_service_account_email}"

  condition {
    title       = "adgrams-audit-view-only"
    description = "監査ログバケットの _AllLogs ビューだけ"
    expression  = "resource.name == \"${local.view_path}\""
  }

  depends_on = [google_logging_project_bucket_config.audit]
}


resource "google_logging_metric" "watch" {
  for_each = local.enable_alerts ? local.metrics : {}

  project     = var.project_id
  name        = each.key
  description = each.value.description
  filter      = each.value.filter

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}

resource "google_monitoring_alert_policy" "watch" {
  for_each = google_logging_metric.watch

  project               = var.project_id
  display_name          = each.key
  combiner              = "OR"
  notification_channels = var.alert_notification_channels

  documentation {
    mime_type = "text/markdown"
    content   = "${local.metrics[each.key].description}。docs/install/troubleshooting.md の「アラートごとの意味と対応」を参照する。"
  }

  conditions {
    display_name = "${each.key}: 5 分に 1 件以上"

    condition_threshold {
      filter          = "metric.type=\"logging.googleapis.com/user/${each.value.name}\" AND resource.type=one_of(${join(",", [for t in local.metrics[each.key].resource_types : "\"${t}\""])})"
      comparison      = "COMPARISON_GT"
      threshold_value = 0
      duration        = "0s"

      aggregations {
        alignment_period   = "300s"
        per_series_aligner = "ALIGN_SUM"
      }

      trigger {
        count = 1
      }
    }
  }
}
