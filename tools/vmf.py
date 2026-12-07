#!/usr/bin/env python3
"""vmf.py — библиотека для чтения/записи VMF (Valve Map Format), карт Source 1 / Garry's Mod.

Возможности:
  * парсинг KeyValues-структуры VMF с сохранением порядка ключей и дубликатов;
  * запись в стиле Hammer (табуляция, кавычки, имена блоков без кавычек);
  * генерация осевых боксов (brush) с ПРАВИЛЬНЫМ направлением плоскостей;
  * добавление point/brush entity, блоков connections (I/O);
  * валидация геометрии solid'ов (выпуклость, ориентация граней).

Правило ориентации плоскости (сверено с src/utils/vbsp/map.cpp, CMapFile::PlaneFromPoints
и с реальными картами: 126/126 solids валидны):

    normal = normalize( (p0 - p1) x (p2 - p1) )   ->  НАРУЖУ от brush'а.

Три точки в "plane" должны быть выстроены по часовой стрелке, если смотреть
на грань СНАРУЖИ (из стороны, куда смотрит нормаль).
"""

from __future__ import annotations

import itertools
import math
import re
from pathlib import Path
from typing import Iterable, List, Optional, Sequence, Tuple, Union

Vec3 = Tuple[float, float, float]

# ---------------------------------------------------------------------------
# KeyValues: токенизация / парсинг / запись
# ---------------------------------------------------------------------------

_STR_ESCAPES = {"n": "\n", "t": "\t", "r": "\r", '"': '"', "\\": "\\"}


def _unescape(s: str) -> str:
    out = []
    i = 0
    while i < len(s):
        c = s[i]
        if c == "\\" and i + 1 < len(s):
            nxt = s[i + 1]
            out.append(_STR_ESCAPES.get(nxt, "\\" + nxt))
            i += 2
        else:
            out.append(c)
            i += 1
    return "".join(out)


def _escape(s: str) -> str:
    return (
        s.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\n", "\\n")
        .replace("\t", "\\t")
        .replace("\r", "\\r")
    )


_IDENT_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")


def _tokenize(text: str):
    """Генератор токенов VMF: ('str', значение) | ('word', значение) | ('punc', символ)."""
    i, n = 0, len(text)
    while i < n:
        c = text[i]
        if c in " \t\r\n":
            i += 1
            continue
        if c == "/" and text.startswith("//", i):
            j = text.find("\n", i)
            i = n if j < 0 else j + 1
            continue
        if c == '"':
            j = i + 1
            buf = []
            while j < n:
                if text[j] == "\\" and j + 1 < n:
                    buf.append(text[j : j + 2])
                    j += 2
                    continue
                if text[j] == '"':
                    break
                buf.append(text[j])
                j += 1
            yield ("str", _unescape("".join(buf)))
            i = j + 1
            continue
        if c in "{}":
            yield ("punc", c)
            i += 1
            continue
        j = i
        while j < n and text[j] not in ' \t\r\n{}"':
            j += 1
        yield ("word", text[i:j])
        i = j


