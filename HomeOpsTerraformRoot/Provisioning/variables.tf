variable "namespace" {
  description = "Namespace used as the Terraform-to-Ansible delivery boundary for external nodes."
  type        = string
  default     = "provisioning"
}

variable "issuer_name" {
  description = "cert-manager ClusterIssuer used for external-node certificates."
  type        = string
  default     = "yig-ca-issuer"
}

variable "endpoints" {
  description = "Non-secret infrastructure endpoints delivered to Ansible through a ConfigMap."
  type        = map(string)
}

variable "nodes" {
  description = "External nodes managed by Terraform resources and Ansible."
  type = map(object({
    address = string
    mqtt_accounts = map(object({
      username = string
      password = string
    }))
    node_exporter = object({
      enabled  = bool
      port     = number
      username = string
      password = string
    })
    certificates = map(object({
      secret_name  = string
      common_name  = optional(string)
      dns_names    = optional(list(string), [])
      ip_addresses = optional(list(string), [])
      usages       = list(string)
      duration     = optional(string, "70080h")
      renew_before = optional(string, "720h")
    }))
  }))

  validation {
    condition = alltrue([
      for node in values(var.nodes) : can(cidrhost("${node.address}/32", 0))
    ])
    error_message = "Every provisioning node address must be a valid IPv4 address."
  }

  validation {
    condition = alltrue(flatten([
      for node in values(var.nodes) : [
        for certificate in values(node.certificates) : alltrue([
          for address in certificate.ip_addresses : can(cidrhost("${address}/32", 0))
        ])
      ]
    ]))
    error_message = "Every certificate ip_addresses entry must be a valid IPv4 address."
  }

  validation {
    condition = length(distinct(flatten([
      for node in values(var.nodes) : [
        for certificate in values(node.certificates) : certificate.secret_name
      ]
      ]))) == length(flatten([
      for node in values(var.nodes) : values(node.certificates)
    ]))
    error_message = "Certificate secret_name values must be globally unique in the provisioning namespace."
  }
}
