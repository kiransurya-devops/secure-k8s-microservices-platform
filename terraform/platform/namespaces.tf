locals {
  # Pod Security Standards level enforced per namespace.
  namespaces = {
    apps         = "restricted"
    data         = "restricted"
    cert-manager = "restricted"
    ingress      = "baseline"   # controller needs NET_BIND_SERVICE; still warns on "restricted"
    monitoring   = "privileged" # node-exporter needs host namespaces to read node metrics
  }

  quotas = {
    apps = { "requests.cpu" = "1", "requests.memory" = "1Gi", "limits.cpu" = "4", "limits.memory" = "2Gi", pods = "15" }
    data = { "requests.cpu" = "1", "requests.memory" = "1Gi", "limits.cpu" = "3", "limits.memory" = "2Gi", pods = "5" }
  }
}

resource "kubernetes_namespace_v1" "this" {
  for_each = local.namespaces

  metadata {
    name = each.key
    labels = {
      "pod-security.kubernetes.io/enforce" = each.value
      "pod-security.kubernetes.io/warn"    = each.value == "privileged" ? "privileged" : "restricted"
      "pod-security.kubernetes.io/audit"   = each.value == "privileged" ? "privileged" : "restricted"
    }
  }
}

resource "kubernetes_resource_quota_v1" "this" {
  for_each = local.quotas

  metadata {
    name      = "quota"
    namespace = kubernetes_namespace_v1.this[each.key].metadata[0].name
  }
  spec {
    hard = each.value
  }
}

resource "kubernetes_limit_range_v1" "this" {
  for_each = local.quotas

  metadata {
    name      = "defaults"
    namespace = kubernetes_namespace_v1.this[each.key].metadata[0].name
  }
  spec {
    limit {
      type            = "Container"
      default         = { cpu = "500m", memory = "256Mi" }
      default_request = { cpu = "50m", memory = "96Mi" }
    }
  }
}
