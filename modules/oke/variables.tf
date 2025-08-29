variable "compartment_ocid" { type = string }
variable "name"             { type = string }
variable "kubernetes_version" { type = string }
variable "vcn_id"           { type = string }
variable "endpoint_subnet_id" { type = string }

variable "lb_subnet_id" {
  type    = string
  default = null
}

variable "is_endpoint_public" { type = bool }

variable "nodepool_name"  { type = string }
variable "node_shape"     { type = string }
variable "node_ocpus"     { type = number }
variable "node_memory_gbs"{ type = number }
variable "node_count"     { type = number }
variable "worker_subnet_id" { type = string }
variable "ssh_public_key" { type = string }

variable "node_image_id" {
  type    = string
  default = null
}

// OKE cluster types: "BASIC_CLUSTER" or "ENHANCED_CLUSTER"
variable "cluster_type" {
  type        = string
  default     = "BASIC_CLUSTER"
  description = "OKE cluster type. BASIC_CLUSTER uses FLANNEL_OVERLAY; ENHANCED_CLUSTER uses OCI_VCN_IP_NATIVE."
}

// Optional pod networking parameters for ENHANCED clusters (OCI VCN IP Native)
variable "pod_subnet_ids" {
  type        = list(string)
  default     = null
  description = "List of subnet OCIDs to use for pod IPs (required if specifying pod_nsg_ids or max_pods_per_node)."
}

variable "pod_nsg_ids" {
  type        = list(string)
  default     = null
  description = "Optional list of NSG OCIDs to attach to pod VNIs."
}

variable "max_pods_per_node" {
  type        = number
  default     = null
  description = "Optional max pods per node for VCN IP Native."
}
