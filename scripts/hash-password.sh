#!/usr/bin/env bash
# Prints iterations$salt$hash (PBKDF2-SHA256). Reads the password from $PW.
set -euo pipefail
salt="$(openssl rand -hex 16)"
hash="$(openssl kdf -keylen 32 -kdfopt digest:SHA256 -kdfopt "pass:${PW}" \
        -kdfopt "hexsalt:${salt}" -kdfopt iter:600000 PBKDF2 | tr -d ':\n' | tr 'A-F' 'a-f')"
printf '600000$%s$%s' "$salt" "$hash"
