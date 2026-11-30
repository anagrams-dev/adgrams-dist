output "database_name" {
  description = "Firestore のデータベース ID (FIRESTORE_DATABASE)"
  value       = google_firestore_database.this.name
}
