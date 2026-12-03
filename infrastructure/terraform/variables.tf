variable "project_id" {
  description = "ADgrams 専用のプロジェクト ID (顧客のもの)"
  type        = string
}

variable "region" {
  description = "Cloud Run・サブネット・KMS・バケット・ログバケットの場所"
  type        = string
  default     = "asia-northeast1"
}

variable "app_domain" {
  description = "独自ドメインの形にするときの ADgrams のドメイン (例 adgrams.example.com、専用に取ったドメインなら adgrams.jp)。画面を {app_domain}、MCP を mcp.{app_domain} にし、ALB を作る。顧客の DNS に、2 つの名前の A レコード (出力 dns_records) を足す。null なら ALB を作らず、run.app の URL で受ける"
  type        = string
  default     = null

  validation {
    condition     = var.app_domain == null || can(regex("^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z]{2,}$", coalesce(var.app_domain, "x")))
    error_message = "app_domain は null か、adgrams.example.com の形 (小文字・末尾のドットなし) にしてください。"
  }

  # error_message は null のときも組み立てられるので、coalesce で null を文に入れない
  validation {
    condition     = !contains([for m in var.iap_accessors : lower(trimprefix(m, "domain:")) if startswith(m, "domain:")], coalesce(var.app_domain, "-"))
    error_message = "app_domain に、IAP を通す会社のドメイン (${coalesce(var.app_domain, "-")}) と同じ値が入っています。会社のドメインそのものを ADgrams に向けると、会社のサイトが止まります。adgrams.${coalesce(var.app_domain, "-")} のようなサブドメインか、ADgrams 専用に取ったドメインにしてください。"
  }
}

variable "connector_client_ids" {
  description = "コネクタ用 OAuth クライアントの ID。claude.ai 用は必須、Claude Code 用は任意。CONNECTOR_CLIENT_IDS (API・MCP) とホームの案内を作る"
  type        = object({ claude_ai = string, claude_code = optional(string) })

  validation {
    condition     = can(regex("^[0-9]+-[a-z0-9]+\\.apps\\.googleusercontent\\.com$", var.connector_client_ids.claude_ai))
    error_message = "connector_client_ids.claude_ai は、Google のクライアント ID の形 (数字-文字.apps.googleusercontent.com) にしてください。"
  }

  validation {
    condition     = var.connector_client_ids.claude_code == null || can(regex("^[0-9]+-[a-z0-9]+\\.apps\\.googleusercontent\\.com$", coalesce(var.connector_client_ids.claude_code, "x")))
    error_message = "connector_client_ids.claude_code は null か、Google のクライアント ID の形にしてください。"
  }
}

variable "iap_accessors" {
  description = "IAP を通す人とグループ (group:ops@example.com・user:…)"
  type        = list(string)

  validation {
    condition     = alltrue([for m in var.iap_accessors : can(regex("^(user|group|domain):.+$", m))])
    error_message = "iap_accessors の値は、user:・group:・domain: のどれかで始めてください。"
  }
}

variable "iap_reauth_max_age" {
  description = "IAP の再認証を求める間隔 (例 \"3600s\")。null なら付けない"
  type        = string
  default     = null

  validation {
    condition     = var.iap_reauth_max_age == null || can(regex("^[0-9]+s$", var.iap_reauth_max_age))
    error_message = "iap_reauth_max_age は null か、秒の指定 (例 \"3600s\") にしてください。"
  }
}

variable "iap_access_levels" {
  description = "IAP を通すときに求めるアクセスレベル (accessPolicies/{p}/accessLevels/{l})"
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for l in var.iap_access_levels : can(regex("^accessPolicies/[0-9]+/accessLevels/[A-Za-z0-9_]+$", l))])
    error_message = "iap_access_levels の値は accessPolicies/{番号}/accessLevels/{名前} の形にしてください。"
  }
}

variable "images" {
  description = "最初に動かすイメージ。@sha256: の digest で指す (タグだけの変更は plan に出ないため)"
  type        = object({ api = string, mcp = string, frontend = string })

  validation {
    condition     = alltrue([for img in values(var.images) : can(regex("@sha256:[0-9a-f]{64}$", img))])
    error_message = "images の値は、どれも @sha256:{64 桁の 16 進} で終わる digest の指定にしてください。"
  }
}

variable "firestore_location" {
  description = "Firestore の場所。firestore_cmek が true のときは region と同じにする (鍵は region のキーリング)"
  type        = string
  default     = "asia-northeast1"

  validation {
    condition     = !var.firestore_cmek || var.firestore_location == var.region
    error_message = "firestore_cmek が true のとき、firestore_location は region と同じにしてください (Firestore の鍵は region のキーリングにある)。"
  }
}

variable "firestore_cmek" {
  description = "Firestore を顧客の KMS の鍵で暗号化する (作った後は変えられない)"
  type        = bool
  default     = false
}

variable "audit_retention_days" {
  description = "監査ログバケットの保持の日数 (1〜3650)"
  type        = number
  default     = 400

  validation {
    condition     = var.audit_retention_days >= 1 && var.audit_retention_days <= 3650 && floor(var.audit_retention_days) == var.audit_retention_days
    error_message = "audit_retention_days は 1 から 3650 の整数にしてください。"
  }
}

