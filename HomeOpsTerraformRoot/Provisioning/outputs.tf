output "namespace" {
  value = kubernetes_namespace_v1.provisioning.metadata[0].name
}

output "certificate_secrets" {
  value = {
    for key, certificate in local.certificates : key => certificate.secret_name
  }
}
