#!/usr/bin/env python3
"""Cut out the blue-screen illustrations and export Flutter WebP assets (design spec §11).

Usage (from the ezbiz/ folder):
    python tool/assets/process_generated.py IMG-02 IMG-03     # selected IDs
    python tool/assets/process_generated.py --all             # every source found
    python tool/assets/process_generated.py --all --debug DIR # also dump keyed PNGs

Input : assets_src/images/IMG-xx_*.png  (subject on a flat blue #0047BB-ish screen)
Output: assets/images/<name>.webp + 2.0x/<name>.webp + 3.0x/<name>.webp

Steps per cut-out: sample the key colour from a background pixel area (top-left),
pull a matte (distance from the key + "known foreground" projection on the edges,
so edge colours come from the subject and not from the blue), despill blue,
feather 1 px, trim, pad to a square with 6 % margin, export lossy WebP with alpha.
IMG-01 (optional texture, no blue screen) is exported as a plain 1080 px wide WebP, only
when the exact file assets_src/images/IMG-01_hero_texture.png exists (no glob guessing).
Fails (exit 1) when all files in assets/images/ together exceed 1.2 MB.
Pillow only (no numpy).
"""
import argparse
import statistics
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageFilter, ImageMath

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "assets_src" / "images"
OUT = ROOT / "assets" / "images"

EMPTY = (160, 320, 480)  # 1x / 2x / 3x
HERO = (280, 560, 840)
ASSETS = {  # ID -> (output name, sizes)
    "IMG-01": ("hero_texture", None),  # plain texture, handled separately
    "IMG-02": ("login", HERO),
    "IMG-03": ("device_approval", EMPTY),
    "IMG-04": ("empty_cart", EMPTY),
    "IMG-05": ("no_results", EMPTY),
    "IMG-06": ("offline", EMPTY),
    "IMG-07": ("insights_empty", EMPTY),
    "IMG-08": ("printer", EMPTY),
    "IMG-09": ("order_placed", EMPTY),
    "IMG-10": ("bill_saved", EMPTY),
    "IMG-11": ("no_customers", EMPTY),
}
# Retired slots: still processable when named explicitly, never by --all (the owner removed
# the order-placed screen, so its image must not come back into the bundle by accident).
RETIRED = {"IMG-09"}
BUDGET_BYTES = 1_200_000
QUALITY = 82  # lossy WebP quality for cut-outs
TEXTURE_QUALITY = 70
MARGIN = 0.06

# Matte thresholds, as RGB distance from the key colour.
T_BG = 38  # closer than this -> background (alpha 0)
T_FG = 80  # further than this -> solid subject (core)


def fail(msg):
    print(f"ERROR: {msg}", file=sys.stderr)
    sys.exit(1)


def _pixels(band):
    """Flat pixel list of a single-band image (Pillow 12+ and older)."""
    return list(getattr(band, "get_flattened_data", band.getdata)())


def sample_key(img):
    """Median colour of a patch in the top-left background area (away from watermark corners)."""
    w, h = img.size
    x0, y0, s = int(w * 0.02), int(h * 0.02), max(8, int(min(w, h) * 0.04))
    patch = img.crop((x0, y0, x0 + s, y0 + s))
    key = tuple(int(statistics.median(_pixels(ch))) for ch in patch.split())
    spread = max(max(_pixels(ch)) - min(_pixels(ch)) for ch in patch.split())
    if spread > 40:
        print(f"  warning: key sample area is not flat (spread {spread}); check the source")
    if not (key[2] > key[0] + 60 and key[2] > key[1] + 40):
        fail(f"sampled key colour {key} does not look like a blue screen")
    return key


def math(fn, **images):
    return ImageMath.lambda_eval(fn, **images)


def cut_out(img, key):
    """Return an RGBA image with the blue screen removed."""
    kr, kg, kb = key
    r, g, b = (c.convert("F") for c in img.split())

    # Distance from the key colour, as an 8-bit image.
    dist = math(
        lambda a: a["min"](((a["r"] - kr) ** 2 + (a["g"] - kg) ** 2 + (a["b"] - kb) ** 2) ** 0.5, 255.0),
        r=r, g=g, b=b,
    ).convert("L")

    # Core = surely subject (far from key), eroded 2 px so it never contains edge blends.
    core = dist.point(lambda v: 255 if v > T_FG else 0).filter(ImageFilter.MinFilter(5))

    # Bleed the core colours outwards (normalised blur) -> estimated subject colour S at the edges.
    black = Image.new("RGB", img.size, 0)
    num = Image.composite(img, black, core).filter(ImageFilter.GaussianBlur(3))
    den = core.filter(ImageFilter.GaussianBlur(3))
    den_f = den.convert("F")
    known = den.point(lambda v: 255 if v > 6 else 0)
    s_ch = [
        math(lambda a: a["min"](a["n"] * 255.0 / a["max"](a["d"], 1.0), 255.0), n=c.convert("F"), d=den_f)
        for c in num.split()
    ]
    sr, sg, sb = s_ch

    # Edge alpha: project C onto the line K->S (C = a*S + (1-a)*K).
    proj = math(
        lambda a: a["max"](a["min"](
            ((a["r"] - kr) * (a["sr"] - kr) + (a["g"] - kg) * (a["sg"] - kg) + (a["b"] - kb) * (a["sb"] - kb))
            / a["max"]((a["sr"] - kr) ** 2 + (a["sg"] - kg) ** 2 + (a["sb"] - kb) ** 2, 1.0),
            1.0), 0.0) * 255.0,
        r=r, g=g, b=b, sr=sr, sg=sg, sb=sb,
    ).convert("L")
    # Fallback alpha where no subject colour is known nearby: linear ramp on distance.
    lin = dist.point(lambda v: 0 if v <= T_BG else 255 if v >= T_FG else round(255 * (v - T_BG) / (T_FG - T_BG)))
    alpha = Image.composite(proj, lin, known)
    alpha = ImageChops.lighter(alpha, core)  # core is fully opaque
    alpha = Image.composite(alpha, Image.new("L", img.size, 0), dist.point(lambda v: 255 if v > T_BG else 0))

    # Colour: core keeps its pixels; edges take the bled subject colour; elsewhere despill (B <= max(R,G)).
    rr, gg, bb = img.split()
    despilled = Image.merge("RGB", (rr, gg, ImageChops.darker(bb, ImageChops.lighter(rr, gg))))
    bled = Image.merge("RGB", [c.convert("L") for c in s_ch])
    rgb = Image.composite(bled, despilled, known)
    rgb = Image.composite(img, rgb, core)

    # Feather 1 px without growing the matte into the background.
    alpha = ImageChops.darker(alpha, alpha.filter(ImageFilter.GaussianBlur(1)))
    out = rgb.convert("RGBA")
    out.putalpha(alpha)
    return out


