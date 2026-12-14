# Secure Kubernetes Microservices Platform

Three Python services, PostgreSQL and RabbitMQ on a multi-node Kubernetes cluster, provisioned with
Terraform and Helm, with TLS ingress, Prometheus/Grafana and layered security controls. Runs locally.

## Architecture

```mermaid
flowchart LR
  U[Client] -- HTTPS :8443 --> I[NGINX Ingress<br/>ns: ingress]
  subgraph apps [ns: apps - PSS restricted]
    AU[auth-service]
    API[api-service]
    W[worker-service]
  end
  subgraph data [ns: data - PSS restricted]
    PG[(PostgreSQL)]
    MQ[[RabbitMQ]]
  end
  I -- /auth/ --> AU
  I -- /api/ --> API
  API --> PG
  API --> MQ
  MQ --> W
  W --> PG
  P[Prometheus + Grafana<br/>ns: monitoring] -. scrape :9100 .-> apps
  P -. scrape :15692 .-> MQ
```

Flow: a client gets a token from `auth-service`, posts a task to `api-service`, which stores it and queues
it; `worker-service` processes it and writes the result. One `request_id` appears in the logs of both.

## Repository layout

| Path | Content |
|---|---|
| `services/` | Application code, shared package, Dockerfiles, tests |
| `images/postgresql` | Hardened PostgreSQL image (unused `gosu` removed) |
| `terraform/cluster` | Kind cluster (1 control plane, 2 workers) |
| `terraform/platform` | Namespaces, Pod Security, quotas, cert-manager, ingress, monitoring |
| `helm/` | Library chart, three service charts, PostgreSQL and RabbitMQ charts |
| `k8s/` | NetworkPolicies, RBAC, TLS/Ingress, ServiceMonitors, alerts, dashboards |
| `scripts/` | Numbered setup, test, verification and scan scripts |
| `.github/workflows/ci.yaml` | DevSecOps pipeline |
| `docs/` | [Security assessment](docs/SECURITY-ASSESSMENT.md), [troubleshooting record](docs/TROUBLESHOOTING.md), [screenshots](docs/screenshots/README.md) |

## Prerequisites

Ubuntu (native or WSL2) with Docker Engine, Kind, kubectl, Helm, Terraform (>= 1.9), openssl and jq.
`./scripts/00-install-tools.sh` installs them. 16 GB RAM is recommended; with 8 GB set
`TF_VAR_worker_count=1`.

## Deploy

```bash
export TF_VAR_grafana_admin_password='choose-a-long-password'
./scripts/01-cluster.sh              # Terraform: Kind cluster
./scripts/02-encryption-at-rest.sh   # encrypt Secrets in etcd
./scripts/03-platform.sh             # Terraform: platform components, then monitors and alerts
./scripts/04-build.sh                # build images and load them into Kind
./scripts/05-secrets.sh              # generate credentials
./scripts/06-deploy.sh               # NetworkPolicies, TLS, datastores, services
```

The order matters: encryption is enabled before any application Secret exists, and monitoring CRDs
exist before monitors and alerts are applied.

## Use

```bash
source .local/credentials.env
TOKEN=$(curl -sk https://platform.localtest.me:8443/auth/token -H 'content-type: application/json' \
  -d "{\"username\":\"admin\",\"password\":\"$ADMIN_PASSWORD\"}" | jq -r .access_token)
curl -sk https://platform.localtest.me:8443/api/tasks -H "authorization: Bearer $TOKEN" \
  -H 'content-type: application/json' -d '{"payload":"hello"}'
curl -sk https://platform.localtest.me:8443/api/tasks/<id> -H "authorization: Bearer $TOKEN"
```

| Endpoint | Method | Access |
|---|---|---|
| `/auth/token` | POST | username and password |
| `/api/tasks` | POST | role `admin` |
| `/api/tasks/{id}` | GET | role `admin` or `viewer` |

`-k` skips certificate verification for brevity; `07-smoke-test.sh` verifies against the local CA.

