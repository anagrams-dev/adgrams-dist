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

run "iap_service_agent_is_created_before_frontend_backend" {
  command = plan

  variables {
    app_domain = "adgrams.example.com"
  }

  # IAP を付けるバックエンドサービスだけを target にして、サービス エージェントがその依存として先に作られることを確かめる
  plan_options {
    target = [module.lb[0].google_compute_backend_service.frontend]
  }

  assert {
    condition     = google_project_service_identity.iap.service == "iap.googleapis.com" && google_project_service_identity.iap.project == var.project_id
    error_message = "IAP を付けるバックエンドサービスより前に、このプロジェクトの IAP のサービス エージェント (iap.googleapis.com) を作ってください。無いと IAP が「The IAP service account is not provisioned」を返します。"
  }
}

run "iap_service_agent_is_created_before_cloud_run_frontend" {
  command = plan

  # 既定の形は Frontend の Cloud Run のサービスに IAP を付けるので、そのサービスだけを target にして同じことを確かめる
  plan_options {
    target = [module.cloud_run.google_cloud_run_v2_service.this["frontend"]]
  }

  assert {
    condition     = google_project_service_identity.iap.service == "iap.googleapis.com" && google_project_service_identity.iap.project == var.project_id
    error_message = "IAP を付ける Frontend の Cloud Run のサービスより前に、このプロジェクトの IAP のサービス エージェント (iap.googleapis.com) を作ってください。無いと IAP が「The IAP service account is not provisioned」を返します。"
  }
}
