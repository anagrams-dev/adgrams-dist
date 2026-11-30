variable "project_id" {
  description = "ADgrams を建てるプロジェクト ID"
  type        = string
}

variable "app_host" {
  description = "ゾーンの名前 (adgrams.{domain})。顧客の DNS からこのゾーンに委任する"
  type        = string
}

variable "mcp_host" {
  description = "MCP のホスト名 (mcp.adgrams.{domain})。このゾーンの中に A レコードを作る"
  type        = string
}

variable "lb_ip_address" {
  description = "ALB の IP (A レコードの値)"
  type        = string
}

variable "dns_authorization_records" {
  description = "証明書の DNS 認証の CNAME (キーは app・mcp。値は name・type・data。lb モジュールの出力)"
  type = map(object({
    name = string
    type = string
    data = string
  }))
}

variable "caa_issuers" {
  description = "CAA で証明書の発行を許す発行元 (Certificate Manager の Google が管理する証明書の発行元。要確認)"
  type        = list(string)
  default     = ["pki.goog", "letsencrypt.org"]
}
