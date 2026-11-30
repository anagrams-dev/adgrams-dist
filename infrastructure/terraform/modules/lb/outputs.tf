output "ip_address" {
  description = "ALB の IP (A レコードに入れる)"
  value       = google_compute_global_address.this.address
}

output "frontend_backend_service_generated_id" {
  description = "Frontend のバックエンドサービスの番号。IAP の JWT の aud (/projects/{番号}/global/backendServices/{この値}) に使う"
  value       = google_compute_backend_service.frontend.generated_id
}

output "backend_service_names" {
  description = "バックエンドサービスの名前 (キーは frontend・mcp)"
  value = {
    frontend = google_compute_backend_service.frontend.name
    mcp      = google_compute_backend_service.mcp.name
  }
}

output "dns_authorization_records" {
  description = "証明書の DNS 認証の CNAME (キーは app・mcp。値は name・type・data)。dns モジュールが作る"
  value = {
    for k, a in google_certificate_manager_dns_authorization.this : k => {
      name = a.dns_resource_record[0].name
      type = a.dns_resource_record[0].type
      data = a.dns_resource_record[0].data
    }
  }
}

output "certificate_map_id" {
  description = "Certificate Manager の証明書の map の ID"
  value       = google_certificate_manager_certificate_map.this.id
}
