#!/usr/bin/env python3
"""Generate the NeinGag "Nope cat" app icon sources (SVG).

Run:  python3 design/app-icon/gen_icon_sources.py design/app-icon/src
Then rasterize the SVGs (see design/app-icon/README.md).
"""
import os
import sys

OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "src")
os.makedirs(OUT, exist_ok=True)

# Each variant: background gradient, cat, features (eyes/mouth), nose, floor shadow.
VARIANTS = {
    "cream":    dict(bg=("#FFF8EE", "#F1E3CF"), cat="#1C1214", ink="#FFF4E8", nose="#E8352C", shadow=("#B89F84", 0.25)),
    "black":    dict(bg=("#2A242E", "#0F0D12"), cat="#FFF4E8", ink="#1C1214", nose="#FF6B61", shadow=("#000000", 0.45)),
    "red":      dict(bg=("#F4473B", "#C21F1A"), cat="#FFF4E8", ink="#1C1214", nose="#FF8E86", shadow=("#7A0E0B", 0.25)),
    "midnight": dict(bg=("#2A2550", "#14122B"), cat="#FF5A4E", ink="#14122B", nose="#FFD3CF", shadow=("#000000", 0.35)),
    # iOS 18 tinted appearance: grayscale, the system applies the tint.
    "tinted":   dict(bg=("#000000", "#000000"), cat="#FFFFFF", ink="#000000", nose="#8C8C8C", shadow=None),
}

CAT_CENTER = (512, 525)


def cat(v, mono=False):
    """The cat on a 1024 grid, centred near CAT_CENTER."""
    fg, ink, nose = v["cat"], v["ink"], v["nose"]
    out = []
    if v.get("shadow"):
        col, op = v["shadow"]
        out.append(f'<ellipse cx="512" cy="800" rx="250" ry="22" fill="{col}" opacity="{op}"/>')
    ear = 'stroke-width="56" stroke-linejoin="round"'
    out.append(f'<polygon points="300,470 318,250 470,360" fill="{fg}" stroke="{fg}" {ear}/>')
    out.append(f'<polygon points="724,470 706,250 554,360" fill="{fg}" stroke="{fg}" {ear}/>')
    out.append(f'<path d="M512,320 C700,320 772,420 772,560 C772,700 668,780 512,780 '
               f'C356,780 252,700 252,560 C252,420 324,320 512,320 Z" fill="{fg}"/>')
    for cx in (414, 610):  # heavy-lidded, unimpressed eyes
        out.append(f'<path d="M{cx-52},548 H{cx+52} A52,52 0 0 1 {cx-52},548 Z" fill="{ink}"/>')
    out.append(f'<path d="M494,622 H530 Q536,622 532,628 L516,644 Q512,648 508,644 L492,628 '
               f'Q488,622 494,622 Z" fill="{ink if mono else nose}"/>')
    out.append(f'<path d="M512,646 V664 M512,664 Q496,684 476,672 M512,664 Q528,684 548,672" fill="none" '
               f'stroke="{ink}" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>')
    return "".join(out)


def scaled(body, s):
    cx, cy = CAT_CENTER
    return f'<g transform="translate({cx} {cy}) scale({s}) translate({-cx} {-cy})">{body}</g>'


def doc(inner, defs=""):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">'
            f'<defs>{defs}</defs>{inner}</svg>')


def bg_grad(v, gid="bg"):
    t, b = v["bg"]
    return (f'<linearGradient id="{gid}" x1="0" y1="0" x2="0.35" y2="1">'
            f'<stop offset="0" stop-color="{t}"/><stop offset="1" stop-color="{b}"/></linearGradient>')


def write(name, svg):
    with open(os.path.join(OUT, name), "w") as f:
        f.write(svg)


for key, v in VARIANTS.items():
    # iOS: full-bleed square, the OS applies the mask.
    write(f"ios-{key}.svg", doc(f'<rect width="1024" height="1024" fill="url(#bg)"/>{scaled(cat(v), 1.05)}', bg_grad(v)))
    if key == "tinted":
        continue
    # Android adaptive foreground: 108dp canvas, cat inside the 66dp safe circle.
    write(f"android-fg-{key}.svg", doc(scaled(cat(v), 0.74)))
    # Legacy (API < 26) square and round icons.
    write(f"android-legacy-{key}.svg",
          doc(f'<rect x="64" y="64" width="896" height="896" rx="200" fill="url(#bg)"/>{scaled(cat(v), 0.86)}', bg_grad(v)))
    write(f"android-legacy-round-{key}.svg",
          doc(f'<circle cx="512" cy="512" r="448" fill="url(#bg)"/>{scaled(cat(v), 0.78)}', bg_grad(v)))

# The standalone red cat logo (in-app top bar, branding): features punched out
# so the cat sits on any background.
LOGO_RED = "#E5312B"
logo_mask = dict(cat="#FFFFFF", ink="#000000", nose="#000000", shadow=None)
write("logo-cat-red.svg", (
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="224 214 576 594" width="576" height="594">'
    '<defs><mask id="m" maskUnits="userSpaceOnUse" x="0" y="0" width="1024" height="1024">'
    f'<rect width="1024" height="1024" fill="#000"/>{cat(logo_mask, mono=True)}</mask></defs>'
    f'<g mask="url(#m)"><rect width="1024" height="1024" fill="{LOGO_RED}"/></g></svg>'))

# Android 13+ themed icon: alpha mask only; features punched out.
mono = dict(cat="#FFFFFF", ink="#000000", nose="#000000", shadow=None)
write("android-mono.svg", doc(
    f'<g mask="url(#m)"><rect width="1024" height="1024" fill="#FFFFFF"/></g>',
    f'<mask id="m" maskUnits="userSpaceOnUse" x="0" y="0" width="1024" height="1024">'
    f'<rect width="1024" height="1024" fill="#000"/>{scaled(cat(mono, mono=True), 0.74)}</mask>'))

# In-app picker previews (the "auto" one is split diagonally light/dark).
for key in ("red", "midnight", "cream", "black"):
    v = VARIANTS[key]
    write(f"preview-{key}.svg", doc(f'<rect width="1024" height="1024" fill="url(#bg)"/>{scaled(cat(v), 1.05)}', bg_grad(v)))
# Auto = red by day, midnight by night.
L, D = VARIANTS["red"], VARIANTS["midnight"]
write("preview-auto.svg", doc(
    f'<rect width="1024" height="1024" fill="url(#bgL)"/>{scaled(cat(L), 1.05)}'
    f'<g clip-path="url(#half)"><rect width="1024" height="1024" fill="url(#bgD)"/>{scaled(cat(D), 1.05)}</g>',
    bg_grad(L, "bgL") + bg_grad(D, "bgD") + '<clipPath id="half"><polygon points="1024,0 1024,1024 0,1024"/></clipPath>'))

print("\n".join(sorted(os.listdir(OUT))))
