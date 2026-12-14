resource "helm_release" "cert_manager" {
  name       = "cert-manager"
  repository = "oci://quay.io/jetstack/charts"
  chart      = "cert-manager"
  version    = var.chart_versions.cert_manager
  namespace  = kubernetes_namespace_v1.this["cert-manager"].metadata[0].name
  values     = [file("${path.module}/values/cert-manager.yaml")]
  timeout    = 600
}

# F5 NGINX Ingress Controller. The community ingress-nginx project was retired in March 2026.
resource "helm_release" "nginx_ingress" {
  name       = "nginx-ingress"
  repository = "oci://ghcr.io/nginx/charts"
  chart      = "nginx-ingress"
  version    = var.chart_versions.nginx_ingress
  namespace  = kubernetes_namespace_v1.this["ingress"].metadata[0].name
  values     = [file("${path.module}/values/nginx-ingress.yaml")]
  skip_crds  = true # only standard Ingress resources are used
  timeout    = 600
}

resource "helm_release" "monitoring" {
  name       = "monitoring"
  repository = "oci://ghcr.io/prometheus-community/charts"
  chart      = "kube-prometheus-stack"
  version    = var.chart_versions.kube_prometheus_stack
  namespace  = kubernetes_namespace_v1.this["monitoring"].metadata[0].name
  values     = [file("${path.module}/values/monitoring.yaml")]
  timeout    = 900

  set_sensitive = [{
    name  = "grafana.adminPassword"
    value = var.grafana_admin_password
  }]
}

resource "kubernetes_config_map_v1" "dashboards" {
  metadata {
    name      = "platform-dashboards"
    namespace = kubernetes_namespace_v1.this["monitoring"].metadata[0].name
    labels    = { grafana_dashboard = "1" }
  }

  data = {
    for f in fileset("${path.module}/../../k8s/observability/dashboards", "*.json") :
    f => file("${path.module}/../../k8s/observability/dashboards/${f}")
  }
}
