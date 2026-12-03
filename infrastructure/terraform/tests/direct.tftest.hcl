mock_provider "google" {}

mock_provider "google-beta" {}

override_data {
  target          = data.google_project.this
  override_during = plan
  values = {
    number = "123456789012"
  }
}

variables {
  project_id           = jsondecode(file("examples/test.tfvars.json")).project_id
  region               = jsondecode(file("examples/test.tfvars.json")).region
  connector_client_ids = jsondecode(file("examples/test.tfvars.json")).connector_client_ids
  iap_accessors        = jsondecode(file("examples/test.tfvars.json")).iap_accessors
  images               = jsondecode(file("examples/test.tfvars.json")).images
  kms_protection_level = jsondecode(file("examples/test.tfvars.json")).kms_protection_level
  audit_bucket_locked  = jsondecode(file("examples/test.tfvars.json")).audit_bucket_locked
  deletion_protection  = jsondecode(file("examples/test.tfvars.json")).deletion_protection
}

run "default_shape_creates_no_alb" {
  command = plan

  assert {
    condition     = length(module.lb) == 0
    error_message = "app_domain が無ければ、lb (ALB・Cloud Armor・Certificate Manager) を作らないでください。"
  }

  assert {
    condition     = length(output.dns_records) == 0 && output.lb_ip_address == null
    error_message = "app_domain が無ければ、dns_records は空、lb_ip_address は null にしてください。"
  }

  # cloud_run に渡す use_lb は cloud_run の検証が iap_audience の形と照らし、ingress・IAP・IAM は cloud_run モジュールのテストが確かめる
  assert {
    condition     = local.use_lb == false
    error_message = "app_domain が無ければ、local.use_lb を false にしてください。"
  }
}

run "default_shape_uses_run_app_urls" {
  command = plan

  assert {
    condition     = local.iap_audience == "/projects/123456789012/locations/asia-northeast1/services/adgrams-frontend"
    error_message = "app_domain が無ければ、IAP_AUDIENCE を Cloud Run に直接付けた IAP の aud (/projects/{番号}/locations/{region}/services/adgrams-frontend) にしてください。"
  }

  assert {
    condition     = local.app_url == "https://adgrams-frontend-123456789012.asia-northeast1.run.app" && output.app_url == local.app_url
    error_message = "app_domain が無ければ、APP_URL と出力 app_url を Frontend の run.app の URL にしてください。"
  }

  assert {
    condition     = local.mcp_base_url == "https://adgrams-mcp-123456789012.asia-northeast1.run.app" && output.mcp_url == "https://adgrams-mcp-123456789012.asia-northeast1.run.app/mcp"
    error_message = "app_domain が無ければ、MCP_BASE_URL と出力 mcp_url (MCP_URL) を MCP の run.app の URL にしてください。"
  }

  assert {
    condition     = output.api_url == "https://adgrams-api-123456789012.asia-northeast1.run.app"
    error_message = "API の URL は、どちらの形でも run.app の URL にしてください。"
  }

  assert {
    condition = alltrue([
      for p in ["google", "meta", "yahoo"] :
      output.media_oauth_redirect_uris[p] == "https://adgrams-frontend-123456789012.asia-northeast1.run.app/connections/${p}/callback"
    ])
    error_message = "app_domain が無ければ、媒体アプリの redirect URI を Frontend の run.app の URL から作ってください。"
  }
}

