#!/usr/bin/env bash
# Break the worker on purpose, watch the alert and metrics, then recover.
source "$(dirname "$0")/lib.sh"
source "$ROOT/.local/credentials.env"
base="https://$HOST:$HTTPS_PORT"
c() { curl -sSk --noproxy '*' --resolve "$HOST:$HTTPS_PORT:127.0.0.1" "$@"; }
trap 'k -n apps scale deploy/worker-service --replicas=1' EXIT
step "Stop the worker and send 60 tasks"
k -n apps scale deploy/worker-service --replicas=0
token="$(c -X POST "$base/auth/token" -H 'content-type: application/json' \
  -d "{\"username\":\"admin\",\"password\":\"$ADMIN_PASSWORD\"}" | jq -r .access_token)"
for i in $(seq 60); do
  c -o /dev/null -X POST "$base/api/tasks" -H "authorization: Bearer $token" \
    -H 'content-type: application/json' -d "{\"payload\":\"job-$i\"}"
  sleep 0.1
done
cat <<MSG

Now open Prometheus (see README) and take screenshots:
  * Alerts page: ServiceUnavailable fires after about 1 minute, TaskQueueBacklog after about 2.
  * Grafana "Platform - Application": queue depth rises.
Press Enter to restore the worker.
MSG
read -r
k -n apps scale deploy/worker-service --replicas=1
k -n apps rollout status deploy/worker-service
sleep 5
k -n apps logs deploy/worker-service --tail=10
