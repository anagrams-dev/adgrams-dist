# adgrams.{domain} のゾーン (docs/design/infrastructure.md の「dns」)
# インストーラは、このゾーンだけを先に作り (-target)、NS レコードを出して止まる。そのため、ゾーンは lb の出力に頼らない
resource "google_dns_managed_zone" "this" {
  project     = var.project_id
  name        = "adgrams"
  dns_name    = "${var.app_host}."
  description = "ADgrams のゾーン (顧客の DNS から委任する)"
  visibility  = "public"

  dnssec_config {
    state = "on"
  }

  # 消すと NS が変わり、顧客の DNS の委任と DS を作り直すことになる
  lifecycle {
    prevent_destroy = true
  }
}

resource "google_dns_record_set" "a" {
  for_each = {
    app = "${var.app_host}."
    mcp = "${var.mcp_host}."
  }

  project      = var.project_id
  managed_zone = google_dns_managed_zone.this.name
  name         = each.value
  type         = "A"
  ttl          = 300
  rrdatas      = [var.lb_ip_address]
}

resource "google_dns_record_set" "dns_authorization" {
  for_each = var.dns_authorization_records

  project      = var.project_id
  managed_zone = google_dns_managed_zone.this.name
  name         = each.value.name
  type         = each.value.type
  ttl          = 300
  rrdatas      = [each.value.data]
}

# Certificate Manager の Google が管理する証明書の発行元だけに、証明書の発行を許す。サブドメイン (mcp.adgrams.{domain}) にも効く
resource "google_dns_record_set" "caa" {
  project      = var.project_id
  managed_zone = google_dns_managed_zone.this.name
  name         = "${var.app_host}."
  type         = "CAA"
  ttl          = 3600
  rrdatas      = [for issuer in var.caa_issuers : "0 issue \"${issuer}\""]
}

data "google_dns_keys" "this" {
  project      = var.project_id
  managed_zone = google_dns_managed_zone.this.id
}
