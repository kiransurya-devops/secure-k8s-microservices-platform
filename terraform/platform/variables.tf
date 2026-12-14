variable "kubeconfig_path" {
  type    = string
  default = "~/.kube/config"
}

variable "kube_context" {
  type    = string
  default = "kind-platform"
}

variable "grafana_admin_password" {
  description = "Set with TF_VAR_grafana_admin_password. Never commit it."
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.grafana_admin_password) >= 12
    error_message = "Use at least 12 characters."
  }
}

variable "chart_versions" {
  description = "Pinned third-party chart versions."
  type = object({
    cert_manager          = string
    nginx_ingress         = string
    kube_prometheus_stack = string
  })
  default = {
    cert_manager          = "v1.21.3"
    nginx_ingress         = "2.8.1"
    kube_prometheus_stack = "96.2.1"
  }
}
