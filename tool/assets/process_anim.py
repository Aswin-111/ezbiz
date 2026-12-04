#!/usr/bin/env python3
"""Turn the Grok blue-screen clips into silent animated WebP assets (design spec §12).

Usage (from the ezbiz/ folder; needs ffmpeg + ffprobe on PATH and Pillow):
    python tool/assets/process_anim.py ANIM-01 ANIM-04   # selected IDs (or 1 4, or splash)
    python tool/assets/process_anim.py --all
Options: --similarity / --blend override the chromakey values; --strict-fps forbids the
frame-rate fallback described below; --portrait / --square override a clip's crop shape;
--start S skips the first S seconds of the source (per-clip default in CLIPS).

Input : assets_src/anim/ANIM-xx_*.mp4
Output: assets/anim/<name>.webp        animated WebP with alpha, no audio
        assets/anim/<name>_poster.png  first frame (loops) / last frame (one-shots)

Pipeline: the key colour is the median of a top-left
background patch over all frames (away from the watermark corner); then ffmpeg (-an) crops
a centred square at 80 % of the shorter side (drops the watermark) - or, for clips marked
portrait (ANIM-02, a vertical clip), a centred 3:4 rectangle whose width is 80 % of the
frame width (shrunk if the frame is too short) - chromakeys, despills
blue, scales (lanczos) and resamples to 24 fps, piping raw RGBA frames to Python.
Loops are cut at the earliest frame (after >= 1.5 s) whose difference to frame 0 is within
LOOP_TOLERANCE of the best match (per-clip "speed" first compresses slow sources); one-shots end once the
frames have settled on the clip's final pose, which is then held for 0.5 s.
Frames are encoded with libwebp's animation encoder through Pillow, not ffmpeg's
libwebp_anim, because only Pillow exposes alpha_quality and per-frame durations - without
them the whole-subject clips came out 2-3x over budget.
Loop count: 0 = infinite for loops, 1 = play once for one-shots (the WebP ANIM chunk stores
the number of plays; Skia/Flutter play loop count 1 exactly once; ffmpeg's webp muxer uses
the same numbers: -loop 0 infinite, -loop 1 once).
Budget: quality is lowered step by step; if that is not enough the frame rate drops to 20,
then 16, then 12 fps (loud warning; disable with --strict-fps). The script exits 1 when a file is
still over budget, when the loop count/alpha flag is wrong, or when ffprobe finds any audio
stream in an output.
"""
import argparse
import io
import json
import math
import statistics
import struct
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageFilter, ImageStat

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "assets_src" / "anim"
OUT = ROOT / "assets" / "anim"

