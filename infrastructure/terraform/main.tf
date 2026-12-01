# モジュールの結線。すべてのモジュールに depends_on = [module.project_services] を付ける (API の有効化の前に作らない)
# 依存の向きは lb → cloud_run・lb → dns だけにして、輪を作らない (lb は Cloud Run のサービスを名前で指す)
provider "google" {
  project = var.project_id
  region  = var.region

  # labels を持つリソースにだけ付く (Firestore には付かない)
  default_labels = local.default_labels
}

# google と同じにする (google-beta で作るものにも、Marketplace の帰属のラベルを落とさないため)
provider "google-beta" {
  project        = var.project_id
  region         = var.region
  default_labels = local.default_labels
}

data "google_project" "this" {
  project_id = var.project_id
}

module "project_services" {
  source = "./modules/project_services"

  project_id                  = var.project_id
  enable_binary_authorization = var.binary_authorization_policy != null
  enable_monitoring           = length(var.alert_notification_channels) > 0
}

module "network" {
  source = "./modules/network"

  project_id          = var.project_id
  region              = var.region
  subnet_cidrs        = var.subnet_cidrs
  api_host            = local.api_host
  restrict_mcp_egress = var.restrict_mcp_egress
  restrict_api_egress = var.restrict_api_egress

  depends_on = [module.project_services]
}

module "kms" {
  source = "./modules/kms"

  project_id                = var.project_id
  project_number            = local.project_number
  location                  = var.region
  protection_level          = var.kms_protection_level
  api_service_account_email = google_service_account.api.email
  enable_firestore_cmek     = var.firestore_cmek

  depends_on = [module.project_services]
}

module "firestore" {
  source = "./modules/firestore"

  project_id                = var.project_id
  location                  = var.firestore_location
  kms_key_name              = var.firestore_cmek ? module.kms.firestore_key_id : null
  api_service_account_email = google_service_account.api.email

  depends_on = [module.project_services]
}

module "storage" {
  source = "./modules/storage"

  project_id                = var.project_id
  location                  = var.region
  app_origin                = local.app_url
  api_service_account_email = google_service_account.api.email
  api_service_account_name  = google_service_account.api.name
  mcp_service_account_email = google_service_account.mcp.email

  depends_on = [module.project_services]
}

module "logging" {
  source = "./modules/logging"

  project_id                  = var.project_id
  location                    = var.region
  retention_days              = var.audit_retention_days
  bucket_locked               = var.audit_bucket_locked
  service_names               = [local.service_names.api, local.service_names.mcp]
  api_service_account_email   = google_service_account.api.email
  alert_notification_channels = var.alert_notification_channels

  depends_on = [module.project_services]
}

module "artifact_registry" {
  source = "./modules/artifact_registry"

  project_id = var.project_id
  location   = var.region

  depends_on = [module.project_services]
}

module "lb" {
  source = "./modules/lb"
  count  = local.use_lb ? 1 : 0

  project_id                = var.project_id
  project_number            = local.project_number
  region                    = var.region
  app_host                  = local.app_host
  mcp_host                  = local.mcp_host
  frontend_service_name     = local.service_names.frontend
  mcp_service_name          = local.service_names.mcp
  iap_accessors             = var.iap_accessors
  iap_access_levels         = var.iap_access_levels
  iap_reauth_max_age        = var.iap_reauth_max_age
  mcp_allowed_source_ranges = var.mcp_allowed_source_ranges
  ip_rate_limit_per_minute  = var.mcp_ip_rate_limit_per_minute

  depends_on = [module.project_services, google_project_service_identity.iap]
}

module "cloud_run" {
  source = "./modules/cloud_run"

  project_id     = var.project_id
  project_number = local.project_number
  region         = var.region
  service_names  = local.service_names
  images         = var.images
  use_lb         = local.use_lb

  iap_accessors           = var.iap_accessors
  iap_access_levels       = var.iap_access_levels
  iap_reauth_max_age      = var.iap_reauth_max_age
  iap_service_agent_email = google_project_service_identity.iap.email

  service_account_emails = {
    api      = google_service_account.api.email
    mcp      = google_service_account.mcp.email
    frontend = google_service_account.frontend.email
  }
  service_account_unique_ids = {
    mcp      = google_service_account.mcp.unique_id
    frontend = google_service_account.frontend.unique_id
  }

  network_id = module.network.network_id
  subnet_ids = {
    api      = module.network.subnet_ids["api"]
    mcp      = module.network.subnet_ids["mcp"]
    frontend = module.network.subnet_ids["frontend"]
  }

  app_url                       = local.app_url
  api_url                       = local.api_url
  mcp_base_url                  = local.mcp_base_url
  connector_client_ids          = local.connector_client_ids
  claude_ai_client_id           = var.connector_client_ids.claude_ai
  claude_code_client_id         = var.connector_client_ids.claude_code
  iap_audience                  = local.iap_audience
  firestore_database            = module.firestore.database_name
  kms_key_media_tokens          = module.kms.media_tokens_key_id
  kms_key_media_app_credentials = module.kms.media_app_credentials_key_id
  upload_bucket                 = module.storage.uploads_bucket
  audit_log_view                = module.logging.audit_log_view
  rate_limit_per_minute         = var.rate_limit_per_minute
  rate_limit_per_day            = var.rate_limit_per_day
  max_instances                 = var.cloud_run_max_instances

  deletion_protection         = var.deletion_protection
  binary_authorization_policy = var.binary_authorization_policy

  # 既定の形の Frontend は Cloud Run の IAP を使い、サービス エージェントが無いと IAP が断る
  depends_on = [module.project_services, google_project_service_identity.iap]
}

module "dns" {
  source = "./modules/dns"
  count  = local.use_lb ? 1 : 0

  project_id                = var.project_id
  app_host                  = local.app_host
  mcp_host                  = local.mcp_host
  lb_ip_address             = module.lb[0].ip_address
  dns_authorization_records = module.lb[0].dns_authorization_records

  depends_on = [module.project_services]
}
