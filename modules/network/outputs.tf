output "vcn_id" { value = oci_core_vcn.vcn.id }
output "endpoint_subnet_id" { value = oci_core_subnet.endpoint.id }
output "worker_subnet_id" { value = oci_core_subnet.worker.id }
output "lb_subnet_id" { value = length(oci_core_subnet.lb) > 0 ? oci_core_subnet.lb[0].id : null }
output "bastion_subnet_id" { value = length(oci_core_subnet.bastion) > 0 ? oci_core_subnet.bastion[0].id : null }
output "vcn_cidr" { value = var.vcn_cidr }
output "worker_cidr" { value = var.worker_cidr }
output "endpoint_cidr" { value = var.endpoint_cidr }
