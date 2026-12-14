variable "cluster_name" {
  description = "Name of the Kind cluster (kubectl context is kind-<name>)."
  type        = string
  default     = "platform"
}

variable "node_image" {
  description = "Node image pinned by digest for reproducible builds."
  type        = string
  default     = "kindest/node:v1.36.4@sha256:099e049362a1526b2db71494e1947aae99bd16290d7c895f2b7ea312e3cbfaed"
}

variable "worker_count" {
  description = "Number of worker nodes."
  type        = number
  default     = 2

  validation {
    condition     = var.worker_count >= 1 && var.worker_count <= 4
    error_message = "Use between 1 and 4 workers on a laptop."
  }
}

variable "http_port" {
  type    = number
  default = 8080
}

variable "https_port" {
  type    = number
  default = 8443
}
