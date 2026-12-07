#!/usr/bin/env python3
"""make_demo_map.py — генератор examples/demo_map.vmf для Garry's Mod.

Демонстрирует API tools/vmf.py и полный набор приёмов entity I/O:
  * запечатанный мир из world-brush'ей (комната с перегородкой);
  * скользящая дверь (func_door) с карманом в перегородке;
  * func_button -> func_door (OnPressed -> Open);
  * trigger_multiple -> logic_relay -> light/env_shake (цепочка с задержками);
  * lua_run (GMod) по входу RunCode;
  * авто-закрытие двери (wait) и вывод OnFullyClosed.

Геометрия перегородки (герметизация проверена вручную, пути двери без коллизий):
  перегородка y 256..272 (16 толщина), комната A: y 0..256, комната B: y 272..512
  проём:      x 208..304, z 0..128
  дверь:      x 208..304, y 256..264, z 0..128 (закрывает проём без щелей)
  карман:     x 304..408, y 256..264, z 0..128 (северная половина, мешок из комнаты A)
  крышка:     x 304..408, y 264..272, z 0..128 (юг — закрывает карман из комнаты B)
  movedir "0 0 0" (+X), travel = OBB-2-lip = 94 (либо 96, если OBBSize уже
  расширен движком) => дверь в открытом виде x 302..400, карман до x 408 — влезает.
  При закрытой двери: проём из A перекрыт дверью (без щелей); ниша (y 264..272)
  — тупик из комнаты B; карман — тупик из комнаты A. Связи A<->B нет.

Запуск:  python3 examples/make_demo_map.py
Затем:   python3 tools/vmf_lint.py examples/demo_map.vmf --fgd <garrysmod.fgd>
"""

from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))

from vmf import VMF  # noqa: E402


