#!/usr/bin/env python3
"""Minimal Source-engine BSP analyzer.

Parses the BSP header, lists lumps (with sizes), extracts the entity
lump (LUMP_ENTITIES = 0) and tallies entity classnames, and lists a few
embedded files from the PAKFILE lump when feasible.

Works on little-endian Source BSP files ("VBSP" magic). For other BSP
flavours it reports what it can and bails gracefully.
"""
import struct
import sys
import re
from collections import Counter

# Source engine lump indices (bspfile.h)
LUMP_NAMES = {
    0: "ENTITIES", 1: "PLANES", 2: "TEXDATA", 3: "VERTEXES", 4: "VISIBILITY",
    5: "NODES", 6: "TEXINFO", 7: "FACES", 8: "LIGHTING", 9: "OCCLUSION",
    10: "LEAFS", 11: "FACEIDS", 12: "EDGES", 13: "SURFEDGES", 14: "MODELS",
    15: "WORLDLIGHTS", 16: "LEAFFACES", 17: "LEAFBRUSHES", 18: "BRUSHES",
    19: "BRUSHSIDES", 20: "AREAS", 21: "AREAPORTALS", 22: "UNUSED0",
    23: "UNUSED1", 24: "UNUSED2", 25: "UNUSED3", 26: "DISPINFO",
    27: "ORIGINALFACES", 28: "PHYSDISP", 29: "PHYSCOLLIDE", 30: "VERTNORMALS",
    31: "VERTNORMALINDICES", 32: "DISP_LIGHTMAP_ALPHAS", 33: "DISP_VERTS",
    34: "DISP_LIGHTMAP_SAMPLE_POSITIONS", 35: "GAME_LUMP", 36: "LEAFWATERDATA",
    37: "PRIMITIVES", 38: "PRIMVERTS", 39: "PRIMINDICES", 40: "PAKFILE",
    41: "CLIPPORTALVERTS", 42: "CUBEMAPS", 43: "TEXDATA_STRING_DATA",
    44: "TEXDATA_STRING_TABLE", 45: "OVERLAYS", 46: "LEAFMINDISTTOWATER",
    47: "FACE_MACRO_TEXTURE_INFO", 48: "DISP_TRIS", 49: "PHYSCOLLIDESURFACE",
    50: "WATEROVERLAYS", 51: "LIGHTMAPPAGES", 52: "LEAF_AMBIENT_INDEX_HDR",
    53: "LEAF_AMBIENT_INDEX", 54: "LIGHTMAPPAGEINFOS", 55: "LEAF_AMBIENT_LIGHTING_HDR",
    56: "LEAF_AMBIENT_LIGHTING", 57: "XZIPPAKFILE", 58: "FACES_HDR",
    59: "MAP_FLAGS", 60: "OVERLAY_FADE", 61: "OVERLAY_SYSTEM_LEVELS",
    62: "PHYSLEVEL", 63: "DISP_MULTIBLEND",
}


def human(n):
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if n < 1024:
            return f"{n:.1f} {unit}" if unit != "B" else f"{n} B"
        n /= 1024.0
    return f"{n:.1f} PB"


def main(path):
    with open(path, "rb") as f:
        data = f.read()

    size = len(data)
    print(f"# BSP analysis: {path}")
    print(f"File size: {human(size)} ({size} bytes)")

    if size < 8:
        print("ERROR: file too small to be a BSP")
        return 1

    magic = data[:4]
    print(f"Magic: {magic!r}")
    if magic != b"VBSP":
        print(f"WARNING: not a Source 'VBSP' file (got {magic!r}); "
              f"stopping structured parse.")
        return 0

    version = struct.unpack_from("<i", data, 4)[0]
    print(f"Version: {version}")

    # lumps start at offset 8, each lump_t is 16 bytes (ofs, len, ver, fourCC[4])
    lump_count = (size - 8) // 16
    lump_count = min(lump_count, 64)
    print(f"\n## Lumps ({lump_count} parsed)")
    total_lump_bytes = 0
    entities_bytes = 0
    lumps = []
    for i in range(lump_count):
        base = 8 + i * 16
        ofs, ln, ver = struct.unpack_from("<iii", data, base)
        fourcc = data[base + 12:base + 16]
        name = LUMP_NAMES.get(i, f"LUMP_{i}")
        lumps.append((i, name, ofs, ln, ver, fourcc))
        total_lump_bytes += ln
        if i == 0:
            entities_bytes = ln

    # print top lumps by size
    for i, name, ofs, ln, ver, fourcc in sorted(lumps, key=lambda x: -x[3])[:20]:
        fc = fourcc if fourcc == b"\x00\x00\x00\x00" else fourcc
        print(f"  {name:24s} len={human(ln):>10s} offset={ofs:>10d} ver={ver} fourCC={fc!r}")

    print(f"\nTotal bytes referenced by lumps: {human(total_lump_bytes)}")

    # ---- Entities ----
    ent_lump = next((l for l in lumps if l[0] == 0), None)
    if ent_lump and ent_lump[3] > 0:
        ofs, ln = ent_lump[2], ent_lump[3]
        ent_text = data[ofs:ofs + ln].decode("utf-8", errors="replace")
        # entity blocks are delimited by { }
        blocks = ent_text.count("{")
        classes = Counter(re.findall(r'"classname"\s+"([^"]+)"', ent_text))
        print(f"\n## Entities lump: {human(entities_bytes)}")
        print(f"Entity blocks (approx): {blocks}")
        print(f"Distinct classnames: {len(classes)}")
        print("Top classnames:")
        for cls, c in classes.most_common(40):
            print(f"  {c:6d}  {cls}")
        # worldspawn spawnflags / map info hints
        m = re.search(r'"classname"\s+"worldspawn"(.*?)\}', ent_text, re.S)
        if m:
            ws = m.group(1)
            for key in ("mapversion", "maxplayers", "skyname", "texscale",
                        "detailvbsp", "comment", "gametitle", "samm", "weather"):
                mm = re.search(rf'"{key}"\s+"([^"]*)"', ws)
                if mm:
                    print(f"  worldspawn.{key} = {mm.group(1)}")
    else:
        print("\nNo ENTITIES lump found.")

    # ---- PAKFILE (embedded assets) ----
    pak = next((l for l in lumps if l[0] == 40), None)
    if pak and pak[3] > 0:
        ofs, ln = pak[2], pak[3]
        pakdata = data[ofs:ofs + ln]
        # zip local file headers start with b"PK\x03\x04"
        names = re.findall(rb'PK\x03\x04.{22}?(?:.{2})?([ -~]{1,200}?\.(?:vmt|vtf|mdl|mdl|phy|wav|pcf|txt|lst|bsp|nav|ani|vtx|vvd|rag))(?=[\x00\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f\x20])', pakdata)
        # simpler: list all printable paths with common extensions
        names = re.findall(rb'[ -~]{2,200}\.(?:vmt|vtf|mdl|phy|wav|pcf|txt|lst|nav|vtx|vvd|rag|anim|smd)', pakdata)
        seen = []
        for n in names:
            s = n.decode("utf-8", "replace")
            if s not in seen:
                seen.append(s)
            if len(seen) >= 60:
                break
        print(f"\n## PAKFILE lump: {human(pak[3])} (embedded assets)")
        print(f"Sample embedded file paths ({len(seen)} shown):")
        for s in seen:
            print(f"  {s}")

    return 0


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("usage: analyze_bsp.py <file.bsp>")
        sys.exit(2)
    sys.exit(main(sys.argv[1]))
