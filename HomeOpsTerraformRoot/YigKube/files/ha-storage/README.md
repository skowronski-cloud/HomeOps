# Capture archive adapter

`archive.js` and `archive.css` integrate the vendored flatpickr 4.6.13 calendar
with the existing `s3-bucket-listing` XML parser. They run as static files in
RustFS, with no build step and no server process.

The HTML template supplies `window.HA_STORAGE_ARCHIVE` with `prefix`,
`listingUrl`, and `latestUrl`. `S3BL_AUTO_LOAD = false` prevents the legacy
listing UI from starting while its parser is reused.

The adapter discovers month prefixes with a delimited ListObjects request,
then paginates a recursive listing for only the selected month. Timestamped
image keys are grouped by their filename date; object modification timestamps
do not affect calendar placement. Expected layout:

```text
roborock/YYYY-MM/YYYY-MM-DD_HH-mm-SS.png
roborock/latest.png
```

The previous `HHmmSS` time format and JPEG/GIF/WebP suffixes are also supported.
Month/path and filename dates must agree. Invalid dates/times and non-image
objects are ignored by the calendar but remain in the plain file listing.
The latest shortcut is independent of archive timestamps and does not affect
daily counts.

DOM labels are written as text and image URLs are encoded from object keys.
The browser never receives S3 credentials. Bucket policy enforces the public
prefix; the UI's date and prefix controls are not an authorization boundary.
Month results are cached until Refresh; images are loaded only when selected.

The machine interface stays the standard S3 XML endpoint at `/_list`, with
prefix filters and pagination. `/files` retains the original browser. Native
S3 clients use the separate `ha-storage` ingress without rewrites.