def trim_and_pad(rgba):
    bbox = rgba.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
    if not bbox:
        fail("nothing left after keying (whole image matched the key colour)")
    sub = rgba.crop(bbox)
    w, h = sub.size
    side = int(round(max(w, h) / (1 - 2 * MARGIN)))
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    canvas.paste(sub, ((side - w) // 2, (side - h) // 2))
    return canvas


def save_webp(img, path, quality):
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, "WEBP", quality=quality, method=6, alpha_quality=90)
    return path.stat().st_size


IMG01_FILE = "IMG-01_hero_texture.png"  # exact name required for the optional texture


def find_source(asset_id):
    if asset_id == "IMG-01":  # only the exact, owner-approved file; never a near match
        exact = SRC / IMG01_FILE
        return exact if exact.is_file() else None
    matches = sorted(SRC.glob(f"{asset_id}_*.png"))
    return matches[0] if matches else None


def process(asset_id, debug_dir=None):
    name, sizes = ASSETS[asset_id]
    src = find_source(asset_id)
    if src is None:
        if asset_id == "IMG-01":
            # Glob only as a hint: near matches are reported, never processed.
            near = [m.name for m in sorted(SRC.glob("IMG-01_*.png"))]
            print(f"{asset_id}: skipped (optional) - expected the exact file "
                  f"{(SRC / IMG01_FILE).relative_to(ROOT).as_posix()} (rename the chosen texture, "
                  f"e.g. 'Translucent Teal Ribbon Waves.png', to that name)"
                  + (f"; found {', '.join(near)} - not used, rename it" if near else ""))
            return
        fail(f"{asset_id}: no source file {SRC}/{asset_id}_*.png")
    img = Image.open(src)

    if sizes is None:  # IMG-01: plain texture
        img = img.convert("RGB")
        h = round(img.height * 1080 / img.width)
        n = save_webp(img.resize((1080, h), Image.LANCZOS), OUT / f"{name}.webp", TEXTURE_QUALITY)
        print(f"{asset_id}: {name}.webp 1080x{h} {n / 1024:.1f} KB")
        return

    img = img.convert("RGB")
    key = sample_key(img)
    cut = trim_and_pad(cut_out(img, key))
    if debug_dir:
        Path(debug_dir).mkdir(parents=True, exist_ok=True)
        cut.save(Path(debug_dir) / f"{name}_keyed.png")
    if cut.width < sizes[-1]:
        print(f"  warning: cut-out is {cut.width}px, upscaling to {sizes[-1]}px for 3.0x")
    report = []
    for size, folder in zip(sizes, ("", "2.0x", "3.0x")):
        path = OUT / folder / f"{name}.webp" if folder else OUT / f"{name}.webp"
        n = save_webp(cut.resize((size, size), Image.LANCZOS), path, QUALITY)
        report.append(f"{size}px {n / 1024:.1f} KB")
    print(f"{asset_id}: key {key} -> {name}.webp  [{', '.join(report)}]")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("ids", nargs="*", help="asset IDs such as IMG-02 (or 2)")
    ap.add_argument("--all", action="store_true", help="process every ID")
    ap.add_argument("--debug", metavar="DIR", help="also write full-size keyed PNGs to DIR")
    args = ap.parse_args()
    if args.all:
        ids = [i for i in ASSETS if i not in RETIRED]
    else:
        ids = []
        for raw in args.ids:
            key = raw.upper() if raw.upper().startswith("IMG-") else f"IMG-{int(raw):02d}"
            if key not in ASSETS:
                fail(f"unknown asset ID {raw}")
            ids.append(key)
    if not ids:
        ap.error("give asset IDs or --all")

    for asset_id in ids:
        process(asset_id, args.debug)

    total = sum(p.stat().st_size for p in OUT.rglob("*") if p.is_file())
    print(f"assets/images total: {total / 1024:.1f} KB (budget {BUDGET_BYTES / 1024:.0f} KB)")
    if total > BUDGET_BYTES:
        fail("image budget exceeded")


if __name__ == "__main__":
    main()
