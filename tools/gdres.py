"""Read/write the few Godot 4 binary resource shapes used by audio streams (format 6, uncompressed)."""
import struct
U = struct.Struct("<I")
def pad(n): return -n % 4
class Res:
    def __init__(s, d):
        assert d[:4] == b"RSRC"; s.d = d; s.o = 4
        be, r64, s.vmaj, s.vmin, s.fmt = s.u(), s.u(), s.u(), s.u(), s.u(); assert not be
        s.type = s.st(); s.o += 8; s.flags = s.u(); s.uid_etc = d[s.o:s.o+8+44]; s.o += 52
        s.head_end = s.o
        s.names = [s.st() for _ in range(s.u())]
        s.next = s.u(); assert s.next == 0, "external resources not supported"
        s.ints = []
        for _ in range(s.u()): p = s.st(); s.ints.append((p, struct.unpack_from("<Q", d, s.o)[0])); s.o += 8
        s.objs = []
        for p, off in s.ints:
            s.o = off; t = s.st(); s.objs.append([p, t, [(s.u(), s.var()) for _ in range(s.u())]])
    def u(s): v, = U.unpack_from(s.d, s.o); s.o += 4; return v
    def st(s): n = s.u(); v = s.d[s.o:s.o+n]; s.o += n; return v
    def var(s):
        t = s.u(); d = s.d
        if t == 1: return (t, None)
        if t in (2, 3): return (t, struct.unpack("<i", struct.pack("<I", s.u()))[0])
        if t == 4: v = struct.unpack_from("<f", d, s.o)[0]; s.o += 4; return (t, v)
        if t == 40: v = struct.unpack_from("<q", d, s.o)[0]; s.o += 8; return (t, v)
        if t == 41: v = struct.unpack_from("<d", d, s.o)[0]; s.o += 8; return (t, v)
        if t == 5: return (t, s.st())
        if t == 24: k = s.u(); return (t, (k, s.u() if k in (2, 3) else None))
        if t == 30: return (t, [s.var() for _ in range(s.u() & 0x7fffffff)])
        if t == 31: n = s.u(); v = d[s.o:s.o+n]; s.o += n + pad(n); return (t, v)
        if t == 48: n = s.u(); v = list(struct.unpack_from(f"<{n}q", d, s.o)); s.o += 8*n; return (t, v)
        raise ValueError(f"variant {t}")
    def get(s, i, name, default=None):
        for k, v in s.objs[i][2]:
            if s.names[k].rstrip(b"\0") == name.encode(): return v[1]
        return default
    def set(s, i, name, t, val):
        k = [n.rstrip(b"\0") for n in s.names].index(name.encode()); P = s.objs[i][2]
        for j, (a, _) in enumerate(P):
            if a == k: P[j] = (k, (t, val)); return
        P.append((k, (t, val)))
    @staticmethod
    def ev(v):
        t, x = v; h = U.pack(t)
        if t == 1: return h
        if t in (2, 3): return h + struct.pack("<i", x)
        if t == 4: return h + struct.pack("<f", x)
        if t == 40: return h + struct.pack("<q", x)
        if t == 41: return h + struct.pack("<d", x)
        if t == 5: return h + U.pack(len(x)) + x
        if t == 24: return h + U.pack(x[0]) + (U.pack(x[1]) if x[1] is not None else b"")
        if t == 30: return h + U.pack(len(x)) + b"".join(map(Res.ev, x))
        if t == 31: return h + U.pack(len(x)) + x + b"\0" * pad(len(x))
        if t == 48: return h + U.pack(len(x)) + struct.pack(f"<{len(x)}q", *x)
    def dump(s):
        S = lambda b: U.pack(len(b)) + b
        h = s.d[:s.head_end] + U.pack(len(s.names)) + b"".join(map(S, s.names)) + U.pack(0) + U.pack(len(s.objs))
        off = len(h) + sum(12 + len(p) for p, _, _ in s.objs); tab = b""; body = b""
        for p, t, props in s.objs:
            tab += S(p) + struct.pack("<Q", off + len(body))
            body += S(t) + U.pack(len(props)) + b"".join(U.pack(k) + s.ev(v) for k, v in props)
        return h + tab + body + b"RSRC"
