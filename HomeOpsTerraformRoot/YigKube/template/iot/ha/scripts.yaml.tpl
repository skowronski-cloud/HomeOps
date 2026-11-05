---
ha_storage_upload_image:
  alias: Upload entity image to HA storage
  description: Save an image or camera snapshot, upload it to S3, and remove the successful staging file.
  mode: queued
  max: 10
  fields:
    entity_id:
      name: Image or camera entity
      required: true
      selector:
        entity:
          domain:
            - image
            - camera
    object_key:
      name: Object key
      description: Include the use-case prefix and the correct image extension, for example roborock/map.png.
      required: true
      example: roborock/map.png
      selector:
        text: {}
    latest_key:
      name: Latest object key
      description: Optional second key for the same snapshot, for example roborock/latest.png.
      example: roborock/latest.png
      selector:
        text: {}
  sequence:
    - if: "{{ entity_id is not defined or entity_id.split('.')[0] not in ['image', 'camera'] or object_key is not defined or not object_key }}"
      then:
        - stop: An image or camera entity and a nonempty object key are required.
          error: true
    - variables:
        upload_id: "{{ now().strftime('%Y%m%d%H%M%S%f') }}"
    - variables:
        upload_file: "/tmp/ha-storage/{{ upload_id }}.img"
    - action: "{{ 'image.snapshot' if entity_id.startswith('image.') else 'camera.snapshot' }}"
      target:
        entity_id: "{{ entity_id }}"
      data:
        filename: "{{ upload_file }}"
    - action: minio.put
      data:
        file_path: "{{ upload_file }}"
        bucket: ${ha_storage_bucket}
        key: "{{ object_key }}"
    - if: "{{ latest_key is defined and latest_key and latest_key != object_key }}"
      then:
        - action: minio.put
          data:
            file_path: "{{ upload_file }}"
            bucket: ${ha_storage_bucket}
            key: "{{ latest_key }}"
    - action: shell_command.ha_storage_remove_upload
      data:
        upload_id: "{{ upload_id }}"
