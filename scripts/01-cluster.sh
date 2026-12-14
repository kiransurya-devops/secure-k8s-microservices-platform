#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
step "Create the Kind cluster with Terraform"
terraform -chdir="$ROOT/terraform/cluster" init
terraform -chdir="$ROOT/terraform/cluster" apply -var "cluster_name=$CLUSTER" -auto-approve
k get nodes -o wide
