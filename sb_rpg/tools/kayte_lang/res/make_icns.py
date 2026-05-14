#!/usr/bin/env python3
"""
make_icns.py — Generate ValkyrieInterpreter.icns for macOS
Pure Python stdlib (no PIL/Pillow required).
Uses macOS built-in `iconutil` to package the final .icns.

Usage:
    python3 make_icns.py [output_dir]
    output_dir defaults to the directory containing this script (res/)
"""

import os
import sys
import struct
import zlib
import subprocess
import shutil

# ---------------------------------------------------------------------------
# Minimal PNG writer (stdlib only)
# ---------------------------------------------------------------------------

def _png_chunk(tag: bytes, data: bytes) -> bytes:
    crc = zlib.crc32(tag + data) & 0xFFFFFFFF
    return struct.pack('>I', len(data)) + tag + data + struct.pack('>I', crc)


def write_png(path: str, width: int, height: int, pixels: list):
    """
    Write an RGBA PNG.
    pixels: flat list of (r, g, b, a) tuples, row-major order.
    """
    ihdr = struct.pack('>IIBBBBB', width, height, 8, 6, 0, 0, 0)

    raw = bytearray()
    for y in range(height):
        raw.append(0)           # filter = None
        for x in range(width):
            r, g, b, a = pixels[y * width + x]
            raw.extend([r & 0xFF, g & 0xFF, b & 0xFF, a & 0xFF])

    idat = zlib.compress(bytes(raw), 6)

    with open(path, 'wb') as f:
        f.write(b'\x89PNG\r\n\x1a\n')
        f.write(_png_chunk(b'IHDR', ihdr))
        f.write(_png_chunk(b'IDAT', idat))
        f.write(_png_chunk(b'IEND', b''))


# ---------------------------------------------------------------------------
# Icon renderer  (Catppuccin Macchiato palette)
# ---------------------------------------------------------------------------
#
#  Design: dark rounded-rect, purple play-triangle, three blue debug lines.
#
#   ┌──────────────────────┐
#   │                      │
#   │   ▶  ────────        │
#   │      ────────        │
#   │      ────────        │
#   │                      │
#   └──────────────────────┘

BG   = (24,  25,  38, 255)   # #181926 crust
ACC  = (198, 160, 246, 255)  # #C6A0F6 mauve  — play triangle
LINE = (138, 173, 244, 255)  # #8AADF4 blue   — debug lines
EDGE = (36,  37,  52, 255)   # #242434 subtle border


def _sdf_rounded_rect(nx: float, ny: float,
                      half_w: float, half_h: float,
                      radius: float) -> float:
    """Signed distance to a centred axis-aligned rounded rectangle."""
    qx = abs(nx - 0.5) - half_w + radius
    qy = abs(ny - 0.5) - half_h + radius
    return (max(qx, 0.0)**2 + max(qy, 0.0)**2) ** 0.5 - radius


def _alpha(sdf: float, px_size: float) -> int:
    """Convert SDF value to 0-255 alpha with 1-pixel antialiasing."""
    t = sdf / px_size
    a = max(0.0, min(1.0, 0.5 - t))
    return int(a * 255 + 0.5)


def _blend(dst, src, src_a: int):
    """Alpha-composite src onto dst (both RGBA tuples)."""
    if src_a == 0:
        return dst
    if src_a == 255:
        return src
    t = src_a / 255.0
    return tuple(int(d + (s - d) * t) for d, s in zip(dst, src))