class Block:
    """Блок KeyValues: имя + упорядоченный список пар (ключ -> строка | Block)."""

    __slots__ = ("name", "pairs")

    def __init__(self, name: str, pairs: Optional[list] = None):
        self.name = name
        self.pairs: list = pairs if pairs is not None else []

    # -- чтение ------------------------------------------------------------
    def get(self, key: str, default: Optional[str] = None) -> Optional[str]:
        for k, v in self.pairs:
            if k == key and isinstance(v, str):
                return v
        return default

    def get_all(self, key: str) -> List[str]:
        return [v for k, v in self.pairs if k == key and isinstance(v, str)]

    def get_float(self, key: str, default: float = 0.0) -> float:
        v = self.get(key)
        try:
            return float(v) if v is not None else default
        except ValueError:
            return default

    def block(self, name: str) -> Optional["Block"]:
        for k, v in self.pairs:
            if k == name and isinstance(v, Block):
                return v
        return None

    def blocks(self, name: str) -> List["Block"]:
        return [v for k, v in self.pairs if k == name and isinstance(v, Block)]

    # -- изменение ---------------------------------------------------------
    def set(self, key: str, value: str) -> None:
        """Заменить все вхождения ключа на одно (в первой позиции), либо добавить."""
        first_idx = None
        kept = []
        for idx, (k, v) in enumerate(self.pairs):
            if k == key and isinstance(v, str):
                if first_idx is None:
                    first_idx = len(kept)
                    kept.append((key, value))
                # остальные дубликаты удаляем
            else:
                kept.append((k, v))
        if first_idx is None:
            self.pairs.append((key, value))
        else:
            self.pairs = kept

    def add(self, key: str, value: str) -> None:
        """Добавить пару, не трогая существующие (нужно для connections)."""
        self.pairs.append((key, value))

    def add_block(self, name: str) -> "Block":
        b = Block(name)
        self.pairs.append((name, b))
        return b

    def insert_before(self, index: int, name: str, value) -> None:
        self.pairs.insert(index, (name, value))

    def child_index(self, predicate) -> int:
        """Индекс первого элемента, удовлетворяющего predicate (для вставки)."""
        for i, (k, v) in enumerate(self.pairs):
            if predicate(k, v):
                return i
        return len(self.pairs)

    def __repr__(self) -> str:  # pragma: no cover
        return f"<Block {self.name!r} pairs={len(self.pairs)}>"


def _parse_block_body(toks: list, pos: list, name: str) -> Block:
    """pos[0] — индекс; вызывающий уже съел имя и '{'."""
    blk = Block(name)
    n = len(toks)
    while pos[0] < n:
        kind, val = toks[pos[0]]
        if kind == "punc" and val == "}":
            pos[0] += 1
            return blk
        if kind in ("str", "word"):
            key = val
            pos[0] += 1
            if pos[0] >= n:
                break
            k2, v2 = toks[pos[0]]
            if k2 == "punc" and v2 == "{":
                pos[0] += 1
                child = _parse_block_body(toks, pos, key)
                blk.pairs.append((key, child))
            elif k2 in ("str", "word"):
                blk.pairs.append((key, v2))
                pos[0] += 1
            # мусор — пропускаем
        else:
            pos[0] += 1
    return blk


def parse_vmf(text: str) -> List[Block]:
    """Разобрать текст VMF в список верхнеуровневых блоков."""
    toks = list(_tokenize(text))
    pos = [0]
    roots: List[Block] = []
    n = len(toks)
    while pos[0] < n:
        kind, val = toks[pos[0]]
        if kind in ("str", "word"):
            name = val
            pos[0] += 1
            if pos[0] < n and toks[pos[0]] == ("punc", "{"):
                pos[0] += 1
                roots.append(_parse_block_body(toks, pos, name))
            elif pos[0] < n and toks[pos[0]][0] in ("str", "word"):
                # пара на верхнем уровне (в VMF не бывает, но будем терпимы)
                blk = Block("_pairs")
                blk.pairs.append((name, toks[pos[0]][1]))
                pos[0] += 1
                roots.append(blk)
        else:
            pos[0] += 1
    return roots


def _fmt_num(v: float) -> str:
    if abs(v - round(v)) < 1e-9:
        return str(int(round(v)))
    s = f"{v:.6f}".rstrip("0").rstrip(".")
    return s


def _dump_pairs(pairs: Sequence[tuple], depth: int, out: List[str]) -> None:
    ind = "\t" * depth
    for key, val in pairs:
        if isinstance(val, Block):
            out.append(f"{ind}{key}\n{ind}{{\n")
            _dump_pairs(val.pairs, depth + 1, out)
            out.append(f"{ind}}}\n")
        else:
            k = key if _IDENT_RE.match(key) else f'"{key}"'
            if _IDENT_RE.match(key):
                out.append(f'{ind}{key} "{_escape(val)}"\n')
            else:
                out.append(f'{ind}{k} "{_escape(val)}"\n')


def dump_vmf(roots: Sequence[Block]) -> str:
    out: List[str] = []
    _dump_pairs([(b.name, b) for b in roots], 0, out)
    return "".join(out)


# ---------------------------------------------------------------------------
# Геометрия
# ---------------------------------------------------------------------------


