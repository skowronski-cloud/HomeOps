locals {
  labels = {
    "app.kubernetes.io/managed-by" = "terraform"
    "app.kubernetes.io/part-of"    = "external-node-provisioning"
  }

  certificates = merge({}, [
    for node_name, node in var.nodes : {
      for certificate_name, certificate in node.certificates :
      "${node_name}/${certificate_name}" => merge(certificate, {
        node_name        = node_name
        certificate_name = certificate_name
      })
    }
  ]...)

  node_exporters = {
    for node_name, node in var.nodes : node_name => node
    if node.node_exporter.enabled
  }
}
