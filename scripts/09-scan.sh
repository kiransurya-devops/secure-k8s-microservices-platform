#!/usr/bin/env bash
# Vulnerability, misconfiguration and secret scans. Reports go to reports/.
source "$(dirname "$0")/lib.sh"
# Pinned on purpose: Trivy 0.69.4-0.69.6 were malicious releases (CVE-2026-33634).
TRIVY="${TRIVY_IMAGE:-aquasec/trivy:0.77.0}"
out="$ROOT/reports"; mkdir -p "$out"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
# Images are scanned from a tar file, so the scanner never gets the Docker socket.
trivy() { docker run --rm -v "$tmp:/scan:ro" -v "$ROOT:/src:ro" -v trivy-cache:/root/.cache "$TRIVY" "$@"; }
rc=0
for s in "${SERVICES[@]}" postgresql; do
  step "Image scan $s"
  docker save "platform/$s:$IMAGE_TAG" -o "$tmp/$s.tar"
  trivy image --input "/scan/$s.tar" --scanners vuln,secret --severity HIGH,CRITICAL | tee "$out/image-$s.txt"
  # Gate: fail only on findings that have a fix available.
  trivy image --input "/scan/$s.tar" --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 --quiet >/dev/null || rc=1
done
img=rabbitmq:4.3-management-alpine
step "Image scan $img (third party, report only)"
docker pull -q "$img" && docker save "$img" -o "$tmp/rabbitmq.tar"
trivy image --input /scan/rabbitmq.tar --severity HIGH,CRITICAL | tee "$out/image-rabbitmq.txt"
step "IaC and manifest misconfiguration scan"
trivy config --severity HIGH,CRITICAL /src | tee "$out/config.txt"
step "Secret scan of the repository"
trivy fs --scanners secret --skip-dirs /src/.local /src | tee "$out/secrets.txt"
exit $rc
