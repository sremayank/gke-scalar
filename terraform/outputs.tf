output "cloud_run_uri" {
  description = "Cloud Run service URI."
  value       = google_cloud_run_v2_service.scalar.uri
}

output "worker_service_account" {
  description = "Worker VM service account email to bind in Kubernetes RBAC."
  value       = google_service_account.worker.email
}

output "scheduler_service_account" {
  description = "Cloud Scheduler invoker service account email."
  value       = google_service_account.scheduler.email
}
