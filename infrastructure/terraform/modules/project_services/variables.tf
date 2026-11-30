variable "project_id" {
  description = "ADgrams を建てるプロジェクト ID"
  type        = string
}

variable "enable_binary_authorization" {
  description = "Binary Authorization の API を有効にする (binary_authorization_policy があるときだけ true)"
  type        = bool
  default     = false
}

variable "enable_monitoring" {
  description = "Cloud Monitoring の API を有効にする (alert_notification_channels があるときだけ true)"
  type        = bool
  default     = false
}
