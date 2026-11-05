#!/bin/sh
set -eu

s3() {
  aws --endpoint-url "$S3_ENDPOINT" --no-cli-pager "$@"
}

if ! s3 s3api head-bucket --bucket '${bucket}' >/dev/null 2>&1; then
  s3 s3api create-bucket --bucket '${bucket}'
fi

# Public policies are intentional only for the published prefixes below.
s3 s3api put-public-access-block --bucket '${bucket}' \
  --public-access-block-configuration '{"BlockPublicAcls":true,"IgnorePublicAcls":true,"BlockPublicPolicy":false,"RestrictPublicBuckets":false}'
s3 s3api put-bucket-policy --bucket '${bucket}' --policy file:///bootstrap/bucket-policy.json

%{ for name, browser in browsers ~}
s3 s3api put-object --bucket '${bucket}' --key '${browser.prefix}index.html' \
  --body '/bootstrap/${name}-index.html' --content-type text/html --cache-control no-cache
s3 s3api put-object --bucket '${bucket}' --key '${browser.prefix}files.html' \
  --body '/bootstrap/${name}-files.html' --content-type text/html --cache-control no-cache
%{ for filename, asset in assets ~}
s3 s3api put-object --bucket '${bucket}' --key '${browser.prefix}${filename}' \
  --body '/bootstrap/${filename}' --content-type '${asset.content_type}' --cache-control no-cache
%{ endfor ~}
%{ endfor ~}
