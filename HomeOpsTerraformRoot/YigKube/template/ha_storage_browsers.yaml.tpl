---
CustomResources:
  - name: ha-storage-bucket-prefix
    fullnameOverride: ha-storage-bucket-prefix
    apiVersion: traefik.io/v1alpha1
    kind: Middleware
    spec:
      addPrefix:
        prefix: /${bucket}
  - name: ha-storage-latest-no-cache
    fullnameOverride: ha-storage-latest-no-cache
    apiVersion: traefik.io/v1alpha1
    kind: Middleware
    spec:
      headers:
        customResponseHeaders:
          Cache-Control: no-cache
%{ for name, image_type in image_types ~}
  - name: ha-storage-inline-${name}
    fullnameOverride: ha-storage-inline-${name}
    apiVersion: traefik.io/v1alpha1
    kind: Middleware
    spec:
      headers:
        customResponseHeaders:
          Content-Type: ${image_type.content_type}
          Content-Disposition: inline
%{ endfor ~}
%{ for name, browser in browsers ~}
  - name: ha-storage-${name}-index
    fullnameOverride: ha-storage-${name}-index
    apiVersion: traefik.io/v1alpha1
    kind: Middleware
    spec:
      replacePath:
        path: /${bucket}/${browser.prefix}index.html
  - name: ha-storage-${name}-list
    fullnameOverride: ha-storage-${name}-list
    apiVersion: traefik.io/v1alpha1
    kind: Middleware
    spec:
      replacePath:
        path: /${bucket}
  - name: ha-storage-${name}-files
    fullnameOverride: ha-storage-${name}-files
    apiVersion: traefik.io/v1alpha1
    kind: Middleware
    spec:
      replacePath:
        path: /${bucket}/${browser.prefix}files.html
  - name: ha-storage-${name}-latest
    fullnameOverride: ha-storage-${name}-latest
    apiVersion: traefik.io/v1alpha1
    kind: Middleware
    spec:
      replacePath:
        path: /${bucket}/${browser.prefix}latest.png
  - name: ha-storage-${name}
    fullnameOverride: ha-storage-${name}
    apiVersion: traefik.io/v1alpha1
    kind: IngressRoute
    spec:
      entryPoints:
        - websecure
      routes:
        - match: Host(`${browser.hostname}`) && Path(`/`) && (Method(`GET`) || Method(`HEAD`))
          kind: Rule
          middlewares:
            - name: ha-storage-${name}-index
          services:
            - name: ${service_name}
              port: ${service_port}
        - match: Host(`${browser.hostname}`) && Path(`/_list`) && Method(`GET`)
          kind: Rule
          middlewares:
            - name: ha-storage-${name}-list
          services:
            - name: ${service_name}
              port: ${service_port}
        - match: Host(`${browser.hostname}`) && (Path(`/files`) || Path(`/files/`)) && (Method(`GET`) || Method(`HEAD`))
          kind: Rule
          middlewares:
            - name: ha-storage-${name}-files
          services:
            - name: ${service_name}
              port: ${service_port}
        - match: Host(`${browser.hostname}`) && (Path(`/latest.png`) || Path(`/${browser.prefix}latest.png`)) && (Method(`GET`) || Method(`HEAD`))
          kind: Rule
          priority: 30
          middlewares:
            - name: ha-storage-${name}-latest
            - name: ha-storage-inline-png
            - name: ha-storage-latest-no-cache
          services:
            - name: ${service_name}
              port: ${service_port}
%{ for image_name, image_type in image_types ~}
        - match: Host(`${browser.hostname}`) && PathPrefix(`/${browser.prefix}`) && PathRegexp(`(?i)${image_type.pattern}`) && (Method(`GET`) || Method(`HEAD`))
          kind: Rule
          priority: 20
          middlewares:
            - name: ha-storage-bucket-prefix
            - name: ha-storage-inline-${image_name}
          services:
            - name: ${service_name}
              port: ${service_port}
%{ endfor ~}
        - match: Host(`${browser.hostname}`) && PathPrefix(`/${browser.prefix}`) && (Method(`GET`) || Method(`HEAD`))
          kind: Rule
          priority: 10
          middlewares:
            - name: ha-storage-bucket-prefix
          services:
            - name: ${service_name}
              port: ${service_port}
      tls: {}
%{ endfor ~}
