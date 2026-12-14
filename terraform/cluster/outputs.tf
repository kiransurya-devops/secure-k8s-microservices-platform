output "kube_context" {
  value = "kind-${kind_cluster.this.name}"
}
