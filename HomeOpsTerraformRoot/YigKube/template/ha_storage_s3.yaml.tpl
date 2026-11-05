---
CustomResources:
  - name: ha-storage-s3
    fullnameOverride: ha-storage-s3
    apiVersion: traefik.io/v1alpha1
    kind: IngressRoute
    spec:
      entryPoints:
        - websecure
      routes:
        # Preserve the original host, path, query, and all S3 HTTP methods so
        # RustFS can validate Signature Version 4, including presigned URLs.
        - match: Host(`${hostname}`)
          kind: Rule
          services:
            - name: ${service_name}
              port: ${service_port}
              passHostHeader: true
      tls: {}
