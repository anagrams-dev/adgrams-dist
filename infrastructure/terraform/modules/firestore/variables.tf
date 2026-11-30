variable "project_id" {
  description = "ADgrams を建てるプロジェクト ID"
  type        = string
}

variable "location" {
  description = "Firestore の場所 (firestore_location)"
  type        = string
}

variable "database_name" {
  description = "データベース ID。アプリは FIRESTORE_DATABASE で同じ名前を指す (ローカルとテストも同じ)"
  type        = string
  default     = "adgrams"
}

variable "kms_key_name" {
  description = "Firestore を暗号化する顧客の KMS の鍵 (projects/…/cryptoKeys/…)。null なら Google が管理する鍵。作った後は変えられない"
  type        = string
  default     = null
}

variable "api_service_account_email" {
  description = "API のサービスアカウントのメール。データベース adgrams に限って roles/datastore.user を付ける"
  type        = string
}
