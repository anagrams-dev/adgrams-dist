output "project_id" {
  description = "ADgrams を建てたプロジェクト ID"
  value       = var.project_id
}

output "region" {
  description = "ADgrams を建てたリージョン"
  value       = var.region
}

output "app_url" {
  description = "人向けの URL (IAP の後ろ)。domain があれば https://adgrams.{domain}、無ければ Frontend の run.app の URL"
  value       = local.app_url
}

output "mcp_url" {
  description = "claude.ai・Claude Code のコネクタに入れる MCP の URL。domain があれば https://mcp.adgrams.{domain}/mcp、無ければ MCP の run.app の URL の末尾に /mcp を付けたもの"
  value       = "${local.mcp_base_url}/mcp"
}

output "api_url" {
  description = "API の run.app の URL (呼び出し先であり、ID トークンの audience)"
  value       = local.api_url
}

output "media_oauth_redirect_uris" {
  description = "媒体アプリに登録するリダイレクト URI"
  value       = { for p in ["google", "meta", "yahoo"] : p => "${local.app_url}/connections/${p}/callback" }
}

output "service_account_emails" {
  description = "3 つのサービスアカウントのメール"
  value = {
    api      = google_service_account.api.email
    mcp      = google_service_account.mcp.email
    frontend = google_service_account.frontend.email
  }
}

output "service_account_unique_ids" {
  description = "3 つのサービスアカウントの一意の ID (FRONTEND_SA_UNIQUE_ID・MCP_SA_UNIQUE_ID。消して作り直した同じ名前の SA を通さないため)"
  value = {
    api      = google_service_account.api.unique_id
    mcp      = google_service_account.mcp.unique_id
    frontend = google_service_account.frontend.unique_id
  }
}

output "uploads_bucket" {
  description = "一時置き場のバケットの名前"
  value       = module.storage.uploads_bucket
}

output "audit_bucket" {
  description = "監査ログバケットの名前"
  value       = module.logging.audit_bucket_id
}

output "dns_name_servers" {
  description = "顧客の DNS に足す NS レコード (adgrams.{domain} の委任)。domain が無ければ空"
  value       = local.use_lb ? module.dns[0].name_servers : []
}

output "dnssec_ds_records" {
  description = "親のゾーンに足す DS レコード (DNSSEC を親からつなぐとき)。domain が無ければ空"
  value       = local.use_lb ? module.dns[0].ds_records : []
}

output "lb_ip_address" {
  description = "ALB の IP。domain が無ければ null"
  value       = local.use_lb ? module.lb[0].ip_address : null
}
