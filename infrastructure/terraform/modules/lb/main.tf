# グローバルの外部アプリケーション LB (docs/design/infrastructure.md の「lb」)
# Cloud Run のサービスは名前 (文字列) で指し、cloud_run モジュールに依存しない
locals {
  hosts = {
    app = var.app_host
    mcp = var.mcp_host
  }

  backends = {
    frontend = var.frontend_service_name
    mcp      = var.mcp_service_name
  }

  hsts = "Strict-Transport-Security: max-age=31536000; includeSubDomains"

  # 0.0.0.0/0 があれば、送り元で絞る決まり (MCP の 1100) を作らない
  mcp_source_restricted = !contains(var.mcp_allowed_source_ranges, "0.0.0.0/0")

  # 送り元は origin.ip (LB に直につないだ IP) で見る。X-Forwarded-For は送り手が書けるので見ない
  mcp_source_deny_expr = join(" && ", [for r in var.mcp_allowed_source_ranges : "!inIpRange(origin.ip, '${r}')"])

  # Cloud Armor は matches() の正規表現の ( ) を受けないので、path ごとに比べる
  mcp_path_deny_expr = format("!(%s)", join(" || ", [
    for path in ["/mcp", "/.well-known/oauth-protected-resource", "/.well-known/oauth-protected-resource/mcp"] : "request.path == '${path}'"
  ]))
}

resource "google_compute_global_address" "this" {
  project     = var.project_id
  name        = "adgrams-lb"
  description = "ADgrams の ALB の IP (adgrams.{domain} と mcp.adgrams.{domain} の A レコード)"
}


resource "google_certificate_manager_dns_authorization" "this" {
  for_each = local.hosts

  project     = var.project_id
  name        = each.key == "app" ? "adgrams" : "adgrams-mcp"
  description = "${each.value} の証明書の DNS 認証 (CNAME は dns モジュールが作る)"
  domain      = each.value
}

resource "google_certificate_manager_certificate" "this" {
  project     = var.project_id
  name        = "adgrams"
  description = "adgrams.{domain} と mcp.adgrams.{domain} の Google が管理する証明書"

  managed {
    domains            = [var.app_host, var.mcp_host]
    dns_authorizations = [for k in keys(local.hosts) : google_certificate_manager_dns_authorization.this[k].id]
  }
}

resource "google_certificate_manager_certificate_map" "this" {
  project     = var.project_id
  name        = "adgrams"
  description = "ADgrams の ALB の証明書の map"
}

resource "google_certificate_manager_certificate_map_entry" "this" {
  for_each = local.hosts

  project      = var.project_id
  name         = "adgrams-${each.key}"
  map          = google_certificate_manager_certificate_map.this.name
  hostname     = each.value
  certificates = [google_certificate_manager_certificate.this.id]
}


resource "google_compute_security_policy" "this" {
  for_each = local.backends

  project     = var.project_id
  name        = "adgrams-${each.key}"
  description = each.key == "mcp" ? "MCP の前: MCP の path だけ・送り元の許可・WAF (記録だけ)・IP ごとの上限" : "Frontend の前: WAF (記録だけ)・IP ごとの上限"
  type        = "CLOUD_ARMOR"

  # log_level = "VERBOSE" は付けない (当たった値の一部がリクエストのログに残り、_Default で読めるため)
  dynamic "advanced_options_config" {
    for_each = each.key == "mcp" ? [1] : []
    content {
      json_parsing = "STANDARD"
    }
  }

  dynamic "rule" {
    for_each = each.key == "mcp" ? [1] : []
    content {
      priority    = 1000
      action      = "deny(404)"
      description = "MCP の path (/mcp と Protected Resource Metadata) のほかは断る"

      match {
        expr {
          expression = local.mcp_path_deny_expr
        }
      }
    }
  }

  dynamic "rule" {
    for_each = each.key == "mcp" && local.mcp_source_restricted ? [1] : []
    content {
      priority    = 1100
      action      = "deny(403)"
      description = "mcp_allowed_source_ranges に無い送り元を断る (origin.ip で見る)"

      match {
        expr {
          expression = local.mcp_source_deny_expr
        }
      }
    }
  }

  # 用意された WAF の決まり。MCP の body に任意の媒体の値が入り、誤って止めやすいので、記録だけにする
  rule {
    priority    = 2000
    action      = "deny(403)"
    preview     = true
    description = "SQL の差し込み (記録だけ)"

    match {
      expr {
        expression = "evaluatePreconfiguredWaf('sqli-v33-stable')"
      }
    }
  }

  rule {
    priority    = 2001
    action      = "deny(403)"
    preview     = true
    description = "XSS (記録だけ)"

    match {
      expr {
        expression = "evaluatePreconfiguredWaf('xss-v33-stable')"
      }
    }
  }

  # 送り元の IP ごとの粗い上限。claude.ai からは Anthropic の共有の IP で来るので大きくする (1 人ごとの上限は API が数える)
  rule {
    priority    = 3000
    action      = "throttle"
    description = "送り元の IP ごとに 1 分あたり ${var.ip_rate_limit_per_minute} 回まで"

    match {
      versioned_expr = "SRC_IPS_V1"
      config {
        src_ip_ranges = ["*"]
      }
    }

    rate_limit_options {
      conform_action = "allow"
      exceed_action  = "deny(429)"
      enforce_on_key = "IP"

      rate_limit_threshold {
        count        = var.ip_rate_limit_per_minute
        interval_sec = 60
      }
    }
  }

  rule {
    priority    = 2147483647
    action      = "allow"
    description = "既定"

    match {
      versioned_expr = "SRC_IPS_V1"
      config {
        src_ip_ranges = ["*"]
      }
    }
  }
}


