terraform {
  required_version = ">= 1.6.0"
  required_providers {
    oci = {
      source  = "oracle/oci"
      version = ">= 5.0.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = ">= 2.8.0"
    }
  }
}

variable "oci_profile" {
  type    = string
  default = "DEFAULT"
}

provider "oci" {
  region              = var.region
  config_file_profile = var.oci_profile
}

provider "helm" {
  kubernetes = {
    config_raw = module.oke.kubeconfig
  }
}
