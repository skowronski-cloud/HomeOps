# Transfer existing peer ownership without deleting any RouterOS connections.
removed {
  from = module.net_peering.routeros_routing_bgp_connection.yig_peer
  lifecycle {
    destroy = false
  }
}

variable "routeros_bgp_import_peers" {
  description = "One-time raw REST adoption: existing peer IPs to look up by name. Clear after successful migration."
  type        = set(string)
  default     = []

  validation {
    condition     = length(setsubtract(var.routeros_bgp_import_peers, toset(var.bgp_metallb_ips))) == 0
    error_message = "Every imported BGP peer must also be declared in bgp_metallb_ips."
  }
}

data "restapi_object" "existing_yig_peer" {
  for_each     = var.routeros_bgp_import_peers
  provider     = restapi.hex
  path         = "/routing/bgp/connection"
  search_key   = "name"
  search_value = "yig-peer-${replace(each.value, ".", "-")}"
  # Query both the collection and the selected object without retrieving secrets.
  # These arguments omit '?', which the provider inserts (unlike read_path).
  query_string      = ".proplist=.id,name"
  read_query_string = ".proplist=.id,name"
}

import {
  for_each = var.routeros_bgp_import_peers
  to       = module.net_peering.restapi_object.yig_peer[each.value]
  id       = "/routing/bgp/connection/${data.restapi_object.existing_yig_peer[each.value].id}"
}

output "routeros_bgp_peer_ids" {
  description = "Configured BGP peer object IDs; verify sessions separately on the router."
  value       = module.net_peering.routeros_peer_ids
}
