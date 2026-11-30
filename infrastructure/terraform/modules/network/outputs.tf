output "network_id" {
  description = "VPC の ID (projects/{p}/global/networks/adgrams)"
  value       = google_compute_network.this.id
}

output "network_name" {
  description = "VPC の名前"
  value       = google_compute_network.this.name
}

output "subnet_ids" {
  description = "サブネットの ID (キーは mcp・api・frontend)。Cloud Run の Direct VPC egress が使う"
  value       = { for k, s in google_compute_subnetwork.this : k => s.id }
}

output "subnet_names" {
  description = "サブネットの名前 (キーは mcp・api・frontend)"
  value       = { for k, s in google_compute_subnetwork.this : k => s.name }
}

output "mcp_egress_fqdns" {
  description = "MCP の外向きに許す FQDN (mcp_egress_fqdns.json と API のホスト)"
  value       = local.mcp_fqdns
}

output "firewall_policy_name" {
  description = "外向きのファイアウォールポリシーの名前"
  value       = google_compute_network_firewall_policy.egress.name
}
