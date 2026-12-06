locals {
  victoria_logs_vector_config = templatefile("${path.module}/template/victoria_logs_vector.yaml.tpl", {
    syslog_tls_port              = var.victoria_logs_config.syslog_tls_port
    syslog_timezone              = coalesce(var.victoria_logs_config.syslog_timezone, "UTC")
    vector_buffer_max_size_bytes = var.victoria_logs_config.vector_buffer_max_size_bytes
    normalization_script         = file("${path.module}/template/victoria_logs_normalize.vrl")
  })
}

resource "synology_filestation_folder" "victoria_logs_vector_buffer" {
  path           = "${var.victoria_logs_config.synology_project_path}/vector-buffer"
  create_parents = true
}
