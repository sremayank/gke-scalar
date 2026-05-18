import os

import pytest

import main


def test_render_startup_script_substitutes_cluster_values(monkeypatch, tmp_path):
    script = tmp_path / "scale_down.sh"
    script.write_text(
        "cluster=$cluster_name project=$project_id location=$cluster_location selector=$namespace_selector protected=$protected_namespaces zone=$compute_zone",
        encoding="utf-8",
    )

    monkeypatch.setenv("STARTUP_SCRIPT_PATH", str(script))
    monkeypatch.setenv("PROJECT_ID", "demo-project")
    monkeypatch.setenv("CLUSTER_NAME", "dev-cluster")
    monkeypatch.setenv("CLUSTER_LOCATION", "europe-west2")
    monkeypatch.setenv("WORKER_ZONE", "europe-west2-a")
    monkeypatch.setenv("NAMESPACE_SELECTOR", "scale-down!=false")
    monkeypatch.setenv("PROTECTED_NAMESPACES", "kube-system,gke-system")

    rendered = main.render_startup_script()

    assert "cluster=dev-cluster" in rendered
    assert "project=demo-project" in rendered
    assert "location=europe-west2" in rendered
    assert "selector=scale-down!=false" in rendered
    assert "protected=kube-system gke-system" in rendered
    assert "zone=europe-west2-a" in rendered


def test_env_raises_for_missing_required_value(monkeypatch):
    monkeypatch.delenv("PROJECT_ID", raising=False)

    with pytest.raises(RuntimeError, match="PROJECT_ID"):
        main.env("PROJECT_ID")
