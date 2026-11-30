# Cloud Run の 3 つのサービス (docs/design/infrastructure.md の「cloud_run」)
# 環境変数の名前の正は docs/design/README.md の「環境変数」。ローカルだけの切り替えや秘密は決して入れない (Cloud Run は K_SERVICE を入れるので、どれかがあればアプリは起動を止める)
locals {
  common_env = {
    APP_URL = var.app_url
  }

  env = {
    api = merge(local.common_env, {
      GOOGLE_CLOUD_PROJECT          = var.project_id
      API_AUDIENCE                  = var.api_url
      CONNECTOR_CLIENT_IDS          = jsonencode(var.connector_client_ids)
      BOOTSTRAP_ADMIN_EMAILS        = jsonencode(var.bootstrap_admin_emails)
      FRONTEND_SA_EMAIL             = var.service_account_emails.frontend
      FRONTEND_SA_UNIQUE_ID         = var.service_account_unique_ids.frontend
      MCP_SA_EMAIL                  = var.service_account_emails.mcp
      MCP_SA_UNIQUE_ID              = var.service_account_unique_ids.mcp
      IAP_AUDIENCE                  = var.iap_audience
      FIRESTORE_DATABASE            = var.firestore_database
      KMS_KEY_MEDIA_TOKENS          = var.kms_key_media_tokens
      KMS_KEY_MEDIA_APP_CREDENTIALS = var.kms_key_media_app_credentials
      UPLOAD_BUCKET                 = var.upload_bucket
      UPLOAD_SIGNER_SA              = var.service_account_emails.api
      AUDIT_LOG_VIEW                = var.audit_log_view
      RATE_LIMIT_PER_MINUTE         = tostring(var.rate_limit_per_minute)
      RATE_LIMIT_PER_DAY            = tostring(var.rate_limit_per_day)
    })
    mcp = merge(local.common_env, {
      GOOGLE_CLOUD_PROJECT        = var.project_id
      INTERNAL_API_URL            = var.api_url
      MCP_BASE_URL                = var.mcp_base_url
      CONNECTOR_CLIENT_IDS        = jsonencode(var.connector_client_ids)
      UPLOAD_BUCKET               = var.upload_bucket
      FASTMCP_ENABLE_RICH_LOGGING = "false"
    })
    frontend = merge(local.common_env, local.claude_code_env, {
      INTERNAL_API_URL        = var.api_url
      MCP_URL                 = "${var.mcp_base_url}/mcp"
      CLAUDE_AI_CLIENT_ID     = var.claude_ai_client_id
      NEXT_TELEMETRY_DISABLED = "1"
    })
  }

  claude_code_env = var.claude_code_client_id == null ? {} : { CLAUDE_CODE_CLIENT_ID = var.claude_code_client_id }

  services = {
    api = {
      description = "ADgrams の API。内部からだけ受け、呼べるのは Frontend と MCP の SA だけ"
      # 内部からだけ。Frontend と MCP は run.app の URL で、Direct VPC egress を通って呼ぶ
      ingress              = "INGRESS_TRAFFIC_INTERNAL_ONLY"
      invoker_iam_disabled = false
      default_uri_disabled = false
      cpu                  = "1"
      memory               = "1Gi"
      timeout              = "60s"
      concurrency          = 80
      port                 = 8000
      health_path          = "/health/check"
    }
    mcp = {
      description = "ADgrams の MCP。LB からだけ受ける (Cloud Armor で送り元と path を絞る)"
      ingress     = "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"
      # allUsers の invoker を付けずに済ませる (ドメイン制限付き共有の組織ポリシーがあっても建つ)。
      # ingress が LB からだけなので、LB を通らない呼び出しは届かない
      invoker_iam_disabled = true
      # run.app の URL を止める (要確認: サーバーレスの NEG を通る呼び出しが届くか)
      default_uri_disabled = true
      cpu                  = "1"
      # アップロードの同時数をインスタンスごとに 2 にした見積もり (docs/design/mcp-tools.md の「アップロード」)
      memory      = "2Gi"
      timeout     = "900s"
      concurrency = 20
      port        = 8000
      health_path = "/health/check"
    }
    frontend = {
      description          = "ADgrams の Frontend。LB からだけ受け、IAP の後ろに置く"
      ingress              = "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"
      invoker_iam_disabled = true
      default_uri_disabled = true
      cpu                  = "1"
      memory               = "512Mi"
      timeout              = "60s"
      concurrency          = 80
      port                 = 3000
      # / は IAP の JWT が要るので、起動の確かめは TCP にする
      health_path = null
    }
  }
}

resource "google_cloud_run_v2_service" "this" {
  for_each = local.services

  project     = var.project_id
  location    = var.region
  name        = var.service_names[each.key]
  description = each.value.description

  ingress              = each.value.ingress
  invoker_iam_disabled = each.value.invoker_iam_disabled
  default_uri_disabled = each.value.default_uri_disabled
  deletion_protection  = var.deletion_protection

  dynamic "binary_authorization" {
    for_each = var.binary_authorization_policy == null ? [] : [var.binary_authorization_policy]
    content {
      policy = binary_authorization.value
    }
  }

  template {
    service_account                  = var.service_account_emails[each.key]
    timeout                          = each.value.timeout
    max_instance_request_concurrency = each.value.concurrency

    scaling {
      min_instance_count = 0
      max_instance_count = var.max_instances
    }

    # Direct VPC egress。すべての外向きをサブネットに通し、ファイアウォールポリシーの FQDN ルールで絞る
    vpc_access {
      egress = "ALL_TRAFFIC"

      network_interfaces {
        network    = var.network_id
        subnetwork = var.subnet_ids[each.key]
      }
    }

    containers {
      name  = each.key
      image = var.images[each.key]

      ports {
        container_port = each.value.port
      }

      resources {
        limits = {
          cpu    = each.value.cpu
          memory = each.value.memory
        }
      }

      dynamic "env" {
        for_each = local.env[each.key]
        content {
          name  = env.key
          value = env.value
        }
      }

      startup_probe {
        dynamic "http_get" {
          for_each = each.value.health_path == null ? [] : [each.value.health_path]
          content {
            path = http_get.value
            port = each.value.port
          }
        }

        dynamic "tcp_socket" {
          for_each = each.value.health_path == null ? [each.value.port] : []
          content {
            port = tcp_socket.value
          }
        }
      }
    }
  }

  lifecycle {
    # イメージはリリースの手順 (adgrams-updater の gcloud run services update --image) が替えるので、次の apply で元に戻さない
    # gcloud がほかに書き換える項目があれば足す (要確認)
    ignore_changes = [
      template[0].containers[0].image,
      client,
      client_version,
    ]
  }
}

# API を呼べるのは Frontend と MCP の SA だけ
resource "google_cloud_run_v2_service_iam_member" "api_invoker" {
  for_each = {
    frontend = var.service_account_emails.frontend
    mcp      = var.service_account_emails.mcp
  }

  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.this["api"].name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${each.value}"
}
