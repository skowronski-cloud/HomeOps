/* Calendar adapter for flatpickr and the vendored s3-bucket-listing parser. */
(function () {
  'use strict';

  document.addEventListener('DOMContentLoaded', function () {
    const config = window.HA_STORAGE_ARCHIVE;
    const byId = id => document.getElementById(id);
    const ui = {
      date: byId('archive-date'), calendar: byId('calendar'), status: byId('calendar-status'),
      title: byId('selected-title'), detail: byId('selected-detail'), image: byId('preview'),
      imageStatus: byId('preview-status'), open: byId('open-image'), heading: byId('day-heading'),
      captures: byId('capture-list'), earlier: byId('previous-capture'), later: byId('next-capture'),
      latest: byId('show-latest'), refresh: byId('refresh')
    };
    const monthCache = new Map();
    const pending = new Map();
    let dataEpoch = 0;
    const state = { months: [], month: null, day: null, captures: [], key: null, latest: false, version: 0 };
    const pad = value => String(value).padStart(2, '0');
    const dateKey = date => date.getFullYear() + '-' + pad(date.getMonth() + 1) + '-' + pad(date.getDate());
    const localDate = key => {
      const [year, month, day] = key.split('-').map(Number);
      const date = new Date(2000, 0, 1, 12);
      date.setFullYear(year, month - 1, day);
      return date;
    };
    const validDate = key => /^\d{4}-\d{2}-\d{2}$/.test(key) && dateKey(localDate(key)) === key;
    const dayLabel = key => new Intl.DateTimeFormat(undefined, { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' }).format(localDate(key));
    const monthLabel = key => new Intl.DateTimeFormat(undefined, { month: 'long', year: 'numeric' }).format(localDate(key + '-01'));
    const objectUrl = key => '/' + encodePath(key);
    let calendar;

    async function listPrefix(prefix, delimiter) {
      const files = [], directories = [], markers = new Set();
      let marker = null;
      do {
        const url = new URL(config.listingUrl, location.origin);
        url.searchParams.set('prefix', prefix);
        if (delimiter) url.searchParams.set('delimiter', delimiter);
        if (marker) url.searchParams.set('marker', marker);
        const response = await fetch(url, { cache: 'no-store' });
        if (!response.ok) throw new Error('Listing request failed: HTTP ' + response.status);
        const xml = new DOMParser().parseFromString(await response.text(), 'text/xml');
        const page = getInfoFromS3Data(xml);
        files.push(...page.files);
        directories.push(...page.directories);
        marker = page.nextMarker;
        if (marker && markers.has(marker)) throw new Error('Listing returned a repeated pagination marker');
        if (marker) markers.add(marker);
      } while (marker);
      return { files, directories };
    }

    function parseCapture(file, month) {
      if (!file.Key.startsWith(config.prefix)) return null;
      const match = /^(\d{4}-\d{2})\/(\d{4}-\d{2}-\d{2})_(\d{2}-\d{2}-\d{2}|\d{6})\.(png|jpe?g|gif|webp)$/i.exec(file.Key.slice(config.prefix.length));
      if (!match || match[1] !== month || match[2].slice(0, 7) !== month || !validDate(match[2])) return null;
      const time = match[3].replaceAll('-', '');
      if (Number(time.slice(0, 2)) > 23 || Number(time.slice(2, 4)) > 59 || Number(time.slice(4, 6)) > 59) return null;
      return { key: file.Key, day: match[2], time: time.slice(0, 2) + ':' + time.slice(2, 4) + ':' + time.slice(4, 6), size: file.Size };
    }

    async function loadMonth(month) {
      if (monthCache.has(month)) return monthCache.get(month);
      if (!pending.has(month)) {
        const epoch = dataEpoch;
        let request;
        request = (async () => {
          const result = state.months.includes(month) ? await listPrefix(config.prefix + month + '/') : { files: [] };
          const days = new Map();
          for (const file of result.files) {
            const capture = parseCapture(file, month);
            if (!capture) continue;
            if (!days.has(capture.day)) days.set(capture.day, []);
            days.get(capture.day).push(capture);
          }
          for (const entries of days.values()) entries.sort((a, b) => b.key.localeCompare(a.key));
          if (epoch === dataEpoch) monthCache.set(month, days);
          return days;
        })().finally(() => {
          if (pending.get(month) === request) pending.delete(month);
        });
        pending.set(month, request);
      }
      return pending.get(month);
    }

    function writeLocation(push) {
      const params = new URLSearchParams();
      if (state.latest) params.set('view', 'latest');
      else if (state.day) {
        params.set('date', state.day);
        if (state.key) params.set('key', state.key);
      }
      const hash = '#' + params;
      if (location.hash !== hash) history[push ? 'pushState' : 'replaceState'](null, '', hash);
    }

    function preview(url, title, detail) {
      ui.title.textContent = title;
      ui.detail.textContent = detail;
      ui.open.href = url;
      ui.open.hidden = false;
      ui.image.hidden = true;
      ui.imageStatus.hidden = false;
      ui.imageStatus.textContent = 'Loading image...';
      ui.image.alt = title;
      ui.image.onload = function () {
        ui.image.hidden = false;
        ui.imageStatus.hidden = true;
      };
      ui.image.onerror = function () {
        ui.image.hidden = true;
        ui.imageStatus.hidden = false;
        ui.imageStatus.textContent = 'Image unavailable. Use Refresh to check for new captures.';
      };
      ui.image.src = url;
    }

    function updateSelection() {
      for (const button of ui.captures.querySelectorAll('button')) button.setAttribute('aria-pressed', String(!state.latest && button.dataset.key === state.key));
      const index = state.captures.findIndex(capture => capture.key === state.key);
      ui.earlier.disabled = state.latest || index < 0 || index === state.captures.length - 1;
      ui.later.disabled = state.latest || index <= 0;
      ui.latest.setAttribute('aria-pressed', String(state.latest));
    }

    function chooseCapture(capture, push) {
      if (push) state.version++;
      state.latest = false;
      state.key = capture.key;
      preview(objectUrl(capture.key), capture.time, dayLabel(capture.day) + ' - ' + capture.size);
      updateSelection();
      writeLocation(push);
    }

    function chooseLatest(push) {
      state.version++;
      state.latest = true;
      state.key = null;
      const url = new URL(config.latestUrl, location.origin);
      url.searchParams.set('t', Date.now());
      preview(url.pathname + url.search, 'Latest image', 'Most recently uploaded snapshot');
      updateSelection();
      writeLocation(push);
    }

    function showDay(day, key, push) {
      const captures = monthCache.get(day.slice(0, 7))?.get(day) || [];
      state.day = day;
      state.captures = captures;
      ui.heading.textContent = dayLabel(day) + ' (' + captures.length + ')';
      ui.captures.replaceChildren();
      for (const capture of captures) {
        const item = document.createElement('div');
        item.setAttribute('role', 'listitem');
        const button = document.createElement('button');
        button.type = 'button';
        button.className = 'capture-button';
        button.dataset.key = capture.key;
        button.textContent = capture.time;
        button.addEventListener('click', () => chooseCapture(capture, true));
        item.append(button);
        ui.captures.append(item);
      }
      if (captures.length) chooseCapture(captures.find(capture => capture.key === key) || captures[0], push);
      else showEmpty('No captures for this day.');
    }

    function showEmpty(message) {
      state.key = null;
      state.captures = [];
      ui.captures.replaceChildren();
      const text = document.createElement('p');
      text.textContent = message;
      ui.captures.append(text);
      ui.image.hidden = true;
      ui.open.hidden = true;
      ui.imageStatus.hidden = false;
      ui.imageStatus.textContent = message;
      ui.title.textContent = 'No capture selected';
      ui.detail.textContent = 'Choose another date or view the latest image.';
      updateSelection();
    }

    async function showMonth(month, desiredDay, desiredKey, push = false) {
      const version = ++state.version;
      state.month = month;
      ui.status.textContent = 'Loading ' + monthLabel(month) + '...';
      if (!state.latest) showEmpty('Loading captures...');
      try {
        const days = await loadMonth(month);
        if (state.month !== month) return;
        calendar.redraw();
        const available = [...days.keys()].sort();
        const total = [...days.values()].reduce((sum, entries) => sum + entries.length, 0);
        ui.status.textContent = total + ' capture' + (total === 1 ? '' : 's') + ' across ' + available.length + ' day' + (available.length === 1 ? '' : 's') + ' in ' + monthLabel(month) + '.';
        if (state.latest) {
          ui.heading.textContent = 'Captures';
          ui.captures.replaceChildren();
          const prompt = document.createElement('p');
          prompt.textContent = 'Select a day to browse archived captures.';
          ui.captures.append(prompt);
          return;
        }
        if (version !== state.version) return;
        if (!available.length) {
          calendar.clear(false);
          ui.heading.textContent = 'Captures';
          showEmpty('No captures in this month.');
          return;
        }
        const day = days.has(desiredDay) ? desiredDay : available[available.length - 1];
        calendar.setDate(day, false, 'Y-m-d');
        showDay(day, desiredKey, push);
      } catch (error) {
        if (version !== state.version) return;
        ui.status.textContent = error.message;
        if (!state.latest) showEmpty('Could not load captures. Try Refresh.');
      }
    }

    function calendarMonth() {
      return calendar.currentYear + '-' + pad(calendar.currentMonth + 1);
    }

    function restoreLocation() {
      const params = new URLSearchParams(location.hash.slice(1));
      if (params.get('view') === 'latest') {
        chooseLatest(false);
        return;
      }
      const day = params.get('date');
      if (!day || !validDate(day)) return;
      state.latest = false;
      calendar.jumpToDate(localDate(day), false);
      showMonth(day.slice(0, 7), day, params.get('key'), false);
    }

    async function refresh() {
      ui.refresh.disabled = true;
      ui.status.textContent = 'Loading archive...';
      const params = new URLSearchParams(location.hash.slice(1));
      const desiredDay = params.get('date');
      const desiredKey = params.get('key');
      const latest = params.get('view') === 'latest';
      try {
        const root = await listPrefix(config.prefix, '/');
        state.months = root.directories.map(directory => directory.Key.slice(config.prefix.length)).filter(key => /^\d{4}-(0[1-9]|1[0-2])\/$/.test(key)).map(key => key.slice(0, -1)).sort();
        dataEpoch++;
        monthCache.clear();
        pending.clear();
        if (state.months.length) {
          const first = state.months[0], last = state.months[state.months.length - 1];
          const lastDay = localDate(last + '-01');
          lastDay.setMonth(lastDay.getMonth() + 1, 0);
          calendar.set({ minDate: localDate(first + '-01'), maxDate: lastDay });
          const month = desiredDay && validDate(desiredDay) && state.months.includes(desiredDay.slice(0, 7)) ? desiredDay.slice(0, 7) : last;
          calendar.jumpToDate(localDate(month + '-01'), false);
          await showMonth(month, desiredDay, desiredKey, false);
        } else {
          ui.status.textContent = 'No dated captures yet.';
          showEmpty('No dated captures yet.');
        }
        if (latest) chooseLatest(false);
      } catch (error) {
        ui.status.textContent = error.message;
        if (!state.latest) showEmpty('Could not load archive. Try Refresh or use Plain files.');
      } finally {
        ui.refresh.disabled = false;
      }
    }

    calendar = flatpickr(ui.date, {
      inline: true, appendTo: ui.calendar, dateFormat: 'Y-m-d', disableMobile: true,
      locale: { firstDayOfWeek: 1 },
      disable: [date => !(monthCache.get(dateKey(date).slice(0, 7))?.get(dateKey(date))?.length)],
      onChange: function (_, day) { if (day) showDay(day, null, true); },
      onMonthChange: function () { state.latest = false; showMonth(calendarMonth()); },
      onYearChange: function () { state.latest = false; showMonth(calendarMonth()); },
      onDayCreate: function (_, __, ___, dayElement) {
        const key = dateKey(dayElement.dateObj);
        const count = monthCache.get(key.slice(0, 7))?.get(key)?.length || 0;
        dayElement.title = key + ': ' + count + ' capture' + (count === 1 ? '' : 's');
        if (count) {
          dayElement.classList.add('has-captures');
          const badge = document.createElement('span');
          badge.className = 'capture-count';
          badge.textContent = count;
          dayElement.append(badge);
        }
      }
    });
    ui.latest.addEventListener('click', () => chooseLatest(true));
    ui.refresh.addEventListener('click', refresh);
    ui.earlier.addEventListener('click', function () {
      const index = state.captures.findIndex(capture => capture.key === state.key);
      if (index >= 0 && state.captures[index + 1]) chooseCapture(state.captures[index + 1], true);
    });
    ui.later.addEventListener('click', function () {
      const index = state.captures.findIndex(capture => capture.key === state.key);
      if (index > 0) chooseCapture(state.captures[index - 1], true);
    });
    window.addEventListener('popstate', restoreLocation);
    refresh();
  });
}());