def build() -> VMF:
    vmf = VMF.new(skyname="sky_day01_01")
    world = vmf.world
    assert world is not None

    # -- внешняя оболочка: пол, потолок, 4 стены (полностью запечатывает) ----
    vmf.add_solid(world, (-16, -16, -16), (528, 528, 0))     # пол
    vmf.add_solid(world, (-16, -16, 256), (528, 528, 272))   # потолок
    vmf.add_solid(world, (-16, -16, 0), (528, 0, 256))       # север y<0
    vmf.add_solid(world, (-16, 512, 0), (528, 528, 256))     # юг y>512
    vmf.add_solid(world, (-16, 0, 0), (0, 512, 256))         # запад x<0
    vmf.add_solid(world, (512, 0, 0), (528, 512, 256))       # восток x>512

    # -- перегородка с проёмом и карманом для двери --------------------------
    vmf.add_solid(world, (0, 256, 0), (208, 272, 256))       # западный сегмент
    vmf.add_solid(world, (208, 256, 128), (304, 272, 256))   # перемычка над проёмом
    vmf.add_solid(world, (304, 264, 0), (408, 272, 128))     # крышка кармана (юг)
    vmf.add_solid(world, (304, 256, 128), (408, 272, 256))   # над карманом
    vmf.add_solid(world, (408, 256, 0), (512, 272, 256))     # восточный сегмент

    # -- дверь: скользит +X в карман; spawnflags 0 — открывается только I/O --
    #    дверь 96x8x128 точно закрывает проём (x 208..304, z 0..128) без щелей;
    #    карман 104x8x128 (x 304..408) вмещает дверь при travel 94..96.
    door = vmf.add_brush_entity(
        "func_door",
        [((208, 256, 0), (304, 264, 128), "DEV/DEV_MEASUREGENERIC01")],
        keys={
            "targetname": "door1",
            "spawnflags": "0",   # без Touch/Use — управляется только связями
            "speed": "100",
            "wait": "4",         # авто-закрытие через 4 с
            "lip": "0",          # без остатка «нахлёста» при открытии
            "movedir": "0 0 0",  # yaw 0 => +X
        },
        editor_color="220 30 220",
    )

    # -- кнопка у двери (стена комнаты A, западнее проёма) --------------------
    #    spawnflags 1025 = 1 (Don't move — кнопка не анимируется, нет риска
    #    упереться в стену) + 1024 (Use Activates — нажатие E).
    vmf.add_brush_entity(
        "func_button",
        [((160, 248, 64), (192, 256, 96), "brick/brickwall001a")],
        keys={
            "targetname": "btn1",
            "spawnflags": "1025",
            "movedir": "0 90 0",  # «в стену» (+Y); при Don't move не используется
            "speed": "5",
            "wait": "1",
        },
        connections={
            # target, input, param, delay, times (-1 = всегда)
            "OnPressed": [
                ("door1", "Open", "", 0.0, -1),
                ("luarun1", "RunCode", "", 0.2, -1),
            ],
        },
        editor_color="30 180 30",
    )

    # -- триггер в проёме -> реле -> свет + тряска ---------------------------
    vmf.add_brush_entity(
        "trigger_multiple",
        [((196, 240, 0), (316, 288, 96), "TOOLS/TOOLSTRIGGER")],
        keys={
            "targetname": "trig1",
            "spawnflags": "1",   # Clients
            "StartDisabled": "0",
            "wait": "1",
        },
        connections={
            "OnStartTouch": [("relay1", "Trigger", "", 0.0, -1)],
        },
        editor_color="0 160 255",
    )

    vmf.add_point_entity(
        "logic_relay",
        (448, 64, 128),
        keys={"targetname": "relay1"},
        connections={
            "OnTrigger": [
                ("light1", "TurnOff", "", 0.0, -1),
                ("light1", "TurnOn", "", 2.0, -1),   # задержка 2 с
                ("shake1", "StartShake", "", 0.0, -1),
            ],
        },
        editor_color="255 128 0",
    )

    # -- свет с targetname (управляется I/O) --------------------------------
    vmf.add_point_entity(
        "light",
        (256, 128, 200),
        keys={
            "targetname": "light1",
            "_light": "255 255 255 200",
            "_lightHDR": "-1 -1 -1 1",
            "_lightscaleHDR": "1",
            "_quadratic_attn": "1",
            "style": "0",
        },
        editor_color="255 255 0",
    )

    # -- тряска экрана ------------------------------------------------------
    vmf.add_point_entity(
        "env_shake",
        (400, 128, 64),
        keys={
            "targetname": "shake1",
            "amplitude": "4",
            "radius": "500",
            "duration": "1",
            "frequency": "2.5",
        },
        editor_color="255 0 0",
    )

    # -- GMod: запуск Lua-кода по входу из карты ---------------------------
    vmf.add_point_entity(
        "lua_run",
        (128, 128, 128),
        keys={
            "targetname": "luarun1",
            "Code": 'print("[demo_map] lua_run fired at " .. CurTime())',
        },
        editor_color="0 255 128",
    )

    # -- спавн игрока (ноги чуть выше пола, взгляд +Y к двери) --------------
    vmf.add_point_entity(
        "info_player_start",
        (128, 64, 1),
        keys={"angles": "0 90 0"},
        editor_color="0 255 0",
    )

    # -- вывод двери: лог при полном закрытии (демо OnFullyClosed) ----------
    vmf.add_connection(
        door,
        "OnFullyClosed",
        "luarun1",
        "RunCode",
        delay=0.0,
        times=-1,
    )
    return vmf


def main() -> int:
    out = ROOT / "examples" / "demo_map.vmf"
    vmf = build()
    vmf.save(out)
    # round-trip: перечитать и переписать — структура должна совпасть
    text1 = out.read_text(encoding="utf-8")
    vmf2 = VMF.parse(text1)
    text2 = vmf2.dump()
    if text1 != text2:
        out.write_text(text2, encoding="utf-8")
        print(f"{out}: round-trip нормализован (вторая запись стабильна)")
    print(f"{out}: записан, entities={len(vmf2.entities)}, "
          f"solids(world)={len(vmf2.world.blocks('solid')) if vmf.world else 0}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
