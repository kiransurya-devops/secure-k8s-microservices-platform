#!/usr/bin/env bash
source "$(dirname "$0")/lib.sh"
source "$ROOT/.local/credentials.env"
ca="$(mktemp)"; trap 'rm -f "$ca"' EXIT
k -n apps get secret platform-tls -o jsonpath='{.data.ca\.crt}' | base64 -d > "$ca"
base="https://$HOST:$HTTPS_PORT"
c() { curl -sS --noproxy '*' --cacert "$ca" --resolve "$HOST:$HTTPS_PORT:127.0.0.1" "$@"; }
code() { c -o /dev/null -w '%{http_code}' "$@"; }
login() { c -X POST "$base/auth/token" -H 'content-type: application/json' \
  -d "{\"username\":\"$1\",\"password\":\"$2\"}" | jq -r .access_token; }
fail=0
check() { if [[ "$2" == "$3" ]]; then echo "PASS  $1 ($3)"; else echo "FAIL  $1: expected $2, got $3"; fail=1; fi; }

admin="$(login admin "$ADMIN_PASSWORD")"; viewer="$(login viewer "$VIEWER_PASSWORD")"
rid="smoke-$(openssl rand -hex 6)"
id="$(c -X POST "$base/api/tasks" -H "authorization: Bearer $admin" -H "x-request-id: $rid" \
  -H 'content-type: application/json' -d '{"payload":"hello"}' | jq -r .id)"
status=""
for _ in $(seq 20); do
  status="$(c "$base/api/tasks/$id" -H "authorization: Bearer $viewer" | jq -r .status)"
  [[ "$status" == "done" ]] && break; sleep 1
done
check "task processed end to end" "done" "$status"
check "no token is rejected" 401 "$(code "$base/api/tasks/$id")"
check "viewer cannot create" 403 "$(code -X POST "$base/api/tasks" -H "authorization: Bearer $viewer" -H 'content-type: application/json' -d '{"payload":"x"}')"
check "metrics not exposed" 404 "$(code "$base/metrics")"
check "health not exposed" 404 "$(code "$base/healthz")"
check "http redirects to https" 301 "$(curl -s --noproxy '*' -o /dev/null -w '%{http_code}' -H "Host: $HOST" "http://127.0.0.1:${HTTP_PORT:-8080}/api/tasks/$id")"

step "Logs for request $rid"
k -n apps logs -l app.kubernetes.io/part-of=platform --tail=500 --prefix | grep "$rid" || true
exit $fail
