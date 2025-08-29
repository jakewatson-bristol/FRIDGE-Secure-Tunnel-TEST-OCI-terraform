output "kubeconfig_fetch_cmd" {
  value = "oci ce cluster create-kubeconfig --cluster-id ${module.oke.cluster_id} --file $PWD/kubeconfig --region ${var.region} --token-version 2.0.0 --kube-endpoint PUBLIC_ENDPOINT && KUBECONFIG=$PWD/kubeconfig kubectl get nodes"
}
