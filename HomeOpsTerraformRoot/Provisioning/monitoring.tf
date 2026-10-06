resource "kubernetes_manifest" "node_exporter_scrape" {
  for_each = local.node_exporters

  manifest = {
    apiVersion = "operator.victoriametrics.com/v1beta1"
    kind       = "VMStaticScrape"
    metadata = {
      name      = "node-exporter-${each.key}"
      namespace = kubernetes_namespace_v1.provisioning.metadata[0].name
      labels = merge(local.labels, {
        "homeops.ds64.pl/node"    = each.key
        "homeops.ds64.pl/vmagent" = "primary"
      })
    }
    spec = {
      jobName = "external-node-exporter"
      targetEndpoints = [{
        targets         = ["${each.value.address}:${each.value.node_exporter.port}"]
        path            = "/metrics"
        scheme          = "https"
        scrape_interval = "30s"
        labels = {
          node        = each.key
          role        = "hastur"
          monitor_svc = "infrastructure"
        }
        basicAuth = {
          username = {
            name = kubernetes_secret_v1.node[each.key].metadata[0].name
            key  = "node_exporter_username"
          }
          password = {
            name = kubernetes_secret_v1.node[each.key].metadata[0].name
            key  = "node_exporter_password"
          }
        }
        tlsConfig = {
          ca = {
            secret = {
              name = each.value.certificates.node_exporter.secret_name
              key  = "ca.crt"
            }
          }
        }
      }]
    }
  }

  depends_on = [
    kubernetes_manifest.certificate,
    kubernetes_secret_v1.node
  ]
}