def render_icon(size: int) -> list:
    """Return flat list of (r,g,b,a) for a `size × size` icon."""
    px   = 1.0 / size          # one pixel in normalised coords
    aa   = px * 1.2            # antialiasing width

    # Rounded-rect geometry (normalised units, 0..1)
    pad    = 0.07
    hw     = 0.5 - pad         # half-width of rect
    hh     = 0.5 - pad         # half-height
    corner = 0.18              # corner radius

    # Play triangle (right-pointing, slightly left of centre)
    tri_cx  = 0.44             # horizontal centre of triangle
    tri_cy  = 0.50
    tri_hw  = 0.13             # half-width (horizontal reach from tip)
    tri_hh  = 0.17             # half-height

    # Debug lines
    line_x0   = 0.575
    line_x1   = 0.84
    line_ys   = [0.36, 0.50, 0.64]
    line_half = 0.028          # half-thickness

    out = []
    for y in range(size):
        ny = (y + 0.5) / size
        for x in range(size):
            nx = (x + 0.5) / size
            pixel = (0, 0, 0, 0)   # start transparent

            # 1. Background rounded rect
            sdf = _sdf_rounded_rect(nx, ny, hw, hh, corner) - 0
            bg_a = _alpha(sdf, aa)
            if bg_a > 0:
                pixel = _blend(pixel, BG, bg_a)

                # Thin inner border (1-2 px)
                border_sdf = abs(sdf + px * 1.5) - px * 1.5
                b_a = _alpha(border_sdf, aa)
                if b_a > 0:
                    pixel = _blend(pixel, EDGE, b_a)

                # 2. Play triangle
                lx = nx - (tri_cx - tri_hw)
                ly = ny - tri_cy
                if 0 <= lx <= tri_hw * 2:
                    slope_limit = (lx / (tri_hw * 2)) * tri_hh
                    if abs(ly) <= slope_limit:
                        pixel = _blend(pixel, ACC, 255)

                # 3. Horizontal debug lines
                if line_x0 <= nx <= line_x1:
                    for ly_center in line_ys:
                        if abs(ny - ly_center) <= line_half:
                            # Fade line alpha toward edges for nicer look
                            fade = 1.0 - abs(ny - ly_center) / line_half * 0.3
                            pixel = _blend(pixel, LINE, int(fade * 255))
                            break

            out.append(pixel)

    return out


# ---------------------------------------------------------------------------
# iconutil size table
# Required filenames: https://developer.apple.com/design/human-interface-guidelines/app-icons
# ---------------------------------------------------------------------------

ICONSET_ENTRIES = [
    # (logical_size, scale, pixel_size, filename)
    (16,  1,  16,   'icon_16x16.png'),
    (16,  2,  32,   'icon_16x16@2x.png'),
    (32,  1,  32,   'icon_32x32.png'),
    (32,  2,  64,   'icon_32x32@2x.png'),
    (128, 1, 128,   'icon_128x128.png'),
    (128, 2, 256,   'icon_128x128@2x.png'),
    (256, 1, 256,   'icon_256x256.png'),
    (256, 2, 512,   'icon_256x256@2x.png'),
    (512, 1, 512,   'icon_512x512.png'),
    (512, 2, 1024,  'icon_512x512@2x.png'),
]


def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__))
    icns_path      = os.path.join(out_dir, 'ValkyrieInterpreter.icns')
    iconset_dir    = os.path.join(out_dir, 'ValkyrieInterpreter.iconset')

    # Check iconutil is available (macOS only)
    if shutil.which('iconutil') is None:
        print('ERROR: iconutil not found — this script requires macOS.', file=sys.stderr)
        sys.exit(1)

    os.makedirs(iconset_dir, exist_ok=True)

    print(f'[make_icns] Rendering icon sizes...')
    rendered_cache = {}     # pixel_size → pixels list (avoid re-rendering duplicates)

    for _ls, _sc, px_size, filename in ICONSET_ENTRIES:
        if px_size not in rendered_cache:
            print(f'  rendering {px_size}×{px_size}...')
            rendered_cache[px_size] = render_icon(px_size)
        dest = os.path.join(iconset_dir, filename)
        write_png(dest, px_size, px_size, rendered_cache[px_size])
        print(f'  wrote {filename}')

    print(f'[make_icns] Running iconutil...')
    result = subprocess.run(
        ['iconutil', '-c', 'icns', iconset_dir, '-o', icns_path],
        capture_output=True, text=True
    )
    if result.returncode != 0:
        print(f'iconutil error:\n{result.stderr}', file=sys.stderr)
        sys.exit(result.returncode)

    shutil.rmtree(iconset_dir)
    print(f'[make_icns] Created: {icns_path}')


if __name__ == '__main__':
    main()