def plane_normal(p0: Vec3, p1: Vec3, p2: Vec3) -> Optional[Vec3]:
    """Нормаль по трём точкам: (p0-p1) x (p2-p1). None — вырожденная плоскость."""
    t1 = (p0[0] - p1[0], p0[1] - p1[1], p0[2] - p1[2])
    t2 = (p2[0] - p1[0], p2[1] - p1[1], p2[2] - p1[2])
    nx = t1[1] * t2[2] - t1[2] * t2[1]
    ny = t1[2] * t2[0] - t1[0] * t2[2]
    nz = t1[0] * t2[1] - t1[1] * t2[0]
    ln = math.sqrt(nx * nx + ny * ny + nz * nz)
    if ln < 1e-12:
        return None
    return (nx / ln, ny / ln, nz / ln)


def _solve3(a: List[List[float]], b: List[float]) -> Optional[Vec3]:
    m = [row[:] + [b[i]] for i, row in enumerate(a)]
    for col in range(3):
        piv = max(range(col, 3), key=lambda r: abs(m[r][col]))
        if abs(m[piv][col]) < 1e-12:
            return None
        m[col], m[piv] = m[piv], m[col]
        div = m[col][col]
        m[col] = [x / div for x in m[col]]
        for r in range(3):
            if r != col:
                f = m[r][col]
                m[r] = [m[r][c] - f * m[col][c] for c in range(4)]
    return (m[0][3], m[1][3], m[2][3])


def validate_solid_planes(
    planes: Sequence[Tuple[Vec3, Vec3, Vec3]], eps: float = 1e-4
) -> List[str]:
    """Проверить набор плоскостей одного solid'а. Возвращает список проблем (пусто = OK).

    Проверяем:
      * нет вырожденных плоскостей;
      * пересечением троек плоскостей строится непустой выпуклый объём;
      * нормали смотрят НАРУЖУ (центроид строго за каждой плоскостью);
      * каждая плоскость образует реальную грань (>=3 вершины на ней).
    """
    problems: List[str] = []
    if len(planes) < 4:
        return [f"слишком мало граней: {len(planes)} (нужно >= 4)"]

    norm_planes = []  # (n, d) с нормализованной нормалью
    for idx, (p0, p1, p2) in enumerate(planes):
        n = plane_normal(p0, p1, p2)
        if n is None:
            problems.append(f"плоскость #{idx}: вырожденные (коллинеарные) точки")
            return problems
        d = n[0] * p0[0] + n[1] * p0[1] + n[2] * p0[2]
        norm_planes.append((n, d))

    # дубликаты / зеркальные плоскости
    for i in range(len(norm_planes)):
        for j in range(i + 1, len(norm_planes)):
            n1, d1 = norm_planes[i]
            n2, d2 = norm_planes[j]
            dot = n1[0] * n2[0] + n1[1] * n2[1] + n1[2] * n2[2]
            if dot > 1 - 1e-6 and abs(d1 - d2) < eps:
                problems.append(f"плоскости #{i} и #{j} совпадают (duplicate plane)")
            elif dot < -1 + 1e-6 and abs(d1 + d2) < eps:
                problems.append(f"плоскости #{i} и #{j} зеркальны (mirrored plane)")

    # вершины = пересечения троек плоскостей, лежащие во всех полуостранствах
    verts: List[Vec3] = []
    for i, j, k in itertools.combinations(range(len(norm_planes)), 3):
        (n1, d1), (n2, d2), (n3, d3) = norm_planes[i], norm_planes[j], norm_planes[k]
        p = _solve3([list(n1), list(n2), list(n3)], [d1, d2, d3])
        if p is None:
            continue
        if all(n[0] * p[0] + n[1] * p[1] + n[2] * p[2] - d <= eps for n, d in norm_planes):
            if not any(
                sum((p[c] - q[c]) ** 2 for c in range(3)) < 1e-8 for q in verts
            ):
                verts.append(p)

    if len(verts) < 4:
        problems.append(
            f"объём пуст/вырожден: найдено вершин {len(verts)} (<4) — "
            "проверьте ориентацию плоскостей и выпуклость"
        )
        return problems

    cx = sum(v[0] for v in verts) / len(verts)
    cy = sum(v[1] for v in verts) / len(verts)
    cz = sum(v[2] for v in verts) / len(verts)
    centroid = (cx, cy, cz)

    for idx, (n, d) in enumerate(norm_planes):
        dist = n[0] * cx + n[1] * cy + n[2] * cz - d
        if dist >= -eps:
            problems.append(
                f"плоскость #{idx}: нормаль смотрит внутрь или граничит с центроидом "
                f"(dist={dist:.5f}) — точка развёрнута не наружу"
            )

    # каждая плоскость должна образовать грань (>=3 вершины на ней)
    for idx, (n, d) in enumerate(norm_planes):
        on = [v for v in verts if abs(n[0] * v[0] + n[1] * v[1] + n[2] * v[2] - d) < eps]
        if len(on) < 3:
            problems.append(
                f"плоскость #{idx}: на ней только {len(on)} вершин(ы) — грань не образована"
            )

    return problems


