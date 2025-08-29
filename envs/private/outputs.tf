output "kubeconfig_on_bastion_cmd" {
  value = "ssh opc@${module.bastion.bastion_public_ip} 'oci ce cluster create-kubeconfig --cluster-id ${module.oke.cluster_id} --file ~/kubeconfig --region ${var.region} --token-version 2.0.0 --kube-endpoint PRIVATE_ENDPOINT && KUBECONFIG=~/kubeconfig kubectl get nodes'"
}

output "optional_local_tunnel_hint" {
  value = "After creating kubeconfig on the bastion, discover the private API host from the kubeconfig and then: ssh -N -L 6443:<PRIVATE_API_HOST>:6443 opc@${module.bastion.bastion_public_ip}; update kubeconfig server to https://127.0.0.1:6443"
}