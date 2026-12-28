#!/usr/bin/env python3
"""Merge Verilator coverage .dat files and print a hit/miss report."""
import collections, re, sys

hits = collections.Counter()
for path in sys.argv[1:]:
    for line in open(path, errors="replace"):
        m = re.match(r"C '(.*)' (\d+)$", line)
        if m:
            hits[m[1]] += int(m[2])

groups = collections.defaultdict(list)
for key, n in hits.items():
    f = dict(p.split("\x02", 1) for p in key.split("\x01") if "\x02" in p)
    kind, _, unit = f["page"].partition("/")
    if kind == "v_covergroup":
        name = "FUNCTIONAL " + unit.split("::")[-1]
        item = f["h"].split("::")[-1]
    elif kind == "v_user":
        name, item = "COVER PROPERTIES", f["o"]
    elif unit in ("async_fifo", "sync_2ff"):          # code coverage: RTL only
        name = f"RTL {kind[2:]} {unit}"
        item = f"line {f['l']} {f.get('o', '')} ({f['h']})"
    else:
        continue
    groups[name].append((item, n))

for name in sorted(groups):
    items = groups[name]
    hit = sum(n > 0 for _, n in items)
    print(f"{name:32s} {hit:4d}/{len(items):<4d} {100 * hit / len(items):6.1f}%")
    for item, n in sorted(items):
        if name.startswith(("FUNC", "COVER")):
            print(f"    {'ok  ' if n else 'MISS'} {item:45s} {n}")
        elif n == 0:
            print(f"    MISS {item}")
