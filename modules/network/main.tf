resource "oci_core_vcn" "vcn" {
  compartment_id = var.compartment_ocid
  cidr_block     = var.vcn_cidr
  display_name   = "oke-vcn"
  dns_label      = "okevcn"
}

resource "oci_core_internet_gateway" "igw" {
  count          = var.endpoint_is_public || var.bastion_cidr != null || (var.lb_cidr != null && var.lb_is_public) ? 1 : 0
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.vcn.id
  enabled        = true
  display_name   = "igw"
}

resource "oci_core_nat_gateway" "nat" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.vcn.id
  display_name   = "nat"
}

data "oci_core_services" "svc" {
  filter {
    name   = "name"
    values = ["All .* Services In Oracle Services Network"]
    regex  = true
  }
}

resource "oci_core_service_gateway" "sgw" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.vcn.id
  display_name   = "svc-gw"
  services {
    service_id = data.oci_core_services.svc.services[0].id
  }
}

resource "oci_core_route_table" "rt_public" {
  count          = length(oci_core_internet_gateway.igw) > 0 ? 1 : 0
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.vcn.id
  display_name   = "rt-public"
  route_rules {
    network_entity_id = oci_core_internet_gateway.igw[0].id
    destination       = "0.0.0.0/0"
  }
}

resource "oci_core_route_table" "rt_private" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.vcn.id
  display_name   = "rt-private"
  route_rules {
    network_entity_id = oci_core_nat_gateway.nat.id
    destination       = "0.0.0.0/0"
  }
  route_rules {
    network_entity_id = oci_core_service_gateway.sgw.id
    destination_type  = "SERVICE_CIDR_BLOCK"
    destination       = data.oci_core_services.svc.services[0].cidr_block
  }
}

resource "oci_core_security_list" "sl_endpoint" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.vcn.id
  display_name   = "sl-endpoint"

  // Allow worker nodes (and other VCN resources) to reach the Kube API on 6443
  ingress_security_rules {
    protocol = "6"
    source   = var.vcn_cidr
    tcp_options {
      min = 6443
      max = 6443
    }
    description = "Allow Kube API from VCN"
  }

  // Allow worker nodes to reach the API health/metrics port 12250
  ingress_security_rules {
    protocol = "6"
    source   = var.vcn_cidr
    tcp_options {
      min = 12250
      max = 12250
    }
    description = "Allow API 12250 from VCN"
  }

  // Path discovery ICMP from workers
  ingress_security_rules {
    protocol = "1"
    source   = var.vcn_cidr
    icmp_options {
      type = 3
      code = 4
    }
    description = "Allow ICMP 3,4 from VCN"
  }

  // If endpoint is public, allow user-specified client CIDRs to the Kube API
  dynamic "ingress_security_rules" {
    for_each = var.endpoint_is_public ? var.allowed_cidrs_for_kube_api : []
    content {
      protocol = "6"
      source   = ingress_security_rules.value
      tcp_options {
        min = 6443
        max = 6443
      }
      description = "Allow Kube API"
    }
  }

  egress_security_rules {
    protocol    = "all"
    destination = "0.0.0.0/0"
  }
}

resource "oci_core_security_list" "sl_worker" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.vcn.id
  display_name   = "sl-worker"
  ingress_security_rules {
    protocol = "all"
    source   = var.vcn_cidr
  }
  egress_security_rules {
    protocol    = "all"
    destination = "0.0.0.0/0"
  }
}

resource "oci_core_security_list" "sl_public" {
  count          = var.lb_cidr != null || var.bastion_cidr != null ? 1 : 0
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.vcn.id
  display_name   = "sl-public"
  ingress_security_rules {
    protocol = "6"
    source   = "0.0.0.0/0"
    tcp_options {
      min = 22
      max = 22
    }
    description = "SSH"
  }
  egress_security_rules {
    protocol    = "all"
    destination = "0.0.0.0/0"
  }
}

resource "oci_core_subnet" "endpoint" {
  compartment_id    = var.compartment_ocid
  vcn_id            = oci_core_vcn.vcn.id
  cidr_block        = var.endpoint_cidr
  display_name      = "sbn-endpoint"
  prohibit_public_ip_on_vnic = !var.endpoint_is_public
  route_table_id    = var.endpoint_is_public ? oci_core_route_table.rt_public[0].id : oci_core_route_table.rt_private.id
  security_list_ids = [oci_core_security_list.sl_endpoint.id]
  dns_label         = "endpoint"
}

resource "oci_core_subnet" "worker" {
  compartment_id    = var.compartment_ocid
  vcn_id            = oci_core_vcn.vcn.id
  cidr_block        = var.worker_cidr
  display_name      = "sbn-worker"
  prohibit_public_ip_on_vnic = true
  route_table_id    = oci_core_route_table.rt_private.id
  security_list_ids = [oci_core_security_list.sl_worker.id]
  dns_label         = "worker"
}

resource "oci_core_subnet" "lb" {
  count             = var.lb_cidr != null ? 1 : 0
  compartment_id    = var.compartment_ocid
  vcn_id            = oci_core_vcn.vcn.id
  cidr_block        = var.lb_cidr
  display_name      = "sbn-lb"
  prohibit_public_ip_on_vnic = !var.lb_is_public
  route_table_id    = var.lb_is_public ? oci_core_route_table.rt_public[0].id : oci_core_route_table.rt_private.id
  security_list_ids = var.lb_is_public ? [oci_core_security_list.sl_public[0].id] : [oci_core_security_list.sl_worker.id]
  dns_label         = "lb"
}

resource "oci_core_subnet" "bastion" {
  count             = var.bastion_cidr != null ? 1 : 0
  compartment_id    = var.compartment_ocid
  vcn_id            = oci_core_vcn.vcn.id
  cidr_block        = var.bastion_cidr
  display_name      = "sbn-bastion"
  prohibit_public_ip_on_vnic = false
  route_table_id    = oci_core_route_table.rt_public[0].id
  security_list_ids = [oci_core_security_list.sl_public[0].id]
  dns_label         = "bastion"
}
