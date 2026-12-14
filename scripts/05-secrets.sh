#!/usr/bin/env bash
# Generates every credential at deploy time. Nothing secret is stored in Git.
source "$(dirname "$0")/lib.sh"
if k -n apps get secret auth-secrets >/dev/null 2>&1; then
  echo "secrets already exist; delete the cluster to regenerate"; exit 0
fi
umask 077
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
rand() { openssl rand -hex 24; }
put() { printf '%s' "$2" > "$tmp/$1"; }

put superuser-password "$(rand)"; put api-db "$(rand)"; put worker-db "$(rand)"
put api-mq "$(rand)"; put worker-mq "$(rand)"
openssl genrsa -out "$tmp/jwt.key" 2048 2>/dev/null
openssl rsa -in "$tmp/jwt.key" -pubout -out "$tmp/jwt.pub" 2>/dev/null

admin_pw="$(rand)"; viewer_pw="$(rand)"
printf '{"admin":{"hash":"%s","role":"admin"},"viewer":{"hash":"%s","role":"viewer"}}' \
  "$(PW="$admin_pw" "$ROOT/scripts/hash-password.sh")" \
  "$(PW="$viewer_pw" "$ROOT/scripts/hash-password.sh")" > "$tmp/users.json"
API_PW="$(cat "$tmp/api-mq")" WORKER_PW="$(cat "$tmp/worker-mq")" \
  "$ROOT/scripts/rabbitmq-definitions.sh" > "$tmp/definitions.json"

secret() { k -n "$1" create secret generic "$2" "${@:3}"; }
secret data postgresql-secrets --from-file=superuser-password="$tmp/superuser-password" \
  --from-file=api-password="$tmp/api-db" --from-file=worker-password="$tmp/worker-db"
secret data rabbitmq-secrets --from-file=definitions.json="$tmp/definitions.json"
secret apps auth-secrets --from-file=users.json="$tmp/users.json" --from-file=jwt.key="$tmp/jwt.key"
secret apps api-secrets --from-file=db-password="$tmp/api-db" --from-file=mq-password="$tmp/api-mq" \
  --from-file=jwt.pub="$tmp/jwt.pub"
secret apps worker-secrets --from-file=db-password="$tmp/worker-db" --from-file=mq-password="$tmp/worker-mq"

mkdir -p "$ROOT/.local"
printf 'ADMIN_PASSWORD=%s\nVIEWER_PASSWORD=%s\n' "$admin_pw" "$viewer_pw" > "$ROOT/.local/credentials.env"
echo "secrets created; demo logins saved in .local/credentials.env (git-ignored)"
