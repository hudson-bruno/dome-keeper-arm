"""Small edits inside a compiled Godot 4.3 script (.gdc, token version 100) of the player's own copy: replace a few tokens, or put lines of ours before a place.
Anything that is not found exactly as often as expected stops the conversion.
A place is named by a few words of the script, or, so that no line of the game is quoted here, by "#number of tokens:checksum" (see checksum)."""
import hashlib, re, struct

NAMES = ["", "", "", "", "<", "<=", ">", ">=", "==", "!=", "and", "or", "not", "&&", "||", "!", "&", "|", "~", "^", "<<", ">>", "+", "-", "*", "**", "/", "%", "=", "+=", "-=",
         "*=", "**=", "/=", "%=", "<<=", ">>=", "&=", "|=", "^=", "if", "elif", "else", "for", "while", "break", "continue", "pass", "return", "match", "when", "as", "assert",
         "await", "breakpoint", "class", "class_name", "const", "enum", "extends", "func", "in", "is", "namespace", "preload", "self", "signal", "static", "super", "trait",
         "var", "void", "yield", "[", "]", "{", "}", "(", ")", ",", ";", ".", "..", ":", "$", "->", "_", "", "", "", "PI", "TAU", "INF", "NAN"]
KIND = {n: i for i, n in enumerate(NAMES) if n}; NAME, VALUE = 2, 3
WORDS = re.compile(r'\s*(?:("[^"]*")|(\d+\.\d+|\d+)|([A-Za-z_]\w*)|(<<=|>>=|\*\*=|\*\*|&&|\|\||->|\.\.|[<>=!+\-*/%&|^]=|<<|>>|[\[\](){},;.:$<>=!+\-*/%&|^~]))')

def u32(b, o): return struct.unpack_from("<I", b, o)[0]

