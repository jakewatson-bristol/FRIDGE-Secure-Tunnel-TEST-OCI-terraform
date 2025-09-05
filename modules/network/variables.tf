variable "compartment_ocid" { type = string }
variable "vcn_cidr" { type = string }
variable "endpoint_cidr" { type = string }

variable "endpoint_is_public" {
  type    = bool
  default = true
}

variable "worker_cidr" { type = string }

variable "lb_cidr" {
  type    = string
  default = null
}

variable "lb_is_public" {
  type    = bool
  default = true
}

variable "bastion_cidr" {
  type    = string
  default = null
}

variable "allowed_cidrs_for_kube_api" {
  type    = list(string)
  default = []
}
