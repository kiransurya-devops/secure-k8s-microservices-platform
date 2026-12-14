#!/usr/bin/env bash
# Evidence for the security controls. Every "should fail" line must be blocked.
source "$(dirname "$0")/lib.sh"
probe='import socket,sys
try:
    socket.create_connection((sys.argv[1], int(sys.argv[2])), timeout=3); print("CONNECTED")
except Exception as e:
    print("BLOCKED", type(e).__name__)'
reach() { k -n apps exec "deploy/$1" -- python -c "$probe" "$2" "$3"; }

step "Non-root user, no capabilities, read-only root filesystem"
for s in "${SERVICES[@]}"; do
  echo "--- $s"
  k -n apps exec "deploy/$s" -- id
  k -n apps exec "deploy/$s" -- grep -E '^(CapEff|NoNewPrivs|Seccomp):' /proc/1/status
  k -n apps exec "deploy/$s" -- sh -c 'touch /srv/x 2>&1 || true'
  k -n apps exec "deploy/$s" -- sh -c 'ls /var/run/secrets/kubernetes.io 2>&1 || true'
done

step "Network policies (allowed, then should be blocked)"
echo "api -> postgresql:    $(reach api-service postgresql.data 5432)"
echo "api -> rabbitmq:      $(reach api-service rabbitmq.data 5672)"
echo "api -> auth-service:  $(reach api-service auth-service 8080)   # should fail"
echo "auth -> postgresql:   $(reach auth-service postgresql.data 5432)   # should fail"
echo "worker -> internet:   $(reach worker-service 1.1.1.1 443)   # should fail"

step "Pod Security Standards reject a privileged pod (should fail)"
k -n apps run psa-test --image=alpine --privileged --dry-run=server 2>&1 || true

step "RBAC least privilege"
as=system:serviceaccount:apps:developer-viewer
for q in "list pods" "get secrets" "delete deployments"; do
  echo "developer-viewer can $q: $(k -n apps auth can-i $q --as=$as || true)"
done
echo "api-service can list pods: $(k -n apps auth can-i list pods --as=system:serviceaccount:apps:api-service || true)"

step "Secrets are encrypted in etcd (value must start with k8s:enc:aescbc)"
k -n kube-system exec "etcd-${CLUSTER}-control-plane" -- etcdctl \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key get /registry/secrets/apps/auth-secrets |
  head -c 160 | tr -c '[:print:]\n' '.'; echo

step "Namespace labels, quotas, policies"
k get ns --show-labels
k get networkpolicy,resourcequota -A
