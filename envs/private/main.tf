variable "compartment_ocid" { type = string }
variable "kubernetes_version" { type = string }
variable "vcn_cidr"      { type = string }
variable "endpoint_cidr" { type = string }
variable "worker_cidr"   { type = string }
variable "bastion_cidr"  { type = string }

// Added to match public env usage in outputs and network module
variable "region" { type = string }

// Allow CIDRs for kube API (only used if endpoint is public; keep for parity)
variable "allowed_cidrs_for_kube_api" {
  type    = list(string)
  default = []
}

variable "node_shape"      { type = string }
variable "node_ocpus"      { type = number }
variable "node_memory_gbs" { type = number }
variable "node_count"      { type = number }
variable "ssh_public_key"  { type = string }

variable "bastion_shape" { type = string }
variable "bastion_image_id" { type = string }

// Optional override; otherwise module auto-selects a compatible Oracle OKE image
variable "node_image_id" {
  type    = string
  default = null
}

data "oci_identity_availability_domains" "ads" {
  compartment_id = var.compartment_ocid
}

module "network" {
  source             = "../../modules/network"
  compartment_ocid   = var.compartment_ocid
  vcn_cidr           = var.vcn_cidr
  endpoint_cidr      = var.endpoint_cidr
  endpoint_is_public = false
  worker_cidr        = var.worker_cidr
  bastion_cidr       = var.bastion_cidr
  // Pass-through for parity (has effect only if endpoint_is_public=true)
  allowed_cidrs_for_kube_api = var.allowed_cidrs_for_kube_api
}

module "bastion" {
  source               = "../../modules/bastion"
  compartment_ocid     = var.compartment_ocid
  subnet_id            = module.network.bastion_subnet_id
  availability_domain  = data.oci_identity_availability_domains.ads.availability_domains[0].name
  shape                = var.bastion_shape
  ssh_public_key       = var.ssh_public_key
  image_id             = var.bastion_image_id
  display_name         = "bastion"
}

module "oke" {
  source               = "../../modules/oke"
  compartment_ocid     = var.compartment_ocid
  name                 = "oke-private"
  kubernetes_version   = var.kubernetes_version
  vcn_id               = module.network.vcn_id
  endpoint_subnet_id   = module.network.endpoint_subnet_id
  lb_subnet_id         = null
  is_endpoint_public   = false
  cluster_type         = "BASIC_CLUSTER"

  nodepool_name        = "np-private"
  node_shape           = var.node_shape
  node_ocpus           = var.node_ocpus
  node_memory_gbs      = var.node_memory_gbs
  node_count           = var.node_count
  worker_subnet_id     = module.network.worker_subnet_id
  ssh_public_key       = var.ssh_public_key
  node_image_id        = var.node_image_id
}

output "cluster_id"        { value = module.oke.cluster_id }
output "cluster_name"      { value = module.oke.cluster_name }
output "bastion_public_ip" { value = module.bastion.bastion_public_ip }
