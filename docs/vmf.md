# VMF: формат карт Valve (шпаргалка)

VMF (Valve Map Format) — текстовый формат карт Hammer. Разбирается `tools/vmf.py`,
валидируется `tools/vmf_lint.py`. Официальная спецификация:
<https://developer.valvesoftware.com/wiki/Valve_Map_Format>

## Структура файла

```
versioninfo   { editorversion 400, formatversion 100, prefab "0" }
visgroups     { ... }          // группы визуальности Hammer (дерево)
viewsettings  { ... }          // настройки вида (gridgap и т.п.)
world         { ... }          // ВСЯ геометрия мира (worldspawn)
entity        { ... }          // точечная или brush-сущность
entity        { ... }          // ...ещё сущности (плоский список, без обёртки)
cameras       { activecamera "-1", camera { position look } }
cordon        { mins maxs active "0" }   // выделенная область
```

Порядок блоков стандартный (Hammer пишет именно так). Сущности — отдельные
корневые блоки `entity`, **без** обёртки `entities { }` (её нет в реальных VMF).

## Синтаксис

- Блок: `имя { ... }`, имя **без кавычек**.
- Ключ: `ключ "значение"` — значения всегда в двойных кавычках.
- Экранирование внутри значения: `\"`, `\\`, `\n`, `\t`, `\r`.
- Пустые строки и комментарии Hammer не пишет; round-trip
  (`parse → dump → parse`) обязан давать байт-в-байт тот же текст —
  `examples/make_demo_map.py` проверяет это при каждой генерации.

## world (worldspawn)

```
world
{
	id "1"
	skyname "sky_day01_01"     // обязательно для compile
	mapversion "1"
	className "worldspawn"
	maxpropscreenwidth "-1"
	solidprops "1"
	solid { id "..." side { ... } editor { ... } }
	solid { ... }              // НЕТ entities-обёртки: world содержит только solid
}
```

## solid и side (геометрия)

```
solid
{
	id "12"
	side
	{
		id "13"
		plane "(x0 y0 z0) (x1 y1 z1) (x2 y2 z2)"   // 3 точки, по часовой СНАРУЖИ
		material "BRICK/BRICKWALL001A"
		uaxis "[1 0 0 0.25]"        // ось U, сдвиг, масштаб 0.25
		vaxis "[0 -1 0 0.25]"
		rotation "0"
		lightmapscale "16"
		smoothing_groups "0"
	}
	... // >= 4 side, иначе vbsp ругнётся
	editor { color "220 220 220" visgroupshown "1" visgroupautoshown "1" }
}
```

### Правило виндинга плоскости (самое важное!)

Три точки плоскости идут **по часовой стрелке, если смотреть снаружи браша
внутрь**. Нормаль, наружная из браша:

```
normal = normalize( (p0 - p1) × (p2 - p1) )
```

Неверный виндинг → браш «вывернут наизнанку», vbsp выдаёт ошибку или карту
ломает. Проверка всех геометрии: `python3 tools/vmf_lint.py FILE` (метод
перечисления вершин, не bbox-приближение).

## entity

```
entity
{
	id "79"
	classname "func_door"
	targetname "door1"
	spawnflags "0"
	origin "256 260 64"        // центр браша — обязателен для brush entities
	movedir "0 0 0"            // угол (pitch yaw roll), 0 0 0 = +X
	connections                // ОБЯЗАТЕЛЬНО после ключей, до solid/editor
	{
		OnPressed "door1,Open,,0,-1"
	}
	solid { ... }              // только для brush entities
	editor { ... }
}
```

- **id** — уникален *внутри категории* (side/solid/entity считаются отдельно);
  на практике безопаснее глобальный счётчик (так делает `tools/vmf.py`).
- **origin** — для brush entities Hammer пишет центр bbox; влияет на позицию
  звука и как точка отсчёта движения (`m_vecPosition1 = GetLocalOrigin()`).
- Порядок ключей не важен, важен порядок блоков `connections` → `solid` →
  `editor`.

## connections (I/O)

Формат значения — **одна строка через запятую** (до L4D2, в т.ч. GMod):

```
ИмяВхода "Цель,Вход,Параметр,Задержка,Повторы"
```

| Поле       | Пример        | Пояснение                                    |
|------------|---------------|----------------------------------------------|
| ИмяВхода   | `OnPressed`   | имя **выхода** у источника                   |
| Цель       | `door1`       | targetname цели; `!activator`, `!caller`, `!self`, `!player` |
| Вход       | `Open`        | имя **входа** цели                           |
| Параметр   | `""`          | строка (для `RunCode` — сам Lua-код)         |
| Задержка   | `0.2`         | секунды, десятичная точка                    |
| Повторы    | `-1`          | `-1` = всегда, `1` = один раз, `0` = не выстрелит |

Пример:

```
connections
{
	OnPressed "door1,Open,,0,-1"
	OnPressed "luarun1,RunCode,print(1),0.2,-1"
}
```

Правила (проверяются линтером):
- минимум 5 полей; задержка — число; повторы — целое;
- цель с `targetname` должна существовать в карте (иначе WARNING,
  `--strict` — ERROR);
- `&i` в имени цели — префикс инстансов, линтер пропускает (INFO).

## Типичные ошибки при ручном редактировании

1. Неверный виндинг `plane` → ломаная геометрия.
2. Дубль `id` в одной категории.
3. Пропущенное поле в connections («Hammer падает, если среднее значение
   пропущено» — пишите все 5 полей, даже пустые).
4. Обёртка `entities { }` вокруг entity — валидный VMF так не пишет.
5. Brush entity без `origin`.

## Проверка

```bash
python3 tools/vmf_lint.py examples/demo_map.vmf            # базово
python3 tools/vmf_lint.py map.vmf --fgd garrysmod.fgd -q   # + сверка I/O с FGD
```
