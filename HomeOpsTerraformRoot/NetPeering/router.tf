resource "routeros_routing_bgp_instance" "yig_metallb" {
  name = "yig-metallb"
  as   = var.router_asn
}
resource "restapi_object" "yig_peer" {
  for_each = toset(var.metallb_ips)
  path     = "/routing/bgp/connection"

  # routeros 1.99.1 injects the removed add-path-out field into every write.
  # Use only the connection properties supported by RouterOS 7.25.
  data = jsonencode({
    name             = "yig-peer-${replace(each.value, ".", "-")}"
    instance         = routeros_routing_bgp_instance.yig_metallb.name
    as               = tostring(var.router_asn)
    "keepalive-time" = "30s"
    "remote.address" = "${each.value}/32"
    "remote.as"      = tostring(var.metallb_asn)
    "local.role"     = "ebgp"
    "local.port"     = "179"
    connect          = "true"
    listen           = "true"
    "tcp-md5-key"    = var.password
  })

  # Read only owned fields, excluding the secret from refresh responses.
  # Terragrunt marks REST data/response attributes sensitive for write responses.
  # Preserve its state value during refresh, while HCL password changes still
  # cause an update. Out-of-band MD5-key changes cannot be detected this way.
  read_path         = "/routing/bgp/connection/{id}?.proplist=as,connect,instance,keepalive-time,listen,local.port,local.role,name,remote.address,remote.as"
  ignore_changes_to = ["tcp-md5-key"]
}
resource "routeros_ip_firewall_nat" "nat_bgp" {
  for_each           = toset(var.bgp_prefixes)
  comment            = "NAT for BGP prefix ${each.value}"
  action             = "masquerade"
  chain              = "srcnat"
  out_interface_list = "LAN"
  dst_address        = each.value
}

output "routeros_peer_ids" {
  description = "RouterOS connection IDs, for verifying in-place ownership migration."
  value       = { for ip, peer in restapi_object.yig_peer : ip => peer.id }
}
