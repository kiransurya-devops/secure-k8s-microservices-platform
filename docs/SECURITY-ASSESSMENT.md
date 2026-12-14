# Security assessment summary

## Scope and method
Application code, container images, Helm charts, Kubernetes manifests, Terraform and CI.
Methods: unit tests for authentication and authorisation, Bandit, pip-audit, Trivy (image, config,
secret) and in-cluster verification (`scripts/08-verify-security.sh`).

## Static and dependency scan results (14 Dec 2026)

| Check | Result |
|---|---|
| Unit tests | 14 of 14 passed |
| Ruff (including security rules) | passed |
| pip-audit, all three services | no known vulnerabilities |
| Bandit | 3 medium B104 and 1 low B105, reviewed as false positives and annotated |

B104: services listen on 0.0.0.0 because they must be reachable on the pod IP; NetworkPolicies limit who
connects. B105: the string `bearer` is a token type, not a password.

## Image and configuration scan results (Trivy 0.77.0, 14 Dec 2026, HIGH and CRITICAL)

| Target | Critical | High | Action |
|---|---|---|---|
| auth-service, api-service, worker-service | 0 | 0 | none needed |
| rabbitmq:4.3-management-alpine | 0 | 0 | none needed |
| postgres:18-alpine (official) | 1 | 25 | all in the `gosu` binary; removed in `images/postgresql` |
| platform/postgresql (hardened) | 0 | 0 | rescanned after the fix |
| IaC and manifests | 0 | 1 | false positive (KSV-0109 matched the key name `TOKEN_TTL_MINUTES`); key renamed |
| Secret scan | 0 | 1 | Kind client key in local `terraform.tfstate`; see risk 6 |

The CRITICAL was CVE-2025-68121 (Go `crypto/tls`). The official image ran `gosu` only when started as
root, which never happens here. Reports are in `docs/scan-results/`.

One documented exception is in `.trivyignore.yaml`: KSV-0109 on the rendered PostgreSQL ConfigMap matched
the word `PASSWORD` in the init script, which only references a value read from a Secret at run time.

## Controls implemented

| Area | Control | Where | Evidence |
|---|---|---|---|
| Container | Multi-stage Alpine build, no pip in runtime, UID 10001 | Dockerfiles | script 08, image scan |
| Container | Read-only root filesystem, all capabilities dropped, no privilege escalation, RuntimeDefault seccomp | `helm/common-lib`, datastore charts | script 08 |
| Supply chain | Hash-locked Python dependencies, pinned chart and scanner versions, node image by digest | requirements, Terraform, CI | repository |
| Kubernetes | Pod Security Standards: restricted (apps, data, cert-manager), baseline (ingress) | `terraform/platform/namespaces.tf` | script 08 |
| Kubernetes | ServiceAccount per workload, no API token mounted; read-only developer role without Secret access | charts, `k8s/rbac.yaml` | script 08 |
| Kubernetes | Default-deny ingress and egress, explicit allows | `k8s/network-policies.yaml` | script 08 |
| Kubernetes | Requests, limits, quotas, LimitRange | charts, Terraform | script 08 |
| Secrets | Generated at deploy time, never in Git, mounted as files, encrypted in etcd | scripts 02 and 05 | script 08 |
| Application | RS256 tokens with expiry, issuer and audience checks; roles; login throttling; input limits; parameterised SQL | `services/` | unit tests, smoke test |
| Application | API docs disabled; health and metrics not routed | `web.py`, `k8s/tls.yaml` | smoke test |
| Data | Per-service database and broker permissions | init script, RabbitMQ definitions | verified in local integration test |
| Ingress | TLS from a cert-manager CA, HTTP redirect, HSTS, request size and rate limits | `k8s/tls.yaml` | smoke test |
| CI/CD | Lint, tests, SAST, dependency audit, secret scan, IaC scan, image gate; read-only token | `.github/workflows/ci.yaml` | pipeline run |

## Risks found and remediation

| # | Finding | Severity | Status / remediation |
|---|---|---|---|
| 1 | Community ingress-nginx is retired and unpatched | High | **Fixed:** use the maintained F5 NGINX Ingress Controller |
| 2 | Trivy 0.69.4-0.69.6 and most `trivy-action` tags were compromised (CVE-2026-33634) | Critical | **Mitigated:** pinned later scanner image, no Trivy Action, scan from tar without the Docker socket. Pin by digest |
| 3 | Base and datastore images referenced by tag | Medium | Open: pin by digest and update through Renovate or Dependabot |
| 4 | Traffic inside the cluster (app to database and broker) is plaintext | Medium | Open: NetworkPolicies limit exposure; add TLS or a service mesh |
| 5 | Encryption key for etcd sits on the control plane node | Medium | Accepted locally; use a KMS provider in production |
| 6 | Terraform state holds the cluster client key and the Grafana password (found by the secret scan) | High | Mitigated: state is git-ignored and never committed. Use encrypted remote state with restricted access |
| 7 | Monitoring namespace runs at privileged level (node-exporter) | Medium | Accepted; isolate and restrict access to the namespace |
| 8 | No token revocation or key rotation | Low | 15-minute lifetime; add rotation and JWKS |
| 9 | Login throttling is per replica | Low | Use a shared store or gateway-level limits |
| 10 | Self-signed CA | Low | Local only; use ACME or corporate PKI |
| 11 | No image signing or admission verification | Medium | Open: Cosign signatures verified by an admission policy |
| 12 | `pika` BlockingConnection is deprecated | Low | Pinned below 2.0; migrate before upgrading |
| 13 | Ingress rate limit is keyed on the source address, which NodePort with `externalTrafficPolicy: Cluster` can replace with a node address, so clients may share one limit | Low | Open: preserve client IPs with a load balancer and `externalTrafficPolicy: Local` |
| 14 | Official PostgreSQL image shipped vulnerable `gosu` | Critical | **Fixed:** removed in a derived image and gated in CI |

## Protecting secrets at rest and in production
Kubernetes Secrets are only base64 encoded by default. Here the API server encrypts them in etcd with
AES-CBC, using a key generated at setup and kept out of Git. In production use a cloud KMS (envelope
encryption), keep the source of truth in a secrets manager synced by External Secrets Operator or the CSI
driver, rotate automatically, restrict `get`/`list` on Secrets through RBAC and audit access.
