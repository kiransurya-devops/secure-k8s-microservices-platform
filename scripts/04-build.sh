#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
for s in "${SERVICES[@]}"; do
  step "Build $s"
  docker build --pull --provenance=false -f "$ROOT/services/$s/Dockerfile" -t "platform/$s:$IMAGE_TAG" "$ROOT/services"
  kind load docker-image "platform/$s:$IMAGE_TAG" --name "$CLUSTER"
done
step "Build postgresql (hardened)"
docker build --pull --provenance=false -t "platform/postgresql:$IMAGE_TAG" "$ROOT/images/postgresql"
kind load docker-image "platform/postgresql:$IMAGE_TAG" --name "$CLUSTER"
docker images 'platform/*'
