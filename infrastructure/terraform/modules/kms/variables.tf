variable "project_id" {
  description = "ADgrams を建てるプロジェクト ID"
  type        = string
}

variable "project_number" {
  description = "プロジェクトの番号 (Firestore のサービスエージェントのメールを作る)"
  type        = string
}

variable "location" {
  description = "キーリングの場所 (region)。firestore_cmek のときは Firestore の場所と同じにする"
  type        = string
}

variable "protection_level" {
  description = "鍵の保護レベル (SOFTWARE か HSM)"
  type        = string
  default     = "HSM"

  validation {
    condition     = contains(["SOFTWARE", "HSM"], var.protection_level)
    error_message = "protection_level は SOFTWARE か HSM にしてください。"
  }
}

variable "api_service_account_email" {
  description = "API のサービスアカウントのメール。暗号・復号の権限を付ける唯一の主体"
  type        = string
}

variable "enable_firestore_cmek" {
  description = "Firestore 用の鍵を作り、Firestore のサービスエージェントに権限を付ける"
  type        = bool
  default     = false
}
