#!/bin/sh
# Runs once on an empty data directory. Creates one least-privilege login per service.
set -eu
API_PW="$(cat /secrets/api-password)"
WORKER_PW="$(cat /secrets/worker-password)"

psql -v ON_ERROR_STOP=1 --username "${POSTGRES_USER:-postgres}" --dbname "$POSTGRES_DB" \
     -v api_pw="$API_PW" -v worker_pw="$WORKER_PW" -v db="$POSTGRES_DB" <<'SQL'
CREATE TABLE IF NOT EXISTS tasks (
    id         uuid PRIMARY KEY,
    payload    text NOT NULL,
    owner      text NOT NULL,
    status     text NOT NULL DEFAULT 'queued',
    result     text,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE ROLE api_service    LOGIN PASSWORD :'api_pw';
CREATE ROLE worker_service LOGIN PASSWORD :'worker_pw';

REVOKE ALL ON DATABASE :"db" FROM PUBLIC;
GRANT CONNECT ON DATABASE :"db" TO api_service, worker_service;
REVOKE ALL ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO api_service, worker_service;

GRANT SELECT, INSERT ON tasks TO api_service;
GRANT UPDATE (status, updated_at) ON tasks TO api_service;
GRANT SELECT ON tasks TO worker_service;
GRANT UPDATE (status, result, updated_at) ON tasks TO worker_service;
SQL
