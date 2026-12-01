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

run "default_shape_creates_no_alb_or_dns" {
  command = plan

  assert {
    condition     = length(module.lb) == 0 && length(module.dns) == 0
    error_message = "domain が無ければ、lb (ALB・Cloud Armor・Certificate Manager) と dns (Cloud DNS) を作らないでください。"
  }

  assert {
    condition     = length(output.dns_name_servers) == 0 && length(output.dnssec_ds_records) == 0 && output.lb_ip_address == null
    error_message = "domain が無ければ、dns_name_servers・dnssec_ds_records は空、lb_ip_address は null にしてください。"
  }

  # cloud_run に渡す use_lb は cloud_run の検証が iap_audience の形と照らし、ingress・IAP・IAM は cloud_run モジュールのテストが確かめる
  assert {
    condition     = local.use_lb == false
    error_message = "domain が無ければ、local.use_lb を false にしてください。"
  }
}

run "default_shape_uses_run_app_urls" {
  command = plan

  assert {
    condition     = local.iap_audience == "/projects/123456789012/locations/asia-northeast1/services/adgrams-frontend"
    error_message = "domain が無ければ、IAP_AUDIENCE を Cloud Run に直接付けた IAP の aud (/projects/{番号}/locations/{region}/services/adgrams-frontend) にしてください。"
  }

  assert {
    condition     = local.app_url == "https://adgrams-frontend-123456789012.asia-northeast1.run.app" && output.app_url == local.app_url
    error_message = "domain が無ければ、APP_URL と出力 app_url を Frontend の run.app の URL にしてください。"
  }

  assert {
    condition     = local.mcp_base_url == "https://adgrams-mcp-123456789012.asia-northeast1.run.app" && output.mcp_url == "https://adgrams-mcp-123456789012.asia-northeast1.run.app/mcp"
    error_message = "domain が無ければ、MCP_BASE_URL と出力 mcp_url (MCP_URL) を MCP の run.app の URL にしてください。"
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
    error_message = "domain が無ければ、媒体アプリの redirect URI を Frontend の run.app の URL から作ってください。"
  }
}

run "domain_shape_uses_alb_urls" {
  command = plan

  variables {
    domain = "example.com"
  }

  override_resource {
    target          = module.lb[0].google_compute_backend_service.frontend
    override_during = plan
    values = {
      generated_id = 4242
    }
  }

  assert {
    condition     = length(module.lb) == 1 && length(module.dns) == 1 && local.use_lb
    error_message = "domain があれば、lb と dns を 1 つずつ作り、local.use_lb を true にしてください。"
  }

  assert {
    condition     = local.iap_audience == "/projects/123456789012/global/backendServices/4242"
    error_message = "domain があれば、IAP_AUDIENCE を Frontend のバックエンドサービスの aud にしてください。"
  }

  assert {
    condition     = output.app_url == "https://adgrams.example.com" && output.mcp_url == "https://mcp.adgrams.example.com/mcp" && output.api_url == "https://adgrams-api-123456789012.asia-northeast1.run.app"
    error_message = "domain があれば、画面と MCP の URL を adgrams.{domain}・mcp.adgrams.{domain} にしてください (API は run.app のまま)。"
  }
}

run "source_ranges_without_domain_is_rejected" {
  command = plan

  variables {
    mcp_allowed_source_ranges = ["1.2.3.0/24"]
  }

  expect_failures = [var.mcp_allowed_source_ranges]
}

run "malformed_domain_is_rejected" {
  command = plan

  variables {
    domain = "Example.com."
  }

  expect_failures = [var.domain]
}
