locals {
  # Add future views here; all share the native ha-storage S3 endpoint.
  ha_storage_public_browsers = {
    roborock = {
      hostname = "roborock.${var.ingress_domain}"
      prefix   = "roborock/"
      calendar = true
    }
  }

  # HA's Minio action uploads snapshots as application/octet-stream. Serve
  # known raster-image extensions inline, including objects already uploaded.
  ha_storage_inline_image_types = {
    png  = { pattern = "[.]png$", content_type = "image/png" }
    jpeg = { pattern = "[.]jpe?g$", content_type = "image/jpeg" }
    gif  = { pattern = "[.]gif$", content_type = "image/gif" }
    webp = { pattern = "[.]webp$", content_type = "image/webp" }
  }
}

resource "helm_release" "ha_storage_browsers" {
  repository = "oci://ghcr.io/deliveryhero/helm-charts"
  chart      = "k8s-resources"
  version    = var.ver_helm_k8sr

  name        = "ha-storage-browsers"
  namespace   = local.ha_storage_namespace
  description = "Prefix-scoped file browsers for shared HA storage"

  values = [templatefile("${path.module}/template/ha_storage_browsers.yaml.tpl", {
    browsers     = local.ha_storage_public_browsers
    service_name = local.ha_storage_name
    service_port = local.ha_storage_port
    bucket       = local.ha_storage_bucket
    image_types  = local.ha_storage_inline_image_types
  })]

  depends_on = [
    kubernetes_job_v1.ha_storage_bootstrap,
    kubernetes_network_policy.ha_storage_traefik,
    helm_release.traefik
  ]
}
