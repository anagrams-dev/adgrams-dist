variable "project_id" {
  description = "ADgrams を建てるプロジェクト ID (GOOGLE_CLOUD_PROJECT)"
  type        = string
}

variable "project_number" {
  description = "プロジェクトの番号 (既定の形の google_iap_settings の名前)"
  type        = string
}

variable "region" {
  description = "Cloud Run のサービスの場所"
  type        = string
}

variable "service_names" {
  description = "サービスの名前 (api・mcp・frontend)。LB のサーバーレスの NEG も同じ名前で指す"
  type        = object({ api = string, mcp = string, frontend = string })
}

variable "images" {
  description = "最初の apply で動かすイメージ (@sha256: の digest)。その後の差し替えはリリースの手順が行い、Terraform は戻さない (ignore_changes)"
  type        = object({ api = string, mcp = string, frontend = string })

  validation {
    condition     = alltrue([for img in values(var.images) : can(regex("@sha256:[0-9a-f]{64}$", img))])
    error_message = "images の値は、どれも @sha256:{64 桁の 16 進} で終わる digest の指定にしてください。"
  }
}

variable "service_account_emails" {
  description = "各サービスを動かすサービスアカウントのメール (api・mcp・frontend)"
  type        = object({ api = string, mcp = string, frontend = string })
}

variable "service_account_unique_ids" {
  description = "呼び出し元の SA の一意の ID (mcp・frontend)。API がメールと両方で比べる (FRONTEND_SA_UNIQUE_ID・MCP_SA_UNIQUE_ID)"
  type        = object({ mcp = string, frontend = string })
}

variable "network_id" {
  description = "Direct VPC egress でつなぐ VPC の ID"
  type        = string
}

variable "subnet_ids" {
  description = "Direct VPC egress でつなぐサブネットの ID (キーは api・mcp・frontend)"
  type        = object({ api = string, mcp = string, frontend = string })
}

variable "app_url" {
  description = "人向けの URL (独自ドメインの形は https://adgrams.{domain}、既定の形は Frontend の run.app の URL)。APP_URL"
  type        = string
}

variable "api_url" {
  description = "API の run.app の URL。INTERNAL_API_URL (MCP・Frontend) と API_AUDIENCE (API) に入れる"
  type        = string

  validation {
    condition     = can(regex("^https://[a-z0-9.-]+\\.run\\.app$", var.api_url))
    error_message = "api_url は https://{サービス}-{番号}.{リージョン}.run.app の形にしてください。"
  }
}

variable "mcp_base_url" {
  description = "MCP の URL の基 (独自ドメインの形は https://mcp.adgrams.{domain}、既定の形は MCP の run.app の URL。path なし)。MCP_BASE_URL と、Frontend の MCP_URL ({mcp_base_url}/mcp)"
  type        = string

  validation {
    condition     = can(regex("^https://[a-z0-9.-]+$", var.mcp_base_url))
    error_message = "mcp_base_url は https:// で始まり、path の無い URL にしてください。"
  }
}

variable "connector_client_ids" {
  description = "コネクタ用 OAuth クライアントの ID の一覧 (claude.ai 用と、あれば Claude Code 用)。CONNECTOR_CLIENT_IDS (JSON の配列)"
  type        = list(string)

  validation {
    condition     = length(var.connector_client_ids) >= 1 && alltrue([for id in var.connector_client_ids : can(regex("^[0-9]+-[a-z0-9]+\\.apps\\.googleusercontent\\.com$", id))])
    error_message = "connector_client_ids は 1 つ以上で、どれも Google のクライアント ID の形にしてください (空の一覧は、どのクライアントのトークンも通してしまう)。"
  }
}

variable "claude_ai_client_id" {
  description = "ホームの案内に出す claude.ai 用のクライアント ID (CLAUDE_AI_CLIENT_ID)"
  type        = string
}

variable "claude_code_client_id" {
  description = "ホームの案内に出す Claude Code 用のクライアント ID (CLAUDE_CODE_CLIENT_ID)。null なら環境変数を入れない"
  type        = string
  default     = null
}

