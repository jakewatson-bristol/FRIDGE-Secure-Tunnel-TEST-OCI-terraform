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

// Optional: Customer Managed Key for node pool PV encryption
variable "nodepool_kms_key_id" {
  type    = string
  default = null
  description = "OCID of the KMS key to encrypt node boot/data volumes. Leave null to use Oracle-managed keys."
}

// Optional: Enable in-transit encryption for PV paravirtualized attachment
variable "enable_pv_encryption_in_transit" {
  type        = bool
  default     = false
  description = "Enable in-transit encryption for the data volume's paravirtualized attachment."
}

// OKE cluster types: "BASIC_CLUSTER" or "ENHANCED_CLUSTER"
variable "cluster_type" {
  type        = string
  default     = "BASIC_CLUSTER"
  description = "OKE cluster type. BASIC_CLUSTER uses FLANNEL_OVERLAY; ENHANCED_CLUSTER uses OCI_VCN_IP_NATIVE."
}

// Optional: if you plan to remove cluster add-ons, Enhanced clusters are required by OKE.
// When non-empty, the module will automatically upgrade the cluster type to ENHANCED_CLUSTER.
variable "cluster_addons_to_remove" {
  type        = list(string)
  default     = []
  description = "List of default OKE cluster add-ons to remove post-provisioning. Non-empty list will force ENHANCED_CLUSTER."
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