KB = 1024
# ID -> (output name, loops?, width px, budget bytes[, options]). Options:
#   shape: "square" (default, width x width) or "portrait" (3:4, width x width*4/3)
#   start: seconds skipped at the start of the source (drops a lead-in that leaves the crop)
#   similarity / blend: per-clip chromakey values (the command-line flags still win)
#   clean_haze: alpha threshold; alpha below it that is not within HAZE_REACH px of the solid
#          subject is dropped, e.g. a dim reflection of a glow, or a light ring that keys out
#          as grey noise (a light glow on blue cannot be recovered by a chroma key)
#   speed: playback speed-up applied before resampling to 24 fps. The Grok sources are 6 s of
#          slow motion (2-3x the spec's loop length); at 480 px every frame costs ~8-12 KB
#          (the whole subject moves, WebP has no inter-frame prediction), so a 6 s loop cannot
#          fit 400 KB. Speeding up to the spec's duration halves/thirds the frame count.
CLIPS = {
    "ANIM-01": ("splash", False, 480, 400 * KB),
    "ANIM-02": ("bill_saved", False, 360, 400 * KB, {"shape": "portrait"}),  # vertical source -> 360x480
    # The 8 s source opens with flaps/ribbons sweeping past the crop edges until ~4.1 s; from
    # 4.25 s it is the bow settling and the check badge popping on (~2.3 s + hold).
    "ANIM-03": ("order_placed", False, 480, 400 * KB, {"start": 4.25}),
    "ANIM-04": ("empty_cart", True, 480, 400 * KB, {"speed": 2.0}),  # 6 s float -> 3 s (spec ~3 s)
    # Matte teal printer body sits closer to the key than the glossy teal: 0.08 punched blotchy
    # holes in it; 0.05/0.03 keeps it solid and still clears the background (0.035 does not).
    # The button glow also reflects as a faint (alpha <= ~0.25) flickering blob below the printer.
    "ANIM-05": ("printing", True, 480, 400 * KB,
                {"speed": 2.0, "similarity": 0.05, "blend": 0.03, "clean_haze": 96}),
    "ANIM-06": ("searching", True, 480, 400 * KB, {"speed": 2.0}),  # 6 s -> 3 s (spec ~3 s)
    "ANIM-07": ("syncing", True, 192, 120 * KB, {"speed": 3.0}),  # 6 s spin -> 2 s (spec ~2 s)
    "ANIM-08": ("offline", True, 480, 400 * KB),
    # The "ring of warm light" keys out as a grainy grey-teal halo on the light UI. clean_haze
    # 129 only trims its faint grain (192 breaks the ring); the result was still rejected in
    # review (2026-12) - the app uses the IMG-03 still. Kept here for a regenerated source.
    "ANIM-09": ("waiting_approval", True, 480, 400 * KB, {"clean_haze": 129}),
}
# Retired slots: still processable when named explicitly, never by --all (the owner removed
# the order-placed screen, so its clip must not come back into the bundle by accident).
RETIRED = {"ANIM-03"}
FPS = 24
FALLBACK_FPS = (20, 16, 12)
CROP = 0.80  # square: fraction of the shorter side; portrait: fraction of the width
PORTRAIT = (3, 4)  # width : height of the portrait crop
QUALITIES = (70, 60, 50, 40)  # tried in order until the file fits the budget
LAST_RESORT_QUALITIES = (30, 25)  # only at the lowest frame rate, before giving up
ALPHA_QUALITY = 50
MIN_LOOP_S = 1.5
LOOP_TOLERANCE = 0.2  # the shortest loop within this of the best match wins (fewer frames)
HOLD_S = 0.5
SETTLE_DIFF = 0.25  # mean 0-255 difference (96 px analysis frames) that counts as "still"
ANALYSIS_PX = 96
HAZE_REACH = 5  # clean_haze: px (odd) around the solid subject that are always kept
CHOKE_MIN_PX = 320  # outputs at least this big get a 1 px matte choke
# Chromakey thresholds (YUV chroma distance). The spec suggests 0.16/0.06, but measured on the
# real clips the brand teal (#0BAE98) sits only ~0.18 from the blue key, so 0.16+0.06 made the
# teal parts half transparent. 0.08/0.05 still clears the drifting background (<= ~0.04).
SIMILARITY = 0.08
BLEND = 0.05


def fail(msg):
    print(f"ERROR: {msg}", file=sys.stderr)
    sys.exit(1)


def run(cmd, binary=False):
    if cmd[0] == "ffmpeg":
        cmd = [cmd[0], "-nostdin", *cmd[1:]]
    res = subprocess.run(cmd, capture_output=True, stdin=subprocess.DEVNULL)
    if res.returncode != 0:
        fail(f"command failed: {' '.join(map(str, cmd))}\n{res.stderr.decode(errors='replace')[-2000:]}")
    return res.stdout if binary else res.stdout.decode()


def probe_size(path):
    info = json.loads(run(["ffprobe", "-v", "error", "-select_streams", "v:0",
                           "-show_entries", "stream=width,height", "-of", "json", str(path)]))
    s = info["streams"][0]
    return s["width"], s["height"]


