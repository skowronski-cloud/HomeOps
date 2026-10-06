# External node provisioning

The playbooks in this directory configure machines outside Kubernetes. Inventory and environment-specific values live in the encrypted `HomeOpsData` repository. Hastur uses its own `provisioning_inventory.yaml` so the legacy Yig inventory remains untouched.

Install controller dependencies:

```bash
python3 -m pip install -r requirements.txt
ansible-galaxy collection install -r requirements.yaml
```

`HomeOpsData/provisioning.yaml` follows this shape. Node addresses come from `ansible_host` in `provisioning_inventory.yaml`; `{inventory_hostname}` and `{inventory_fqdn}` are derived from that inventory entry. `{service_hostname}` comes from the node's enabled service configuration.

```yaml
---
version: 1

software:
  node_exporter:
    version: "1.12.1"
    linux_arm64_sha256: "REPLACE_WITH_NODE_EXPORTER_SHA256"
  rtl433:
    channel: nightly
    commit: "REPLACE_WITH_40_CHARACTER_COMMIT"
    linux_arm64_url: "https://github.com/merbanan/rtl_433/releases/download/nightly/rtl_433-rtlsdr-Linux-arm64-nightly.zip"
    linux_arm64_sha256: "REPLACE_WITH_RTL433_SHA256"

mqtt_roles:
  rtl433:
    emqx_acl:
      - topic: "rtl_433/#"
        action: all
        permission: allow

pki:
  node_domain: "ds64.pl"
  common_requests: [node_exporter, node_client]
  templates:
    node_exporter:
      secret_name: "node-exporter-{inventory_hostname}"
      common_name: "{inventory_hostname}"
      ip_addresses: ["{ansible_host}"]
      usages: ["digital signature", "key encipherment", "server auth"]
    node_client:
      secret_name: "node-client-{inventory_hostname}"
      common_name: "{inventory_fqdn}"
      dns_names: ["{inventory_fqdn}"]
      usages: ["digital signature", "client auth"]
    adsb_web:
      secret_name: "adsb-web-{inventory_hostname}"
      common_name: "{service_hostname}"
      dns_names: ["{service_hostname}"]
      usages: ["digital signature", "key encipherment", "server auth"]

ansible_defaults:
  mqtt_uri: "mqtt://mqtt.example.invalid"
  rtl433:
    frequency: "868.380Mhz"
    sample_rate: "1536k"
    gain: 65
    pulse_detection: [classic, magest]
    protocols: [150, 166, 175, 182, 353]
    logrotate:
      rotate: 14
      max_size: "100M"
  adsb:
    ultrafeeder_image: "ghcr.io/sdr-enthusiasts/docker-adsb-ultrafeeder:latest"
    fr24feed_image: "ghcr.io/sdr-enthusiasts/docker-flightradar24:latest"
    timezone: "Europe/Warsaw"
    mlat_user: "REPLACE_WITH_MLAT_USER"

nodes:
  hastur01:
    mqtt_accounts:
      rtl433:
        account_id: "hastur01-rtl433"
        username: "rtl433-hastur01"
        password: "REPLACE_WITH_MQTT_PASSWORD"
        role: rtl433
    node_exporter:
      enabled: false
      port: 9100
      username: "vmagent-hastur01"
      password: "REPLACE_WITH_NODE_EXPORTER_PASSWORD"
    certificate_requests:
      - adsb_web
    services:
      rtl433:
        enabled: true
        mqtt_account: rtl433
        device_serial: null # omit the rtl_433 device directive
      adsb:
        enabled: true
        device_serial: "REPLACE_WITH_ADSB_SDR_SERIAL"
        latitude: 50.0
        longitude: 20.0
        altitude: "200m"
        adsbx_uuid: "REPLACE_WITH_ADSBX_UUID"
        fr24key: "REPLACE_WITH_FR24_KEY"
        hostname: "adsb.example.invalid"
```

Replace the inventory and password placeholders before enabling the corresponding services. Start a new node with only the base and Docker plays:

```bash
./play playbooks/base.yaml --limit hastur01 --check --diff
./play playbooks/docker.yaml --limit hastur01 --check --diff
```

Do not use `site.yaml` until Terraform has created the `provisioning` namespace resources and the node is ready for all enabled services.

The service plays read non-secret endpoints and node-scoped secrets from that namespace. Terraform requests eight-year certificates for each declared node purpose; Ansible installs them but never writes private keys back to the data repository. ADS-B binds its HTTP UI only to loopback and publishes `adsb.ds64.pl` through nginx on HTTPS.
