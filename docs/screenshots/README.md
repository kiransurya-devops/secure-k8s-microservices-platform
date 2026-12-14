# Screenshots

## Cluster and deployment

**Three-node Kind cluster, all Ready**

![Three-node Kind cluster, all Ready](01-cluster.png)

**All pods Running**

![All pods Running](02-workloads.png)

**Helm releases deployed**

![Helm releases deployed](03-helm.png)

## Service health and TLS

**Smoke test and one request traced across services**

![Smoke test and one request traced across services](04-health.png)

**Certificate Ready and ingress**

![Certificate Ready and ingress](05-tls.png)

## Monitoring and troubleshooting

**Application dashboard: queue backlog and recovery**

![Application dashboard: queue backlog and recovery](06-grafana-app.png)

**Infrastructure dashboard**

![Infrastructure dashboard](07-grafana-infra.png)

**Prometheus targets UP**

![Prometheus targets UP](08-targets.png)

**Alerts firing during the worker outage**

![Alerts firing during the worker outage](09-alerts.png)

**Investigation of a false positive**

![Investigation of a false positive](09b-alert-false-positive.png)

## Vulnerability scans

**All five images: no HIGH or CRITICAL findings**

![All five images: no HIGH or CRITICAL findings](10-trivy.png)

**api-service detail**

![api-service detail](10a-trivy-api.png)

**worker-service detail**

![worker-service detail](10b-trivy-worker.png)

## Security controls

**Non-root, capabilities, network policies, Pod Security Standards**

![Non-root, capabilities, network policies, Pod Security Standards](11a-security.png)

**RBAC, encryption at rest, namespaces and quotas**

![RBAC, encryption at rest, namespaces and quotas](11b-security.png)

## CI pipeline

**GitHub Actions run**

![GitHub Actions run](12-ci.png)
