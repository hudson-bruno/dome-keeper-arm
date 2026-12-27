"""Re-encode every audio resource of the player's own pack into a cache directory.

Usage: audio.py <original.pck> <outdir> low|tiny [--rate 22050]
  low   mono at --rate; WAV samples become IMA ADPCM, Ogg Vorbis is re-encoded with ffmpeg (quality 0)
  tiny  THROWAWAY EXPERIMENT: 0.25 s of silence everywhere, the lower bound for any audio saving
Needs: build/ima (built from ima.c) and ffmpeg (set FFMPEG to override the command).
"""
import hashlib, os, struct, subprocess, sys, time
from concurrent.futures import ProcessPoolExecutor
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
from pck import Pck
from gdres import Res
IMA = os.path.join(HERE, "..", "build", "ima"); FF = os.environ.get("FFMPEG", "ffmpeg")
CRC = []
for i in range(256):
    r = i << 24
    for _ in range(8): r = (r << 1 ^ 0x04c11db7) & 0xffffffff if r & 0x80000000 else r << 1
    CRC.append(r)
def crc(b):
    c = 0
    for x in b: c = (c << 8 & 0xffffffff) ^ CRC[(c >> 24) ^ x]
    return c
def run(cmd, data):
    for attempt in range(4):
        r = subprocess.run(cmd, input=data, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        if r.returncode == 0 and r.stdout: return r.stdout
        time.sleep(0.5 * (attempt + 1))
    raise RuntimeError(f"{cmd[0]} failed ({r.returncode}): {r.stderr[:300]!r}")
def recode(data, infmt, rate, frames, enc):
    """Decode to mono PCM of an exact length, then encode; keeps loop lengths exact."""
    pcm = run([FF, "-v", "error", "-f", infmt, "-i", "pipe:0", "-map", "0:a", "-ac", "1", "-ar", str(rate), "-f", "s16le", "pipe:1"], data)
    if frames is not None:
        diff = len(pcm) // 2 - frames
        if abs(diff) > rate // 10: raise RuntimeError(f"decoded length is off by {diff} frames")
        pcm = pcm[:frames * 2] + b"\0" * (frames * 2 - len(pcm))
    return encode(pcm, rate, enc)
def encode(pcm, rate, enc): return run([FF, "-v", "error", "-f", "s16le", "-ar", str(rate), "-ac", "1", "-i", "pipe:0", "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", *enc, "pipe:1"], pcm)
VORBIS = ["-c:a", "libvorbis", "-q:a", "0", "-f", "ogg"]
def mux(pages, grans):
    """Godot packet pages -> Ogg bitstream."""
    out = []; seq = 0
    def page(segs, body, g, fl):
        nonlocal seq
        h = struct.pack("<4sBBqIIIB", b"OggS", 0, fl, g, 1, seq, 0, len(segs)) + bytes(segs); p = bytearray(h + body)
        p[22:26] = struct.pack("<I", crc(p)); out.append(bytes(p)); seq += 1
    for i, (pk, g) in enumerate(zip(pages, grans)):
        segs = []; body = b""
        for x in pk: segs += [255] * (len(x) // 255) + [len(x) % 255]; body += x
        pos = 0; cont = 0
        for a in range(0, max(1, len(segs)), 255):
            s = segs[a:a+255]; n = sum(s); last = a + 255 >= len(segs)
            fl = cont | (2 if seq == 0 else 0) | (4 if last and i == len(pages) - 1 else 0)
            page(s, body[pos:pos+n], g if last else -1, fl); pos += n; cont = 1 if s and s[-1] == 255 else 0
    return b"".join(out)
def demux(b):
    pages = []; grans = []; o = 0; part = b""
    while o < len(b):
        assert b[o:o+4] == b"OggS"; g, = struct.unpack_from("<q", b, o + 6); n = b[o+26]; segs = b[o+27:o+27+n]; o += 27 + n; pk = []
        for s in segs:
            part += b[o:o+s]; o += s
            if s < 255: pk.append(part); part = b""
        if pk: pages.append(pk); grans.append(g)
    return pages, grans
def sample(d, mode, rate):
    r = Res(d); g = lambda k, z=0: r.get(0, k, z)
    ir = g("mix_rate", 44100); ch = 2 if g("stereo", False) else 1; fmt = g("format"); data = g("data", b"")
    assert fmt in (0, 1), "unexpected sample format"
    frames = len(data) // (ch * (2 if fmt else 1)); orate = min(ir, rate); k = orate / ir
    n = max(2, round(frames * k))
    if mode == "tiny": n = orate // 4; data = b"\0" * 64
    out = run([IMA, str(fmt), str(ch), str(ir), str(orate), str(n)], data); r.set(0, "data", 31, out)
    r.set(0, "format", 3, 2); r.set(0, "mix_rate", 3, orate); r.set(0, "stereo", 2, 0)
    if g("loop_mode"):
        lb, le = (0, n) if mode == "tiny" else (min(round(g("loop_begin") * k), n - 2), min(round(g("loop_end") * k), n))
        r.set(0, "loop_begin", 3, lb); r.set(0, "loop_end", 3, le)
    return r.dump()
def ogg(d, mode, rate, tiny):
    r = Res(d); i = next(j for j, x in enumerate(r.objs) if x[1].startswith(b"OggPacketSequence"))
    if mode == "tiny": new = tiny
    else:
        pages = [[x[1] for x in pg[1]] for pg in r.get(i, "packet_data")]
        gp = r.get(i, "granule_positions"); sr0 = int(r.get(i, "sampling_rate")); orate = min(rate, sr0); want = round(gp[-1] * orate / sr0)
        new = recode(mux(pages, gp), "ogg", orate, want, VORBIS)
    pages, gr = demux(new)
    if mode != "tiny" and gr[-1] != want: raise RuntimeError(f"length {gr[-1]} != {want}")
    sr, = struct.unpack_from("<I", pages[0][0], 12)
    r.set(i, "packet_data", 30, [(30, [(31, x) for x in pg]) for pg in pages]); r.set(i, "granule_positions", 48, gr); r.set(i, "sampling_rate", 4, float(sr))
    return r.dump()
def one(j):
    src, k, out, mode, rate, tiny, tmp3 = j; f = os.path.join(out, hashlib.sha1(k.encode()).hexdigest()); d = Pck(src).read(k) if not os.path.exists(f) else None
    if d is None: return k, 0, os.path.getsize(f), None
    try:
        if k.endswith(".sample"): n = sample(d, mode, rate)
        elif k.endswith(".oggvorbisstr"): n = ogg(d, mode, rate, tiny)
        else:
            n = d  # MP3 re-encoding adds padding that would lengthen loops; the files total only 3 MB
            if tmp3: r = Res(d); r.set(0, "data", 31, tmp3); n = r.dump()
    except Exception as e: return k, len(d), 0, repr(e)
    with open(f + ".tmp", "wb") as h: h.write(n)
    os.replace(f + ".tmp", f); return k, len(d), len(n), None
def main():
    src, out, mode = sys.argv[1:4]; rate = int(sys.argv[sys.argv.index("--rate") + 1]) if "--rate" in sys.argv else 22050
    os.makedirs(out, exist_ok=True); p = Pck(src); sil = b"\0" * (rate // 4 * 2); tiny = tmp3 = None
    if mode == "tiny": tiny = encode(sil, rate, VORBIS); tmp3 = encode(sil, rate, ["-c:a", "libmp3lame", "-b:a", "24k", "-f", "mp3"])
    ks = sorted((k for k in p.files if k.endswith((".sample", ".oggvorbisstr", ".mp3str"))), key=lambda k: -p.files[k][1])
    with ProcessPoolExecutor(12) as ex: res = list(ex.map(one, [(src, k, out, mode, rate, tiny, tmp3) for k in ks]))
    for k, _, _, e in res:
        if e: print("FAILED", k, e)
    for x in (".sample", ".oggvorbisstr", ".mp3str"): print(f"{mode} {x}: {sum(k.endswith(x) for k in ks)} files, {sum(p.files[k][1] for k in ks if k.endswith(x)) / 1048576:.1f} -> {sum(r[2] for r in res if r[0].endswith(x)) / 1048576:.1f} MB")
    sys.exit(any(r[3] for r in res))
if __name__ == "__main__": main()
