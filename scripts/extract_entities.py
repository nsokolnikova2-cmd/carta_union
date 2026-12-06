#!/usr/bin/env python3
"""Extract entity landmarks from a Source BSP (ENTITIES lump only).

No geometry decompile needed: the ENTITIES lump is plain keyvalue text and
already contains classname/targetname/model/origin for every placed entity.
We use it to locate map landmarks (ships, temple, outposts, cranes, shields...)
so gameplay features can be placed at real coordinates.
"""
import re
import sys
from collections import Counter


def main(path):
    with open(path, "rb") as f:
        data = f.read()
    if data[:4] != b"VBSP":
        print("ERROR: not a VBSP file")
        return 1

    lump_count = min((len(data) - 8) // 16, 64)
    lumps = {}
    for i in range(lump_count):
        base = 8 + i * 16
        ofs, ln, ver = (
            int.from_bytes(data[base:base + 4], "little"),
            int.from_bytes(data[base + 4:base + 8], "little"),
            int.from_bytes(data[base + 8:base + 12], "little"),
        )
        lumps[i] = (ofs, ln)

    ofs, ln = lumps[0]
    text = data[ofs:ofs + ln].decode("utf-8", "replace")
    blocks = re.findall(r"\{([^{}]*)\}", text, re.S)
    ents = []
    for b in blocks:
        kv = dict(re.findall(r'"([^"]+)"\s+"([^"]*)"', b))
        if kv:
            ents.append(kv)

    out = []
    w = out.append
    w(f"# Entity extraction: {path}")
    w(f"Total entities parsed: {len(ents)}")

    cc = Counter(e.get("classname", "?") for e in ents)
    w("\n## Classname counts (top 70)")
    for c, n in cc.most_common(70):
        w(f"  {n:6d}  {c}")

    kws = ["aclamat", "acclamator", "temple", "jedi", "outpost", "crane",
           "frigate", "hanger", "hangar", "base", "union", "kns", "lfs",
           "shield", "generator", "landing", "pad", "dock", "destroyer",
           "imperial", "cruiser", "station", "ship", "ship_", "frigate",
           "aklamator", "aclam", "jedai", "jeedai"]
    w("\n## Keyword-matched entities (classname/targetname/model/origin)")
    seen = 0
    for e in ents:
        blob = " ".join(f"{k}={v}" for k, v in e.items()).lower()
        if any(k in blob for k in kws):
            cn = e.get("classname", "?")
            tn = e.get("targetname", "")
            mdl = e.get("model", "")
            o = e.get("origin", "")
            w(f"  [{cn}] name={tn!r} model={mdl!r} origin={o!r}")
            seen += 1
            if seen >= 250:
                break
    w(f"  ...({seen} matched, capped)")

    tns = sorted({e.get("targetname", "") for e in ents if e.get("targetname")})
    w(f"\n## Unique targetnames: {len(tns)} (first 500 shown)")
    w(" ".join(tns[:500]))

    # models that look like ships / large props
    ships = set()
    for e in ents:
        m = e.get("model", "").lower()
        if any(k in m for k in ["ship", "frigate", "cruiser", "destroyer",
                                 "aclam", "star", "station", "vehicle", "crane"]):
            ships.add(m)
    w(f"\n## Ship/large-prop models referenced ({len(ships)}):")
    for s in sorted(ships)[:120]:
        w(f"  {s}")

    print("\n".join(out))
    return 0


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("usage: extract_entities.py <file.bsp>")
        sys.exit(2)
    sys.exit(main(sys.argv[1]))
