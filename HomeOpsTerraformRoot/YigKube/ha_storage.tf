locals {
  ha_storage_name      = "ha-storage"
  ha_storage_namespace = "home-assistant"
  ha_storage_bucket    = "ha-storage"
  ha_storage_port      = 9000
  ha_storage_browser_assets = {
    "list.js" = {
      source = "s3-bucket-listing/list.js", content_type = "application/javascript"
    }
    "LICENSE.txt" = {
      source = "s3-bucket-listing/LICENSE.txt", content_type = "text/plain"
    }
    "archive.js" = {
      source = "ha-storage/archive.js", content_type = "application/javascript"
    }
    "archive.css" = {
      source = "ha-storage/archive.css", content_type = "text/css"
    }
    "flatpickr.min.js" = {
      source = "flatpickr/flatpickr.min.js", content_type = "application/javascript"
    }
    "flatpickr.min.css" = {
      source = "flatpickr/flatpickr.min.css", content_type = "text/css"
    }
    "LICENSE-flatpickr.md" = {
      source = "flatpickr/LICENSE.md", content_type = "text/plain"
    }
  }

  # This module owns the complete policy. Add future public views to
  # ha_storage_public_browsers; other prefixes remain private.
  ha_storage_bucket_policy = jsonencode({
    Version = "2012-10-17"
    Statement = flatten([
      for name, browser in local.ha_storage_public_browsers : [
        {
          Sid       = "${name}List"
          Effect    = "Allow"
          Principal = "*"
          Action    = "s3:ListBucket"
          Resource  = "arn:aws:s3:::${local.ha_storage_bucket}"
          Condition = {
            StringLike = { "s3:prefix" = [browser.prefix, "${browser.prefix}*"] }
          }
        },
        {
          Sid       = "${name}Download"
          Effect    = "Allow"
          Principal = "*"
          Action    = "s3:GetObject"
          Resource  = "arn:aws:s3:::${local.ha_storage_bucket}/${browser.prefix}*"
        }
      ]
    ])
  })
}

resource "random_password" "ha_storage_access_key" {
  length  = 20
  special = false
}

resource "random_password" "ha_storage_secret_key" {
  length  = 40
  special = false
}

resource "kubernetes_secret" "ha_storage_auth" {
  metadata {
    name      = "ha-storage-auth"
    namespace = local.ha_storage_namespace
  }

  data = {
    access-key = random_password.ha_storage_access_key.result
    secret-key = random_password.ha_storage_secret_key.result
  }

  type       = "Opaque"
  depends_on = [kubernetes_namespace.ns]
}

resource "kubernetes_persistent_volume_claim_v1" "ha_storage" {
  metadata {
    name      = local.ha_storage_name
    namespace = local.ha_storage_namespace
  }

  spec {
    access_modes = ["ReadWriteOnce"]
    resources {
      requests = { storage = "10G" }
    }
    # Omit storage_class_name so the cluster default is selected.
  }

  # Support default classes that wait for the first consuming pod to bind.
  wait_until_bound = false

  lifecycle {
    prevent_destroy = true
  }

  depends_on = [helm_release.longhorn, kubernetes_namespace.ns]
}

resource "helm_release" "ha_storage" {
  # https://artifacthub.io/packages/helm/quench-rustfs/rustfs
  repository = "oci://ghcr.io/quenchworks/charts"
  chart      = "rustfs"
  version    = var.ver_helm_rustfs

  name        = local.ha_storage_name
  namespace   = local.ha_storage_namespace
  description = "Shared Home Assistant S3 storage AHID=quench-rustfs/rustfs"

  values = [templatefile("${path.module}/template/ha_storage.yaml.tpl", {
    name                 = local.ha_storage_name
    auth_secret_name     = kubernetes_secret.ha_storage_auth.metadata[0].name
    existing_claim       = kubernetes_persistent_volume_claim_v1.ha_storage.metadata[0].name
    credentials_checksum = sha256(jsonencode(kubernetes_secret.ha_storage_auth.data))
  })]

  depends_on = [helm_release.longhorn]
}

resource "helm_release" "ha_storage_s3" {
  repository = "oci://ghcr.io/deliveryhero/helm-charts"
  chart      = "k8s-resources"
  version    = var.ver_helm_k8sr

  name        = "ha-storage-s3"
  namespace   = local.ha_storage_namespace
  description = "Native S3 ingress for shared Home Assistant storage"

  values = [templatefile("${path.module}/template/ha_storage_s3.yaml.tpl", {
    hostname     = "ha-storage.${var.ingress_domain}"
    service_name = local.ha_storage_name
    service_port = local.ha_storage_port
  })]

  depends_on = [helm_release.ha_storage, helm_release.traefik, kubernetes_network_policy.ha_storage_traefik]
}

