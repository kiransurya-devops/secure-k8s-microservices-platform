#!/usr/bin/env bash
# Prints RabbitMQ definitions: users, permissions and queues. Stored in a Kubernetes Secret.
# Usage: API_PW=... WORKER_PW=... rabbitmq-definitions.sh
set -euo pipefail

# RabbitMQ password hash: base64(salt + sha256(salt + password)) with a 4-byte salt.
hash_password() {
  local salt_hex esc
  salt_hex="$(openssl rand -hex 4)"
  esc="$(printf '%s' "$salt_hex" | sed 's/../\\x&/g')"
  { printf '%b' "$esc"; { printf '%b' "$esc"; printf '%s' "$1"; } | openssl dgst -sha256 -binary; } | base64 | tr -d '\n'
}

cat <<JSON
{
  "vhosts": [{"name": "/"}],
  "users": [
    {"name": "api", "password_hash": "$(hash_password "$API_PW")", "hashing_algorithm": "rabbit_password_hashing_sha256", "tags": []},
    {"name": "worker", "password_hash": "$(hash_password "$WORKER_PW")", "hashing_algorithm": "rabbit_password_hashing_sha256", "tags": []}
  ],
  "permissions": [
    {"user": "api", "vhost": "/", "configure": "^\$", "write": "^amq\\\\.default\$", "read": "^\$"},
    {"user": "worker", "vhost": "/", "configure": "^\$", "write": "^\$", "read": "^tasks\$"}
  ],
  "queues": [
    {"name": "tasks", "vhost": "/", "durable": true, "auto_delete": false,
     "arguments": {"x-dead-letter-exchange": "", "x-dead-letter-routing-key": "tasks.dead"}},
    {"name": "tasks.dead", "vhost": "/", "durable": true, "auto_delete": false, "arguments": {}}
  ]
}
JSON