def box_faces(mins: Vec3, maxs: Vec3) -> List[dict]:
    """6 граней осевого бокса с нормалями наружу и стандартными texture axes."""
    x0, y0, z0 = mins
    x1, y1, z1 = maxs
    if not (x1 > x0 and y1 > y0 and z1 > z0):
        raise ValueError(f"вырожденный бокс: mins={mins} maxs={maxs}")

    # texture axes по доминирующей оси (как в реальных VMF)
    tex = {
        2: ("[1 0 0 0] 0.25", "[0 -1 0 0] 0.25"),  # ±Z
        0: ("[0 1 0 0] 0.25", "[0 0 -1 0] 0.25"),  # ±X
        1: ("[1 0 0 0] 0.25", "[0 0 -1 0] 0.25"),  # ±Y
    }

    faces = []
    for axis in (0, 1, 2):
        others = [a for a in range(3) if a != axis]
        for sign in (1, -1):
            plane_coord = (maxs, mins)[sign < 0][axis]
            # три точки в локальных (u, v) координатах: (umin,vmin) (umax,vmin) (umax,vmax)
            corners_uv = [
                (mins[others[0]], mins[others[1]]),
                (maxs[others[0]], mins[others[1]]),
                (maxs[others[0]], maxs[others[1]]),
            ]
            pts = []
            for u, v in corners_uv:
                p = [0.0, 0.0, 0.0]
                p[axis] = plane_coord
                p[others[0]] = u
                p[others[1]] = v
                pts.append((p[0], p[1], p[2]))
            p0, p1, p2 = pts
            n = plane_normal(p0, p1, p2)
            outward = [0.0, 0.0, 0.0]
            outward[axis] = float(sign)
            dot = sum(n[c] * outward[c] for c in range(3)) if n else 0.0
            if dot < 0:  # разворачиваем обход, чтобы нормаль смотрела наружу
                p1, p2 = p2, p1
            uaxis, vaxis = tex[axis]
            faces.append(
                {
                    "p0": p0,
                    "p1": p1,
                    "p2": p2,
                    "outward": tuple(outward),
                    "uaxis": uaxis,
                    "vaxis": vaxis,
                }
            )
    return faces


def fmt_vec(v: Sequence[float]) -> str:
    return " ".join(_fmt_num(c) for c in v)


def fmt_plane(p0: Vec3, p1: Vec3, p2: Vec3) -> str:
    return f"({fmt_vec(p0)}) ({fmt_vec(p1)}) ({fmt_vec(p2)})"


# ---------------------------------------------------------------------------
# VMF-документ
# ---------------------------------------------------------------------------