variable "iap_audience" {
  description = "IAP の JWT の aud。IAP_AUDIENCE。use_lb = true (独自ドメインの形) は /projects/{番号}/global/backendServices/{Frontend のバックエンドサービスの generated_id}、false (既定の形) は /projects/{番号}/locations/{region}/services/{Frontend のサービスの名前}"
  type        = string

  # 形と合わない aud では、API がすべてのログインの JWT を断る
  validation {
    condition = (var.use_lb
      ? can(regex("^/projects/[0-9]+/global/backendServices/[0-9]+$", var.iap_audience))
      : can(regex("^/projects/[0-9]+/locations/[a-z0-9-]+/services/[a-z0-9-]+$", var.iap_audience))
    )
    error_message = "iap_audience は、use_lb = true なら /projects/{数字}/global/backendServices/{数字}、false なら /projects/{数字}/locations/{region}/services/{サービスの名前} の形にしてください。"
  }
}

variable "firestore_database" {
  description = "Firestore のデータベース ID (FIRESTORE_DATABASE。adgrams)"
  type        = string
}

variable "kms_key_media_tokens" {
  description = "媒体連携のトークンを包む KMS の鍵の名前 (KMS_KEY_MEDIA_TOKENS)"
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.kms_key_media_tokens))
    error_message = "kms_key_media_tokens は projects/…/locations/…/keyRings/…/cryptoKeys/… の形にしてください。"
  }
}

variable "kms_key_media_app_credentials" {
  description = "媒体アプリの secret と developer token を包む KMS の鍵の名前 (KMS_KEY_MEDIA_APP_CREDENTIALS)"
  type        = string

  validation {
    condition     = can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.kms_key_media_app_credentials))
    error_message = "kms_key_media_app_credentials は projects/…/locations/…/keyRings/…/cryptoKeys/… の形にしてください。"
  }
}

variable "upload_bucket" {
  description = "一時置き場のバケットの名前 (UPLOAD_BUCKET。API と MCP)"
  type        = string
}

variable "audit_log_view" {
  description = "監査ログのビューの完全な名前 (AUDIT_LOG_VIEW)"
  type        = string
}

variable "rate_limit_per_minute" {
  description = "1 人の 1 分あたりの呼び出しの上限 (RATE_LIMIT_PER_MINUTE)"
  type        = number
}

variable "rate_limit_per_day" {
  description = "1 人の 1 日あたりの呼び出しの上限 (RATE_LIMIT_PER_DAY)"
  type        = number
}

variable "max_instances" {
  description = "各サービスのインスタンスの数の上限 (api・mcp・frontend に同じ値)"
  type        = number
}

variable "deletion_protection" {
  description = "Cloud Run のサービスの削除保護"
  type        = bool
  default     = true
}

variable "binary_authorization_policy" {
  description = "Cloud Run に付ける Binary Authorization のポリシー。null なら付けない"
  type        = string
  default     = null
}

variable "use_lb" {
  description = "true なら ALB の後ろの形 (MCP と Frontend は LB からだけ受け、IAP は ALB に付く)。false なら run.app で受け、Frontend に Cloud Run の IAP を付ける"
  type        = bool
}

variable "iap_accessors" {
  description = "既定の形で Frontend の IAP を通す人とグループ (group:ops@example.com・user:…)。use_lb = true では使わない"
  type        = list(string)
  default     = []
}

variable "iap_access_levels" {
  description = "既定の形で IAP を通すときに求めるアクセスレベル (accessPolicies/{p}/accessLevels/{l})。use_lb = true では使わない"
  type        = list(string)
  default     = []
}

variable "iap_reauth_max_age" {
  description = "既定の形の IAP の再認証を求める間隔 (例 \"3600s\")。null なら付けない。use_lb = true では使わない"
  type        = string
  default     = null
}

variable "iap_service_agent_email" {
  description = "IAP のサービス エージェントのメール。既定の形で Frontend の roles/run.invoker を付ける"
  type        = string
}
