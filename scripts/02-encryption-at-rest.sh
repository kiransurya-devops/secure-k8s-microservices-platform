#!/usr/bin/env bash
# Turns on encryption of Secrets in etcd. Run before any application secret is created.
source "$(dirname "$0")/lib.sh"
node="${CLUSTER}-control-plane"
manifest=/etc/kubernetes/manifests/kube-apiserver.yaml
if docker exec "$node" grep -q encryption-provider-config "$manifest"; then
  echo "already enabled"; exit 0
fi
tmp="$(mktemp)"; trap 'rm -f "$tmp"' EXIT
cat > "$tmp" <<CFG
apiVersion: apiserver.config.k8s.io/v1
kind: EncryptionConfiguration
resources:
  - resources: ["secrets"]
    providers:
      - aescbc:
          keys:
            - name: key1
              secret: $(openssl rand -base64 32)
      - identity: {}
CFG
step "Copy the key to the control plane (it never touches the repository)"
docker cp "$tmp" "$node:/etc/kubernetes/pki/encryption-config.yaml"
docker exec "$node" chmod 600 /etc/kubernetes/pki/encryption-config.yaml
step "Restart the API server with the new flag"
docker exec "$node" sed -i '/^    - kube-apiserver$/a\    - --encryption-provider-config=/etc/kubernetes/pki/encryption-config.yaml' "$manifest"
sleep 20
until k get --raw /readyz >/dev/null 2>&1; do sleep 3; done
k -n kube-system wait --for=condition=Ready "pod/kube-apiserver-$node" --timeout=180s
echo "encryption at rest enabled"
