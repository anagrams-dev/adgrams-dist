locals {
  project_number = data.google_project.this.number
  app_host       = "adgrams.${var.domain}"
  mcp_host       = "mcp.adgrams.${var.domain}"
  app_url        = "https://${local.app_host}"
  mcp_base_url   = "https://${local.mcp_host}"
  service_names  = { api = "adgrams-api", mcp = "adgrams-mcp", frontend = "adgrams-frontend" }

  api_host = "${local.service_names.api}-${local.project_number}.${var.region}.run.app"
  api_url  = "https://${local.api_host}"

  iap_audience = "/projects/${local.project_number}/global/backendServices/${module.lb.frontend_backend_service_generated_id}"

  connector_client_ids = compact([var.connector_client_ids.claude_ai, var.connector_client_ids.claude_code])

  # Marketplace の帰属を示すラベルの名前は goog-partner-solution
  default_labels = merge(
    { app = "adgrams" },
    var.partner_solution_label == null ? {} : { "goog-partner-solution" = var.partner_solution_label },
  )
}
