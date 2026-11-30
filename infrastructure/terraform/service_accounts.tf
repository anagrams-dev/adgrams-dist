# サービスアカウントはプロセスごとに分ける。鍵は作らない (組織ポリシー iam.disableServiceAccountKeyCreation があっても困らない)
# kms・storage・logging の IAM が cloud_run より先に SA を要るので、cloud_run モジュールの中には置かない

resource "google_service_account" "api" {
  project      = var.project_id
  account_id   = local.service_names.api
  display_name = "ADgrams API"
  description  = "API。Firestore・KMS・一時置き場への署名・監査ログの閲覧"

  depends_on = [module.project_services]
}

resource "google_service_account" "mcp" {
  project      = var.project_id
  account_id   = local.service_names.mcp
  display_name = "ADgrams MCP"
  description  = "MCP。API を呼び、一時置き場を読むだけ。Firestore・KMS・ログには触れない"

  depends_on = [module.project_services]
}

resource "google_service_account" "frontend" {
  project      = var.project_id
  account_id   = local.service_names.frontend
  display_name = "ADgrams Frontend"
  description  = "Frontend。API を呼ぶことしかできない"

  depends_on = [module.project_services]
}
