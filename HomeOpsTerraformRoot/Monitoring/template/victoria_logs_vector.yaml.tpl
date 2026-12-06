---
data_dir: /var/lib/vector
timezone: ${jsonencode(syslog_timezone)}

sources:
  syslog_tls:
    type: socket
    address: "0.0.0.0:${syslog_tls_port}"
    mode: tcp
    decoding:
      codec: bytes
    framing:
      method: newline_delimited
      newline_delimited:
        max_length: 262144
    tls:
      enabled: true
      crt_file: /run/secrets/tls.crt
      key_file: /run/secrets/tls.key
      # The senders verify our server certificate; client certificates are optional.
      verify_certificate: false

transforms:
  normalize_syslog:
    type: remap
    inputs: [syslog_tls]
    source: |
      ${indent(6, normalization_script)}

sinks:
  victoria_logs:
    type: http
    inputs: [normalize_syslog]
    # Private Compose network only; the unauthenticated API is not published.
    uri: "http://victoria-logs:9428/insert/jsonline?_msg_field=message&_time_field=timestamp&_stream_fields=hostname,app_name,proc_id,cef.device_vendor,cef.device_product,cef.device_event_class_id"
    method: post
    compression: gzip
    encoding:
      codec: json
    framing:
      method: newline_delimited
    batch:
      max_bytes: 1048576
      timeout_secs: 1
    buffer:
      type: disk
      max_size: ${vector_buffer_max_size_bytes}
      when_full: block
    healthcheck:
      enabled: false
