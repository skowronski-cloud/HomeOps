resource "kubernetes_manifest" "certificate" {
  for_each = local.certificates

  manifest = {
    apiVersion = "cert-manager.io/v1"
    kind       = "Certificate"
    metadata = {
      name      = each.value.secret_name
      namespace = kubernetes_namespace_v1.provisioning.metadata[0].name
      labels = merge(local.labels, {
        "homeops.ds64.pl/node"                = each.value.node_name
        "homeops.ds64.pl/certificate-purpose" = each.value.certificate_name
      })
    }
    spec = merge(
      {
        secretName  = each.value.secret_name
        duration    = each.value.duration
        renewBefore = each.value.renew_before
        usages      = each.value.usages
        privateKey = {
          algorithm      = "ECDSA"
          size           = 256
          encoding       = "PKCS8"
          rotationPolicy = "Always"
        }
        issuerRef = {
          name  = var.issuer_name
          kind  = "ClusterIssuer"
          group = "cert-manager.io"
        }
      },
      each.value.common_name != null ? { commonName = each.value.common_name } : {},
      length(each.value.dns_names) > 0 ? { dnsNames = each.value.dns_names } : {},
      length(each.value.ip_addresses) > 0 ? { ipAddresses = each.value.ip_addresses } : {}
    )
  }

  depends_on = [kubernetes_namespace_v1.provisioning]
}
