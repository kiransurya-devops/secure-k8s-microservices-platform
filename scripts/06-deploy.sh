#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
h() { helm --kube-context "$CTX" "$@"; }
step "Network policies, RBAC, TLS and ingress"
k apply -f "$ROOT/k8s/network-policies.yaml" -f "$ROOT/k8s/rbac.yaml" -f "$ROOT/k8s/tls.yaml"
for d in postgresql rabbitmq; do
  step "Deploy $d"
  h upgrade --install "$d" "$ROOT/helm/$d" -n data --wait --timeout 8m
done
for s in "${SERVICES[@]}"; do
  step "Deploy $s"
  h dependency update "$ROOT/helm/$s" >/dev/null
  h upgrade --install "$s" "$ROOT/helm/$s" -n apps --set "image.tag=$IMAGE_TAG" --wait --timeout 5m
done
k -n apps wait --for=condition=Ready certificate/platform-tls --timeout=120s
k get pods -n apps -o wide
k get pods -n data -o wide
