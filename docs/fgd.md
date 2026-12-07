# FGD (Forge Game Data) — определения сущностей — шпаргалка

FGD описывает сущности для Hammer и для валидатора `tools/vmf_lint.py --fgd`.
Референс: <https://developer.valvesoftware.com/wiki/FGD_(file_format)>.

Garry's Mod: `garrysmod/bin/garrysmod.fgd` = `@include "base.fgd"` +
`@include "halflife2.fgd"` (+ свои определения, напр. `lua_run`).
Разобранный пример: 561 класс при полном include (`tools/fgd.py`).

## Директивы

```fgd
@include "base.fgd"                 // подключение другого FGD (поиск рядом
                                     // с файлом или в game dir)
@PointClass base(Targetname, Angles) iconsprite("editor/light.vmt") = light : "Описание"
@BaseClass base(Targetname) = MyBase : "Базовый класс"
@SolidClass base(Targetname) = func_wall : "Brush entity"
@NPCClass / @FilterClass / @FaceList / @IncludeDir — прочие директивы
```

- `base(A, B)` — наследование: класс получает ключи/входы/выходы A и B.
- `iconsprite(...)` — иконка в Hammer.
- `size(x1 y1 z1, x2 y2 z2)` — отображаемый bbox point-сущности.
- `color(r g b)` — цвет в Hammer.
- `studio("model.mdl")` / `sprite("...")` — модель/спрайт для отображения.

## Структура класса

```fgd
@PointClass base(Targetname, Parentname) size(-8 -8 -8, 8 8 8)
    color(255 0 0) = my_trigger : "Моя сущность"
[
	key(integer) : "Целое" : 42 : "Описание"
	name(string) : "Строка" : "дефолт"
	origin(vector) : "Позиция" : "0 0 0"
	flag(choices) : "Флаги" : 0 = [ 1 "Первый" 2 "Второй" ]
	spawnflags(flags) = [ 1 "Клиенты" : 1  2 "NPC" : 0 ]   // :1 = default on
	color255(color) : "Цвет" : "255 255 255"
	target_destination : "Цель"              // поле-ссылка на targetname
	target_source : "Источник"
	node_dest(node) : "Nav-нода"

	input Enable(void) : "Включить"
	input SetValue(string) : "Установить значение"
	output OnFired(string) : "Событие"
]
```

### Типы ключей (первое слово до скобки)

| Тип                | Пример хранения в VMF         |
|--------------------|-------------------------------|
| `integer`          | `"42"`                        |
| `string`           | `"текст"`                     |
| `float`            | `"0.5"`                       |
| `vector`           | `"1 2 3"`                     |
| `angle`            | `"0 90 0"` (pitch yaw roll)   |
| `color` / `color255` | `"255 0 0"`                 |
| `choices`          | значение = ключ списка        |
| `flags`            | битовая маска в десятичном    |
| `target_destination`| targetname другой сущности    |
| `sound` / `material` / `model` | строковые пути        |

### Входы и выходы

```fgd
input  Name(type) : "Описание"    // что МОЖНО послать сущности (в connections)
output Name(type) : "Описание"    // что сущность МОГЛА бы отправить
```

Типы: `void`, `string`, `float`, `integer`, `vector`, `target_destination`...
В VMF параметр входа — всегда строка (после запятой в connections).

## Полный мини-пример: своя сущность

```fgd
@PointClass base(Targetname) iconsprite("editor/env_gunshot.vmt")
    size(-8 -8 -8, 8 8 8) color(0 200 255) = my_beacon : "Мой маяк"
[
	Power(integer) : "Мощность" : 100 : "0..200"
	Target(target_destination) : "Кого пинговать"
	spawnflags(flags) =
	[
		1 "Включён при спавне" : 1
	]
	input Ping(void) : "Один пинг"
	input SetPower(integer) : "Сменить мощность"
	output OnPinged(void) : "Пинг выполнен"
]
```

Использование в VMF:

```
entity
{
	id "55"
	classname "my_beacon"
	targetname "beacon1"
	Power "150"
	connections
	{
		OnPinged "my_beacon,SetPower,50,1,-1"   // пример: сам на себя
	}
}
```

Проверка:

```bash
python3 tools/vmf_lint.py map.vmf --fgd my.fgd
```

Линтер сверит: classname существует, каждый вход/выход из connections
объявлен в FGD (иначе ERROR), типы параметров — построчно.

## Как GMod использует FGD

- FGD нужен **только Hammer** (и линтеру) — сама игра его не читает.
- В игре сущность определяется кодом (Lua `scripted_ents` или C++); FGD —
  лишь описание для редактора и компилятора.
- Соответствие FGD ↔ реальность: если в FGD объявлен `input Foo`, а в Lua
  нет обработки `Foo` — вход проигнорируется молча.
