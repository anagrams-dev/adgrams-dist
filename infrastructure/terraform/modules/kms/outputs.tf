output "key_ring_id" {
  description = "キーリングの ID"
  value       = google_kms_key_ring.this.id
}

output "media_tokens_key_id" {
  description = "媒体連携のトークン用の鍵の ID (KMS_KEY_MEDIA_TOKENS)"
  value       = google_kms_crypto_key.data["media-tokens"].id
}

output "media_app_credentials_key_id" {
  description = "媒体アプリの secret と developer token 用の鍵の ID (KMS_KEY_MEDIA_APP_CREDENTIALS)"
  value       = google_kms_crypto_key.data["media-app-credentials"].id
}

output "firestore_key_id" {
  description = "Firestore 用の鍵の ID。firestore_cmek が false のときは null"
  value       = one(google_kms_crypto_key.firestore[*].id)

  depends_on = [google_kms_crypto_key_iam_member.firestore_agent]
}
