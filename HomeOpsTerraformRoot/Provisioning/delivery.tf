resource "kubernetes_config_map_v1" "endpoints" {
  metadata {
    name      = "provisioning-endpoints"
    namespace = kubernetes_namespace_v1.provisioning.metadata[0].name
    labels    = local.labels
  }

  data = var.endpoints
}

resource "kubernetes_secret_v1" "node" {
  for_each = var.nodes

  metadata {
    name      = "provisioning-${each.key}"
    namespace = kubernetes_namespace_v1.provisioning.metadata[0].name
    labels = merge(local.labels, {
      "homeops.ds64.pl/node" = each.key
    })
  }

  data = merge(
    {
      "certificates.json"  = jsonencode(each.value.certificates)
      "mqtt_accounts.json" = jsonencode(each.value.mqtt_accounts)
    },
    each.value.node_exporter.enabled ? {
      node_exporter_username = each.value.node_exporter.username
      node_exporter_password = each.value.node_exporter.password
    } : {}
  )

  type = "Opaque"
}
