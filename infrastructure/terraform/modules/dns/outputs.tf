output "name_servers" {
  description = "顧客の DNS に足す NS レコード (adgrams.{domain} の委任)"
  value       = google_dns_managed_zone.this.name_servers
}

output "ds_records" {
  description = "親のゾーンに足す DS レコード (DNSSEC を親からつなぐとき。足さなくても動く)"
  value       = [for k in data.google_dns_keys.this.key_signing_keys : k.ds_record if k.is_active]
}

output "zone_name" {
  description = "Cloud DNS のゾーンの名前"
  value       = google_dns_managed_zone.this.name
}
