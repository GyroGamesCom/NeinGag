(function () {
  'use strict';

  var root = document.documentElement;
  var THEME_KEY = 'neingag-theme';

  function effectiveTheme() {
    var explicit = root.dataset.theme;
    if (explicit === 'light' || explicit === 'dark') return explicit;
    return window.matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light';
  }

  function syncThemeButton() {
    var btn = document.getElementById('theme-toggle');
    if (!btn) return;
    var next = effectiveTheme() === 'dark' ? 'light' : 'dark';
    btn.setAttribute('aria-label', 'Switch to ' + next + ' theme');
    btn.title = 'Switch to ' + next + ' theme';
  }

  var themeToggle = document.getElementById('theme-toggle');
  if (themeToggle) {
    syncThemeButton();
    themeToggle.addEventListener('click', function () {
      var next = effectiveTheme() === 'dark' ? 'light' : 'dark';
      root.dataset.theme = next;
      try {
        localStorage.setItem(THEME_KEY, next);
      } catch (e) {}
      syncThemeButton();
    });
    var media = window.matchMedia('(prefers-color-scheme: dark)');
    var onSchemeChange = function () {
      if (root.dataset.theme !== 'light' && root.dataset.theme !== 'dark') {
        syncThemeButton();
      }
    };
    if (media.addEventListener) media.addEventListener('change', onSchemeChange);
    else if (media.addListener) media.addListener(onSchemeChange);
  }

  // Mobile navigation
  var navToggle = document.getElementById('nav-toggle');
  var navLinks = document.getElementById('nav-links');
  if (navToggle && navLinks) {
    function closeNav() {
      navLinks.classList.remove('open');
      navToggle.setAttribute('aria-expanded', 'false');
      navToggle.setAttribute('aria-label', 'Open menu');
    }

    navToggle.addEventListener('click', function () {
      var open = navLinks.classList.toggle('open');
      navToggle.setAttribute('aria-expanded', String(open));
      navToggle.setAttribute('aria-label', open ? 'Close menu' : 'Open menu');
    });

    navLinks.querySelectorAll('a').forEach(function (link) {
      link.addEventListener('click', closeNav);
    });

    document.addEventListener('click', function (event) {
      if (!navLinks.classList.contains('open')) return;
      if (!navLinks.contains(event.target) && !navToggle.contains(event.target)) {
        closeNav();
      }
    });

    document.addEventListener('keydown', function (event) {
      if (event.key === 'Escape') closeNav();
    });
  }

  // Sticky header border
  var header = document.querySelector('.site-header');
  if (header) {
    var onScroll = function () {
      header.classList.toggle('scrolled', window.scrollY > 4);
    };
    onScroll();
    window.addEventListener('scroll', onScroll, { passive: true });
  }

  // Footer year
  document.querySelectorAll('[data-year]').forEach(function (el) {
    el.textContent = String(new Date().getFullYear());
  });

  // Scroll reveal
  var revealEls = document.querySelectorAll('.reveal');
  if ('IntersectionObserver' in window && revealEls.length) {
    var observer = new IntersectionObserver(function (entries) {
      entries.forEach(function (entry) {
        if (entry.isIntersecting) {
          entry.target.classList.add('visible');
          observer.unobserve(entry.target);
        }
      });
    }, { rootMargin: '0px 0px -8% 0px', threshold: 0.08 });

    revealEls.forEach(function (el, index) {
      el.style.transitionDelay = (index % 4) * 55 + 'ms';
      observer.observe(el);
    });
  } else {
    revealEls.forEach(function (el) {
      el.classList.add('visible');
    });
  }

  // Feature explorer tabs
  var featureTabs = Array.prototype.slice.call(document.querySelectorAll('.feature-tab'));
  var featurePanels = Array.prototype.slice.call(document.querySelectorAll('.feature-panel'));
  if (featureTabs.length && featureTabs.length === featurePanels.length) {
    var selectFeature = function (index, moveFocus) {
      var next = (index + featureTabs.length) % featureTabs.length;
      featureTabs.forEach(function (tab, i) {
        var active = i === next;
        tab.classList.toggle('is-active', active);
        tab.setAttribute('aria-selected', String(active));
        tab.tabIndex = active ? 0 : -1;
      });
      featurePanels.forEach(function (panel, i) {
        var active = i === next;
        panel.classList.toggle('is-active', active);
        if (active) panel.removeAttribute('hidden');
        else panel.setAttribute('hidden', '');
      });
      var activeTab = featureTabs[next];
      if (moveFocus) activeTab.focus();
      if (activeTab.scrollIntoView) {
        activeTab.scrollIntoView({ block: 'nearest', inline: 'nearest' });
      }
    };

    featureTabs.forEach(function (tab, index) {
      tab.addEventListener('click', function () {
        selectFeature(index, false);
      });
      tab.addEventListener('keydown', function (event) {
        var target = null;
        if (event.key === 'ArrowDown' || event.key === 'ArrowRight') target = index + 1;
        else if (event.key === 'ArrowUp' || event.key === 'ArrowLeft') target = index - 1;
        else if (event.key === 'Home') target = 0;
        else if (event.key === 'End') target = featureTabs.length - 1;
        if (target === null) return;
        event.preventDefault();
        selectFeature(target, true);
      });
    });
  }

  // Lightbox gallery
  var shots = Array.prototype.slice.call(document.querySelectorAll('.shot'));
  var lightbox = document.getElementById('lightbox');
  var lightboxImg = document.getElementById('lightbox-img');
  var lightboxCaption = document.getElementById('lightbox-caption');
  var lightboxClose = document.getElementById('lightbox-close');
  var lightboxPrev = document.getElementById('lightbox-prev');
  var lightboxNext = document.getElementById('lightbox-next');
  var currentShot = 0;
  var lastFocused = null;

  function showShot(index) {
    if (!shots.length) return;
    currentShot = (index + shots.length) % shots.length;
    var shot = shots[currentShot];
    var img = shot.querySelector('img');
    lightboxImg.src = shot.dataset.full || (img ? img.src : '');
    lightboxImg.alt = img ? (img.alt || '') : '';
    lightboxCaption.textContent = shot.dataset.caption || '';
  }

  function openLightbox(index) {
    if (!lightbox) return;
    lastFocused = document.activeElement;
    showShot(index);
    lightbox.hidden = false;
    document.body.style.overflow = 'hidden';
    if (lightboxClose) lightboxClose.focus();
  }

  function closeLightbox() {
    if (!lightbox || lightbox.hidden) return;
    lightbox.hidden = true;
    lightboxImg.src = '';
    document.body.style.overflow = '';
    if (lastFocused && typeof lastFocused.focus === 'function') lastFocused.focus();
  }

  shots.forEach(function (shot, index) {
    shot.addEventListener('click', function () {
      openLightbox(index);
    });
  });

  if (lightbox) {
    if (lightboxClose) lightboxClose.addEventListener('click', closeLightbox);
    if (lightboxPrev) lightboxPrev.addEventListener('click', function () { showShot(currentShot - 1); });
    if (lightboxNext) lightboxNext.addEventListener('click', function () { showShot(currentShot + 1); });

    lightbox.addEventListener('click', function (event) {
      if (event.target === lightbox) closeLightbox();
    });

    document.addEventListener('keydown', function (event) {
      if (lightbox.hidden) return;
      if (event.key === 'Escape') closeLightbox();
      else if (event.key === 'ArrowLeft') showShot(currentShot - 1);
      else if (event.key === 'ArrowRight') showShot(currentShot + 1);
      else if (event.key === 'Tab') {
        // Keep focus inside the dialog's controls.
        var focusables = [lightboxClose, lightboxPrev, lightboxNext].filter(Boolean);
        var first = focusables[0];
        var last = focusables[focusables.length - 1];
        if (event.shiftKey && document.activeElement === first) {
          event.preventDefault();
          last.focus();
        } else if (!event.shiftKey && document.activeElement === last) {
          event.preventDefault();
          first.focus();
        }
      }
    });
  }

  // Keep download links in sync with the latest GitHub release.
  // Falls back silently to the static links in index.html.
  function formatSize(bytes) {
    if (!bytes || typeof bytes !== 'number') return '';
    var mb = bytes / (1024 * 1024);
    if (mb >= 1) return Math.round(mb) + ' MB';
    return Math.max(1, Math.round(bytes / 1024)) + ' KB';
  }

  fetch('https://api.github.com/repos/GyroGamesCom/NeinGag/releases/latest', {
    headers: { Accept: 'application/vnd.github+json' }
  })
    .then(function (response) {
      if (!response.ok) throw new Error('GitHub API ' + response.status);
      return response.json();
    })
    .then(function (release) {
      if (!release || !release.tag_name || !Array.isArray(release.assets)) return;

      var tag = release.tag_name;
      document.querySelectorAll('[data-release-version]').forEach(function (el) {
        el.textContent = tag;
      });
      document.querySelectorAll('[data-release-label]').forEach(function (el) {
        el.textContent = 'release ' + tag;
      });

      document.querySelectorAll('[data-release-asset]').forEach(function (link) {
        var suffix = link.getAttribute('data-release-asset');
        var asset = release.assets.find(function (candidate) {
          return typeof candidate.name === 'string' &&
            candidate.name.toLowerCase().slice(-suffix.length) === suffix.toLowerCase();
        });
        if (!asset) return;
        if (asset.browser_download_url) link.href = asset.browser_download_url;
        var sizeEl = link.querySelector('.size');
        if (sizeEl && asset.name.endsWith('.apk')) {
          var formatted = formatSize(asset.size);
          if (formatted) sizeEl.textContent = formatted;
        }
        if (sizeEl && asset.name.endsWith('.ipa')) {
          var ipaSize = formatSize(asset.size);
          if (ipaSize) sizeEl.textContent = ipaSize;
        }
      });
    })
    .catch(function () {
      // Offline or rate-limited: the static v1.5.0 links remain usable.
    });
})();
