mock_provider "google" {}

mock_provider "google-beta" {}

override_data {
  target          = data.google_project.this
  override_during = plan
  values = {
    number = "123456789012"
  }
}

override_resource {
  target          = module.dns[0].google_dns_managed_zone.this
  override_during = plan
  values = {
    name_servers = ["ns-cloud-a1.googledomains.com.", "ns-cloud-a2.googledomains.com."]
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

run "dns_stage_plans_only_zone_and_registry" {
  command = plan

  variables {
    domain = "example.com"
  }

  plan_options {
    target = [module.dns[0].google_dns_managed_zone.this, module.artifact_registry]
  }

  # この run の失敗は、cloud_run・lb のリソースが DNS の段に混ざったということ。この 2 つのモジュールに足したリソースは、すべてここに tripwire を足す
  override_resource {
    target          = module.lb[0].google_compute_global_address.this
    override_during = plan
    values = {
      id = ["tripwire"]
    }
  }

  override_resource {
    target          = module.lb[0].google_certificate_manager_dns_authorization.this
    override_during = plan
    values = {
      id = ["tripwire"]
    }
  }

  override_resource {
    target          = module.lb[0].google_certificate_manager_certificate.this
    override_during = plan
    values = {
      id = ["tripwire"]
    }
  }

  override_resource {
    target          = module.lb[0].google_certificate_manager_certificate_map.this
    override_during = plan
    values = {
      id = ["tripwire"]
    }
  }

  override_resource {
    target          = module.lb[0].google_certificate_manager_certificate_map_entry.this
    override_during = plan
    values = {
      id = ["tripwire"]
    }
  }

  override_resource {
    target          = module.lb[0].google_compute_security_policy.this
    override_during = plan
    values = {
      id = ["tripwire"]
    }
  }

  override_resource {
    target          = module.lb[0].google_compute_region_network_endpoint_group.this
    override_during = plan
    values = {
      id = ["tripwire"]
    }
  }

  override_resource {
    target          = google_project_service_identity.iap
    override_during = plan
    values = {
      id = ["tripwire"]
    }
  }

  override_resource {
    target          = module.lb[0].google_compute_backend_service.frontend
    override_during = plan
    values = {
      id = ["tripwire"]
    }
  }

  override_resource {
    target          = module.lb[0].google_compute_backend_service.mcp
    override_during = plan
    values = {
      id = ["tripwire"]
    }
  }

  override_resource {
    target          = module.lb[0].google_iap_web_backend_service_iam_member.accessors
    override_during = plan
    values = {
      id = ["tripwire"]
    }
  }

  override_resource {
    target          = module.lb[0].google_iap_settings.frontend
    override_during = plan
    values = {
      id = ["tripwire"]
    }
  }

  override_resource {
    target          = module.lb[0].google_compute_url_map.https
    override_during = plan
    values = {
      id = ["tripwire"]
    }
  }

  override_resource {
    target          = module.lb[0].google_compute_url_map.http
    override_during = plan
    values = {
      id = ["tripwire"]
    }
  }

  override_resource {
    target          = module.lb[0].google_compute_ssl_policy.this
    override_during = plan
    values = {
      id = ["tripwire"]
    }
  }

  override_resource {
    target          = module.lb[0].google_compute_target_https_proxy.this
    override_during = plan
    values = {
      id = ["tripwire"]
    }
  }

  override_resource {
    target          = module.lb[0].google_compute_target_http_proxy.this
    override_during = plan
    values = {
      id = ["tripwire"]
    }
  }

  override_resource {
    target          = module.lb[0].google_compute_global_forwarding_rule.https
    override_during = plan
    values = {
      id = ["tripwire"]
    }
  }

  override_resource {
    target          = module.lb[0].google_compute_global_forwarding_rule.http
    override_during = plan
    values = {
      id = ["tripwire"]
    }
  }

  override_resource {
    target          = module.cloud_run.google_cloud_run_v2_service.this
    override_during = plan
    values = {
      id = ["tripwire"]
    }
  }

  override_resource {
    target          = module.cloud_run.google_cloud_run_v2_service_iam_member.api_invoker
    override_during = plan
    values = {
      id = ["tripwire"]
    }
  }

  assert {
    condition     = length(output.dns_name_servers) == 2
    error_message = "DNS の段では、ゾーンの NS (dns_name_servers) が lb・cloud_run なしで出てください。"
  }
}

run "test_example_is_valid" {
  command = plan
}

run "production_example_is_valid" {
  command = plan

  variables {
    project_id                = jsondecode(file("examples/production.tfvars.json")).project_id
    region                    = jsondecode(file("examples/production.tfvars.json")).region
    domain                    = jsondecode(file("examples/production.tfvars.json")).domain
    connector_client_ids      = jsondecode(file("examples/production.tfvars.json")).connector_client_ids
    iap_accessors             = jsondecode(file("examples/production.tfvars.json")).iap_accessors
    images                    = jsondecode(file("examples/production.tfvars.json")).images
    mcp_allowed_source_ranges = jsondecode(file("examples/production.tfvars.json")).mcp_allowed_source_ranges
    kms_protection_level      = lookup(jsondecode(file("examples/production.tfvars.json")), "kms_protection_level", "HSM")
    audit_bucket_locked       = lookup(jsondecode(file("examples/production.tfvars.json")), "audit_bucket_locked", false)
    deletion_protection       = lookup(jsondecode(file("examples/production.tfvars.json")), "deletion_protection", true)
  }
}

run "domain_without_source_ranges_plans" {
  command = plan

  variables {
    domain                    = "example.com"
    mcp_allowed_source_ranges = []
  }
}

run "more_than_five_source_ranges_is_rejected" {
  command = plan

  variables {
    domain                    = "example.com"
    mcp_allowed_source_ranges = ["10.0.0.0/8", "10.1.0.0/16", "10.2.0.0/16", "10.3.0.0/16", "10.4.0.0/16", "10.5.0.0/16"]
  }

  expect_failures = [var.mcp_allowed_source_ranges]
}
