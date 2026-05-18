# GKE Scalar

Scheduled serverless scale-down for GKE dev clusters.

GKE Scalar runs as a Cloud Run service triggered by Cloud Scheduler. Each run creates a short-lived Compute Engine VM inside the project/network that can reach the private or public GKE control plane. The VM executes a startup script, connects to the target dev cluster, and scales down eligible workloads.

## What It Does

- Scales Deployments to `0` replicas.
- Scales StatefulSets to `0` replicas.
- Suspends CronJobs.
- Skips namespaces labelled `scale-down=false`.
- Always skips protected platform namespaces.
- Deletes the worker VM after the script completes.

## Architecture

```text
Cloud Scheduler
  -> Cloud Run service
    -> Compute Engine API
      -> Ephemeral VM with startup script
        -> gcloud container clusters get-credentials
        -> kubectl scale deployments/statefulsets
        -> kubectl patch cronjobs suspend=true
        -> self-delete VM
```

## Namespace Contract

Namespaces are eligible for scale-down unless they opt out:

```bash
kubectl label namespace payments-dev scale-down=false
```

The following namespaces are always protected:

- `kube-system`
- `gke-system`
- `gmp-system`
- `gmp-public`
- `config-management-system`
- `istio-system`
- `cert-manager`

## Repository Layout

```text
app/                Cloud Run service
scripts/            VM startup script
terraform/          GCP infrastructure
docs/               Operating notes
```

## Local Development

```bash
python3 -m venv .venv
. .venv/bin/activate
pip install -r app/requirements.txt
python -m pytest
```

Run the service locally:

```bash
export PROJECT_ID=my-project
export CLUSTER_NAME=dev-cluster
export CLUSTER_LOCATION=europe-west2
export WORKER_SERVICE_ACCOUNT=scalar-worker@my-project.iam.gserviceaccount.com
python app/main.py
```

## Deployment

The Terraform module in `terraform/` creates:

- Cloud Run service
- Cloud Scheduler job
- Cloud Run invoker service account
- Cloud Run runtime service account
- Worker VM service account
- IAM permissions for Compute Engine and GKE access

```bash
terraform -chdir=terraform init
terraform -chdir=terraform plan \
  -var project_id=my-project \
  -var region=europe-west2 \
  -var cluster_name=dev-cluster \
  -var cluster_location=europe-west2
```

## Required Kubernetes RBAC

The worker VM identity must be authorised in the cluster to:

- list namespaces
- list, get, patch, update Deployments
- list, get, patch, update StatefulSets
- list, get, patch, update CronJobs

For GKE clusters using Google Groups or Workload Identity based RBAC, bind the worker service account to a tightly scoped role. See [docs/rbac.yaml](docs/rbac.yaml).
