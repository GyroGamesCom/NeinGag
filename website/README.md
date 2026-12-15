# NeinGag website

This folder is the static project site for NeinGag, deployed to GitHub Pages at
<https://gyrogamescom.github.io/NeinGag/> by
[`.github/workflows/pages.yml`](../.github/workflows/pages.yml).

## Editing

Source files are plain HTML, CSS and JavaScript:

- `index.html` — content, SEO metadata and JSON-LD structured data
- `styles.css` — light/dark themes and responsive layout
- `app.js` — theme toggle, mobile menu, screenshot lightbox, scroll reveals,
  feature explorer and latest-release download links
- `robots.txt`, `sitemap.xml` — crawler and sitemap files
- `assets/` — rounded app icon, screenshots and feature tour
- `scripts/build.mjs` — stamps asset versions and minifies everything into
  `website/dist/` (HTML, CSS, JS and manifest)

The `__ASSET_VERSION__` placeholders are replaced with the commit SHA during the
build so browsers do not keep serving cached CSS/JS/favicon for up to 10 minutes
after an update.

## Build and preview locally

```bash
cd website
npm ci
npm run build -- --version dev
npm run preview
# open http://localhost:8000/
```

`npm run build` writes the minified site to `website/dist/`. Only that folder
is uploaded to GitHub Pages.

## Deploying

Push changes that touch `website/**` (or `.github/workflows/pages.yml`) to
`master`, or run the **Pages** workflow manually from the Actions tab. The
workflow installs the build dependencies, minifies the site into
`website/dist/`, and deploys that artifact. Pages is configured with
**Source: GitHub Actions** (`build_type: workflow`).

## SEO

The page includes a canonical URL, robots meta tags, Open Graph/Twitter cards,
JSON-LD (`WebSite`, `Organization`, `SoftwareApplication`, `FAQPage`),
`robots.txt` and `sitemap.xml`. After deploying, submit
<https://gyrogamescom.github.io/NeinGag/sitemap.xml> in Google Search Console
for the property so Google can index updates promptly.