def sample_key(path, w, h):
    """Median colour of a 32x32 background patch near the top-left corner, over all frames."""
    s = 32
    x, y = int(w * 0.08), int(h * 0.08)
    raw = run(["ffmpeg", "-v", "error", "-i", str(path), "-an", "-vf",
               f"crop={s}:{s}:{x}:{y},scale=1:1:flags=area", "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
              binary=True)
    px = [raw[i:i + 3] for i in range(0, len(raw) - 2, 3)]
    key = tuple(int(statistics.median(p[c] for p in px)) for c in range(3))
    drift = max(max(p[c] for p in px) - min(p[c] for p in px) for c in range(3))
    if not (key[2] > key[0] + 60 and key[2] > key[1] + 40):
        fail(f"sampled key colour {key} does not look like a blue screen")
    return key, drift


def crop_box(w, h, shape):
    """Centred crop (cw, ch, x, y) in source pixels, even sizes."""
    if shape == "portrait":
        pw, ph = PORTRAIT
        cw = min(w * CROP, h * CROP * pw / ph)
        ch = cw * ph / pw
    else:
        cw = ch = min(w, h) * CROP
    cw, ch = int(cw) // 2 * 2, int(ch) // 2 * 2
    return cw, ch, (w - cw) // 2, (h - ch) // 2


def out_size(size, shape):
    """(width, height) of the output frames."""
    if shape == "portrait":
        pw, ph = PORTRAIT
        return size, size * ph // pw
    return size, size


def filter_chain(w, h, key, dims, shape, similarity, blend, speed=1.0):
    cw, ch, x, y = crop_box(w, h, shape)
    ow, oh = dims
    hexkey = "0x%02X%02X%02X" % key
    # despill with mix=0 and blue=-1 clamps B to G only where B > G: removes blue spill
    # while leaving teal (G > B), amber and white untouched.
    return (f"crop={cw}:{ch}:{x}:{y},"
            f"chromakey={hexkey}:{similarity}:{blend},"
            f"despill=type=blue:mix=0:expand=0:red=0:green=0:blue=-1,"
            f"scale={ow}:{oh}:flags=lanczos,"
            + (f"setpts=PTS/{speed}," if speed != 1.0 else "")
            + f"fps={FPS},format=rgba")


def decode(path, chain, dims, start=0.0):
    """Run the ffmpeg chain (audio dropped) from `start` s and return RGBA frames of size dims."""
    seek = ["-ss", f"{start:.3f}"] if start else []
    raw = run(["ffmpeg", "-v", "error", *seek, "-i", str(path), "-an", "-sn", "-dn", "-vf", chain,
               "-f", "rawvideo", "-pix_fmt", "rgba", "-"], binary=True)
    n = dims[0] * dims[1] * 4
    frames = [Image.frombytes("RGBA", dims, raw[i:i + n]) for i in range(0, len(raw) - n + 1, n)]
    if min(dims) >= CHOKE_MIN_PX:
        for f in frames:  # choke the matte 1 px: drops the blue/teal-tinted blend pixels at edges
            f.putalpha(f.getchannel("A").filter(ImageFilter.MinFilter(3)))
    return frames


def clean_haze(frames, threshold):
    """Zero alpha < threshold that is not within HAZE_REACH px of the solid subject
    (alpha >= max(129, threshold))."""
    seed = max(129, threshold)
    for f in frames:
        a = f.getchannel("A")
        near = a.point(lambda v: 255 if v >= seed else 0).filter(ImageFilter.MaxFilter(HAZE_REACH))
        strong = a.point(lambda v: v if v >= threshold else 0)
        f.putalpha(ImageChops.lighter(ImageChops.multiply(a, near), strong))
    return frames


def on_grey(frames):
    grey = Image.new("RGBA", frames[0].size, (128, 128, 128, 255))
    return [Image.alpha_composite(grey, f).convert("RGB") for f in frames]


def diff(a, b):
    return sum(ImageStat.Stat(ImageChops.difference(a, b)).mean) / 3


def pick_length(frames, loops):
    """Number of 24 fps frames to keep (frames given composited on grey)."""
    n = len(frames)
    if loops:
        first = int(math.ceil(MIN_LOOP_S * FPS))
        if n <= first:
            fail(f"clip too short for a {MIN_LOOP_S}s loop ({n} frames)")
        scores = [(diff(frames[0], frames[k]), k) for k in range(first, n)]
        best = min(scores)[0]
        score, k = next((s, k) for s, k in scores if s <= best + LOOP_TOLERANCE)
        print(f"  loop point: frame {k} ({k / FPS:.2f}s), difference to frame 0 = {score:.2f}")
        return k  # frames 0..k-1; frame k ~= frame 0 so playback wraps seamlessly
    # One-shot: the motion has ended once every later frame is within SETTLE_DIFF of the
    # final frame (handles slow fade-outs that a frame-to-frame energy test misses).
    last = frames[-1]
    settled = [diff(f, last) <= SETTLE_DIFF for f in frames]
    end = n - 1
    while end > 0 and settled[end - 1]:
        end -= 1
    print(f"  motion ends at frame {end} ({end / FPS:.2f}s of {n / FPS:.2f}s); "
          f"then the final frame is held {HOLD_S}s")
    return end + 1


def timeline(frames, fps, loops, final=None):
    """Resample 24 fps frames to `fps`; return (frames, durations in ms).
    One-shots get `final` (the clip's settled last frame) appended and held HOLD_S."""
    total_ms = len(frames) * 1000 / FPS
    count = max(1, round(len(frames) * fps / FPS))
    idx = [min(len(frames) - 1, round(j * FPS / fps)) for j in range(count)]
    out = [frames[i] for i in idx]
    edges = [round(j * total_ms / count) for j in range(count + 1)]
    durs = [b - a for a, b in zip(edges, edges[1:])]
    if not loops:
        out.append(final)
        durs.append(int(HOLD_S * 1000))
    return out, durs


def encode(frames, durs, loops, quality):
    buf = io.BytesIO()
    frames[0].save(buf, "WEBP", save_all=True, append_images=frames[1:], duration=durs,
                   loop=0 if loops else 1, quality=quality, alpha_quality=ALPHA_QUALITY, method=4)
    return buf.getvalue()


def webp_info(data, name):
    """(loop_count, has_alpha, is_animated) from the RIFF header."""
    if data[:4] != b"RIFF" or data[8:12] != b"WEBP":
        fail(f"{name} is not a WebP file")
    loop, alpha, anim = None, False, False
    pos = 12
    while pos + 8 <= len(data):
        tag, size = data[pos:pos + 4], struct.unpack("<I", data[pos + 4:pos + 8])[0]
        body = data[pos + 8:pos + 8 + size]
        if tag == b"VP8X":
            alpha, anim = bool(body[0] & 0x10), bool(body[0] & 0x02)
        elif tag == b"ANIM":
            loop = struct.unpack("<H", body[4:6])[0]
            break
        pos += 8 + size + (size & 1)
    return loop, alpha, anim


def assert_silent(path):
    """ffprobe must read the file and list no audio stream."""
    streams = json.loads(run(["ffprobe", "-v", "error", "-show_entries", "stream=index,codec_type",
                              "-of", "json", str(path)])).get("streams", [])
    audio = [s for s in streams if s.get("codec_type") == "audio"]
    if audio:
        fail(f"{path.name} contains an audio stream: {audio}")
    return len(streams)


def resolve_id(raw):
    up = raw.upper()
    if up in CLIPS:
        return up
    if raw.isdigit() and f"ANIM-{int(raw):02d}" in CLIPS:
        return f"ANIM-{int(raw):02d}"
    for cid, (name, *_rest) in CLIPS.items():
        if raw.lower() == name:
            return cid
    fail(f"unknown clip {raw}")


def process(cid, similarity, blend, strict_fps, shape_override=None, start_override=None):
    name, loops, size, budget, *rest = CLIPS[cid]
    opts = rest[0] if rest else {}
    shape = shape_override or opts.get("shape", "square")
    start = opts.get("start", 0.0) if start_override is None else start_override
    speed = opts.get("speed", 1.0)
    similarity = opts.get("similarity", SIMILARITY) if similarity is None else similarity
    blend = opts.get("blend", BLEND) if blend is None else blend
    dims = out_size(size, shape)
    matches = sorted(SRC.glob(f"{cid}_*.mp4"))
    if not matches:
        fail(f"{cid}: no source {SRC}/{cid}_*.mp4")
    src = matches[0]
    w, h = probe_size(src)
    key, drift = sample_key(src, w, h)
    cw, ch, cx, cy = crop_box(w, h, shape)
    print(f"{cid} ({'loop' if loops else 'once'}, {shape} crop {cw}x{ch}+{cx}+{cy}): "
          f"{src.name} {w}x{h}" + (f" from {start:.2f}s" if start else "") + f", key #{'%02X%02X%02X' % key}"
          + (f", speed x{speed:g}" if speed != 1.0 else "")
          + (f" (background drifts by {drift})" if drift > 8 else ""))
    if drift > 40:
        print("  warning: the background colour changes a lot over the clip; check the key")

    small_dims = out_size(ANALYSIS_PX, shape)
    small = decode(src, filter_chain(w, h, key, small_dims, shape, similarity, blend, speed), small_dims, start)
    keep = pick_length(on_grey(small), loops)
    full = decode(src, filter_chain(w, h, key, dims, shape, similarity, blend, speed), dims, start)
    if opts.get("clean_haze"):
        clean_haze(full, opts["clean_haze"])
    frames, final = full[:keep], full[-1]

    data = None
    rates = (FPS,) + (() if strict_fps else FALLBACK_FPS)
    for fps in rates:
        seq, durs = timeline(frames, fps, loops, final)
        for q in QUALITIES + (LAST_RESORT_QUALITIES if fps == rates[-1] else ()):
            data = encode(seq, durs, loops, q)
            if len(data) <= budget:
                break
            print(f"  {fps} fps q={q}: {len(data) / KB:.0f} KB > {budget / KB:.0f} KB")
        if len(data) <= budget:
            break
    if len(data) > budget:
        fail(f"{name}.webp is {len(data) / KB:.0f} KB, over the {budget / KB:.0f} KB budget")
    if fps != FPS:
        print(f"  WARNING: budget only met by dropping to {fps} fps (spec asks for {FPS})")

    loop, alpha, anim = webp_info(data, f"{name}.webp")
    want = 0 if loops else 1
    if not anim or not alpha or loop != want:
        fail(f"{name}.webp: animated={anim} alpha={alpha} loop={loop} (expected loop {want})")
    OUT.mkdir(parents=True, exist_ok=True)
    dst = OUT / f"{name}.webp"
    dst.write_bytes(data)
    n_streams = assert_silent(dst)

    poster = OUT / f"{name}_poster.png"
    still = frames[0] if loops else final
    still.save(poster, optimize=True)
    hist = still.getchannel("A").histogram()
    partial, solid = sum(hist[16:240]), sum(hist[240:])
    if solid and partial / solid > 0.05:
        print(f"  warning: {partial / solid:.0%} of the subject is semi-transparent -"
              " the key may be eating subject colours (try a lower --similarity)")
    assert_silent(poster)
    print(f"  -> {dst.relative_to(ROOT).as_posix()}: {dims[0]}x{dims[1]}px, {len(seq)} frames @ {fps} fps, q={q}, "
          f"{len(data) / KB:.0f} KB, loop count {loop}, ffprobe: {n_streams} stream(s), no audio; "
          f"poster {poster.stat().st_size / KB:.0f} KB")


def main():
    sys.stdout.reconfigure(line_buffering=True)
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("ids", nargs="*", help="clip IDs: ANIM-01, 1 or splash")
    ap.add_argument("--all", action="store_true", help="process every clip")
    ap.add_argument("--similarity", type=float, help=f"chromakey similarity (default: per clip, else {SIMILARITY})")
    ap.add_argument("--blend", type=float, help=f"chromakey blend (default: per clip, else {BLEND})")
    ap.add_argument("--strict-fps", action="store_true", help=f"never drop below {FPS} fps to meet the budget")
    shp = ap.add_mutually_exclusive_group()
    shp.add_argument("--portrait", dest="shape", action="store_const", const="portrait",
                     help="force a centred 3:4 portrait crop (width x width*4/3 output)")
    shp.add_argument("--square", dest="shape", action="store_const", const="square",
                     help="force the centred square crop")
    ap.add_argument("--start", type=float, help="seconds to skip at the start of the source (overrides the clip's default)")
    args = ap.parse_args()
    ids = [c for c in CLIPS if c not in RETIRED] if args.all else [resolve_id(r) for r in args.ids]
    if not ids:
        ap.error("give clip IDs or --all")
    for cid in ids:
        process(cid, args.similarity, args.blend, args.strict_fps, args.shape, args.start)


if __name__ == "__main__":
    main()
