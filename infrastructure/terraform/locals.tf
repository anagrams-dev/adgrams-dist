locals {
  project_number = data.google_project.this.number
  use_lb         = var.domain != null
  service_names  = { api = "adgrams-api", mcp = "adgrams-mcp", frontend = "adgrams-frontend" }

  # Cloud Run の決まった形の URL。サービスを作る前に分かるので、環境変数と FQDN ルールに使える
  run_hosts    = { for k, name in local.service_names : k => "${name}-${local.project_number}.${var.region}.run.app" }
  app_host     = local.use_lb ? "adgrams.${var.domain}" : local.run_hosts.frontend
  mcp_host     = local.use_lb ? "mcp.adgrams.${var.domain}" : local.run_hosts.mcp
  app_url      = "https://${local.app_host}"
  mcp_base_url = "https://${local.mcp_host}"
  api_host     = local.run_hosts.api
  api_url      = "https://${local.api_host}"

  iap_audience = (local.use_lb
    ? "/projects/${local.project_number}/global/backendServices/${module.lb[0].frontend_backend_service_generated_id}"
    : "/projects/${local.project_number}/locations/${var.region}/services/${local.service_names.frontend}"
  )

  connector_client_ids = compact([var.connector_client_ids.claude_ai, var.connector_client_ids.claude_code])

  # Marketplace の帰属を示すラベルの名前は goog-partner-solution
  default_labels = merge(
    { app = "adgrams" },
    var.partner_solution_label == null ? {} : { "goog-partner-solution" = var.partner_solution_label },
  )
}