### Monitoring UIs

Not exposed through ingress. Use port-forwarding:

```bash
kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80                    # user: admin
kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090
kubectl -n monitoring port-forward svc/monitoring-kube-prometheus-alertmanager 9093:9093
```

Dashboards: **Platform - Application** and **Platform - Infrastructure**.

Alerts: ServiceUnavailable, DatastoreUnavailable, HighErrorRate, TaskQueueBacklog, DeadLetteredTasks,
HighMemoryUsage, HighCpuUsage, PodRestartingOften.

## Test

```bash
python3 -m venv .venv && . .venv/bin/activate
pip install --require-hashes -r services/api-service/requirements.txt
pip install -r requirements-dev.txt
pytest && ruff check .                # unit tests and lint
./scripts/07-smoke-test.sh            # end to end through ingress
./scripts/08-verify-security.sh       # evidence for security controls
./scripts/09-scan.sh                  # Trivy image, config and secret scans
```

## Troubleshooting with logs and metrics

`./scripts/10-demo-troubleshooting.sh` stops the worker and sends 60 tasks.

1. **Detect:** `ServiceUnavailable` and then `TaskQueueBacklog` fire.
2. **Scope:** the application dashboard shows queue depth rising while tasks created continue and tasks
   processed drop to zero. The API is healthy, so the fault is downstream of the queue.
3. **Inspect:** `kubectl -n apps get deploy,pods`, then `kubectl -n apps get events --sort-by=.lastTimestamp`.
4. **Trace one request:** `kubectl -n apps logs -l app.kubernetes.io/part-of=platform --prefix --tail=1000 | grep <request_id>`.
5. **Recover and confirm:** scale the worker back; queue depth returns to zero and alerts resolve.

| Symptom | Check |
|---|---|
| Kind nodes fail to start, "too many open files" | `sudo sysctl fs.inotify.max_user_watches=524288 fs.inotify.max_user_instances=512` |
| `ImagePullBackOff` on a `platform/*` image | re-run `04-build.sh` |
| Pod rejected by admission | `kubectl -n <ns> get events`; a Pod Security or quota rule was not met |
| RabbitMQ crash loop mentioning read-only file system | `helm upgrade ... --set readOnlyRootFilesystem=false`, then record the exception |
| Service never ready | `kubectl -n apps logs deploy/<name>`; check NetworkPolicies and Secrets |

Remove everything with `./scripts/99-destroy.sh`.

## Key decisions

| Decision | Reason | Trade-off |
|---|---|---|
| Kind with Terraform, split into two root modules | Providers for the platform need an existing cluster | Two applies |
| F5 NGINX Ingress Controller | Community `ingress-nginx` was retired in March 2026 and gets no security fixes | Different annotations (`nginx.org/`) |
| NodePorts mapped to localhost | No `hostPort` or `hostNetwork`, so ingress can run under Pod Security | Ports 8080/8443 |
| Own PostgreSQL and RabbitMQ charts on official images | Full control of security context; no dependency on changing third-party catalogues | No HA or operator features |
| Library chart | One definition of the security baseline for all services | One extra `helm dependency update` |
| RS256 tokens | Only `auth-service` can sign | Key rotation needs a redeploy |
| Secrets as projected files | Not visible in environment or `describe`; each pod gets only its keys | App reads files |
| Separate metrics port | `/metrics` cannot be reached through ingress | Extra NetworkPolicy |
| Database and broker user per service | A compromised service has limited reach | More secrets |
| CI runs scanners as pinned containers | Fewer third-party Actions after the 2026 Trivy compromise | Longer commands |

## Production changes

Managed Kubernetes, database and broker with HA and backups; external secrets manager with KMS envelope
encryption; images in a private registry, pinned by digest, signed and verified at admission; mTLS between
services; trusted CA certificates; central log storage; alert routing to on-call; GitOps delivery; remote,
encrypted Terraform state with locking.
