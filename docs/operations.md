# Operations

## Opt Out a Namespace

```bash
kubectl label namespace namespace-name scale-down=false --overwrite
```

## Opt a Namespace Back In

```bash
kubectl label namespace namespace-name scale-down-
```

## Manually Trigger Cloud Run

```bash
curl -X POST -H "Authorization: Bearer $(gcloud auth print-identity-token)" \
  https://SERVICE_URL/
```

## Verify a Run

```bash
gcloud logging read 'resource.type="cloud_run_revision" resource.labels.service_name="gke-scalar"'
gcloud compute instances list --filter='labels.app=gke-scalar'
```

## Restore Workloads

GKE Scalar only scales down workloads. To restore, apply the desired replica counts from GitOps, Terraform, Helm, or a manual command:

```bash
kubectl scale deployment --all --replicas=1 -n namespace-name
kubectl scale statefulset --all --replicas=1 -n namespace-name
kubectl patch cronjob --all -n namespace-name --type merge --patch '{"spec":{"suspend":false}}'
```
