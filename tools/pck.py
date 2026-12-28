"""Minimal reader for unencrypted Godot 4 PCK format 2."""
import os, struct, threading
class Pck:
    def __init__(self, path):
        self.f = open(path, "rb"); self.lock = threading.Lock()
        h = self.f.read(20)
        assert h[:4] == b"GDPC"
        self.version = struct.unpack("<4I", h[4:])
        self.flags, self.base = struct.unpack("<IQ", self.f.read(12))
        self.f.read(64)
        n, = struct.unpack("<I", self.f.read(4))
        self.files = {}
        for _ in range(n):
            l, = struct.unpack("<I", self.f.read(4))
            p = self.f.read(l).rstrip(b"\0").decode()
            off, size = struct.unpack("<QQ", self.f.read(16))
            md5 = self.f.read(16)
            fl, = struct.unpack("<I", self.f.read(4))
            self.files[p] = (off, size, md5, fl)
    def read(self, p):
        off, size, _, _ = self.files[p]
        if hasattr(os, "pread"): return os.pread(self.f.fileno(), size, self.base + off)  # safe with threads
        with self.lock: self.f.seek(self.base + off); return self.f.read(size)  # Windows has no pread