# The chart already permits same-namespace clients, including HA and bootstrap.
# NetworkPolicies are additive: this also admits the existing Traefik controller.
resource "kubernetes_network_policy" "ha_storage_traefik" {
  metadata {
    name      = "ha-storage-traefik"
    namespace = local.ha_storage_namespace
  }

  spec {
    pod_selector {
      match_labels = {
        "app.kubernetes.io/name"     = "rustfs"
        "app.kubernetes.io/instance" = local.ha_storage_name
      }
    }

    ingress {
      from {
        namespace_selector {
          match_labels = { "kubernetes.io/metadata.name" = "traefik-system" }
        }
        pod_selector {
          match_labels = { "app.kubernetes.io/name" = "traefik" }
        }
      }
      ports {
        port     = "s3"
        protocol = "TCP"
      }
    }

    policy_types = ["Ingress"]
  }

  depends_on = [kubernetes_namespace.ns]
}

resource "kubernetes_config_map" "ha_storage_bootstrap" {
  metadata {
    name      = "ha-storage-bootstrap"
    namespace = local.ha_storage_namespace
  }

  data = merge({
    "bucket-policy.json" = local.ha_storage_bucket_policy
    "bootstrap.sh" = templatefile("${path.module}/template/ha_storage_bootstrap.sh.tpl", {
      bucket   = local.ha_storage_bucket
      browsers = local.ha_storage_public_browsers
      assets   = local.ha_storage_browser_assets
    })
    }, {
    for filename, asset in local.ha_storage_browser_assets : filename => file("${path.module}/files/${asset.source}")
    }, {
    for name, browser in local.ha_storage_public_browsers : "${name}-index.html" => templatefile("${path.module}/template/${try(browser.calendar, false) ? "ha_storage_calendar" : "ha_storage_browser"}.html.tpl", {
      title  = name
      prefix = browser.prefix
    })
    }, {
    for name, browser in local.ha_storage_public_browsers : "${name}-files.html" => templatefile("${path.module}/template/ha_storage_browser.html.tpl", {
      title  = name
      prefix = browser.prefix
    })
  })

  depends_on = [kubernetes_namespace.ns]
}

resource "kubernetes_job_v1" "ha_storage_bootstrap" {
  metadata {
    # A content change creates a fresh Job. Keep completed Jobs in state so
    # ordinary plans do not repeat bootstrap because of automatic TTL deletion.
    name      = "ha-storage-bootstrap-${substr(sha256(jsonencode(kubernetes_config_map.ha_storage_bootstrap.data)), 0, 12)}"
    namespace = local.ha_storage_namespace
  }

  spec {
    backoff_limit           = 3
    active_deadline_seconds = 300

    template {
      metadata {
        labels = { "app.kubernetes.io/name" = "ha-storage-bootstrap" }
      }
      spec {
        restart_policy                  = "Never"
        automount_service_account_token = false

        container {
          name    = "bootstrap"
          image   = "public.ecr.aws/aws-cli/aws-cli:${var.ver_app_aws_cli}"
          command = ["/bin/sh", "/bootstrap/bootstrap.sh"]

          env {
            name  = "S3_ENDPOINT"
            value = "http://${local.ha_storage_name}:${local.ha_storage_port}"
          }
          env {
            name  = "AWS_DEFAULT_REGION"
            value = "us-east-1"
          }
          env {
            name  = "AWS_EC2_METADATA_DISABLED"
            value = "true"
          }
          env {
            name  = "AWS_REQUEST_CHECKSUM_CALCULATION"
            value = "when_required"
          }
          dynamic "env" {
            for_each = { AWS_ACCESS_KEY_ID = "access-key", AWS_SECRET_ACCESS_KEY = "secret-key" }
            content {
              name = env.key
              value_from {
                secret_key_ref {
                  name = kubernetes_secret.ha_storage_auth.metadata[0].name
                  key  = env.value
                }
              }
            }
          }

          volume_mount {
            name       = "bootstrap"
            mount_path = "/bootstrap"
            read_only  = true
          }

          resources {
            requests = { cpu = "100m", memory = "128Mi" }
            limits   = { memory = "512Mi" }
          }
        }

        volume {
          name = "bootstrap"
          config_map {
            name = kubernetes_config_map.ha_storage_bootstrap.metadata[0].name
          }
        }
      }
    }
  }

  wait_for_completion = true
  timeouts {
    create = "6m"
    update = "6m"
  }

  lifecycle {
    replace_triggered_by = [kubernetes_secret.ha_storage_auth]
  }

  depends_on = [helm_release.ha_storage]
}
