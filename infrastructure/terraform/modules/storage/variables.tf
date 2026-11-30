variable "project_id" {
  description = "ADgrams を建てるプロジェクト ID"
  type        = string
}

variable "location" {
  description = "バケットの場所 (region)"
  type        = string
}

variable "app_origin" {
  description = "ブラウザからの PUT を許す送り元 (https://adgrams.{domain})。CORS に使う"
  type        = string
}

variable "api_service_account_email" {
  description = "API のサービスアカウントのメール。署名付き URL の PUT (objectCreator) と、自分への署名の権限を付ける"
  type        = string
}

variable "api_service_account_name" {
  description = "API のサービスアカウントの name (projects/{p}/serviceAccounts/{メール})。自分への tokenCreator の対象"
  type        = string
}

variable "mcp_service_account_email" {
  description = "MCP のサービスアカウントのメール。読み取りだけ (objectViewer) を付ける"
  type        = string
}
