# API を有効にしても作られず、無いと IAP が「The IAP service account is not provisioned」で断る。既定の形では、このメールに Frontend の roles/run.invoker を付ける
resource "google_project_service_identity" "iap" {
  provider = google-beta

  project = var.project_id
  service = "iap.googleapis.com"

  depends_on = [module.project_services]
}
