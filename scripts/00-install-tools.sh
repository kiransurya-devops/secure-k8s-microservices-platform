#!/usr/bin/env bash
# Installs the tools on Ubuntu (WSL2 or native). Uses Docker Engine, so no Docker Desktop licence is needed.
set -euo pipefail
KIND_VERSION=v0.33.0
KUBECTL_VERSION=v1.36.4
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT; cd "$tmp"

sudo apt-get update
sudo apt-get install -y ca-certificates curl gnupg git openssl jq lsb-release

command -v docker >/dev/null || { curl -fsSL https://get.docker.com -o get-docker.sh; sudo sh get-docker.sh; sudo usermod -aG docker "$USER"; }

curl -fsSLo kind "https://kind.sigs.k8s.io/dl/${KIND_VERSION}/kind-linux-amd64"
curl -fsSLo kind.sha "https://github.com/kubernetes-sigs/kind/releases/download/${KIND_VERSION}/kind-linux-amd64.sha256sum"
echo "$(cut -d' ' -f1 kind.sha)  kind" | sha256sum -c -
sudo install -m 0755 kind /usr/local/bin/kind

curl -fsSLo kubectl "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl"
echo "$(curl -fsSL "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl.sha256")  kubectl" | sha256sum -c -
sudo install -m 0755 kubectl /usr/local/bin/kubectl

command -v helm >/dev/null || { curl -fsSLo get-helm https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-4; bash get-helm; }

if ! command -v terraform >/dev/null; then
  curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor --yes -o /usr/share/keyrings/hashicorp.gpg
  echo "deb [signed-by=/usr/share/keyrings/hashicorp.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" |
    sudo tee /etc/apt/sources.list.d/hashicorp.list >/dev/null
  sudo apt-get update && sudo apt-get install -y terraform
fi
echo "Done. Close and reopen the terminal so the docker group applies."
