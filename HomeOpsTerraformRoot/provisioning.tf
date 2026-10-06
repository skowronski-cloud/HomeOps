locals {
  provisioning_config          = yamldecode(file("${var.repo_root}/../HomeOpsData/provisioning.yaml"))
  provisioning_inventory       = yamldecode(file("${var.repo_root}/../HomeOpsData/provisioning_inventory.yaml"))
  provisioning_inventory_nodes = try(local.provisioning_inventory.hastur.hosts, {})

  provisioning_mqtt_account_entries = flatten([
    for node_name, node in local.provisioning_config.nodes : [
      for account_name, account in try(node.mqtt_accounts, {}) : {
        account_id   = account.account_id
        account_name = account_name
        node_name    = node_name
        role         = account.role
        value = {
          user     = account.username
          pass     = account.password
          emqx_acl = try(local.provisioning_config.mqtt_roles[account.role].emqx_acl, [])
        }
      }
    ]
  ])

  provisioning_mqtt_account_groups = {
    for account in local.provisioning_mqtt_account_entries :
    account.account_id => account...
  }

  provisioning_mqtt_accounts = {
    for account_id, accounts in local.provisioning_mqtt_account_groups :
    account_id => accounts[0].value
  }

  provisioning_certificate_requests = {
    for node_name, node in local.provisioning_config.nodes : node_name => concat(
      local.provisioning_config.pki.common_requests,
      try(node.certificate_requests, [])
    )
  }

  provisioning_certificate_contexts = {
    for node_name, node in local.provisioning_config.nodes : node_name => {
      inventory_hostname = node_name
      inventory_fqdn     = "${node_name}.${local.provisioning_config.pki.node_domain}"
      ansible_host       = try(local.provisioning_inventory_nodes[node_name].ansible_host, "")
      service_hostname   = try(node.services.adsb.hostname, "")
    }
  }

  provisioning_certificate_entries = flatten([
    for node_name, requests in local.provisioning_certificate_requests : [
      for certificate_name in toset(requests) : {
        node_name        = node_name
        certificate_name = certificate_name
        template         = try(local.provisioning_config.pki.templates[certificate_name], {})
        context          = local.provisioning_certificate_contexts[node_name]
      }
    ]
  ])

  provisioning_rendered_certificate_entries = [
    for certificate in local.provisioning_certificate_entries : {
      node_name        = certificate.node_name
      certificate_name = certificate.certificate_name
      value = {
        secret_name = replace(replace(replace(replace(
          try(certificate.template.secret_name, ""),
          "{inventory_hostname}", certificate.context.inventory_hostname
          ), "{inventory_fqdn}", certificate.context.inventory_fqdn
          ), "{ansible_host}", certificate.context.ansible_host
        ), "{service_hostname}", certificate.context.service_hostname)
        common_name = try(certificate.template.common_name, null) == null ? null : replace(replace(replace(replace(
          certificate.template.common_name,
          "{inventory_hostname}", certificate.context.inventory_hostname
          ), "{inventory_fqdn}", certificate.context.inventory_fqdn
          ), "{ansible_host}", certificate.context.ansible_host
        ), "{service_hostname}", certificate.context.service_hostname)
        dns_names = [
          for value in try(certificate.template.dns_names, []) : replace(replace(replace(replace(
            value,
            "{inventory_hostname}", certificate.context.inventory_hostname
            ), "{inventory_fqdn}", certificate.context.inventory_fqdn
            ), "{ansible_host}", certificate.context.ansible_host
          ), "{service_hostname}", certificate.context.service_hostname)
        ]
        ip_addresses = [
          for value in try(certificate.template.ip_addresses, []) : replace(replace(replace(replace(
            value,
            "{inventory_hostname}", certificate.context.inventory_hostname
            ), "{inventory_fqdn}", certificate.context.inventory_fqdn
            ), "{ansible_host}", certificate.context.ansible_host
          ), "{service_hostname}", certificate.context.service_hostname)
        ]
        usages       = try(certificate.template.usages, [])
        duration     = try(certificate.template.duration, "70080h")
        renew_before = try(certificate.template.renew_before, "720h")
      }
    }
  ]

  provisioning_node_certificates = {
    for node_name in keys(local.provisioning_config.nodes) : node_name => {
      for certificate in local.provisioning_rendered_certificate_entries :
      certificate.certificate_name => certificate.value
      if certificate.node_name == node_name
    }
  }

  provisioning_nodes = {
    for node_name, node in local.provisioning_config.nodes : node_name => {
      address = local.provisioning_certificate_contexts[node_name].ansible_host
      mqtt_accounts = {
        for account_name, account in try(node.mqtt_accounts, {}) : account_name => {
          username = account.username
          password = account.password
        }
      }
      node_exporter = {
        enabled  = node.node_exporter.enabled
        port     = node.node_exporter.port
        username = node.node_exporter.username
        password = node.node_exporter.password
      }
      certificates = local.provisioning_node_certificates[node_name]
    }
  }
}

