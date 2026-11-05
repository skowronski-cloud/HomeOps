<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${title} capture archive</title>
  <link rel="stylesheet" href="/${prefix}flatpickr.min.css">
  <link rel="stylesheet" href="/${prefix}archive.css">
</head>
<body>
  <main class="archive">
    <header class="page-header">
      <div>
        <p class="eyebrow">${title}</p>
        <h1>Capture archive</h1>
        <p class="intro">Choose a day, then a capture to view.</p>
      </div>
      <nav aria-label="Archive views">
        <button id="show-latest" type="button" aria-pressed="false">Latest image</button>
        <a href="/files">Plain files</a>
        <button id="refresh" type="button">Refresh</button>
      </nav>
    </header>
    <div class="archive-layout">
      <aside class="calendar-panel" aria-label="Capture dates">
        <label for="archive-date">Capture date</label>
        <input id="archive-date" type="text" aria-label="Capture date">
        <div id="calendar"></div>
        <p id="calendar-status" class="status" role="status" aria-live="polite">Loading archive...</p>
        <p class="calendar-help">Numbers show captures per day. Days without captures are dimmed.</p>
      </aside>
      <div class="capture-panel">
        <section class="viewer" aria-label="Image viewer">
          <div class="viewer-heading">
            <div>
              <h2 id="selected-title">Choose a capture</h2>
              <p id="selected-detail" class="status">Dates and times follow the capture filenames.</p>
            </div>
            <a id="open-image" href="/latest.png" target="_blank" rel="noopener" hidden>Open image</a>
          </div>
          <div class="image-frame">
            <img id="preview" alt="" hidden>
            <p id="preview-status" role="status">Your selected image will appear here.</p>
          </div>
        </section>
        <section class="timeline" aria-label="Captures for the selected day">
          <div class="timeline-heading">
            <h2 id="day-heading">Captures</h2>
            <div class="step-controls">
              <button id="previous-capture" type="button" disabled>Earlier</button>
              <button id="next-capture" type="button" disabled>Later</button>
            </div>
          </div>
          <div id="capture-list" class="capture-list" role="list"></div>
        </section>
      </div>
    </div>
    <footer>
      <a href="/files">File browser</a>
      <a href="/_list?prefix=${prefix}">Machine-readable listing</a>
    </footer>
  </main>
  <script>
    window.HA_STORAGE_ARCHIVE = { prefix: ${jsonencode(prefix)}, listingUrl: '/_list', latestUrl: '/latest.png' };
    var S3BL_AUTO_LOAD = false;
    var S3B_ROOT_DIR = ${jsonencode(prefix)};
  </script>
  <script src="/${prefix}flatpickr.min.js"></script>
  <script src="/${prefix}list.js"></script>
  <script src="/${prefix}archive.js"></script>
</body>
</html>
