mock_provider "google" {}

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

run "mcp_source_rule_exists_when_ranges_given" {
  command = plan

  module {
    source = "./modules/lb"
  }

  assert {
    condition     = length([for rule in google_compute_security_policy.this["mcp"].rule : rule if rule.priority == 1100]) == 1
    error_message = "mcp_allowed_source_ranges が 1 つ以上なら、MCP の前に priority 1100 の送り元の規則を作ってください。"
  }
}

run "mcp_source_rule_absent_when_ranges_empty" {
  command = plan

  module {
    source = "./modules/lb"
  }

  variables {
    mcp_allowed_source_ranges = []
  }

  assert {
    condition     = length([for rule in google_compute_security_policy.this["mcp"].rule : rule if rule.priority == 1100]) == 0
    error_message = "mcp_allowed_source_ranges が空なら、priority 1100 の送り元の規則を作らないでください。"
  }
}

run "mcp_source_rule_absent_when_ranges_open" {
  command = plan

  module {
    source = "./modules/lb"
  }

  variables {
    mcp_allowed_source_ranges = ["0.0.0.0/0"]
  }

  assert {
    condition     = length([for rule in google_compute_security_policy.this["mcp"].rule : rule if rule.priority == 1100]) == 0
    error_message = "0.0.0.0/0 を含むなら、priority 1100 の送り元の規則を作らないでください。"
  }
}
