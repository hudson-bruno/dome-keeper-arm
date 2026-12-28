"""Compares two converted packs file by file. Usage: compare.py <a.pck> <b.pck>"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tools"))
from pck import Pck
a, b = Pck(sys.argv[1]), Pck(sys.argv[2])
if set(a.files) != set(b.files): print("only in one of them:", *sorted(set(a.files) ^ set(b.files))[:20], sep="\n  ")
kinds = {}
for k in a.files.keys() & b.files.keys():
    n = kinds.setdefault(k.rsplit(".", 1)[-1], [0, []]); n[0] += 1
    if a.files[k][2] != b.files[k][2]: n[1].append(k)
print("the same list and order of files:", list(a.files) == list(b.files))
for kind, (n, other) in sorted(kinds.items(), key=lambda i: -len(i[1][1])):
    if other: print(f"{kind}: {len(other)} of {n} differ, for example {sorted(other)[0]}")
print(f"identical: {sum(n - len(o) for n, o in kinds.values())} of {len(a.files)}")
