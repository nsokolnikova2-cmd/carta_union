# Сущности и I/O (Entity Input/Output) — шпаргалка

Любая логика в Source-карте — это сущности + связи между их входами/выходами.
Референс: <https://developer.valvesoftware.com/wiki/Entity_I/O>,
<https://developer.valvesoftware.com/wiki/Targetname>.

## Модель: targetname, выходы, входы

```
Источник                     Цель
classname "func_button"      classname "func_door"
targetname "btn1"            targetname "door1"
connections {                (входы определяются FGD/C++)
	OnPressed "door1,Open,,0,-1"
}
```

- **targetname** — имя сущности, на которое ссылаются связи. Без targetname
  сущность нельзя адресовать (кроме classname-fallback и `!`-специальных имён).
- **Выход (output)** объявляется у источника в `connections`.
- **Вход (input)** — то, что умеет принять цель; набор зависит от classname
  (см. FGD: `input Open(void)`).
- Хранятся только выходы; направление «input → output» трассируется при
  компиляции/запуске.

## Синтаксис строки связи

```
Выход "Цель,Вход,Параметр,Задержка,Повторы"
```

- Задержка — секунды (можно дробную: `0.2`).
- Повторы: `-1` бесконечно, `1` один раз (значение по умолчанию при
  опускании), `0` — никогда не срабатывает (полезно как «выключатель»).
- Пустой параметр пишется как два подряд запятых: `door1,Open,,0,-1`.

## Специальные имена целей

| Имя           | Кто получает                                      |
|---------------|---------------------------------------------------|
| `!activator`  | сущность, вызвавшая выход (игрок нажал кнопку)    |
| `!caller`     | сущность, породившая событие (например, relay)    |
| `!self`       | сама сущность-источник                            |
| `!player`     | первый игрок                                     |
| `!picker`     | сущность под прицелом (для отладочных команд)     |
| `!pvsplayer`  | игрок, чей PVS содержит источник                  |
| `classname`   | если targetname не найден — ищется по classname   |

Имена без `!` и `*`; wildcard — только завершающий `targetname*`.

## Приоритет и порядок

- Связи с одинаковой задержкой срабатывают в порядке записи.
- Цепочка: выход A → вход B → (B порождает свой выход) → ... Задержка
  считается от исходного события, не от конца цепочки.
- Петли возможны — следите за `Повторы`, иначе получите лавину.

## Ключевые spawnflags (частые)

**func_button**: `1` Don't move, `32` Toggle, `256` Touch Activates,
`512` Damage Activates, `1024` Use Activates (default on), `2048` Starts
locked, `4096` Sparks, `16384` Non solid.

**func_door** (base.fgd, класс `Door`): `1` Starts open (устарел, см. ключ
`spawnpos`), `4` Non-solid to Player, `8` Passable, `32` Toggle, `256` Use
Opens, `512` NPCs Can't, `1024` Touch Opens (по умолчанию!), `2048` Starts
locked, `4096` Door Silent.

**trigger_*** (base `TriggerOnce`): `1` Clients (default), `2` NPCs,
`4` Pushables, `8` Physics Objects, `16` Only player ally NPCs,
`32` Only clients in vehicles, `64` Everything, `512` Only clients *not* in
vehicles, `1024` Physics debris, `2048` Only NPCs in vehicles, `4096`
Disallow Bots.

**logic_relay**: `1` Only trigger once, `2` Allow fast retrigger.

## Стандартные цепочки (из examples/demo_map.vmf)

```
func_button OnPressed ──► func_door Open            (прямое управление)
                       ──► lua_run RunCode (delay .2)  (GMod-логика)

trigger_multiple OnStartTouch ──► logic_relay Trigger
logic_relay OnTrigger ──► light TurnOff
                      ──► light TurnOn   (delay 2)    (мигание со сдвигом)
                      ──► env_shake StartShake

func_door OnFullyClosed ──► lua_run RunCode           (событие состояния
                                                       двери: авто-закрытие)
```

## Частые сущности

| Сущность           | Тип    | Назначение                                  |
|--------------------|--------|---------------------------------------------|
| `func_button`      | brush  | кнопка: E/касание/урон → выходы OnPressed   |
| `func_door`        | brush  | дверь: входы Open/Close/Toggle/Lock/Unlock   |
| `trigger_multiple` | brush  | зона: OnStartTouch/OnEndTouch/OnTrigger/OnTouching |
| `logic_relay`      | point  | воронка: Trigger → OnTrigger (задержки)     |
| `logic_case`       | point  | выбор по параметру (In0..In15)              |
| `math_counter`     | point  | счётчик: Add/Sub/SetValue → OnHit           |
| `light`            | point  | свет: TurnOn/TurnOff (есть targetname)      |
| `env_shake`        | point  | тряска экрана: StartShake/StopShake         |
| `lua_run` (GMod)   | point  | RunCode — выполнить строку Lua из карты     |
| `info_player_start`| point  | спавн игрока (нужен минимум 1 для GMod)     |

## Отладка

- `developer 2` в консоли + `dumpeventqueue` — трассировка очереди событий.
- В Hammer: Alt+P — «Check for Problems», панель I/O у любой сущности.
- Линтер: `python3 tools/vmf_lint.py map.vmf --fgd garrysmod.fgd` — проверит
  существование целей, формат строк и соответствие входов/выходов FGD.
