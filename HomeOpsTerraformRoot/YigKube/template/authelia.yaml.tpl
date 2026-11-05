---
# https://www.authelia.com/configuration/
# https://artifacthub.io/packages/helm/authelia/authelia?modal=values

global:
  security:
    allowInsecureImages: true  # BUG: FUCK BROADCOM

pod:
  replicas: ${xasc.replicaCount}
  strategy:
    type: ${xasc.updateStrategy.type}
    rollingUpdate:
      maxUnavailable: ${xasc.updateStrategy.rollingUpdate.maxUnavailable}
      maxSurge: ${xasc.updateStrategy.rollingUpdate.maxSurge}
  selectors:
    affinity:
      podAntiAffinity:
        %{if xasc.affinityPreset=="hard"}required%{else}preferred%{endif}DuringSchedulingIgnoredDuringExecution:
          - labelSelector:
              matchLabels:
                app.kubernetes.io/instance: authelia
                app.kubernetes.io/name: authelia
            topologyKey: kubernetes.io/hostname

ingress:
  enabled: true
  certManager: true
  className: treaefik
  traefikCRD:
    enabled: true
    entryPoints:
      - websecure
    tls:
      certResolver: yig-ca-issuer
    sticky: true
    strategy: wrr

secret:
  additionalSecrets:
    authelia-secrets: {}
    oidc-grafana-client: {}
    oidc-netbox-client: {}

