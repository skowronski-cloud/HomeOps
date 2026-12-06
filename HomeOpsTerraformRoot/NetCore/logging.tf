variable "victoria_logs_forwarding" {
  description = "Direct RouterOS 7.23+ CEF/TLS forwarding, using the public VictoriaLogs CA only."
  type = object({
    enabled            = optional(bool, false)
    forwarding_enabled = optional(bool, true)
    host               = optional(string, "")
    port               = optional(number, 6514)
    ca_certificate_pem = optional(string, "")
  })
  default = {}

  validation {
    condition = !var.victoria_logs_forwarding.enabled || (
      can(cidrhost("${var.victoria_logs_forwarding.host}/32", 0)) &&
      can(regex("-----BEGIN CERTIFICATE-----", var.victoria_logs_forwarding.ca_certificate_pem)) &&
      !strcontains(var.victoria_logs_forwarding.ca_certificate_pem, "PRIVATE KEY")
    )
    error_message = "Enabled forwarding requires a VictoriaLogs IPv4 address and a public PEM certificate, without a private key."
  }

  validation {
    condition = (
      var.victoria_logs_forwarding.port >= 1 &&
      var.victoria_logs_forwarding.port <= 65535 &&
      floor(var.victoria_logs_forwarding.port) == var.victoria_logs_forwarding.port
    )
    error_message = "The VictoriaLogs TLS syslog port must be an integer between 1 and 65535."
  }
}

locals {
  victoria_logs_action_name = "VictoriaLogs"
  # RouterOS REST reads numbers and booleans as strings. Match that representation.
  victoria_logs_action_data = {
    name                  = local.victoria_logs_action_name
    target                = "remote"
    remote                = var.victoria_logs_forwarding.host
    "remote-port"         = tostring(var.victoria_logs_forwarding.port)
    "remote-protocol"     = "tls"
    "remote-log-format"   = "cef"
    "check-certificate"   = "true"
    "cef-event-delimiter" = "\n"
    "syslog-time-format"  = "bsd-syslog"
    "src-address"         = var.lan_addr
  }
  # Severity topics can overlap, for example system,error,critical. Select once.
  victoria_logs_rules = {
    critical = ["critical", "!debug", "!packet", "!raw"]
    error    = ["error", "!critical", "!debug", "!packet", "!raw"]
    warning  = ["warning", "!critical", "!error", "!debug", "!packet", "!raw"]
    info     = ["info", "!critical", "!error", "!warning", "!debug", "!packet", "!raw"]
  }
}

data "routeros_x509" "victoria_logs_ca" {
  count = var.victoria_logs_forwarding.enabled ? 1 : 0
  data  = var.victoria_logs_forwarding.ca_certificate_pem
}

resource "routeros_system_certificate" "victoria_logs_ca" {
  count       = var.victoria_logs_forwarding.enabled ? 1 : 0
  name        = "HomeOpsYigCA"
  common_name = data.routeros_x509.victoria_logs_ca[0].common_name

  import {
    cert_file_content = var.victoria_logs_forwarding.ca_certificate_pem
  }
  # The native provider's import path does not apply the trusted attribute.
  # Leave it unmanaged here; the REST object below owns only that property.
}

resource "restapi_object" "victoria_logs_ca_trust" {
  count = var.victoria_logs_forwarding.enabled ? 1 : 0
  path  = "/certificate"

  object_id      = routeros_system_certificate.victoria_logs_ca[0].id
  create_path    = "/certificate/${routeros_system_certificate.victoria_logs_ca[0].id}"
  create_method  = "PATCH"
  destroy_method = "PATCH"
  data           = jsonencode({ trusted = "true" })
  destroy_data   = jsonencode({ trusted = "false" })

  # Project reads onto the property this resource owns. In restapi 3.0.0,
  # ignore_server_additions also hides changes to explicitly managed properties.
  read_path = "/certificate/{id}?.proplist=trusted"

  lifecycle {
    replace_triggered_by = [routeros_system_certificate.victoria_logs_ca[0].id]
  }
}

resource "restapi_object" "victoria_logs_action" {
  count = var.victoria_logs_forwarding.enabled ? 1 : 0
  path  = "/system/logging/action"

  data      = jsonencode(local.victoria_logs_action_data)
  read_path = "/system/logging/action/{id}?.proplist=${join(",", keys(local.victoria_logs_action_data))}"

  depends_on = [restapi_object.victoria_logs_ca_trust]
}

resource "routeros_system_logging" "victoria_logs" {
  for_each = var.victoria_logs_forwarding.enabled ? local.victoria_logs_rules : {}
  action   = local.victoria_logs_action_name
  topics   = each.value
  regex    = ""
  disabled = !var.victoria_logs_forwarding.forwarding_enabled

  depends_on = [restapi_object.victoria_logs_action]
}

output "victoria_logs_forwarding" {
  description = "Non-secret forwarding configuration and managed rules."
  value = {
    enabled            = var.victoria_logs_forwarding.enabled
    action_name        = local.victoria_logs_action_name
    forwarding_enabled = var.victoria_logs_forwarding.forwarding_enabled
    rules = {
      for name, rule in routeros_system_logging.victoria_logs : name => {
        topics   = rule.topics
        regex    = rule.regex
        disabled = rule.disabled
      }
    }
  }
}
