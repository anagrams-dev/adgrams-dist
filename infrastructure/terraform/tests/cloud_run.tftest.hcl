mock_provider "google" {}

variables {
  project_id     = "adgrams-test"
  project_number = "123456789012"
  region         = "asia-northeast1"
  service_names  = { api = "adgrams-api", mcp = "adgrams-mcp", frontend = "adgrams-frontend" }
  images = {
    api      = "asia-northeast1-docker.pkg.dev/adgrams-test/adgrams/api@sha256:0000000000000000000000000000000000000000000000000000000000000001"
    mcp      = "asia-northeast1-docker.pkg.dev/adgrams-test/adgrams/mcp@sha256:0000000000000000000000000000000000000000000000000000000000000002"
    frontend = "asia-northeast1-docker.pkg.dev/adgrams-test/adgrams/frontend@sha256:0000000000000000000000000000000000000000000000000000000000000003"
  }
  service_account_emails = {
    api      = "adgrams-api@adgrams-test.iam.gserviceaccount.com"
    mcp      = "adgrams-mcp@adgrams-test.iam.gserviceaccount.com"
    frontend = "adgrams-frontend@adgrams-test.iam.gserviceaccount.com"
  }
  service_account_unique_ids = { mcp = "222", frontend = "333" }
  network_id                 = "projects/adgrams-test/global/networks/adgrams"
  subnet_ids = {
    api      = "projects/adgrams-test/regions/asia-northeast1/subnetworks/api"
    mcp      = "projects/adgrams-test/regions/asia-northeast1/subnetworks/mcp"
    frontend = "projects/adgrams-test/regions/asia-northeast1/subnetworks/frontend"
  }
  app_url                       = "https://adgrams-frontend-123456789012.asia-northeast1.run.app"
  api_url                       = "https://adgrams-api-123456789012.asia-northeast1.run.app"
  mcp_base_url                  = "https://adgrams-mcp-123456789012.asia-northeast1.run.app"
  connector_client_ids          = ["1234567890-abcdef.apps.googleusercontent.com"]
  claude_ai_client_id           = "1234567890-abcdef.apps.googleusercontent.com"
  iap_audience                  = "/projects/123456789012/global/backendServices/1"
  firestore_database            = "adgrams"
  kms_key_media_tokens          = "projects/adgrams-test/locations/asia-northeast1/keyRings/adgrams/cryptoKeys/media-tokens"
  kms_key_media_app_credentials = "projects/adgrams-test/locations/asia-northeast1/keyRings/adgrams/cryptoKeys/media-app-credentials"
  upload_bucket                 = "adgrams-test-uploads"
  audit_log_view                = "projects/adgrams-test/locations/asia-northeast1/buckets/adgrams-audit/views/_AllLogs"
  rate_limit_per_minute         = 60
  rate_limit_per_day            = 2000
  max_instances                 = 10
  iap_accessors                 = ["group:adgrams-users@example.com"]
  iap_service_agent_email       = "service-123456789012@gcp-sa-iap.iam.gserviceaccount.com"
}