run "subdomain_shape_keeps_the_same_urls" {
  command = plan

  variables {
    app_domain = "adgrams.example.com"
  }

  override_resource {
    target          = module.lb[0].google_compute_backend_service.frontend
    override_during = plan
    values = {
      generated_id = 4242
    }
  }

  assert {
    condition     = length(module.lb) == 1 && local.use_lb
    error_message = "app_domain があれば、lb を 1 つ作り、local.use_lb を true にしてください。"
  }

  assert {
    condition     = local.iap_audience == "/projects/123456789012/global/backendServices/4242"
    error_message = "app_domain があれば、IAP_AUDIENCE を Frontend のバックエンドサービスの aud にしてください。"
  }

  assert {
    condition     = output.app_url == "https://adgrams.example.com" && output.mcp_url == "https://mcp.adgrams.example.com/mcp" && output.api_url == "https://adgrams-api-123456789012.asia-northeast1.run.app"
    error_message = "app_domain があれば、画面と MCP の URL を {app_domain}・mcp.{app_domain} にしてください (API は run.app のまま)。"
  }

  assert {
    condition     = local.app_host == "adgrams.example.com" && local.mcp_host == "mcp.adgrams.example.com"
    error_message = "app_domain が adgrams.example.com なら、ホスト名を adgrams.example.com・mcp.adgrams.example.com にしてください。"
  }

  assert {
    condition = alltrue([
      for p in ["google", "meta", "yahoo"] :
      output.media_oauth_redirect_uris[p] == "https://adgrams.example.com/connections/${p}/callback"
    ])
    error_message = "app_domain があれば、媒体アプリの redirect URI を https://{app_domain} から作ってください。"
  }
}

run "dedicated_domain_shape_uses_the_domain_as_is" {
  command = plan

  variables {
    app_domain = "adgrams.jp"
  }

  override_resource {
    target          = module.lb[0].google_compute_global_address.this
    override_during = plan
    values = {
      address = "203.0.113.10"
    }
  }

  assert {
    condition     = output.app_url == "https://adgrams.jp" && local.app_url == output.app_url
    error_message = "専用のドメインでも、APP_URL と出力 app_url を https://{app_domain} にしてください (adgrams. を足さない)。"
  }

  assert {
    condition     = output.mcp_url == "https://mcp.adgrams.jp/mcp" && local.mcp_base_url == "https://mcp.adgrams.jp"
    error_message = "専用のドメインでも、MCP_BASE_URL を https://mcp.{app_domain}、出力 mcp_url を https://mcp.{app_domain}/mcp にしてください。"
  }

  assert {
    condition = alltrue([
      for p in ["google", "meta", "yahoo"] :
      output.media_oauth_redirect_uris[p] == "https://adgrams.jp/connections/${p}/callback"
    ])
    error_message = "専用のドメインでも、媒体アプリの redirect URI を https://{app_domain} から作ってください。"
  }

  assert {
    condition = jsonencode(output.dns_records) == jsonencode([
      { name = "adgrams.jp", type = "A", data = "203.0.113.10" },
      { name = "mcp.adgrams.jp", type = "A", data = "203.0.113.10" },
    ])
    error_message = "専用のドメインでも、dns_records を {app_domain}・mcp.{app_domain} の A レコード (ALB の IP) にしてください。"
  }
}

run "source_ranges_without_app_domain_is_rejected" {
  command = plan

  variables {
    mcp_allowed_source_ranges = ["1.2.3.0/24"]
  }

  expect_failures = [var.mcp_allowed_source_ranges]
}

run "malformed_app_domain_is_rejected" {
  command = plan

  variables {
    app_domain = "Adgrams.example.com."
  }

  expect_failures = [var.app_domain]
}

run "company_domain_as_app_domain_is_rejected" {
  command = plan

  variables {
    iap_accessors = ["domain:Example.com", "group:adgrams-users@example.com"]
    app_domain    = "example.com"
  }

  expect_failures = [var.app_domain]
}

run "company_subdomain_as_app_domain_plans" {
  command = plan

  variables {
    iap_accessors = ["domain:example.com"]
    app_domain    = "adgrams.example.com"
  }
}

# group:・user: だけの IAP では会社のドメインが分からず、比べられない (脅威モデルの T25 の残る危険)
run "app_domain_with_only_group_accessors_plans" {
  command = plan

  variables {
    app_domain = "example.com"
  }
}