configMap:
  telemetry:
    metrics:
      enabled: true
      port: 9959
      serviceMonitor:
        enabled: true
        labels:
          release: ${metrics_label_release}
  log:
    level: info
  theme: dark
  webauthn:
    disable: false
    enable_passkey_login: true
    display_name: "Yig"
  duo_api:
    enabled: true
    hostname: ${duo_api_hostname}
    integration_key: ${duo_integration_key}
    secret:
      secret_name: authelia-secrets
    enable_self_enrollment: true
  session:
    encryption_key:
      secret_name: authelia-secrets
    redis:
      enabled: true
      deploy: true
      #host: authelia-redis-master.traefik-system.svc.cluster.local
      host: authelia-redis
      port: 26379
      password:
        secret_name: authelia-secrets
      high_availability:
        enabled: true
        password:
          secret_name: authelia-secrets
        sentinel_name: mymaster
    cookies: # this is what controls ingress domains!
      - domain: '${ingress_domain}'
        subdomain: 'authelia'
        authelia_url: 'https://authelia.${ingress_domain}'
        default_redirection_url: 'https://authelia.${ingress_domain}/login'
        name: 'authelia_session'
        inactivity: '1h'
        expiration: '1d'
        remember_me: '28d'
  # FIXME: access_control section should be in separate config map, not managed by main helm chart
  access_control:
    rules:
      - domain: "prometheus.${ingress_domain}"
        resources:
          - '/-/healthy'
        policy: bypass
      - domain: "vm-alert.${ingress_domain}"
        resources:
          - '/-/healthy'
        policy: bypass
      - domain: "vm-alertmanager.${ingress_domain}"
        resources:
          - '/-/healthy'
        policy: bypass
      - domain: "vm-select.${ingress_domain}"
        resources:
          - '/-/healthy'
        policy: bypass
      - domain: "vm-agent.${ingress_domain}"
        resources:
          - '/-/healthy'
        policy: bypass
      - domain: "emqx-dashboard.${ingress_domain}"
        resources:
          - '/api/'
        policy: bypass
      - domain: "echo.${ingress_domain}"
        policy: bypass
      - domain: "ha.${ingress_domain}"
        policy: bypass
      - domain: "authelia.${ingress_domain}"
        policy: bypass
      - domain: "hfm.${ingress_domain}"
        policy: bypass
      - domain: "fridge.${ingress_domain}"
        policy: bypass
      - domain: "vm-auth.${ingress_domain}"
        policy: bypass
      - domain: "ggwd.${ingress_domain}"
        policy: bypass
      - domain: "ggwd-cache.${ingress_domain}"
        policy: bypass
      - domain: "roborock.${ingress_domain}"
        policy: bypass
      - domain: "ha-storage.${ingress_domain}"
        policy: bypass

      # last rule is catch-all
      - domain: "*.${ingress_domain}"
        subjects:
          - group: "${ingress_base_group}"
        policy: two_factor
  authentication_backend:
    ldap:
      enabled: true
      address: ${ldap_url}
      base_dn: ${ldap_basedn}
      user: ${ldap_user}
      password: 
        secret_name: authelia-secrets
      users_filter: ${ldap_filter}
      tls:
        skip_verify: true
      # Synology Directory Server is not exactly AD...
      additional_users_dn: ''
      additional_groups_dn: ''
      attributes:
        username: 'sAMAccountName'
        mail: 'mail'
    password_reset:
      disable: true
  storage:
    encryption_key: 
      secret_name: authelia-secrets
    local:
      enabled: true
  notifier:
    filesystem:
      enabled: false
    smtp:
      enabled: true
      address: submission://${smtp_host}:${smtp_port}
      sender: "Authelia <${smtp_user}>"
      subject: '[Authelia] {title}'
      username: ${smtp_user}
      password: 
        secret_name: authelia-secrets
  identity_validation:
    reset_password:
      secret:
        secret_name: authelia-secrets
  identity_providers:
    oidc:
      enabled: true
      lifespans:
        custom:
          ${oidc_grafana_client_id}:
            access_token: '1h'
            refresh_token: '14d'
            id_token: '1h'
      hmac_secret: 
        secret_name: authelia-secrets
      jwks:
        - key_id: authelia-idp-key-1
          algorithm: RS256
          use: sig
          key: 
            path: /secrets/authelia-secrets/oidc-jwk.RS256.pem
      claims_policies:
        oidccp_profile_in_id_token: # https://www.authelia.com/integration/openid-connect/grafana/
          id_token:
            - email
            - name
            - groups
            - preferred_username
      clients:
        - client_id: ${oidc_grafana_client_id}
          client_name: "Yig Grafana"
          public: false
          pkce_challenge_method: S256
          response_types:
            - 'code'
          grant_types:
            - 'authorization_code'
            - 'refresh_token'
          access_token_signed_response_alg: 'none'
          userinfo_signed_response_alg: 'none'
          token_endpoint_auth_method: 'client_secret_post'
          client_secret:
            path: /secrets/oidc-grafana-client/client-secret
          scopes:
            - openid
            - profile
            - email
            - groups
            - offline_access
          claims_policy: oidccp_profile_in_id_token
          redirect_uris: 
            - https://grafana.${ingress_domain}/login/generic_oauth
            - https://prom-grafana.${ingress_domain}/login/generic_oauth
        - client_id: ${oidc_netbox_client_id}
          client_name: "Yig NetBox"
          public: false
          pkce_challenge_method: S256
          response_types:
            - 'code'
          grant_types:
            - 'authorization_code'
          access_token_signed_response_alg: 'none'
          userinfo_signed_response_alg: 'none'
          token_endpoint_auth_method: 'client_secret_basic'
          client_secret:
            path: /secrets/oidc-netbox-client/client-secret
          scopes:
            - openid
            - profile
            - email
            - groups
          claims_policy: oidccp_profile_in_id_token
          redirect_uris: 
            - https://netbox.${ingress_domain}/oauth/complete/oidc/

persistence:
  enabled: true
  accessModes:
    - ReadWriteMany

# https://artifacthub.io/packages/helm/bitnami/redis?modal=values
redis:
  enabled: true
  architecture: replication
  image:
    repository: bitnamilegacy/redis  # BUG: FUCK BROADCOM
  replica:
    replicaCount: ${xasc.replicaCount}
    podAntiAffinityPreset: ${xasc.affinityPreset}
    terminationGracePeriodSeconds: 0
    tolerations:
      - key: node.kubernetes.io/not-ready
        operator: Exists
        effect: NoExecute
        tolerationSeconds: 15
      - key: node.kubernetes.io/unreachable
        operator: Exists
        effect: NoExecute
        tolerationSeconds: 15
    resources:
      requests:
        memory: 256Mi
        cpu: 100m
    updateStrategy:
      type: ${xasc.updateStrategy.type}
      rollingUpdate:
        maxSurge: ${xasc.updateStrategy.rollingUpdate.maxSurge}
        maxUnavailable: ${xasc.updateStrategy.rollingUpdate.maxUnavailable}
  sentinel:
    enabled: true
    image:
      repository: bitnamilegacy/redis  # BUG: FUCK BROADCOM
    masterSet: mymaster
    downAfterMilliseconds: 15000 # 15s
    failoverTimeout: 60001 # 1m
    terminationGracePeriodSeconds: 30
