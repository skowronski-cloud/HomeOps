---
# Restrict cleanup to generated numeric filenames in the staging directory.
ha_storage_remove_upload: "rm -f -- /tmp/ha-storage/{{ upload_id | int(0) }}.img"
