#!/usr/bin/env python3
"""Locate crane props and ship/vehicle models inside a Source BSP (ENTITIES lump).

We need real in-map anchors so gameplay features can be placed on existing
cranes and so the "frigate" can reuse a ship model that is actually present
in this map's asset set (guaranteed to load on the server).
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
        b = 8 + i * 16
        lumps[i] = (
            int.from_bytes(data[b:b + 4], "little"),
            int.from_bytes(data[b + 4:b + 8], "little"),
        )

    ofs, ln = lumps[0]
    text = data[ofs:ofs + ln].decode("utf-8", "replace")
    ents = []
    for blk in re.findall(r"\{([^{}]*)\}", text, re.S):
        kv = dict(re.findall(r'"([^"]+)"\s+"([^"]*)"', blk))
        if kv:
            ents.append(kv)

    out = []
    w = out.append

    crane_kw = ["crane", "kran", "gantry", "hoist", "magnet_cran", "crane_",
                "_crane", "magnetcran", "forklift", "cran"]
    w("## CRANE-like props (existing on map)")
    n = 0
    for e in ents:
        blob = " ".join(f"{k}={v}" for k, v in e.items()).lower()
        if any(k in blob for k in crane_kw):
            w(f"  [{e.get('classname','?')}] name={e.get('targetname','')!r} "
              f"model={e.get('model','')!r} origin={e.get('origin','')!r} "
              f"angles={e.get('angles','')!r} skin={e.get('skin','')!r}")
            n += 1
    w(f"  ({n} found)")

    ship_pats = ["ship", "frigate", "venator", "acclam", "star", "destroyer",
                 "imperial", "cruiser", "providence", "munificent", "nebula",
                 "victory", "interdictor", "laat", "imp_arch", "star_destroyer",
                 "strike", "nebulon", "arquitens", "consular", "gozanti", "cr90",
                 "raider", "skyhopper", "hutt", "droid", "gunship", "corvette",
                 "interceptor", "capital"]
    w("\n## Ship/large-vehicle models referenced (unique, map-present)")
    models = set()
    for e in ents:
        m = e.get("model", "").lower()
        if m and any(p in m for p in ship_pats):
            models.add(e.get("model", ""))
    for m in sorted(models):
        w(f"  {m}")

    w("\n## Vehicle-ish models (veh/plane in path)")
    mv = set()
    for e in ents:
        m = e.get("model", "")
        if "veh" in m.lower() or "plane" in m.lower():
            mv.add(m)
    for m in sorted(mv)[:400]:
        w(f"  {m}")

    broad = ["cran", "kran", "gan", "hois", "magn", "derri", "fork",
             "lift", "grab", "claw", "pend", "jib", "girder", "rig",
             "derrick", "arm", "hook", "tow", "crane"]
    w("\n## Broad crane/hoist-like models (any substring)")
    bm = set()
    for e in ents:
        m = e.get("model", "").lower()
        if m and any(b in m for b in broad):
            bm.add(e.get("model", ""))
    for m in sorted(bm):
        w(f"  {m}")

    w("\n## ALL unique model paths (sorted)")
    allm = set()
    for e in ents:
        m = e.get("model", "")
        if m:
            allm.add(m)
    for m in sorted(allm):
        w(f"  {m}")

    print("\n".join(out))
    return 0


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("usage: find_props.py <file.bsp>")
        sys.exit(2)
    sys.exit(main(sys.argv[1]))
