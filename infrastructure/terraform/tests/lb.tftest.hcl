mock_provider "google" {}

mock_provider "google-beta" {}

variables {
  project_id                = "adgrams-test"
  project_number            = "123456789012"
  region                    = "asia-northeast1"
  app_host                  = "adgrams.example.com"
  mcp_host                  = "mcp.adgrams.example.com"
  frontend_service_name     = "adgrams-frontend"
  mcp_service_name          = "adgrams-mcp"
  iap_accessors             = ["group:adgrams-users@example.com"]
  mcp_allowed_source_ranges = ["160.79.104.0/21", "153.61.208.0/20"]
  ip_rate_limit_per_minute  = 1200
}

run "mcp_policy_has_no_regex_capture_groups" {
  command = plan

  module {
    source = "./modules/lb"
  }

  # Cloud Armor は matches() の正規表現に ( ) のグループがあると、作成を 400 で断る
  assert {
    condition     = local.mcp_path_deny_expr == "!(request.path == '/mcp' || request.path == '/.well-known/oauth-protected-resource' || request.path == '/.well-known/oauth-protected-resource/mcp')"
    error_message = "MCP の前は、/mcp と Protected Resource Metadata の 2 つの path のほかを、正規表現を使わずに断ってください。"
  }

  assert {
    condition     = contains(flatten([for rule in google_compute_security_policy.this["mcp"].rule : [for expr in rule.match[0].expr : expr.expression] if rule.priority == 1000]), local.mcp_path_deny_expr)
    error_message = "MCP の前の priority 1000 の規則に、mcp_path_deny_expr を使ってください。"
  }
}

run "iap_service_agent_is_created_before_frontend_backend" {
  command = plan

  module {
    source = "./modules/lb"
  }

  # IAP を付けるバックエンドサービスだけを target にして、サービス エージェントがその依存として先に作られることを確かめる
  plan_options {
    target = [google_compute_backend_service.frontend]
  }

  assert {
    condition     = google_project_service_identity.iap.service == "iap.googleapis.com" && google_project_service_identity.iap.project == var.project_id
    error_message = "IAP を付けるバックエンドサービスより前に、このプロジェクトの IAP のサービス エージェント (iap.googleapis.com) を作ってください。無いと IAP が「The IAP service account is not provisioned」を返します。"
  }
}
