resource "kubernetes_namespace_v1" "provisioning" {
  metadata {
    name = var.namespace
    labels = merge(local.labels, {
      "homeops.ds64.pl/purpose" = "external-node-provisioning"
    })
  }

  lifecycle {
    prevent_destroy = true
  }
}
