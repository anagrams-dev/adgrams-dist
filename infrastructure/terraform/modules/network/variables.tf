variable "project_id" {
  description = "ADgrams を建てるプロジェクト ID"
  type        = string
}

variable "region" {
  description = "サブネット・ルーター・Cloud NAT の場所"
  type        = string
}

variable "subnet_cidrs" {
  description = "サブネットの範囲 (mcp・api・frontend)"
  type        = object({ mcp = string, api = string, frontend = string })

  validation {
    condition     = alltrue([for c in values(var.subnet_cidrs) : can(cidrhost(c, 0))])
    error_message = "subnet_cidrs の値は、どれも CIDR (例 10.10.1.0/24) にしてください。"
  }
}

variable "api_host" {
  description = "API の run.app のホスト (adgrams-api-{プロジェクト番号}.{リージョン}.run.app)。MCP と Frontend の外向きに足す"
  type        = string
}

variable "restrict_api_egress" {
  description = "API の外向きも FQDN で絞る。false は障害の切り分けのときだけ (API の外向きをすべての宛先に開ける)"
  type        = bool
  default     = true
}

variable "restrict_mcp_egress" {
  description = "MCP の外向きを FQDN で絞る。false は障害の切り分けのときだけ (持ち出された媒体トークンの宛先を止めない)"
  type        = bool
  default     = true
}
