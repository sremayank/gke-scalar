locals {
  service_name = "gke-scalar"
}

resource "google_service_account" "cloud_run" {
  account_id   = "gke-scalar-run"
  display_name = "GKE Scalar Cloud Run"
}

resource "google_service_account" "scheduler" {
  account_id   = "gke-scalar-scheduler"
  display_name = "GKE Scalar Scheduler Invoker"
}

resource "google_service_account" "worker" {
  account_id   = "gke-scalar-worker"
  display_name = "GKE Scalar Worker VM"
}

resource "google_project_iam_member" "cloud_run_compute_admin" {
  project = var.project_id
  role    = "roles/compute.instanceAdmin.v1"
  member  = google_service_account.cloud_run.member
}

resource "google_project_iam_member" "cloud_run_service_account_user" {
  project = var.project_id
  role    = "roles/iam.serviceAccountUser"
  member  = google_service_account.cloud_run.member
}

resource "google_project_iam_member" "worker_container_developer" {
  project = var.project_id
  role    = "roles/container.developer"
  member  = google_service_account.worker.member
}

resource "google_project_iam_member" "worker_compute_admin" {
  project = var.project_id
  role    = "roles/compute.instanceAdmin.v1"
  member  = google_service_account.worker.member
}

resource "google_cloud_run_v2_service" "scalar" {
  name     = local.service_name
  location = var.region

  template {
    service_account = google_service_account.cloud_run.email

    containers {
      image = var.container_image

      env {
        name  = "PROJECT_ID"
        value = var.project_id
      }

      env {
        name  = "CLUSTER_NAME"
        value = var.cluster_name
      }

      env {
        name  = "CLUSTER_LOCATION"
        value = var.cluster_location
      }

      env {
        name  = "WORKER_ZONE"
        value = var.worker_zone
      }

      env {
        name  = "WORKER_NETWORK"
        value = var.worker_network
      }

      env {
        name  = "WORKER_SUBNETWORK"
        value = coalesce(var.worker_subnetwork, "")
      }

      env {
        name  = "WORKER_EXTERNAL_IP"
        value = tostring(var.worker_external_ip)
      }

      env {
        name  = "WORKER_MACHINE_TYPE"
        value = var.worker_machine_type
      }

      env {
        name  = "WORKER_SERVICE_ACCOUNT"
        value = google_service_account.worker.email
      }

      env {
        name  = "NAMESPACE_SELECTOR"
        value = var.namespace_selector
      }

      env {
        name  = "PROTECTED_NAMESPACES"
        value = join(",", var.protected_namespaces)
      }
    }
  }
}

resource "google_cloud_run_v2_service_iam_member" "scheduler_invoker" {
  location = google_cloud_run_v2_service.scalar.location
  name     = google_cloud_run_v2_service.scalar.name
  role     = "roles/run.invoker"
  member   = google_service_account.scheduler.member
}

resource "google_cloud_scheduler_job" "scale_down" {
  name        = "gke-scalar-scale-down"
  region      = var.region
  description = "Triggers GKE Scalar to scale down eligible dev workloads."
  schedule    = var.schedule
  time_zone   = var.time_zone

  http_target {
    http_method = "POST"
    uri         = google_cloud_run_v2_service.scalar.uri

    oidc_token {
      service_account_email = google_service_account.scheduler.email
      audience              = google_cloud_run_v2_service.scalar.uri
    }
  }
}