resource "google_compute_region_network_endpoint_group" "this" {
  for_each = local.backends

  project               = var.project_id
  name                  = "adgrams-${each.key}"
  region                = var.region
  network_endpoint_type = "SERVERLESS"

  cloud_run {
    service = each.value
  }
}

# API を有効にしても作られず、無いと IAP が「The IAP service account is not provisioned」で断る。Frontend は invoker_iam_disabled なので roles/run.invoker は付けない
resource "google_project_service_identity" "iap" {
  provider = google-beta

  project = var.project_id
  service = "iap.googleapis.com"
}

# サーバーレスの NEG を付けたバックエンドサービスには、timeout_sec・health_checks・port_name を書かない (使えない)
resource "google_compute_backend_service" "frontend" {
  project               = var.project_id
  name                  = "adgrams-frontend"
  description           = "Frontend。IAP の後ろ (Google が管理する OAuth クライアント)"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  protocol              = "HTTPS"
  security_policy       = google_compute_security_policy.this["frontend"].id
  # MCP の応答は Next.js を通らないので、HSTS は 2 つのサービスともここで付ける
  custom_response_headers = [local.hsts]

  backend {
    group = google_compute_region_network_endpoint_group.this["frontend"].id
  }

  iap {
    enabled = true
  }

  log_config {
    enable      = true
    sample_rate = 1
  }

  depends_on = [google_project_service_identity.iap]
}

resource "google_compute_backend_service" "mcp" {
  project                 = var.project_id
  name                    = "adgrams-mcp"
  description             = "MCP。IAP は付けない (MCP は Google のアクセストークンで本人を確かめる)"
  load_balancing_scheme   = "EXTERNAL_MANAGED"
  protocol                = "HTTPS"
  security_policy         = google_compute_security_policy.this["mcp"].id
  custom_response_headers = [local.hsts]

  backend {
    group = google_compute_region_network_endpoint_group.this["mcp"].id
  }

  log_config {
    enable      = true
    sample_rate = 1
  }
}


resource "google_iap_web_backend_service_iam_member" "accessors" {
  for_each = toset(var.iap_accessors)

  project             = var.project_id
  web_backend_service = google_compute_backend_service.frontend.name
  role                = "roles/iap.httpsResourceAccessor"
  member              = each.value

  # アクセスレベルがあれば、すべてを求める (要確認: IAM の条件での書き方)
  dynamic "condition" {
    for_each = length(var.iap_access_levels) > 0 ? [1] : []
    content {
      title       = "adgrams-access-levels"
      description = "iap_access_levels のすべてを満たすときだけ通す"
      expression  = join(" && ", [for l in var.iap_access_levels : "\"${l}\" in request.auth.access_levels"])
    }
  }
}

# 管理画面のため、IAP の再認証を求める (要確認: name の形と値)
resource "google_iap_settings" "frontend" {
  count = var.iap_reauth_max_age == null ? 0 : 1

  name = "projects/${var.project_number}/iap_web/compute/services/${google_compute_backend_service.frontend.generated_id}"

  access_settings {
    reauth_settings {
      method      = "LOGIN"
      max_age     = var.iap_reauth_max_age
      policy_type = "MINIMUM"
    }
  }
}


resource "google_compute_url_map" "https" {
  project     = var.project_id
  name        = "adgrams"
  description = "adgrams.{domain} → Frontend、mcp.adgrams.{domain} → MCP。知らないホスト名は adgrams.{domain} に送り、どちらのバックエンドにも届けない"

  # 知らないホスト名 (IP を直に指すものを含む) はバックエンドに届けず、人向けのホストに送る (脅威モデルの T8)
  # https_redirect は書かない (TargetHttpsProxy の URL map には使えない)
  default_url_redirect {
    host_redirect = var.app_host
    strip_query   = true
  }

  host_rule {
    hosts        = [var.app_host]
    path_matcher = "frontend"
  }

  host_rule {
    hosts        = [var.mcp_host]
    path_matcher = "mcp"
  }

  path_matcher {
    name            = "frontend"
    default_service = google_compute_backend_service.frontend.id
  }

  path_matcher {
    name            = "mcp"
    default_service = google_compute_backend_service.mcp.id
  }
}

resource "google_compute_url_map" "http" {
  project     = var.project_id
  name        = "adgrams-http"
  description = "HTTP を HTTPS に送る"

  default_url_redirect {
    https_redirect = true
    strip_query    = false
  }
}

resource "google_compute_ssl_policy" "this" {
  project         = var.project_id
  name            = "adgrams"
  description     = "TLS 1.2 以上、RESTRICTED の暗号だけ"
  profile         = "RESTRICTED"
  min_tls_version = "TLS_1_2"
}

resource "google_compute_target_https_proxy" "this" {
  project         = var.project_id
  name            = "adgrams"
  url_map         = google_compute_url_map.https.id
  certificate_map = "//certificatemanager.googleapis.com/${google_certificate_manager_certificate_map.this.id}"
  ssl_policy      = google_compute_ssl_policy.this.id

  depends_on = [google_certificate_manager_certificate_map_entry.this]
}

resource "google_compute_target_http_proxy" "this" {
  project = var.project_id
  name    = "adgrams-http"
  url_map = google_compute_url_map.http.id
}

resource "google_compute_global_forwarding_rule" "https" {
  project               = var.project_id
  name                  = "adgrams-https"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  ip_protocol           = "TCP"
  ip_address            = google_compute_global_address.this.id
  port_range            = "443"
  target                = google_compute_target_https_proxy.this.id
}

resource "google_compute_global_forwarding_rule" "http" {
  project               = var.project_id
  name                  = "adgrams-http"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  ip_protocol           = "TCP"
  ip_address            = google_compute_global_address.this.id
  port_range            = "80"
  target                = google_compute_target_http_proxy.this.id
}
