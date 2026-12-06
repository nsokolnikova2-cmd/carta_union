#!/usr/bin/env python3
"""Source-engine BSP analyzer (minimal, dependency-free).

Parses the BSP header and lumps, then reports:
  * magic / version
  * per-lump sizes (top 20)
  * world bounds (from MODELS lump, model 0 = worldspawn)
  * counts: faces, brushes, materials (texdata strings), vertices
  * entity lump: block count, distinct classnames (top N), worldspawn hints
  * PAKFILE lump: sample of embedded asset paths

Source BSP layout is assumed (little-endian, "VBSP" magic, 64 lumps,
lump_t = ofs(int32) + len(int32) + ver(int32) + fourCC(4 bytes)).
"""
import struct
import re
import sys
from collections import Counter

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

# Approximate per-record sizes for counting (enough for rough metrics)
FACE_SIZE = 56        # dface_t (Source)
BRUSH_SIZE = 12       # dbrush_t
TEXINFO_SIZE = 72     # dtexinfo_t
VERTEX_STRIDE = 48    # vertex_t (position+normal+uv+bones...) - approximate


def human(n):
    n = float(n)
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if n < 1024:
            return f"{n:.1f} {unit}" if unit != "B" else f"{int(n)} B"
        n /= 1024.0
    return f"{n:.1f} PB"


def main(path):
    out = []
    w = out.append
    try:
        with open(path, "rb") as f:
            data = f.read()
    except Exception as e:
        w(f"ERROR: cannot open file: {e}")
        print("\n".join(out))
        return 1

    size = len(data)
    w(f"# BSP analysis: {path}")
    w(f"File size: {human(size)} ({size} bytes)")
    if size < 8:
        w("ERROR: file too small to be a BSP")
        print("\n".join(out))
        return 1

    magic = data[:4]
    w(f"Magic: {magic!r}")
    if magic != b"VBSP":
        w(f"WARNING: not a Source 'VBSP' file (got {magic!r}). Stopping structured parse.")
        print("\n".join(out))
        return 0

    version = struct.unpack_from("<i", data, 4)[0]
    w(f"Version: {version}")

    lump_count = min((size - 8) // 16, 64)
    lumps = {}
    for i in range(lump_count):
        base = 8 + i * 16
        ofs, ln, ver = struct.unpack_from("<iii", data, base)
        fourcc = data[base + 12:base + 16]
        lumps[i] = (ofs, ln, ver, fourcc)

    w(f"\n## Lumps ({lump_count} parsed)")
    total = sum(v[1] for v in lumps.values())
    for i, name, ofs, ln, ver, fc in sorted(
            ((i, LUMP_NAMES.get(i, f"LUMP_{i}"), *v) for i, v in lumps.items()),
            key=lambda x: -x[3])[:20]:
        w(f"  {name:22s} {human(ln):>9s}  offset={ofs:>9d}  ver={ver}")
    w(f"Total bytes referenced by lumps: {human(total)}")

    def lump(i):
        if i in lumps and lumps[i][1] > 0:
            ofs, ln, _, _ = lumps[i]
            return data[ofs:ofs + ln]
        return b""

    # ---- World bounds (MODELS lump, model 0 = worldspawn) ----
    m = lump(14)
    if len(m) >= 48:
        mins = struct.unpack_from("<3f", m, 0)
        maxs = struct.unpack_from("<3f", m, 12)
        dim = [maxs[i] - mins[i] for i in range(3)]
        w("\n## World bounds (from MODELS[0])")
        w(f"  min = ({mins[0]:.1f}, {mins[1]:.1f}, {mins[2]:.1f})")
        w(f"  max = ({maxs[0]:.1f}, {maxs[1]:.1f}, {maxs[2]:.1f})")
        w(f"  dimensions ~ ({dim[0]:.0f} x {dim[1]:.0f} x {dim[2]:.0f}) units")

    # ---- Geometry counts ----
    faces = len(lump(7)) // FACE_SIZE
    brushes = len(lump(18)) // BRUSH_SIZE
    texinfo = len(lump(6)) // TEXINFO_SIZE
    verts = len(lump(3)) // VERTEX_STRIDE
    w("\n## Geometry metrics")
    w(f"  faces       : {faces}")
    w(f"  brushes     : {brushes}")
    w(f"  texinfo     : {texinfo}")
    w(f"  vertices    : {verts}")

    # ---- Materials (TEXDATA_STRING_DATA) ----
    tsd = lump(43)
    mats = [s.decode("utf-8", "replace") for s in tsd.split(b"\x00") if s.strip()]
    w(f"  materials   : {len(mats)} (unique texture strings)")
    if mats:
        ext = Counter(re.search(r"\.([a-zA-Z0-9]+)$", x).group(1).lower()
                      for x in mats if re.search(r"\.[a-zA-Z0-9]+$", x))
        w(f"    material extensions: {dict(ext)}")

    # ---- Entities ----
    ent = lump(0)
    if ent:
        text = ent.decode("utf-8", "replace")
        blocks = text.count("{")
        classes = Counter(re.findall(r'"classname"\s+"([^"]+)"', text))
        w(f"\n## Entities lump: {human(len(ent))}")
        w(f"  entity blocks (approx) : {blocks}")
        w(f"  distinct classnames    : {len(classes)}")
        w("  Top classnames:")
        for cls, c in classes.most_common(40):
            w(f"    {c:6d}  {cls}")
        # categories
        cat = Counter()
        for cls in classes:
            if cls.startswith("prop_"): cat["props"] += classes[cls]
            elif cls.startswith("func_"): cat["func_*"] += classes[cls]
            elif cls.startswith("trigger_"): cat["triggers"] += classes[cls]
            elif "player" in cls or "spawn" in cls: cat["spawns"] += classes[cls]
            elif cls.startswith("info_"): cat["info_*"] += classes[cls]
            elif cls.startswith("env_"): cat["env_*"] += classes[cls]
            elif cls.startswith("npc_"): cat["npcs"] += classes[cls]
        if cat:
            w("  Categories:")
            for k, v in cat.most_common():
                w(f"    {k:10s} {v}")
        mw = re.search(r'"classname"\s+"worldspawn"(.*?)\}', text, re.S)
        if mw:
            ws = mw.group(1)
            for key in ("mapversion", "maxplayers", "skyname", "comment",
                        "gametitle", "samm"):
                mm = re.search(rf'"{key}"\s+"([^"]*)"', ws)
                if mm:
                    w(f"  worldspawn.{key} = {mm.group(1)}")
    else:
        w("\nNo ENTITIES lump found.")

    # ---- PAKFILE (embedded assets) ----
    pak = lump(40)
    if pak:
        scan = pak[:100 * 1024 * 1024]  # cap scan to first 100 MB for speed

        names = re.findall(rb'[ -~]{2,200}\.(?:vmt|vtf|mdl|phy|wav|pcf|txt|lst|nav|vtx|vvd|rag|ani|smd|vvd)', scan)
        seen = []
        for n in names:
            s = n.decode("utf-8", "replace")
            if s not in seen:
                seen.append(s)
            if len(seen) >= 80:
                break
        w(f"\n## PAKFILE lump: {human(len(pak))} (embedded assets)")
        w(f"  sample embedded paths ({len(seen)} shown):")
        for s in seen:
            w(f"    {s}")
    else:
        w("\nNo PAKFILE lump found.")

    print("\n".join(out))
    return 0


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("usage: analyze_bsp.py <file.bsp>")
        sys.exit(2)
    sys.exit(main(sys.argv[1]))
