<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${title} files</title>
</head>
<body>
  <h1>${title} files</h1>
  <nav><a href="/">Calendar</a> | <a href="/latest.png">Latest image</a></nav>
  <div id="navigation"></div>
  <div id="listing"></div>
  <script>
    var S3BL_IGNORE_PATH = true;
    var BUCKET_URL = location.origin + '/_list';
    var BUCKET_WEBSITE_URL = location.origin;
    var S3B_ROOT_DIR = ${jsonencode(prefix)};
    var EXCLUDE_FILE = [${jsonencode("${prefix}index.html")}, ${jsonencode("${prefix}files.html")}, ${jsonencode("${prefix}list.js")}, ${jsonencode("${prefix}LICENSE.txt")}, ${jsonencode("${prefix}archive.js")}, ${jsonencode("${prefix}archive.css")}, ${jsonencode("${prefix}flatpickr.min.js")}, ${jsonencode("${prefix}flatpickr.min.css")}, ${jsonencode("${prefix}LICENSE-flatpickr.md")}];
  </script>
  <script src="/${prefix}list.js"></script>
</body>
</html>
