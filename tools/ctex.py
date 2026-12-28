"""Read and write Godot 4 .ctex files holding one lossless WebP/PNG image (no mipmaps)."""
import os, struct, subprocess
import numpy as np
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

def smaller(px, w, h, half_x, half_y, pick):
    """Halve either axis of RGBA8 pixels. pick = 0: box filter on premultiplied colour, for painted images. pick = 1: keep the most frequent pixel of
    each block. Needed for sprites whose red and blue values are indices into the game's palettes: a mean of two indices would be an unrelated colour."""
    if h > 256: # in strips: the work needs many times the memory of the picture
        row = w * 4; h = h >> half_y << half_y
        return b"".join(smaller(px[y * row:(y + 256) * row], w, min(256, h - y), half_x, half_y, pick) for y in range(0, h, 256))
    nw, nh = w >> half_x, h >> half_y; px = np.frombuffer(px, np.uint8, h * w * 4).reshape(h, w, 4)
    p = np.stack([px[j:nh << half_y:1 << half_y, i:nw << half_x:1 << half_x] for j in range(half_y + 1) for i in range(half_x + 1)]); n = len(p)
    seen = p[..., 3] != 0
    if pick:
        same = lambda i, j: (p[i] == p[j]).all(-1) | ~(seen[i] | seen[j])
        votes = np.stack([2 * sum(same(i, j).astype(np.int8) for j in range(n)) + seen[i] for i in range(n)])  # on a tie a visible pixel wins, so thin lines survive
        return np.take_along_axis(p, votes.argmax(0)[None, ..., None], 0)[0].tobytes()
    p = p.astype(np.uint32); a = p[..., 3].sum(0); c = (p[..., :3] * p[..., 3:]).sum(0)
    return np.dstack([(c + a[..., None] // 2) // np.maximum(a, 1)[..., None], (a + n // 2) // n]).astype(np.uint8).tobytes()

def halve(d, half_x, half_y, pick):
    """Store a smaller image and keep the logical size, as Godot's own import size limit does: regions, frame
    sizes and get_size() stay the same."""
    w, h, kind, iw, ih, mips, fmt = header(d); assert (w, h) == (iw, ih)
    _, _, px = decode(d); nw, nh = iw >> half_x, ih >> half_y
    webp = ff(["-f", "rawvideo", "-pix_fmt", "rgba", "-s", f"{nw}x{nh}", "-i", "pipe:0", "-c:v", "libwebp", "-lossless", "1", "-f", "webp", "pipe:1"], smaller(px, iw, ih, half_x, half_y, pick))
    return d[:36] + struct.pack("<IHHIII", 2, nw, nh, 0, fmt, len(webp)) + webp