run "lb_shape_keeps_internal_ingress_and_no_cloud_run_iap" {
  command = plan

  module {
    source = "./modules/cloud_run"
  }

  variables {
    use_lb             = true
    iap_reauth_max_age = "3600s"
  }

  assert {
    condition = alltrue([
      for k in ["mcp", "frontend"] :
      google_cloud_run_v2_service.this[k].ingress == "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"
      && google_cloud_run_v2_service.this[k].invoker_iam_disabled == true
      && google_cloud_run_v2_service.this[k].default_uri_disabled == true
    ])
    error_message = "use_lb = true では、MCP と Frontend を LB からだけ受け、invoker_iam_disabled = true・default_uri_disabled = true にしてください。"
  }

  assert {
    condition     = google_cloud_run_v2_service.this["frontend"].iap_enabled == null && google_cloud_run_v2_service.this["mcp"].iap_enabled == null && google_cloud_run_v2_service.this["api"].iap_enabled == null
    error_message = "use_lb = true では、Cloud Run に IAP を付けず、iap_enabled は null (項目なし) にしてください (ALB の IAP を使う)。"
  }

  assert {
    condition     = google_cloud_run_v2_service.this["mcp"].description == "ADgrams の MCP。LB からだけ受ける (Cloud Armor で送り元と path を絞る)" && google_cloud_run_v2_service.this["frontend"].description == "ADgrams の Frontend。LB からだけ受け、IAP の後ろに置く"
    error_message = "use_lb = true では、MCP と Frontend の description を今のままにしてください (変えると既存のサービスに差分が出る)。"
  }

  assert {
    condition     = length(google_cloud_run_v2_service_iam_member.frontend_iap_invoker) == 0 && length(google_iap_web_cloud_run_service_iam_member.accessors) == 0 && length(google_iap_settings.frontend) == 0
    error_message = "use_lb = true では、Frontend の IAP の invoker・accessor・設定を作らないでください。"
  }

  assert {
    condition     = length(google_cloud_run_v2_service_iam_member.api_invoker) == 2
    error_message = "API の invoker (Frontend と MCP の SA) は、どちらの形でも付けてください。"
  }
}

run "default_shape_attaches_iap_to_frontend" {
  command = plan

  module {
    source = "./modules/cloud_run"
  }

  variables {
    use_lb             = false
    iap_audience       = "/projects/123456789012/locations/asia-northeast1/services/adgrams-frontend"
    iap_reauth_max_age = "3600s"
    iap_access_levels  = ["accessPolicies/1/accessLevels/corp", "accessPolicies/1/accessLevels/managed"]
  }

  assert {
    condition     = [for e in google_cloud_run_v2_service.this["api"].template[0].containers[0].env : e.value if e.name == "IAP_AUDIENCE"] == ["/projects/123456789012/locations/asia-northeast1/services/adgrams-frontend"]
    error_message = "既定の形では、API の IAP_AUDIENCE に Cloud Run に直接付けた IAP の aud (/projects/{番号}/locations/{region}/services/adgrams-frontend) を入れてください。"
  }

  assert {
    condition = (
      [for e in google_cloud_run_v2_service.this["frontend"].template[0].containers[0].env : e.value if e.name == "APP_URL"] == [var.app_url]
      && [for e in google_cloud_run_v2_service.this["frontend"].template[0].containers[0].env : e.value if e.name == "MCP_URL"] == ["${var.mcp_base_url}/mcp"]
      && [for e in google_cloud_run_v2_service.this["mcp"].template[0].containers[0].env : e.value if e.name == "MCP_BASE_URL"] == [var.mcp_base_url]
    )
    error_message = "Frontend の APP_URL・MCP_URL と MCP の MCP_BASE_URL は、渡された run.app の URL から作ってください。"
  }

  assert {
    condition = (
      google_cloud_run_v2_service.this["mcp"].ingress == "INGRESS_TRAFFIC_ALL"
      && google_cloud_run_v2_service.this["mcp"].invoker_iam_disabled == true
      && google_cloud_run_v2_service.this["mcp"].default_uri_disabled == false
      && google_cloud_run_v2_service.this["mcp"].iap_enabled != true
    )
    error_message = "既定の形の MCP は、ingress = ALL・invoker_iam_disabled = true・default_uri_disabled = false・IAP なしにしてください。"
  }

  assert {
    condition = (
      google_cloud_run_v2_service.this["frontend"].ingress == "INGRESS_TRAFFIC_ALL"
      && google_cloud_run_v2_service.this["frontend"].invoker_iam_disabled == false
      && google_cloud_run_v2_service.this["frontend"].default_uri_disabled == false
      && google_cloud_run_v2_service.this["frontend"].iap_enabled == true
    )
    error_message = "既定の形の Frontend は、ingress = ALL・invoker_iam_disabled = false・default_uri_disabled = false・iap_enabled = true にしてください。"
  }

  assert {
    condition = (
      google_cloud_run_v2_service.this["api"].ingress == "INGRESS_TRAFFIC_INTERNAL_ONLY"
      && google_cloud_run_v2_service.this["api"].invoker_iam_disabled == false
      && google_cloud_run_v2_service.this["api"].iap_enabled != true
    )
    error_message = "API は、どちらの形でも INTERNAL_ONLY・invoker_iam_disabled = false・IAP なしにしてください。"
  }

  assert {
    condition = (
      google_cloud_run_v2_service_iam_member.frontend_iap_invoker[0].name == "adgrams-frontend"
      && google_cloud_run_v2_service_iam_member.frontend_iap_invoker[0].role == "roles/run.invoker"
      && google_cloud_run_v2_service_iam_member.frontend_iap_invoker[0].member == "serviceAccount:service-123456789012@gcp-sa-iap.iam.gserviceaccount.com"
    )
    error_message = "Frontend の roles/run.invoker は、IAP のサービス エージェントにだけ付けてください。"
  }

  assert {
    condition = (
      length(google_iap_web_cloud_run_service_iam_member.accessors) == 1
      && google_iap_web_cloud_run_service_iam_member.accessors["group:adgrams-users@example.com"].cloud_run_service_name == "adgrams-frontend"
      && google_iap_web_cloud_run_service_iam_member.accessors["group:adgrams-users@example.com"].role == "roles/iap.httpsResourceAccessor"
    )
    error_message = "Frontend の roles/iap.httpsResourceAccessor を iap_accessors に付けてください。"
  }

  assert {
    condition     = google_iap_web_cloud_run_service_iam_member.accessors["group:adgrams-users@example.com"].condition[0].expression == "\"accessPolicies/1/accessLevels/corp\" in request.auth.access_levels && \"accessPolicies/1/accessLevels/managed\" in request.auth.access_levels"
    error_message = "iap_access_levels があれば、lb と同じ IAM の条件で、すべてのアクセスレベルを求めてください。"
  }

  assert {
    condition     = google_iap_settings.frontend[0].name == "projects/123456789012/iap_web/cloud_run-asia-northeast1/services/adgrams-frontend" && google_iap_settings.frontend[0].access_settings[0].reauth_settings[0].max_age == "3600s"
    error_message = "iap_reauth_max_age があれば、Frontend に google_iap_settings で再認証を付けてください。"
  }
}

