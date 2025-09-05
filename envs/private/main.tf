variable "compartment_ocid" { type = string }
variable "kubernetes_version" { type = string }
variable "vcn_cidr"      { type = string }
variable "endpoint_cidr" { type = string }
variable "worker_cidr"   { type = string }
variable "bastion_cidr"  { type = string }
variable "lb_cidr"       { type = string }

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
variable "enable_pv_encryption_in_transit" {
  type    = bool
  default = false
}
variable "nodepool_kms_key_id" {
  type    = string
  default = null
}

variable "bastion_shape" { type = string }
variable "bastion_image_id" { type = string }

// Optional override; otherwise module auto-selects a compatible Oracle OKE image
variable "node_image_id" {
  type    = string
  default = null
}
variable "cluster_addons_to_remove" {
  type    = list(string)
  default = []
}

// Optional: create IAM policy so Compute/Blockstorage can use the KMS key (if you don't manage it elsewhere)
variable "create_kms_policies" {
  type    = bool
  default = false
}

// If your KMS key is in a different compartment, set this to that compartment OCID. Defaults to this env's compartment.
variable "kms_compartment_ocid" {
  type    = string
  default = null
}

// Optional KMS policy automation

data "oci_identity_availability_domains" "ads" {
  compartment_id = var.compartment_ocid
}

locals {
  kms_compartment_id = var.kms_compartment_ocid != null ? var.kms_compartment_ocid : var.compartment_ocid
}

data "oci_identity_compartment" "kms_compartment" {
  id = local.kms_compartment_id
}

resource "oci_identity_policy" "allow_compute_blockstorage_use_keys" {
  count          = var.create_kms_policies ? 1 : 0
  compartment_id = local.kms_compartment_id
  name           = "oke-kms-use-keys-${replace(var.region, "-", "")}"
  description    = "Allow Compute/Block Volume services to use KMS keys for OKE node pool volumes"
  statements = [
    "Allow service blockstorage to use keys in compartment ${data.oci_identity_compartment.kms_compartment.name}",
    "Allow service compute to use keys in compartment ${data.oci_identity_compartment.kms_compartment.name}"
  ]
}


module "network" {
  source             = "../../modules/network"
  compartment_ocid   = var.compartment_ocid
  vcn_cidr           = var.vcn_cidr
  endpoint_cidr      = var.endpoint_cidr
  endpoint_is_public = false
  worker_cidr        = var.worker_cidr
  bastion_cidr       = var.bastion_cidr
  lb_cidr            = var.lb_cidr
  lb_is_public       = false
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
  lb_subnet_id         = module.network.lb_subnet_id
  is_endpoint_public   = false
  cluster_type         = "ENHANCED_CLUSTER"

  nodepool_name        = "np-private"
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

  // Ensure KMS policy (if enabled) is created before provisioning nodes
  // When count=0, this reference resolves to an empty list and has no effect.
  depends_on = [oci_identity_policy.allow_compute_blockstorage_use_keys]
}

resource "helm_release" "cilium" {
  name       = "cilium"
  repository = "https://helm.cilium.io/"
  chart      = "cilium"
  namespace  = "kube-system"
  version    = "1.15.0"  # Pin to a stable version; check https://helm.cilium.io/ for latest
  
  set = [{
    name  = "k8sNetworkPolicy.enabled"
    value = "true"
  },
  {
    name  = "policyEnforcementMode"
    value = "always"  # For advanced CiliumNetworkPolicies
  },
  {
    name  = "hubble.enabled"
    value = "true"
  },
  {
    name  = "hubble.ui.enabled"
    value = "true"
  }]

  depends_on = [module.oke]  # Ensure cluster is ready
}

output "cluster_id"        { value = module.oke.cluster_id }
output "cluster_name"      { value = module.oke.cluster_name }
output "bastion_public_ip" { value = module.bastion.bastion_public_ip }
output "existing_addons"   { value = module.oke.existing_addons }
