#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
: "${TF_VAR_grafana_admin_password:?export TF_VAR_grafana_admin_password (12+ characters) first}"
step "Install namespaces, cert-manager, ingress and monitoring"
terraform -chdir="$ROOT/terraform/platform" init
terraform -chdir="$ROOT/terraform/platform" apply -var "kube_context=$CTX" -auto-approve
step "Apply monitors and alert rules (their CRDs now exist)"
k apply -f "$ROOT/k8s/observability/servicemonitors.yaml" -f "$ROOT/k8s/observability/alerts.yaml"