run "default_shape_without_optional_iap_settings" {
  command = plan

  module {
    source = "./modules/cloud_run"
  }

  variables {
    use_lb       = false
    iap_audience = "/projects/123456789012/locations/asia-northeast1/services/adgrams-frontend"
  }

  assert {
    condition     = length(google_iap_settings.frontend) == 0 && length(google_iap_web_cloud_run_service_iam_member.accessors) == 1 && length(google_iap_web_cloud_run_service_iam_member.accessors["group:adgrams-users@example.com"].condition) == 0
    error_message = "iap_reauth_max_age と iap_access_levels が無ければ、再認証の設定も IAM の条件も付けないでください。"
  }
}

run "iap_audience_with_project_id_is_rejected" {
  command = plan

  module {
    source = "./modules/cloud_run"
  }

  variables {
    use_lb       = false
    iap_audience = "/projects/adgrams-test/locations/asia-northeast1/services/adgrams-frontend"
  }

  expect_failures = [var.iap_audience]
}

run "lb_shape_with_cloud_run_audience_is_rejected" {
  command = plan

  module {
    source = "./modules/cloud_run"
  }

  variables {
    use_lb       = true
    iap_audience = "/projects/123456789012/locations/asia-northeast1/services/adgrams-frontend"
  }

  expect_failures = [var.iap_audience]
}

run "default_shape_with_backend_service_audience_is_rejected" {
  command = plan

  module {
    source = "./modules/cloud_run"
  }

  variables {
    use_lb       = false
    iap_audience = "/projects/123456789012/global/backendServices/1"
  }

  expect_failures = [var.iap_audience]
}
