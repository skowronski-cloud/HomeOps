# S3 bucket listing

Vendored from [rufuspollock/s3-bucket-listing](https://github.com/rufuspollock/s3-bucket-listing)
at commit `c838de602094ddc647d85d70626303ccb03b5af5` (MIT license).
Original `list.js` SHA-256:
`e7cc263224cfc4dc1a5e5d016646b6b1d126b5edce91304821249cd99f14b3b5`.

Local changes:

- Use local text for the loading indicator, with no external asset requests.
- Escape filenames, bucket names, prefixes, and error messages when rendering.
- Remove the injected base URL, which breaks query-based folder navigation.
- Decode prefix query parameters and keep navigation under the configured root.
- Report HTTP, malformed XML, and missing pagination marker errors.
- Allow the calendar view to reuse the XML parser without starting the file UI.

This browser uses ListObjects v1 and its marker pagination. It does not use S3
website hosting. Traefik routes `/_list` to the bucket API and object links to
the published prefix. Bucket policy enforces the anonymous access boundary;
the browser's root-directory setting only controls navigation.
