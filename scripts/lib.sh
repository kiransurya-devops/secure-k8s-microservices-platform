# shellcheck shell=bash disable=SC2034
# Shared settings for all scripts.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CLUSTER="${CLUSTER:-platform}"
CTX="kind-${CLUSTER}"
HOST="platform.localtest.me"
HTTPS_PORT="${HTTPS_PORT:-8443}"
SERVICES=(auth-service api-service worker-service)
IMAGE_TAG="${IMAGE_TAG:-1.0.0}"
k() { kubectl --context "$CTX" "$@"; }
step() { printf '\n=== %s ===\n' "$*"; }
