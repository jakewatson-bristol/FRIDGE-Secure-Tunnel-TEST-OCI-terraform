variable "compartment_ocid" { type = string }
variable "kubernetes_version" { type = string }
variable "vcn_cidr"      { type = string }
variable "endpoint_cidr" { type = string }
variable "worker_cidr"   { type = string }
variable "lb_cidr"       { type = string }

variable "allowed_cidrs_for_kube_api" {
  type    = list(string)
  default = []
}

variable "node_shape"      { type = string }
variable "node_ocpus"      { type = number }
variable "node_memory_gbs" { type = number }
variable "node_count"      { type = number }
variable "ssh_public_key"  { type = string }
variable "enable_pv_encryption_in_transit" {
  type    = bool
  default = false
}
variable "nodepool_kms_key_id" {
  type    = string
  default = null
}

variable "node_image_id" {
  type    = string
  default = null
}
variable "cluster_addons_to_remove" {
  type    = list(string)
  default = []
}

module "network" {
  source                     = "../../modules/network"
  compartment_ocid           = var.compartment_ocid
  vcn_cidr                   = var.vcn_cidr
  endpoint_cidr              = var.endpoint_cidr
  endpoint_is_public         = true
  worker_cidr                = var.worker_cidr
  lb_cidr                    = var.lb_cidr
  allowed_cidrs_for_kube_api = var.allowed_cidrs_for_kube_api
}

module "oke" {
  source               = "../../modules/oke"
  compartment_ocid     = var.compartment_ocid
  name                 = "oke-public"
  kubernetes_version   = var.kubernetes_version
  vcn_id               = module.network.vcn_id
  endpoint_subnet_id   = module.network.endpoint_subnet_id
  lb_subnet_id         = module.network.lb_subnet_id
  is_endpoint_public   = true
  cluster_type         = "BASIC_CLUSTER"

  nodepool_name        = "np-public"
  node_shape           = var.node_shape
  node_ocpus           = var.node_ocpus
  node_memory_gbs      = var.node_memory_gbs
  node_count           = var.node_count
  worker_subnet_id     = module.network.worker_subnet_id
  ssh_public_key       = var.ssh_public_key
  node_image_id        = var.node_image_id
  nodepool_kms_key_id  = var.nodepool_kms_key_id
  enable_pv_encryption_in_transit = var.enable_pv_encryption_in_transit
  cluster_addons_to_remove = var.cluster_addons_to_remove
}

output "cluster_id"   { value = module.oke.cluster_id }
output "cluster_name" { value = module.oke.cluster_name }
