data "oci_identity_availability_domains" "ads" {
  compartment_id = var.compartment_ocid
}

data "oci_containerengine_node_pool_option" "opts" {
  // Fetch image sources valid for this cluster/region
  node_pool_option_id = oci_containerengine_cluster.cluster.id
  compartment_id      = var.compartment_ocid
}

// Discover current cluster add-ons
data "oci_containerengine_addons" "addons" {
  cluster_id = oci_containerengine_cluster.cluster.id
}

locals {
  version_full        = replace(var.kubernetes_version, "v", "")
  version_parts       = split(".", local.version_full)
  version_major_minor = length(local.version_parts) >= 2 ? "${local.version_parts[0]}.${local.version_parts[1]}" : local.version_full

  // Build a regex pattern to search for the major.minor version within the image source name
  // Escape the dot in the version (e.g., 1.30 -> 1\.30) and make a contains-style pattern
  version_mm_pattern = ".*${replace(lower(local.version_major_minor), ".", "\\.")}.*"

  // Determine architecture/GPU requirements from the shape
  is_arm_shape = length(regexall("\\.a1\\.", lower(var.node_shape))) > 0
  is_gpu_shape = length(regexall("gpu", lower(var.node_shape))) > 0

  image_sources = [for s in data.oci_containerengine_node_pool_option.opts.sources : s if s.source_type == "IMAGE"]

  // Match by version and ensure arch/GPU compatibility with the selected shape
  matched_sources = [
    for s in local.image_sources : s
    if length(regexall(local.version_mm_pattern, lower(s.source_name))) > 0
      && (local.is_arm_shape ? length(regexall("aarch64", lower(s.source_name))) > 0 : length(regexall("aarch64", lower(s.source_name))) == 0)
      && (local.is_gpu_shape ? length(regexall("gpu", lower(s.source_name))) > 0 : length(regexall("gpu", lower(s.source_name))) == 0)
  ]

  // Only use a node image that matches the requested K8s version; otherwise, omit and let OCI select a compatible default
  selected_image_id = var.node_image_id != null ? var.node_image_id : (length(local.matched_sources) > 0 ? local.matched_sources[0].image_id : null)

  // If cluster_addons_to_remove is non-empty or pod_subnet_ids is provided, force ENHANCED_CLUSTER
  effective_cluster_type = (length(var.cluster_addons_to_remove) > 0 || (var.pod_subnet_ids != null && length(var.pod_subnet_ids) > 0)) ? "ENHANCED_CLUSTER" : var.cluster_type
  is_enhanced = local.effective_cluster_type == "ENHANCED_CLUSTER"
  // If ENHANCED and caller didn't provide pod_subnet_ids, default to worker subnet
  effective_pod_subnet_ids = local.is_enhanced ? (var.pod_subnet_ids != null && length(var.pod_subnet_ids) > 0 ? var.pod_subnet_ids : [var.worker_subnet_id]) : null

  requested_addons          = toset(var.cluster_addons_to_remove)
  existing_addon_names      = toset([for a in data.oci_containerengine_addons.addons.addons : a.addon_name])
  requested_existing_addons = tolist(setintersection(local.requested_addons, local.existing_addon_names))
}

resource "oci_containerengine_cluster" "cluster" {
  compartment_id      = var.compartment_ocid
  name                = var.name
  kubernetes_version  = var.kubernetes_version
  vcn_id              = var.vcn_id
  type                = local.effective_cluster_type

  endpoint_config {
    is_public_ip_enabled = var.is_endpoint_public
    subnet_id            = var.endpoint_subnet_id
  }

  cluster_pod_network_options {
    cni_type          = "OCI_VCN_IP_NATIVE"
  }

  options {
    service_lb_subnet_ids = var.lb_subnet_id != null ? [var.lb_subnet_id] : []
  }
}

data "oci_containerengine_cluster_kube_config" "kubeconfig" {
  cluster_id = oci_containerengine_cluster.cluster.id
}

resource "oci_containerengine_node_pool" "np" {
  compartment_id     = var.compartment_ocid
  cluster_id         = oci_containerengine_cluster.cluster.id
  name               = var.nodepool_name
  kubernetes_version = var.kubernetes_version
  node_shape         = var.node_shape

  lifecycle {
    ignore_changes = [
      node_config_details[0].kms_key_id,
      node_config_details[0].is_pv_encryption_in_transit_enabled,
    ]
  }

  node_shape_config {
    ocpus         = var.node_ocpus
    memory_in_gbs = var.node_memory_gbs
  }

  node_config_details {
    size = var.node_count
    kms_key_id = var.nodepool_kms_key_id
    is_pv_encryption_in_transit_enabled = var.enable_pv_encryption_in_transit
    
    // For ENHANCED clusters, include pod network options; default pod subnet to worker subnet if not provided
    dynamic "node_pool_pod_network_option_details" {
      for_each = local.is_enhanced ? [1] : []
      content {
        cni_type          = "OCI_VCN_IP_NATIVE"
        pod_subnet_ids    = local.effective_pod_subnet_ids
        pod_nsg_ids       = var.pod_nsg_ids
        max_pods_per_node = var.max_pods_per_node
      }
    }
    placement_configs {
      availability_domain = data.oci_identity_availability_domains.ads.availability_domains[0].name
      subnet_id           = var.worker_subnet_id
    }
  }

  dynamic "node_source_details" {
    for_each = local.selected_image_id == null ? [] : [local.selected_image_id]
    content {
      source_type             = "IMAGE"
      image_id                = node_source_details.value
      boot_volume_size_in_gbs = 50
    }
  }

  ssh_public_key = var.ssh_public_key
}

// Manage cluster add-ons: for each requested addon, ensure the addon is absent by not installing it and enabling resource removal on delete
resource "oci_containerengine_addon" "removed" {
  count                            = length(var.cluster_addons_to_remove)
  addon_name                       = var.cluster_addons_to_remove[count.index]
  cluster_id                       = oci_containerengine_cluster.cluster.id
  remove_addon_resources_on_delete = true
  override_existing                = false

  lifecycle {
    prevent_destroy = false
  }
}
