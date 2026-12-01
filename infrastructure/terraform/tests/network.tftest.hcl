mock_provider "google" {}

variables {
  project_id   = "adgrams-test"
  region       = "asia-northeast1"
  subnet_cidrs = { mcp = "10.10.1.0/24", api = "10.10.2.0/24", frontend = "10.10.3.0/24" }
  api_host     = "adgrams-api-123456789012.asia-northeast1.run.app"
}

run "mcp_egress_is_restricted_by_default" {
  command = plan

  module {
    source = "./modules/network"
  }

  assert {
    condition     = google_compute_network_firewall_policy_rule.mcp_allow.match[0].dest_fqdns == local.mcp_fqdns
    error_message = "既定では、MCP の外向きを mcp_egress_fqdns.json の FQDN だけにしてください。"
  }

  assert {
    condition     = length(coalesce(google_compute_network_firewall_policy_rule.mcp_allow.match[0].dest_ip_ranges, [])) == 0
    error_message = "既定では、MCP の外向きに dest_ip_ranges を持たせないでください。"
  }

  assert {
    condition     = google_compute_network_firewall_policy_rule.deny_all.priority == 65000
    error_message = "優先度 65000 の deny を残してください。"
  }
}

run "mcp_egress_can_be_opened_for_troubleshooting" {
  command = plan

  module {
    source = "./modules/network"
  }

  variables {
    restrict_mcp_egress = false
  }

  assert {
    condition     = contains(coalesce(google_compute_network_firewall_policy_rule.mcp_allow.match[0].dest_ip_ranges, []), "0.0.0.0/0")
    error_message = "restrict_mcp_egress = false では、MCP の外向きを 0.0.0.0/0 にしてください。"
  }

  assert {
    condition     = length(coalesce(google_compute_network_firewall_policy_rule.mcp_allow.match[0].dest_fqdns, [])) == 0
    error_message = "restrict_mcp_egress = false では、MCP の外向きに dest_fqdns を持たせないでください。"
  }

  assert {
    condition     = google_compute_network_firewall_policy_rule.deny_all.priority == 65000
    error_message = "優先度 65000 の deny を残してください。"
  }
}
