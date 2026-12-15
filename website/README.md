# NeinGag website

This folder is the static project site for NeinGag, deployed to GitHub Pages at
<https://gyrogamescom.github.io/NeinGag/> by
[`.github/workflows/pages.yml`](../.github/workflows/pages.yml).

## Editing

Everything is plain HTML, CSS and JavaScript with no build step:

- `index.html` — content and metadata
- `styles.css` — light/dark themes and responsive layout
- `app.js` — theme toggle, mobile menu, screenshot lightbox, scroll reveals and
  latest-release download links (via the GitHub Releases API, with static
  fallback links)
- `assets/` — copies of the app icon, screenshots and feature tour from the
  repository root

The `__ASSET_VERSION__` placeholders on `styles.css` and `app.js` are replaced
with the commit SHA during deployment so browsers do not keep serving cached
CSS/JS for up to 10 minutes after an update.

Download links point at the latest GitHub release automatically; if JavaScript
or the GitHub API is unavailable, the static `v1.3.0` links in `index.html` are
used instead.

## Preview locally

```bash
cd website
python3 -m http.server 8000
# open http://localhost:8000/
```

## Deploying

Push changes that touch `website/**` (or `.github/workflows/pages.yml`) to
`master`, or run the **Pages** workflow manually from the Actions tab. Pages is
configured with **Source: GitHub Actions** (`build_type: workflow`).
