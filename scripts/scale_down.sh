#!/bin/bash
set -euo pipefail

PROJECT_ID="${project_id}"
CLUSTER_NAME="${cluster_name}"
CLUSTER_LOCATION="${cluster_location}"
NAMESPACE_SELECTOR="${namespace_selector}"
COMPUTE_ZONE="${compute_zone}"
PROTECTED_NAMESPACES="${protected_namespaces}"

log() {
  echo "[$(date --iso-8601=seconds)] $*"
}

is_protected_namespace() {
  local namespace="$1"
  for protected in $PROTECTED_NAMESPACES; do
    if [[ "$namespace" == "$protected" ]]; then
      return 0
    fi
  done
  return 1
}

cleanup() {
  local status=$?
  log "Scale-down worker finished with status ${status}; deleting VM."
  INSTANCE_NAME="$(curl -sf -H 'Metadata-Flavor: Google' http://metadata.google.internal/computeMetadata/v1/instance/name || true)"
  if [[ -n "${INSTANCE_NAME:-}" ]]; then
    gcloud compute instances delete "$INSTANCE_NAME" \
      --project "$PROJECT_ID" \
      --zone "$COMPUTE_ZONE" \
      --quiet || true
  fi
}
trap cleanup EXIT

log "Installing kubectl component if required."
if ! command -v kubectl >/dev/null 2>&1; then
  gcloud components install kubectl --quiet
fi

log "Fetching credentials for ${CLUSTER_NAME} in ${CLUSTER_LOCATION}."
gcloud container clusters get-credentials "$CLUSTER_NAME" \
  --project "$PROJECT_ID" \
  --region "$CLUSTER_LOCATION" || \
gcloud container clusters get-credentials "$CLUSTER_NAME" \
  --project "$PROJECT_ID" \
  --zone "$CLUSTER_LOCATION"

mapfile -t namespaces < <(kubectl get namespaces -l "$NAMESPACE_SELECTOR" -o jsonpath='{range .items[*]}{.metadata.name}{"\n"}{end}')

for namespace in "${namespaces[@]}"; do
  if [[ -z "$namespace" ]]; then
    continue
  fi

  if is_protected_namespace "$namespace"; then
    log "Skipping protected namespace ${namespace}."
    continue
  fi

  log "Scaling down workloads in namespace ${namespace}."
  kubectl scale deployment --all --replicas=0 --namespace "$namespace" || true
  kubectl scale statefulset --all --replicas=0 --namespace "$namespace" || true
  kubectl patch cronjob --all --namespace "$namespace" --type merge --patch '{"spec":{"suspend":true}}' || true
done

log "Scale-down complete."