class Script:
    def __init__(self, data):
        from compression import zstd
        assert data[:4] == b"GDSC" and u32(data, 4) == 100, "unknown script format"
        self.head = data[:8]; b = zstd.decompress(data[12:]) if u32(data, 8) else data[12:]
        names, values, lines, self.spare, tokens = struct.unpack_from("<5I", b); o = 20; self.names = []; self.values = []
        for _ in range(names):
            n = u32(b, o); self.names.append(bytes(x ^ 0xb6 for x in b[o+4:o+4+4*n]).decode("utf-32-le")); o += 4 + 4 * n
        for _ in range(values): n = self._size(b, o); self.values.append(b[o:o+n]); o += n
        at = [struct.unpack_from("<II", b, o + 8 * i) for i in range(2 * lines)]; o += 16 * lines
        self.lines = dict(at[:lines]); self.columns = dict(at[lines:]); self.tokens = []  # token number -> line, column; [kind, number of the name or value, line]
        for _ in range(tokens):
            if b[o] & 0x80: a = u32(b, o); self.tokens.append((a & 0x7f, a >> 8, u32(b, o + 4))); o += 8
            else: self.tokens.append((b[o], None, u32(b, o + 1))); o += 5
        self.rest = b[o:]

    @staticmethod
    def _size(b, o):
        """Length of one stored constant."""
        h = u32(b, o); kind = h & 0xffff; long = h >> 16 & 1
        if kind == 0: return 4
        if kind == 1: return 8
        if kind in (2, 3): return 12 if long else 8
        if kind in (4, 21): return 8 + (u32(b, o + 4) + 3 & ~3)
        if kind == 22:
            p = o + 16
            for _ in range((u32(b, o + 4) & 0x7fffffff) + u32(b, o + 8)): p += 4 + (u32(b, p) + 3 & ~3)
            return p - o
        raise ValueError("unknown constant %d" % kind)

    def data(self):
        out = [struct.pack("<5I", len(self.names), len(self.values), len(self.lines), self.spare, len(self.tokens))]
        for n in self.names: out.append(struct.pack("<I", len(n)) + bytes(x ^ 0xb6 for x in n.encode("utf-32-le")))
        out += self.values
        for table in (self.lines, self.columns): out += [struct.pack("<II", *i) for i in table.items()]
        for kind, number, line in self.tokens: out.append(struct.pack("<BI", kind, line) if number is None else struct.pack("<II", kind | 0x80 | number << 8, line))
        return self.head + struct.pack("<I", 0) + b"".join(out) + self.rest

    def _read(self, text, add):
        """Text to (kind, number) pairs. With add, new names and constants are stored; without it, None when the script does not know one of them."""
        out = []; o = 0; text = text.rstrip()
        while o < len(text):
            m = WORDS.match(text, o); assert m, "cannot read: " + text[o:]
            o = m.end(); string, number, word, sign = m.groups()
            if (word or sign) in KIND: out.append((KIND[word or sign], 0)); continue
            if word in ("true", "false"): kind, table, item = VALUE, self.values, struct.pack("<II", 1, word == "true")
            elif word: kind, table, item = NAME, self.names, word
            elif string: s = string[1:-1].encode(); kind, table, item = VALUE, self.values, struct.pack("<II", 4, len(s)) + s + b"\0" * (-len(s) % 4)
            elif "." in number:
                v = float(number); short = struct.unpack("<f", struct.pack("<f", v))[0] == v
                kind, table, item = VALUE, self.values, struct.pack("<If", 3, v) if short else struct.pack("<Id", 3 | 1 << 16, v)
            else: kind, table, item = VALUE, self.values, struct.pack("<Ii", 2, int(number))
            if item not in table:
                if not add: return None
                table.append(item)
            out.append((kind, table.index(item)))
        return out

    def _function(self, name):
        starts = sorted(self.lines)
        for i in starts:
            if self.tokens[i][0] == KIND["func"] and self.names[self.tokens[i + 1][1]] == name:
                return i, next((j for j in starts if j > i and self.columns[j] == 1), len(self.tokens))
        raise AssertionError("no function " + name)

    def checksum(self, i, n):
        """Stands for the n tokens from i on: names and constants by what they are, not by their number."""
        words = [self.names[number].encode() if kind == NAME else self.values[number] if kind == VALUE else b"" for kind, number, _ in self.tokens[i:i+n]]
        return hashlib.sha256(b"".join(struct.pack("<II", t[0], len(w)) + w for t, w in zip(self.tokens[i:i+n], words))).hexdigest()[:16]

    def _length(self, text): return int(text[1:].split(":")[0]) if text[0] == "#" else len(self._read(text, False))

    def find(self, text, func=None):
        if text[0] == "#":
            first, last = self._function(func) if func else (0, len(self.tokens)); n = self._length(text); want = text.split(":")[1]
            return [i for i in range(first, last - n + 1) if self.checksum(i, n) == want]
        want = self._read(text, False); first, last = self._function(func) if func else (0, len(self.tokens)); n = len(want or ())
        return [i for i in range(first, last - n + 1) if all(t[0] == w[0] and (t[1] == w[1] or w[0] not in (NAME, VALUE)) for t, w in zip(self.tokens[i:i+n], want))] if want else []

    def _put(self, first, last, new, starts, keep):
        """Tokens first..last become new. starts: {place in new: column}; keep: the line that began at first now begins after new."""
        by = len(new) - (last - first); line = self.tokens[first][2]; self.tokens[first:last] = [(k, n, line) for k, n in new]
        for table in (self.lines, self.columns):
            moved = {}
            for i, v in table.items():
                if i < first or (i == first and not keep): moved[i] = v
                elif i >= last: moved[i + by] = v
                else: raise AssertionError("an edit over two lines")
            for i, column in starts.items(): moved[first + i] = line if table is self.lines else column
            table.clear(); table.update(sorted(moved.items()))

    def replace(self, old, new, func=None, count=1):
        hits = self.find(old, func); assert len(hits) == count, "%s: %d times instead of %d" % (old, len(hits), count)
        n = self._length(old); tokens = self._read(new, True)
        for i in reversed(hits): self._put(i, i + n, tokens, {}, False)

    def before(self, place, text, func=None, count=1):
        """Put lines of ours before every line that begins with place. A text that ends with ':' goes in front of it, on the same line."""
        hits = [i for i in self.find(place, func) if i in self.lines]; assert len(hits) == count, "%s: %d times instead of %d" % (place, len(hits), count)
        for i in reversed(hits):
            if text.endswith(":"): self._put(i, i, self._read(text, True), {}, False); continue
            new = []; starts = {}
            for line in text.split("\n"): starts[len(new)] = self.columns[i] + 4 * (len(line) - len(line.lstrip("\t"))); new += self._read(line, True)
            self._put(i, i, new, starts, True)