variable "audit_bucket_locked" {
  description = "監査ログバケットの保持をロックする。元に戻せない。インストーラは聞かないので、本番は入力値の terraform.tfvars.json で true にする"
  type        = bool
  default     = false
}

variable "alert_notification_channels" {
  description = "監査の見張りのアラートの通知先 (projects/{p}/notificationChannels/{id})。空ならアラートを作らない"
  type        = list(string)
  default     = []
}

variable "kms_protection_level" {
  description = "KMS の鍵の保護レベル (SOFTWARE か HSM)"
  type        = string
  default     = "HSM"

  validation {
    condition     = contains(["SOFTWARE", "HSM"], var.kms_protection_level)
    error_message = "kms_protection_level は SOFTWARE か HSM にしてください。"
  }
}

variable "mcp_allowed_source_ranges" {
  description = "MCP に届いてよい送り元の CIDR。5 つまで。空なら絞らない (既定)。ALB の Cloud Armor で絞るので、app_domain が要る"
  type        = list(string)
  default     = []

  validation {
    condition     = length(var.mcp_allowed_source_ranges) <= 5
    error_message = "mcp_allowed_source_ranges は 5 つまでにしてください。空なら送り元で絞りません。"
  }

  validation {
    condition     = alltrue([for r in var.mcp_allowed_source_ranges : can(cidrhost(r, 0))])
    error_message = "mcp_allowed_source_ranges の値は、どれも CIDR (例 160.79.104.0/21) にしてください。"
  }

  # ALB が無いと絞れないのに、絞ったつもりになるのを止める
  validation {
    condition     = length(var.mcp_allowed_source_ranges) == 0 || var.app_domain != null
    error_message = "mcp_allowed_source_ranges で送り元を絞るには、app_domain が要ります (ALB の Cloud Armor で絞るため)。"
  }
}

variable "mcp_ip_rate_limit_per_minute" {
  description = "Cloud Armor の、送り元の IP ごとの粗い上限 (1 分あたり。MCP と Frontend の両方に付ける)。Cloud Armor は ALB に付くので、app_domain のときだけ効く"
  type        = number
  default     = 1200

  validation {
    condition     = var.mcp_ip_rate_limit_per_minute >= 1
    error_message = "mcp_ip_rate_limit_per_minute は 1 以上にしてください。"
  }
}

variable "rate_limit_per_minute" {
  description = "1 人の 1 分あたりの呼び出しの上限 (トークン交換で API が数える)"
  type        = number
  default     = 60

  validation {
    condition     = var.rate_limit_per_minute >= 1
    error_message = "rate_limit_per_minute は 1 以上にしてください。"
  }
}

variable "rate_limit_per_day" {
  description = "1 人の 1 日あたりの上限"
  type        = number
  default     = 2000

  validation {
    condition     = var.rate_limit_per_day >= 1
    error_message = "rate_limit_per_day は 1 以上にしてください。"
  }
}

variable "cloud_run_max_instances" {
  description = "Cloud Run の各サービス (api・mcp・frontend) のインスタンスの数の上限。呼び出しが増えたときの費用と、媒体・Cloud Logging への呼び出しの量の上限になる"
  type        = number
  default     = 10

  validation {
    condition     = var.cloud_run_max_instances >= 1 && var.cloud_run_max_instances == floor(var.cloud_run_max_instances)
    error_message = "cloud_run_max_instances は 1 以上の整数にしてください。"
  }
}

variable "binary_authorization_policy" {
  description = "Cloud Run に付ける Binary Authorization のポリシー。null なら付けない"
  type        = string
  default     = null
}

variable "partner_solution_label" {
  description = "Marketplace の goog-partner-solution ラベルの値。直接契約では null (ラベルを付けない)"
  type        = string
  default     = null

  validation {
    condition     = var.partner_solution_label == null || can(regex("^[a-z0-9_-]{1,63}$", coalesce(var.partner_solution_label, "x")))
    error_message = "partner_solution_label は、小文字・数字・_・- の 63 文字までにしてください。"
  }
}

variable "restrict_mcp_egress" {
  description = "MCP の外向きを FQDN で絞る。false は障害の切り分けのときだけ (外すと、持ち出された媒体トークンの宛先を止めない)"
  type        = bool
  default     = true
}

variable "restrict_api_egress" {
  description = "API の外向きも FQDN で絞る。false は障害の切り分けのときだけ"
  type        = bool
  default     = true
}

variable "deletion_protection" {
  description = "Cloud Run のサービスの削除保護"
  type        = bool
  default     = true
}

variable "subnet_cidrs" {
  description = "サブネットの範囲"
  type        = object({ mcp = string, api = string, frontend = string })
  default     = { mcp = "10.10.1.0/24", api = "10.10.2.0/24", frontend = "10.10.3.0/24" }

  validation {
    condition     = alltrue([for c in values(var.subnet_cidrs) : can(cidrhost(c, 0))])
    error_message = "subnet_cidrs の値は、どれも CIDR にしてください。"
  }
}
