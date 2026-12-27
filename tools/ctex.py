"""Read and write Godot 4 .ctex files holding one lossless WebP/PNG image (no mipmaps)."""
import os, struct, subprocess
FF = os.environ.get("FFMPEG", "ffmpeg")

def header(d):
    """(logical w, logical h, data format, image w, image h, mipmaps, pixel format)"""
    assert d[:4] == b"GST2"
    w, h = struct.unpack_from("<2I", d, 8); return (w, h) + struct.unpack_from("<IHHII", d, 36)

def ff(args, data, n=None):
    r = subprocess.run([FF, "-v", "error", *args], input=data, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if r.returncode or not r.stdout or (n and len(r.stdout) != n): raise RuntimeError(f"ffmpeg: {r.returncode} {len(r.stdout)} {r.stderr[:300]!r}")
    return r.stdout

def decode(d):
    """RGBA8 pixels of the stored image"""
    w, h, kind, iw, ih, mips, fmt = header(d)
    if kind not in (1, 2) or mips: raise ValueError("unsupported texture layout")
    n, = struct.unpack_from("<I", d, 52)
    return iw, ih, ff(["-f", "webp_pipe" if kind == 2 else "png_pipe", "-i", "pipe:0", "-f", "rawvideo", "-pix_fmt", "rgba", "pipe:1"], d[56:56 + n], iw * ih * 4)

def halve(d, half_x, half_y, pick, lib):
    """Store a smaller image and keep the logical size, as Godot's own import size limit does: regions, frame
    sizes and get_size() stay the same."""
    w, h, kind, iw, ih, mips, fmt = header(d); assert (w, h) == (iw, ih)
    _, _, px = decode(d); nw, nh = iw >> half_x, ih >> half_y
    import ctypes
    out = ctypes.create_string_buffer(nw * nh * 4); lib.halve(px, iw, ih, half_x, half_y, pick, out)
    webp = ff(["-f", "rawvideo", "-pix_fmt", "rgba", "-s", f"{nw}x{nh}", "-i", "pipe:0", "-c:v", "libwebp", "-lossless", "1", "-f", "webp", "pipe:1"], out.raw)
    return d[:36] + struct.pack("<IHHIII", 2, nw, nh, 0, fmt, len(webp)) + webp
