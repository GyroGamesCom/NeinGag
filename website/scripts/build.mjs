import { cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import CleanCSS from 'clean-css';
import { minify as minifyHtml } from 'html-minifier-terser';
import { minify as minifyJs } from 'terser';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const outDir = join(root, 'dist');

function parseArgs(argv) {
  const args = {};
  for (let i = 0; i < argv.length; i += 1) {
    if (argv[i] === '--version' && argv[i + 1]) {
      args.version = argv[i + 1];
      i += 1;
    }
  }
  return args;
}

const args = parseArgs(process.argv.slice(2));
const version = (args.version || process.env.ASSET_VERSION || Date.now().toString(36)).slice(0, 12);

function stamp(text) {
  return text.replaceAll('__ASSET_VERSION__', version);
}

function formatBytes(bytes) {
  return `${(bytes / 1024).toFixed(1)} kB`;
}

async function build() {
  rmSync(outDir, { recursive: true, force: true });
  mkdirSync(outDir, { recursive: true });

  // Static files that do not need transformation.
  for (const file of ['assets', 'favicon.ico', 'robots.txt', 'sitemap.xml', '.nojekyll']) {
    const source = join(root, file);
    if (existsSync(source)) cpSync(source, join(outDir, file), { recursive: true });
  }

  // Manifest (stamped + compact JSON).
  const manifestRaw = stamp(readFileSync(join(root, 'manifest.webmanifest'), 'utf8'));
  const manifest = JSON.parse(manifestRaw);
  const manifestOut = JSON.stringify(manifest);
  writeFileSync(join(outDir, 'manifest.webmanifest'), manifestOut);

  // CSS.
  const cssSource = readFileSync(join(root, 'styles.css'), 'utf8');
  const cssResult = new CleanCSS({ level: 2 }).minify(cssSource);
  if (cssResult.errors.length) {
    throw new Error(`CSS minify failed: ${cssResult.errors.join('; ')}`);
  }
  writeFileSync(join(outDir, 'styles.css'), cssResult.styles);

  // JavaScript.
  const jsSource = readFileSync(join(root, 'app.js'), 'utf8');
  const jsResult = await minifyJs(jsSource, {
    compress: { passes: 2 },
    mangle: true,
    format: { comments: false },
  });
  if (jsResult.error) throw jsResult.error;
  writeFileSync(join(outDir, 'app.js'), jsResult.code);

  // HTML (stamped + minified, including inline CSS/JS).
  const htmlSource = stamp(readFileSync(join(root, 'index.html'), 'utf8'));
  const htmlOut = await minifyHtml(htmlSource, {
    collapseWhitespace: true,
    conservativeCollapse: false,
    removeComments: true,
    removeRedundantAttributes: true,
    removeScriptTypeAttributes: true,
    removeStyleLinkTypeAttributes: true,
    useShortDoctype: true,
    minifyCSS: true,
    minifyJS: true,
    sortAttributes: false,
    keepClosingSlash: false,
  });
  writeFileSync(join(outDir, 'index.html'), htmlOut);

  const rows = [
    ['index.html', Buffer.byteLength(htmlSource), Buffer.byteLength(htmlOut)],
    ['styles.css', Buffer.byteLength(cssSource), Buffer.byteLength(cssResult.styles)],
    ['app.js', Buffer.byteLength(jsSource), Buffer.byteLength(jsResult.code)],
    ['manifest.webmanifest', Buffer.byteLength(manifestRaw), Buffer.byteLength(manifestOut)],
  ];

  console.log(`Built website v${version} into website/dist/`);
  for (const [name, before, after] of rows) {
    const saved = before === 0 ? 0 : Math.round((1 - after / before) * 100);
    console.log(`  ${name}: ${formatBytes(before)} -> ${formatBytes(after)} (-${saved}%)`);
  }
}

build().catch((error) => {
  console.error(error);
  process.exit(1);
});
