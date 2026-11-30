variable "project_id" {
  description = "ADgrams を建てるプロジェクト ID"
  type        = string
}

variable "project_number" {
  description = "プロジェクトの番号 (IAP の設定の名前に使う)"
  type        = string
}

variable "region" {
  description = "Cloud Run のサービスの場所 (サーバーレスの NEG の場所)"
  type        = string
}

variable "app_host" {
  description = "人向けのホスト名 (adgrams.{domain})。IAP の後ろの Frontend に送る"
  type        = string
}

variable "mcp_host" {
  description = "MCP のホスト名 (mcp.adgrams.{domain})"
  type        = string
}

variable "frontend_service_name" {
  description = "Frontend の Cloud Run のサービスの名前 (サーバーレスの NEG は名前だけで指す)"
  type        = string
}

variable "mcp_service_name" {
  description = "MCP の Cloud Run のサービスの名前"
  type        = string
}

variable "iap_accessors" {
  description = "IAP を通す人とグループ (group:…・user:…・domain:…)。Frontend のバックエンドサービスの roles/iap.httpsResourceAccessor"
  type        = list(string)
}

variable "iap_access_levels" {
  description = "IAP を通すときに求めるアクセスレベル (accessPolicies/{p}/accessLevels/{l})。すべてを求める。空なら求めない"
  type        = list(string)
  default     = []
}

variable "iap_reauth_max_age" {
  description = "IAP の再認証を求める間隔 (例 \"3600s\")。null なら付けない"
  type        = string
  default     = null
}

variable "mcp_allowed_source_ranges" {
  description = "MCP に届いてよい送り元の CIDR (1〜5 個)。0.0.0.0/0 を含めば、送り元で絞る決まりを作らない"
  type        = list(string)

  validation {
    condition     = length(var.mcp_allowed_source_ranges) >= 1 && length(var.mcp_allowed_source_ranges) <= 5 && alltrue([for r in var.mcp_allowed_source_ranges : can(cidrhost(r, 0))])
    error_message = "mcp_allowed_source_ranges は 1 つ以上 5 つまでの CIDR にしてください。どこからでも受けるなら [\"0.0.0.0/0\"] と書いてください。"
  }
}

variable "ip_rate_limit_per_minute" {
  description = "Cloud Armor の、送り元の IP ごとの 1 分あたりの上限 (Frontend と MCP の両方)"
  type        = number

  validation {
    condition     = var.ip_rate_limit_per_minute >= 1
    error_message = "ip_rate_limit_per_minute は 1 以上にしてください。"
  }
}