check "provisioning_nodes_exist_in_inventory" {
  assert {
    condition = length(setsubtract(
      toset(keys(local.provisioning_config.nodes)),
      toset(keys(local.provisioning_inventory_nodes))
    )) == 0
    error_message = "Every provisioning node must exist in the Hastur Ansible inventory."
  }
}

check "provisioning_mqtt_roles_exist" {
  assert {
    condition = alltrue([
      for account in local.provisioning_mqtt_account_entries :
      contains(keys(local.provisioning_config.mqtt_roles), account.role)
    ])
    error_message = "Every provisioning MQTT account must reference a role declared in mqtt_roles."
  }
}

check "provisioning_mqtt_account_ids_unique" {
  assert {
    condition = alltrue([
      for accounts in values(local.provisioning_mqtt_account_groups) : length(accounts) == 1
    ])
    error_message = "Every provisioning MQTT account_id must be globally unique."
  }
}

check "provisioning_mqtt_accounts_do_not_replace_existing_accounts" {
  assert {
    condition = length(setintersection(
      toset(keys(var.yig_mqtt_accounts)),
      toset(keys(local.provisioning_mqtt_accounts))
    )) == 0
    error_message = "Provisioning MQTT account IDs must not collide with existing yig_mqtt_accounts keys."
  }
}

check "provisioning_certificate_templates_exist" {
  assert {
    condition = alltrue(flatten([
      for requests in values(local.provisioning_certificate_requests) : [
        for certificate_name in requests :
        contains(keys(local.provisioning_config.pki.templates), certificate_name)
      ]
    ]))
    error_message = "Every certificate request must reference a template declared in pki.templates."
  }
}

check "provisioning_certificate_requests_unique" {
  assert {
    condition = alltrue([
      for requests in values(local.provisioning_certificate_requests) :
      length(requests) == length(distinct(requests))
    ])
    error_message = "A node cannot request the same certificate template more than once."
  }
}

check "provisioning_certificate_templates_rendered" {
  assert {
    condition = alltrue([
      for certificate in local.provisioning_rendered_certificate_entries :
      certificate.value.secret_name != "" &&
      length(certificate.value.usages) > 0 &&
      alltrue([
        for placeholder in [
          "{inventory_hostname}",
          "{inventory_fqdn}",
          "{ansible_host}",
          "{service_hostname}"
        ] : !strcontains(jsonencode(certificate.value), placeholder)
      ])
    ])
    error_message = "Certificate templates must render all placeholders and define secret_name and usages."
  }
}

check "provisioning_node_addresses_unique" {
  assert {
    condition = (
      alltrue([
        for context in values(local.provisioning_certificate_contexts) :
        can(cidrhost("${context.ansible_host}/32", 0))
      ]) &&
      length(distinct([
        for context in values(local.provisioning_certificate_contexts) : context.ansible_host
      ])) == length(local.provisioning_certificate_contexts)
    )
    error_message = "Every provisioning node must have a unique IPv4 ansible_host in the Hastur inventory."
  }
}

check "provisioning_node_exporter_credentials_ready" {
  assert {
    condition = alltrue([
      for node in values(local.provisioning_config.nodes) :
      !node.node_exporter.enabled || !startswith(node.node_exporter.password, "REPLACE_")
    ])
    error_message = "An enabled node exporter cannot use a REPLACE_ password placeholder."
  }
}

module "provisioning" {
  source = "./Provisioning/"
  providers = {
    kubernetes = kubernetes
  }

  nodes = local.provisioning_nodes
  endpoints = {
    mqtt_uri                      = local.provisioning_config.ansible_defaults.mqtt_uri
    victoria_logs_host            = var.yig_victoria_logs_config.host
    victoria_logs_syslog_tls_port = tostring(var.yig_victoria_logs_config.syslog_tls_port)
    victoria_logs_tls_server_name = "victoria-logs.${var.yig_ingress_domain}"
  }

  depends_on = [module.yig_kube]
}
