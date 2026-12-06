# Reusable raw RouterOS REST access for settings absent from routeros 1.99.1.
# Defaults to the same management endpoint and credentials as routeros.hex.
provider "restapi" {
  alias = "hex"
  uri = trimsuffix(coalesce(
    var.routeros_rest.uri,
    "http://${var.ros_hex.addr}/rest"
  ), "/")
  username       = var.ros_hex.user
  password       = var.ros_hex.pass
  insecure       = var.routeros_rest.insecure
  root_ca_string = var.routeros_rest.root_ca_pem
  timeout        = var.routeros_rest.timeout
  rate_limit     = var.routeros_rest.rate_limit

  create_method        = "PUT"
  update_method        = "PATCH"
  read_method          = "GET"
  destroy_method       = "DELETE"
  id_attribute         = ".id"
  write_returns_object = true
  debug                = false

  headers = {
    Content-Type = "application/json"
    Accept       = "application/json"
  }
}

variable "routeros_rest" {
  description = "Raw hEX REST management connection; uri includes /rest. Credentials come from ros_hex."
  type = object({
    uri         = optional(string)
    insecure    = optional(bool, false)
    root_ca_pem = optional(string)
    timeout     = optional(number, 30)
    rate_limit  = optional(number, 5)
  })
  default = {}

  validation {
    condition = var.routeros_rest.uri == null ? true : can(regex(
      "^https?://[^/@?#]+/rest/?$", var.routeros_rest.uri
    ))
    error_message = "routeros_rest.uri must be an HTTP(S) URL ending in /rest, without credentials or a query string."
  }

  validation {
    condition = (
      var.routeros_rest.timeout >= 1 &&
      floor(var.routeros_rest.timeout) == var.routeros_rest.timeout &&
      var.routeros_rest.rate_limit > 0
    )
    error_message = "routeros_rest.timeout must be a positive integer and rate_limit must be positive."
  }
}

variable "routeros_logging" {
  description = "Direct hEX CEF/TLS forwarding for critical, error, warning, and info records."
  type = object({
    enabled            = optional(bool, false)
    forwarding_enabled = optional(bool, true)
  })
  default = {}
}

output "routeros_logging" {
  description = "Configured hEX logging settings and rules; live delivery must be checked in VictoriaLogs."
  value       = module.core.victoria_logs_forwarding
}
