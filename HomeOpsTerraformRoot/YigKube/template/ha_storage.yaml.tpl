---
fullnameOverride: ${name}
replicaCount: 1
auth:
  enabled: true
  existingSecret: ${auth_secret_name}
console:
  enabled: false
extraEnvVars:
  - name: RUSTFS_CONSOLE_ENABLE
    value: "false"
podAnnotations:
  checksum/credentials: ${credentials_checksum}
persistence:
  enabled: true
  # A separately managed PVC can grow without modifying immutable claim templates.
  existingClaim: ${existing_claim}
service:
  type: ClusterIP
  port: 9000
networkPolicy:
  enabled: true
  allowExternal: false
# A single-node store cannot guarantee availability during voluntary disruption.
podDisruptionBudget:
  enabled: false
