variable "project_id" {
  description = "GCP project ID."
  type        = string
}

variable "region" {
  description = "Region for Cloud Run and Cloud Scheduler."
  type        = string
}

variable "cluster_name" {
  description = "Target GKE development cluster name."
  type        = string
}

variable "cluster_location" {
  description = "Target GKE cluster region or zone."
  type        = string
}

variable "worker_zone" {
  description = "Zone where the ephemeral worker VM is created."
  type        = string
}

variable "worker_network" {
  description = "VPC network for the ephemeral worker VM."
  type        = string
  default     = "default"
}

variable "worker_subnetwork" {
  description = "Optional subnetwork name for the ephemeral worker VM."
  type        = string
  default     = null
}

variable "worker_external_ip" {
  description = "Whether to attach an external IP to the worker VM."
  type        = bool
  default     = false
}

variable "worker_machine_type" {
  description = "Machine type for the ephemeral worker VM."
  type        = string
  default     = "e2-small"
}

variable "container_image" {
  description = "Container image for the Cloud Run service."
  type        = string
}

variable "schedule" {
  description = "Cloud Scheduler cron expression."
  type        = string
  default     = "0 20 * * 1-5"
}

variable "time_zone" {
  description = "Cloud Scheduler time zone."
  type        = string
  default     = "Europe/London"
}

variable "namespace_selector" {
  description = "Kubernetes namespace label selector used to find scale-down targets."
  type        = string
  default     = "scale-down!=false"
}

variable "protected_namespaces" {
  description = "Namespaces that are never scaled down."
  type        = list(string)
  default = [
    "kube-system",
    "gke-system",
    "gmp-system",
    "gmp-public",
    "config-management-system",
    "istio-system",
    "cert-manager",
  ]
}
