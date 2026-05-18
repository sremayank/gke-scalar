import base64
import json
import logging
import os
import time
from string import Template
from typing import Any

from flask import Flask, jsonify, request
from google.api_core.exceptions import GoogleAPIError
from google.cloud import compute_v1


app = Flask(__name__)
logging.basicConfig(level=os.getenv("LOG_LEVEL", "INFO"))


def env(name: str, default: str | None = None) -> str:
    value = os.getenv(name, default)
    if value is None or value == "":
        raise RuntimeError(f"Missing required environment variable: {name}")
    return value


def load_startup_script() -> str:
    script_path = os.getenv("STARTUP_SCRIPT_PATH", "/app/scripts/scale_down.sh")
    with open(script_path, "r", encoding="utf-8") as script_file:
        return script_file.read()


def render_startup_script() -> str:
    protected_namespaces = [
        namespace.strip()
        for namespace in env(
            "PROTECTED_NAMESPACES",
            "kube-system,gke-system,gmp-system,gmp-public,config-management-system,istio-system,cert-manager",
        ).split(",")
        if namespace.strip()
    ]

    template = Template(load_startup_script())
    return template.safe_substitute(
        project_id=env("PROJECT_ID"),
        cluster_name=env("CLUSTER_NAME"),
        cluster_location=env("CLUSTER_LOCATION"),
        protected_namespaces=" ".join(protected_namespaces),
        namespace_selector=env("NAMESPACE_SELECTOR", "scale-down!=false"),
        compute_zone=env("WORKER_ZONE"),
    )


def build_instance(name: str) -> compute_v1.Instance:
    project_id = env("PROJECT_ID")
    zone = env("WORKER_ZONE")
    machine_type = env("WORKER_MACHINE_TYPE", "e2-small")
    network = env("WORKER_NETWORK", "default")
    subnetwork = os.getenv("WORKER_SUBNETWORK")
    service_account = env("WORKER_SERVICE_ACCOUNT")
    startup_script = render_startup_script()

    network_interface = compute_v1.NetworkInterface()
    if subnetwork:
        network_interface.subnetwork = f"projects/{project_id}/regions/{zone.rsplit('-', 1)[0]}/subnetworks/{subnetwork}"
    else:
        network_interface.network = f"projects/{project_id}/global/networks/{network}"

    if os.getenv("WORKER_EXTERNAL_IP", "false").lower() == "true":
        network_interface.access_configs = [compute_v1.AccessConfig(name="External NAT", type_="ONE_TO_ONE_NAT")]

    instance = compute_v1.Instance(
        name=name,
        machine_type=f"zones/{zone}/machineTypes/{machine_type}",
        disks=[
            compute_v1.AttachedDisk(
                boot=True,
                auto_delete=True,
                initialize_params=compute_v1.AttachedDiskInitializeParams(
                    source_image=env(
                        "WORKER_IMAGE",
                        "projects/cos-cloud/global/images/family/cos-stable",
                    ),
                    disk_size_gb=int(env("WORKER_DISK_SIZE_GB", "20")),
                ),
            )
        ],
        network_interfaces=[network_interface],
        service_accounts=[
            compute_v1.ServiceAccount(
                email=service_account,
                scopes=["https://www.googleapis.com/auth/cloud-platform"],
            )
        ],
        metadata=compute_v1.Metadata(
            items=[
                compute_v1.Items(key="startup-script", value=startup_script),
                compute_v1.Items(key="enable-oslogin", value="TRUE"),
            ]
        ),
        labels={
            "app": "gke-scalar",
            "cluster": env("CLUSTER_NAME").lower().replace("_", "-")[:63],
        },
    )
    return instance


def create_worker() -> dict[str, Any]:
    project_id = env("PROJECT_ID")
    zone = env("WORKER_ZONE")
    name = f"gke-scalar-{int(time.time())}"
    client = compute_v1.InstancesClient()
    operation = client.insert(project=project_id, zone=zone, instance_resource=build_instance(name))
    return {
        "instance": name,
        "zone": zone,
        "operation": operation.name,
    }


def decode_scheduler_payload() -> dict[str, Any]:
    if not request.data:
        return {}
    try:
        payload = request.get_json(silent=True)
        if isinstance(payload, dict):
            return payload
    except Exception:
        pass

    envelope = request.get_json(silent=True) or {}
    message = envelope.get("message", {})
    data = message.get("data")
    if not data:
        return {}
    return json.loads(base64.b64decode(data).decode("utf-8"))


@app.get("/healthz")
def healthz():
    return jsonify({"status": "ok"})


@app.post("/")
def trigger_scale_down():
    payload = decode_scheduler_payload()
    logging.info("Starting GKE Scalar worker with payload: %s", payload)
    try:
        worker = create_worker()
    except GoogleAPIError as exc:
        logging.exception("Failed to create worker VM")
        return jsonify({"status": "error", "message": str(exc)}), 500
    return jsonify({"status": "accepted", "worker": worker}), 202


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "8080")))
