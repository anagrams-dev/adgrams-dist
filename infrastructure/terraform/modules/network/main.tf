locals {
  # MCP の FQDN。catalog は媒体の設定 (YAML の services) のホストと同じ (backend の単体テストが突き合わせる)
  mcp_egress  = jsondecode(file("${path.module}/mcp_egress_fqdns.json"))
  mcp_fqdns   = sort(distinct(concat(local.mcp_egress.catalog, local.mcp_egress.platform, [var.api_host])))
  api_fqdns   = sort(local.api_egress_hosts)
  front_fqdns = [var.api_host]

  api_egress_hosts = [
    "oauth2.googleapis.com",
    "www.googleapis.com",
    "www.gstatic.com",
    "graph.facebook.com",
    "biz-oauth.yahoo.co.jp",
    "firestore.googleapis.com",
    "cloudkms.googleapis.com",
    "logging.googleapis.com",
    "iamcredentials.googleapis.com",
  ]

  subnets = {
    mcp      = var.subnet_cidrs.mcp
    api      = var.subnet_cidrs.api
    frontend = var.subnet_cidrs.frontend
  }
}

resource "google_compute_network" "this" {
  project                 = var.project_id
  name                    = "adgrams"
  auto_create_subnetworks = false
  routing_mode            = "REGIONAL"

  # ファイアウォールポリシーを先に当てる。あとから VPC のルールを足しても、外向きが開かない
  network_firewall_policy_enforcement_order = "BEFORE_CLASSIC_FIREWALL"
}

resource "google_compute_subnetwork" "this" {
  for_each = local.subnets

  project                  = var.project_id
  name                     = "adgrams-${each.key}"
  region                   = var.region
  network                  = google_compute_network.this.id
  ip_cidr_range            = each.value
  private_ip_google_access = true

  # 費用を抑えるため、半分を 10 分ごとにまとめる
  log_config {
    aggregation_interval = "INTERVAL_10_MIN"
    flow_sampling        = 0.5
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

resource "google_compute_router" "this" {
  project = var.project_id
  name    = "adgrams"
  region  = var.region
  network = google_compute_network.this.id
}

# Cloud NAT は mcp と api のサブネットだけ。frontend は run.app (API) にしか出ない
resource "google_compute_router_nat" "this" {
  project                            = var.project_id
  name                               = "adgrams"
  region                             = var.region
  router                             = google_compute_router.this.name
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "LIST_OF_SUBNETWORKS"

  dynamic "subnetwork" {
    for_each = toset(["mcp", "api"])
    content {
      name                    = google_compute_subnetwork.this[subnetwork.value].id
      source_ip_ranges_to_nat = ["ALL_IP_RANGES"]
    }
  }

  log_config {
    enable = true
    filter = "ERRORS_ONLY"
  }
}

resource "google_compute_network_firewall_policy" "egress" {
  project     = var.project_id
  name        = "adgrams-egress"
  description = "ADgrams の外向きの通信。サブネットごとに FQDN で許したホストだけを通し、ほかは拒否する"
}

resource "google_compute_network_firewall_policy_association" "this" {
  project           = var.project_id
  name              = "adgrams"
  attachment_target = google_compute_network.this.id
  firewall_policy   = google_compute_network_firewall_policy.egress.name
}

resource "google_compute_network_firewall_policy_rule" "mcp_allow" {
  project         = var.project_id
  firewall_policy = google_compute_network_firewall_policy.egress.name
  rule_name       = "adgrams-mcp-egress-allow"
  description     = "MCP の外向き: 媒体・Google・API のホストだけ (mcp_egress_fqdns.json)。restrict_mcp_egress が false のときはすべての宛先"
  priority        = 1000
  direction       = "EGRESS"
  action          = "allow"
  enable_logging  = false

  match {
    src_ip_ranges  = [var.subnet_cidrs.mcp]
    dest_fqdns     = var.restrict_mcp_egress ? local.mcp_fqdns : null
    dest_ip_ranges = var.restrict_mcp_egress ? null : ["0.0.0.0/0"]

    layer4_configs {
      ip_protocol = "tcp"
      ports       = ["443"]
    }
  }
}

resource "google_compute_network_firewall_policy_rule" "api_allow" {
  project         = var.project_id
  firewall_policy = google_compute_network_firewall_policy.egress.name
  rule_name       = "adgrams-api-egress-allow"
  description     = "API の外向き: トークン・Firestore・KMS・ログのホストだけ。restrict_api_egress が false のときはすべての宛先"
  priority        = 1100
  direction       = "EGRESS"
  action          = "allow"
  enable_logging  = false

  match {
    src_ip_ranges  = [var.subnet_cidrs.api]
    dest_fqdns     = var.restrict_api_egress ? local.api_fqdns : null
    dest_ip_ranges = var.restrict_api_egress ? null : ["0.0.0.0/0"]

    layer4_configs {
      ip_protocol = "tcp"
      ports       = ["443"]
    }
  }
}

resource "google_compute_network_firewall_policy_rule" "frontend_allow" {
  project         = var.project_id
  firewall_policy = google_compute_network_firewall_policy.egress.name
  rule_name       = "adgrams-frontend-egress-allow"
  description     = "Frontend の外向き: API の run.app のホストだけ"
  priority        = 1200
  direction       = "EGRESS"
  action          = "allow"
  enable_logging  = false

  match {
    src_ip_ranges = [var.subnet_cidrs.frontend]
    dest_fqdns    = local.front_fqdns

    layer4_configs {
      ip_protocol = "tcp"
      ports       = ["443"]
    }
  }
}

resource "google_compute_network_firewall_policy_rule" "deny_all" {
  project         = var.project_id
  firewall_policy = google_compute_network_firewall_policy.egress.name
  rule_name       = "adgrams-egress-deny-all"
  description     = "既定の拒否: 上で許したもの以外の外向きはすべて断る"
  priority        = 65000
  direction       = "EGRESS"
  action          = "deny"
  enable_logging  = true

  match {
    src_ip_ranges  = values(local.subnets)
    dest_ip_ranges = ["0.0.0.0/0"]

    layer4_configs {
      ip_protocol = "all"
    }
  }
}
