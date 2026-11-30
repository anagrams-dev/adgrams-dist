variable "project_id" {
  description = "ADgrams を建てるプロジェクト ID"
  type        = string
}

variable "location" {
  description = "監査ログバケットの場所 (region)"
  type        = string
}

variable "retention_days" {
  description = "監査ログバケットの保持の日数"
  type        = number
}

variable "bucket_locked" {
  description = "保持をロックする。元に戻せない"
  type        = bool
  default     = false
}

variable "service_names" {
  description = "監査の記録を入れる Cloud Run のサービス名 (API と MCP。Frontend は入れない)"
  type        = list(string)
}

variable "api_service_account_email" {
  description = "API のサービスアカウントのメール。監査ログのビューの読み取りだけを付ける"
  type        = string
}

variable "alert_notification_channels" {
  description = "監査の見張りのアラートの通知先 (projects/{p}/notificationChannels/{id})。空ならログベースの指標とアラートを作らない"
  type        = list(string)
  default     = []
}