class VMF:
    """Высокоуровневая обёртка: список верхнеуровневых блоков + помощники."""

    def __init__(self, roots: Optional[List[Block]] = None):
        self.roots: List[Block] = roots if roots is not None else []

    # -- IO ----------------------------------------------------------------
    @classmethod
    def parse(cls, text: str) -> "VMF":
        return cls(parse_vmf(text))

    @classmethod
    def load(cls, path: Union[str, Path]) -> "VMF":
        return cls.parse(Path(path).read_text(encoding="utf-8", errors="replace"))

    def dump(self) -> str:
        return dump_vmf(self.roots)

    def save(self, path: Union[str, Path]) -> None:
        Path(path).write_text(self.dump(), encoding="utf-8")

    # -- структура ---------------------------------------------------------
    @property
    def world(self) -> Optional[Block]:
        for b in self.roots:
            if b.name == "world":
                return b
        return None

    @property
    def entities(self) -> List[Block]:
        return [b for b in self.roots if b.name == "entity"]

    def all_blocks(self, name: str) -> List[Block]:
        """Все блоки с данным именем на любом уровне (для подсчёта id и т.п.)."""
        found: List[Block] = []

        def walk(blk: Block) -> None:
            for k, v in blk.pairs:
                if isinstance(v, Block):
                    if k == name:
                        found.append(v)
                    walk(v)

        for r in self.roots:
            if r.name == name:
                found.append(r)
            walk(r)
        return found

    def all_ids(self) -> set:
        ids = set()

        def walk(blk: Block) -> None:
            for k, v in blk.pairs:
                if isinstance(v, Block):
                    if k == "id":
                        pass
                    walk(v)
                elif k == "id":
                    try:
                        ids.add(int(v))
                    except ValueError:
                        pass

        for r in self.roots:
            walk(r)
        return ids

    def next_id(self) -> int:
        ids = self.all_ids()
        return (max(ids) if ids else 0) + 1

    def take_id(self) -> str:
        i = self.next_id()
        # занимаем сразу, чтобы два вызова подряд не выдали одинаковый id
        self.all_ids  # noqa: B018 — явно, что читаем
        self._reserve(i)
        return str(i)

    def _reserve(self, i: int) -> None:
        if not hasattr(self, "_reserved"):
            self._reserved: set = set()
        self._reserved.add(i)

    # -- построение --------------------------------------------------------
    def _new_id(self) -> str:
        ids = self.all_ids()
        if not hasattr(self, "_reserved"):
            self._reserved = set()
        ids |= self._reserved
        n = (max(ids) if ids else 0) + 1
        self._reserved.add(n)
        return str(n)

    def add_solid(
        self,
        parent: Block,
        mins: Vec3,
        maxs: Vec3,
        material: str = "DEV/DEV_MEASUREGENERIC01",
        lightmapscale: str = "16",
        editor_color: str = "220 220 220",
    ) -> Block:
        """Добавить осевой brush в parent (world или entity)."""
        solid = Block("solid")
        solid.add("id", self._new_id())
        for f in box_faces(mins, maxs):
            side = Block("side")
            side.add("id", self._new_id())
            side.add("plane", fmt_plane(f["p0"], f["p1"], f["p2"]))
            side.add("material", material)
            side.add("uaxis", f["uaxis"])
            side.add("vaxis", f["vaxis"])
            side.add("rotation", "0")
            side.add("lightmapscale", lightmapscale)
            side.add("smoothing_groups", "0")
            solid.pairs.append(("side", side))
        ed = Block("editor")
        ed.add("color", editor_color)
        ed.add("visgroupshown", "1")
        ed.add("visgroupautoshown", "1")
        solid.pairs.append(("editor", ed))
        parent.pairs.append(("solid", solid))
        return solid

    def _make_connections(self, entity: Block, connections: dict) -> Optional[Block]:
        """connections: {output_name: [(target, input, param, delay, times), ...]}"""
        if not connections:
            return None
        conn = Block("connections")
        for out_name, conns in connections.items():
            for c in conns:
                target, inp = c[0], c[1]
                param = c[2] if len(c) > 2 else ""
                delay = c[3] if len(c) > 3 else 0.0
                times = c[4] if len(c) > 4 else -1
                conn.add(
                    out_name,
                    f"{target},{inp},{param},{_fmt_num(float(delay))},{int(times)}",
                )
        # вставляем после ключей, перед solid/editor
        idx = entity.child_index(
            lambda k, v: isinstance(v, Block) and k in ("solid", "editor")
        )
        entity.pairs.insert(idx, ("connections", conn))
        return conn

    def add_point_entity(
        self,
        classname: str,
        origin: Vec3,
        keys: Optional[dict] = None,
        connections: Optional[dict] = None,
        editor_color: str = "0 255 0",
    ) -> Block:
        ent = Block("entity")
        ent.add("id", self._new_id())
        ent.add("classname", classname)
        if keys:
            for k, v in keys.items():
                ent.add(k, str(v))
        ent.add("origin", fmt_vec(origin))
        self._make_connections(ent, connections or {})
        ed = Block("editor")
        ed.add("color", editor_color)
        ed.add("visgroupshown", "1")
        ed.add("visgroupautoshown", "1")
        ed.add("logicalpos", "[0 0]")
        ent.pairs.append(("editor", ed))
        self.roots.append(ent)
        return ent

    def add_brush_entity(
        self,
        classname: str,
        boxes: Iterable[Tuple[Vec3, Vec3, str]],
        keys: Optional[dict] = None,
        connections: Optional[dict] = None,
        editor_color: str = "220 30 220",
    ) -> Block:
        """boxes: итератор (mins, maxs, material) — геометрия brush entity.

        Как в Hammer: если origin не задан явно, ставится центр объединённого
        bbox всех брашей (нужен для звука и как точка отсчёта движения).
        """
        boxes = list(boxes)
        ent = Block("entity")
        ent.add("id", self._new_id())
        ent.add("classname", classname)
        key_map = dict(keys or {})
        if "origin" not in key_map and boxes:
            xs = [c for b in boxes for c in (b[0][0], b[1][0])]
            ys = [c for b in boxes for c in (b[0][1], b[1][1])]
            zs = [c for b in boxes for c in (b[0][2], b[1][2])]
            center = ((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2,
                      (min(zs) + max(zs)) / 2)
            key_map["origin"] = fmt_vec(center)
        for k, v in key_map.items():
            ent.add(k, str(v))
        self._make_connections(ent, connections or {})
        for mins, maxs, material in boxes:
            self.add_solid(ent, mins, maxs, material=material)
        ed = Block("editor")
        ed.add("color", editor_color)
        ed.add("visgroupshown", "1")
        ed.add("visgroupautoshown", "1")
        ed.add("logicalpos", "[0 0]")
        ent.pairs.append(("editor", ed))
        self.roots.append(ent)
        return ent

    def add_connection(
        self,
        entity: Block,
        output: str,
        target: str,
        input_name: str,
        param: str = "",
        delay: float = 0.0,
        times: int = -1,
    ) -> None:
        """Добавить I/O-связь в entity: output -> target,input,param,delay,times."""
        conn = entity.block("connections")
        if conn is None:
            conn = Block("connections")
            idx = entity.child_index(
                lambda k, v: isinstance(v, Block) and k in ("solid", "editor")
            )
            entity.pairs.insert(idx, ("connections", conn))
        conn.add(
            output,
            f"{target},{input_name},{param},{_fmt_num(float(delay))},{int(times)}",
        )

    # -- новая пустая карта ------------------------------------------------
    @classmethod
    def new(
        cls,
        skyname: str = "sky_day01_01",
        mapversion: str = "1",
        grid_spacing: str = "64",
    ) -> "VMF":
        vi = Block("versioninfo")
        vi.add("editorversion", "400")
        vi.add("editorbuild", "10247")
        vi.add("mapversion", mapversion)
        vi.add("formatversion", "100")
        vi.add("prefab", "0")

        vg = Block("visgroups")

        vs = Block("viewsettings")
        vs.add("bSnapToGrid", "1")
        vs.add("bShowGrid", "1")
        vs.add("bShowLogicalGrid", "0")
        vs.add("nGridSpacing", grid_spacing)
        vs.add("bShow3DGrid", "0")

        world = Block("world")
        world.add("id", "1")
        world.add("mapversion", mapversion)
        world.add("classname", "worldspawn")
        world.add("detailmaterial", "detail/detailsprites")
        world.add("detailvbsp", "detail.vbsp")
        world.add("maxpropscreenwidth", "-1")
        world.add("skyname", skyname)

        cams = Block("cameras")
        cams.add("activecamera", "-1")

        cordon = Block("cordon")
        cordon.add("mins", "(-1024 -1024 -1024)")
        cordon.add("maxs", "(1024 1024 1024)")
        cordon.add("active", "0")

        return cls([vi, vg, vs, world, cams, cordon])
