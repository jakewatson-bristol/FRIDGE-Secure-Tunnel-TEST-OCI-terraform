output "cluster_id" { value = oci_containerengine_cluster.cluster.id }
output "cluster_name" { value = oci_containerengine_cluster.cluster.name }

# Helpful: expose current cluster add-on names so callers can choose which to remove
output "existing_addons" {
	description = "Set of existing add-on names discovered on the cluster. Use values from this list in cluster_addons_to_remove."
	value       = local.existing_addon_names
}

# Kubeconfig for connecting to the cluster
output "kubeconfig" {
  description = "Kubeconfig content for the cluster."
  value       = data.oci_containerengine_cluster_kube_config.kubeconfig.content
  sensitive   = true
}
