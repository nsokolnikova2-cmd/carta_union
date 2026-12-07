#!/usr/bin/env python3
"""vmf_lint.py — валидатор VMF-карт (Source 1 / Garry's Mod).

Проверки:
  1.  Структура: worldspawn есть, у каждого entity есть classname.
  2.  ID: уникальность в пределах каждой категории (side / solid / entity).
  3.  Геометрия solid'ов: >=4 плоскостей, выпуклый объём, нормали наружу
      (правило map.cpp: normal = (p0-p1) x (p2-p1)), реальные грани.
  4.  Материалы: заполнены, осевые текстуры на гранях (uaxis/vaxis).
  5.  I/O connections: формат "target,input,param,delay,times", delay — число,
      times — целое; targetname существует среди entity (или special !..., или
      classname, или wildcard 'area*'); при наличии FGD — output существует
      у источника, input у цели.
  6.  info_player_start присутствует (для GMod/HL2 карт).
  7.  Триггерные brush entity используют TOOLS/TOOLSTRIGGER.

Использование:
  python3 tools/vmf_lint.py maps/demo.vmf [--fgd path/to/garrysmod.fgd] [-q]
Код возврата: 0 — нет ошибок, 1 — есть ошибки, 2 — файл не разобрался.
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path
from typing import Dict, List, Optional, Set, Tuple

sys.path.insert(0, str(Path(__file__).resolve().parent))

from vmf import VMF, Block, validate_solid_planes  # noqa: E402

try:
    from fgd import Fgd
except ImportError:  # pragma: no cover
    Fgd = None  # type: ignore

# Спец-имена targetname (!...) и служебные цели, не требующие существования
SPECIAL_TARGETS = {
    "!activator",
    "!caller",
    "!self",
    "!player",
    "!picker",
    "!pvsplayer",
    "!pvs",
    "!team",
    "!teamname",
    "worldspawn",
}

# Известные "вечные" input'ы, которые есть у любой entity (CBaseEntity)
UNIVERSAL_INPUTS = {"Kill", "AddOutput", "FireUser1", "FireUser2", "FireUser3", "FireUser4"}

TRIGGER_PREFIX = "trigger_"
TRIGGER_MATERIALS = {"TOOLS/TOOLSTRIGGER"}


class Report:
    def __init__(self) -> None:
        self.errors: List[str] = []
        self.warnings: List[str] = []
        self.infos: List[str] = []

    def error(self, msg: str) -> None:
        self.errors.append(msg)

    def warn(self, msg: str) -> None:
        self.warnings.append(msg)

    def info(self, msg: str) -> None:
        self.infos.append(msg)

    @property
    def ok(self) -> bool:
        return not self.errors


def _parse_vec3(s: str) -> Optional[Tuple[float, float, float]]:
    parts = s.split()
    if len(parts) != 3:
        return None
    try:
        return (float(parts[0]), float(parts[1]), float(parts[2]))
    except ValueError:
        return None


def _parse_plane(s: str) -> Optional[list]:
    """'(x y z) (x y z) (x y z)' -> [(p0,p1,p2)] или None."""
    import re

    pts = re.findall(r"\(([^)]+)\)", s)
    if len(pts) != 3:
        return None
    vecs = []
    for p in pts:
        v = _parse_vec3(p.strip())
        if v is None:
            return None
        vecs.append(v)
    return tuple(vecs)  # type: ignore[return-value]


def lint_file(
    path: Path,
    fgd: Optional["Fgd"] = None,
    quiet: bool = False,
    strict: bool = False,
) -> Report:
    rep = Report()
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError as e:
        rep.error(f"не удалось прочитать файл: {e}")
        return rep

    try:
        vmf = VMF.parse(text)
    except Exception as e:  # noqa: BLE001
        rep.error(f"ошибка разбора VMF: {e}")
        return rep

    # --- 1. структура ----------------------------------------------------
    world = vmf.world
    if world is None:
        rep.error("отсутствует блок world (worldspawn)")
        return rep
    if world.get("classname") != "worldspawn":
        rep.error(f'world имеет classname="{world.get("classname")}", ожидался worldspawn')
    if not world.blocks("solid"):
        rep.error("worldspawn не содержит ни одного solid — карта пуста")

    entities = vmf.entities
    for idx, ent in enumerate(entities):
        cn = ent.get("classname")
        if not cn:
            rep.error(f"entity[{idx}] (id={ent.get('id')}) без classname")

    # --- 2. ID ------------------------------------------------------------
    for category in ("side", "solid", "entity"):
        seen: Dict[str, int] = {}
        for blk in vmf.all_blocks(category):
            i = blk.get("id")
            if i is None:
                rep.error(f"{category} без id")
                continue
            seen[i] = seen.get(i, 0) + 1
        dups = [i for i, c in seen.items() if c > 1]
        if dups:
            rep.error(
                f"дубликаты id в категории '{category}': {', '.join(sorted(dups, key=int)[:10])}"
            )

    # --- 3+4. геометрия и материалы --------------------------------------
    def check_solids(container: Block, where: str) -> None:
        for si, solid in enumerate(container.blocks("solid")):
            sides = solid.blocks("side")
            if len(sides) < 4:
                rep.error(f"{where} solid id={solid.get('id')}: {len(sides)} граней (<4)")
                continue
            planes = []
            bad_plane = False
            for side in sides:
                pl = side.get("plane")
                mat = side.get("material")
                if not mat:
                    rep.error(
                        f"{where} solid id={solid.get('id')}: side id={side.get('id')} без material"
                    )
                parsed = _parse_plane(pl) if pl else None
                if parsed is None:
                    rep.error(
                        f"{where} solid id={solid.get('id')}: side id={side.get('id')} "
                        f'некорректный plane "{pl}"'
                    )
                    bad_plane = True
                    continue
                if side.get("uaxis") is None or side.get("vaxis") is None:
                    rep.warn(
                        f"{where} solid id={solid.get('id')}: side id={side.get('id')} "
                        "без uaxis/vaxis (Hammer допишет при открытии)"
                    )
                planes.append(parsed)
            if bad_plane:
                continue
            problems = validate_solid_planes(planes)
            for p in problems:
                rep.error(f"{where} solid id={solid.get('id')}: {p}")

    check_solids(world, "world")
    for ent in entities:
        cn = ent.get("classname") or "?"
        if ent.blocks("solid"):
            check_solids(ent, f"entity '{cn}' id={ent.get('id')}")

    # --- 5. I/O connections ----------------------------------------------
    # индекс targetname -> entity
    by_targetname: Dict[str, List[Block]] = {}
    classnames_present: Set[str] = set()
    for ent in entities:
        cn = ent.get("classname")
        if cn:
            classnames_present.add(cn)
        tn = ent.get("targetname")
        if tn:
            by_targetname.setdefault(tn, []).append(ent)

    def target_exists(target: str) -> bool:
        if not target:
            return False
        if target in SPECIAL_TARGETS:
            return True
        if target in by_targetname:
            return True
        if target in classnames_present:
            return True
        if target.endswith("*"):
            prefix = target[:-1]
            if any(t.startswith(prefix) for t in by_targetname):
                return True
            if any(c.startswith(prefix) for c in classnames_present):
                return True
        return False

    def check_connections(ent: Block) -> None:
        cn = ent.get("classname") or "?"
        where = f"entity '{cn}' id={ent.get('id')}"
        conn = ent.block("connections")
        if conn is None:
            return
        src_inputs: Set[str] = set()
        src_outputs: Set[str] = set()
        if fgd and cn in fgd.classes:
            src_inputs, src_outputs = fgd.resolve(cn)

        for out_name, values in conn.pairs:
            if isinstance(values, Block):
                rep.error(f"{where}: блок connections вместо строки вывода")
                continue
            # Пустая строка вывода — безобидный артефакт Hammer (встречается
            # в реальных картах), но бесполезна: предупреждаем.
            if out_name == "" and (not values or values.startswith(",")):
                rep.warn(f'{where}: пустая строка вывода "{values}"')
                continue
            # Instance fixup: цели вида 'name_&i_...' разрешаются при
            # инстансировании префаба — в одиночной карте их не существует.
            fields_probe = values.split(",")
            if len(fields_probe) >= 1 and "&i" in fields_probe[0]:
                rep.info(
                    f"{where}: '{out_name}' -> '{fields_probe[0]}' — "
                    "instance-fixup цель (норма для префабов)"
                )
                continue
            # output существует у источника?
            if fgd and src_outputs and out_name not in src_outputs:
                rep.error(
                    f"{where}: вывод '{out_name}' не существует у '{cn}' (по FGD)"
                )
            fields = values.split(",")
            if len(fields) < 5:
                rep.error(
                    f"{where}: '{out_name}' -> \"{values}\" — ожидается "
                    "target,input,param,delay,times (5 полей)"
                )
                continue
            # param может содержать запятые? В VMF формат фиксированный: 5 полей,
            # но на всякий случай склеиваем середину.
            if len(fields) > 5:
                target = fields[0]
                input_name = fields[1]
                param = ",".join(fields[2:-2])
                delay_s, times_s = fields[-2], fields[-1]
            else:
                target, input_name, param, delay_s, times_s = fields

            if not target:
                (rep.error if strict else rep.warn)(f"{where}: '{out_name}' — пустой target")
                continue
            if not input_name:
                (rep.error if strict else rep.warn)(f"{where}: '{out_name}' — пустой input")
                continue
            try:
                float(delay_s)
            except ValueError:
                rep.error(
                    f"{where}: '{out_name}' — delay '{delay_s}' не число"
                )
            try:
                times_i = int(times_s)
                if times_i == 0:
                    rep.warn(
                        f"{where}: '{out_name}' — times=0 (связь никогда не сработает)"
                    )
            except ValueError:
                rep.error(f"{where}: '{out_name}' — times '{times_s}' не целое")
                times_i = None

            if target and not target_exists(target):
                # В GMod entity может создаваться Lua в рантайме (traplua и
                # т.п.) — по умолчанию предупреждение, --strict — ошибка.
                (rep.error if strict else rep.warn)(
                    f"{where}: '{out_name}' -> target '{target}' не найден "
                    "(нет entity с таким targetname/classname; "
                    "возможно, создаётся Lua в рантайме)"
                )
            elif fgd and target in by_targetname:
                # проверить input у каждой цели
                for t_ent in by_targetname[target]:
                    t_cn = t_ent.get("classname") or "?"
                    if t_cn not in fgd.classes:
                        continue
                    t_in, _ = fgd.resolve(t_cn)
                    if (
                        input_name not in t_in
                        and input_name not in UNIVERSAL_INPUTS
                    ):
                        rep.error(
                            f"{where}: '{out_name}' -> '{target}' ({t_cn}): "
                            f"input '{input_name}' не существует (по FGD)"
                        )
            elif fgd and target in classnames_present and target not in by_targetname:
                t_in, _ = fgd.resolve(target)
                if input_name not in t_in and input_name not in UNIVERSAL_INPUTS:
                    rep.error(
                        f"{where}: '{out_name}' -> classname '{target}': "
                        f"input '{input_name}' не существует (по FGD)"
                    )

    for ent in entities:
        check_connections(ent)

    # --- 6. info_player_start --------------------------------------------
    if not any(
        (e.get("classname") == "info_player_start") for e in entities
    ):
        rep.warn("нет info_player_start — игрок не сможет заспавниться")

    # --- 7. триггеры ------------------------------------------------------
    for ent in entities:
        cn = ent.get("classname") or ""
        if cn.startswith(TRIGGER_PREFIX) and ent.blocks("solid"):
            for solid in ent.blocks("solid"):
                for side in solid.blocks("side"):
                    mat = side.get("material") or ""
                    if mat and mat.upper() not in TRIGGER_MATERIALS:
                        rep.warn(
                            f"entity '{cn}' id={ent.get('id')}: материал '{mat}' "
                            "на триггере (обычно TOOLS/TOOLSTRIGGER)"
                        )
                        break

    # --- сводка info ------------------------------------------------------
    n_conn = 0
    for ent in entities:
        conn = ent.block("connections")
        if conn:
            n_conn += sum(1 for _, v in conn.pairs if not isinstance(v, Block))
    rep.info(
        f"solids(world)={len(world.blocks('solid'))} entities={len(entities)} "
        f"connections={n_conn}"
    )
    return rep


def main(argv: Optional[List[str]] = None) -> int:
    ap = argparse.ArgumentParser(description="Валидатор VMF-карт Source 1 / GMod")
    ap.add_argument("files", nargs="+", type=Path, help="VMF-файлы")
    ap.add_argument("--fgd", type=Path, default=None, help="FGD для проверки I/O")
    ap.add_argument("-q", "--quiet", action="store_true", help="только ошибки")
    ap.add_argument(
        "--strict",
        action="store_true",
        help="висячие target'ы и пустые выводы считать ошибками",
    )
    args = ap.parse_args(argv)

    fgd = None
    if args.fgd is not None:
        if Fgd is None:
            print("FGD-модуль недоступен", file=sys.stderr)
            return 2
        try:
            fgd = Fgd.load(args.fgd)
        except OSError as e:
            print(f"не удалось прочитать FGD {args.fgd}: {e}", file=sys.stderr)
            return 2
        print(f"FGD: {args.fgd} — классов: {len(fgd.classes)}")

    exit_code = 0
    for f in args.files:
        rep = lint_file(f, fgd=fgd, quiet=args.quiet, strict=args.strict)
        status = "OK" if rep.ok else "FAIL"
        print(f"== {f}: {status}")
        for m in rep.errors:
            print(f"  ERROR: {m}")
        for m in rep.warnings:
            if not args.quiet:
                print(f"  WARN:  {m}")
        for m in rep.infos:
            if not args.quiet:
                print(f"  info:  {m}")
        if not rep.ok:
            exit_code = 1
        if not rep.ok and not rep.errors:
            exit_code = 1
    return exit_code


if __name__ == "__main__":
    sys.exit(main())
