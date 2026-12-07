# carta_union

Подготовка к работе с картами и моддингом **Garry's Mod** (Source 1, VMF):
редактирование VMF текстом, сущности и I/O-логика, Lua-аддоны и Source SDK.

## Обучение (docs)

| Документ | О чём |
|----------|-------|
| [docs/vmf.md](docs/vmf.md) | VMF как текст: структура файла, side/plane, entity, connections, типичные ошибки |
| [docs/entities-io.md](docs/entities-io.md) | Сущности и I/O: targetname, входы/выходы, специальные имена, spawnflags, цепочки, отладка |
| [docs/fgd.md](docs/fgd.md) | FGD: определения сущностей, ключи, входы/выходы, своя сущность для Hammer |
| [docs/gmod-lua.md](docs/gmod-lua.md) | GMod Lua: структура аддона, хуки, таймеры, net, сущности, карта↔Lua |
| [docs/source-sdk.md](docs/source-sdk.md) | Source SDK (C++): структура исходника, модули, когда C++, когда Lua |

## Инструменты (tools)

```bash
# разобрать и перегенерировать VMF (round-trip)
python3 -c "from tools.vmf import VMF; VMF.load('examples/demo_map.vmf').save('/tmp/out.vmf')"

# валидация карты: структура, геометрия (виндинг plane), I/O, FGD
python3 tools/vmf_lint.py examples/demo_map.vmf --fgd /path/to/garrysmod.fgd
python3 tools/vmf_lint.py map1.vmf map2.vmf -q      # exit 0 = ошибок нет
python3 tools/vmf_lint.py map.vmf --fgd g.fgd --strict   # warnings → errors

# распарсить FGD и получить определения сущностей
python3 -c "from tools.fgd import load_fgd; c=load_fgd('/tmp/gmod.fgd'); print(len(c['classes']))"
```

- `tools/vmf.py` — парсер/генератор VMF: `VMF.new/parse/load/save`,
  `add_point_entity/add_brush_entity/add_connection`, `box_faces`
  (параллелепипед → 6 side с корректным виндингом), `validate_solid_planes`.
- `tools/fgd.py` — парсер FGD: `@include`, `base()`, `body`, `spawnflags`,
  `resolve(cls)` → ключи/входы/выходы с учётом наследования.
- `tools/vmf_lint.py` — CLI-валидатор (см. команды выше).

## Примеры (examples)

- `examples/demo_map.vmf` — карта-демо (две комнаты, дверь, кнопка,
  триггер→реле→свет/тряска, `lua_run`, `info_player_start`); генерируется:
  `python3 examples/make_demo_map.py`; линт: OK (entities=8, world solids=11,
  connections=7 при `--fgd garrysmod.fgd`).
- `examples/lua_addon/` — минимальный Lua-аддон GMod: `addon.json`,
  `lua/autorun/{shared,server,client}.lua` — обработчик `lua_run` с карты,
  консольные команды, HUD; см. [docs/gmod-lua.md](docs/gmod-lua.md).

## Схема связей

```
VMF (текст карты) ──парсер──► tools/vmf.py ──► lint/генератор
      │                                        │
      │  I/O-строки connections                │ сверка с
      ▼                                        ▼
FGD (описание классов) ──────────► tools/vmf.py + tools/fgd.py
      │
      ▼
Lua-аддон (garrysmod/addons/...) ◄──► карта через lua_run / ent:Fire()
```
