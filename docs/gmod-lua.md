# Garry's Mod: Lua-аддоны — быстрый старт

GMod почти весь моддинг делает на Lua. C++ нужен редко (см. `source-sdk.md`).
Практический пример аддона: `examples/lua_addon/`.

## Структура аддона

```
my_addon/
├── addon.json                 // метаданные (обязателен для workshop/загрузки)
└── lua/
    ├── autorun/
    │   ├── shared.lua         // клиент + сервер
    │   ├── server.lua         // только сервер
    │   └── client.lua         // только клиент
    ├── entities/              // scripted entities (SENT)
    │   └── ent_my_button/
    │       ├── shared.lua
    │       ├── init.lua       // сервер
    │       └── cl_init.lua    // клиент
    ├── weapons/               // оружие (SWEP)
    ├── effects/               // эффекты
    └── modules/               // библиотеки (require'ятся)
```

Куда класть: `GarrysMod/garrysmod/addons/my_addon/`.
Загрузка: `lua/autorun/*` выполняется при старте сервера (shared/server)
и клиента (shared/client) — **до** загрузки карты.

`addon.json` минимум:

```json
{
	"title": "My Addon",
	"type": "tool",
	"tags": ["fun", "roleplay"],
	"ignore": []
}
```

## Язык: базовые напоминания

```lua
local x = 10                     -- локальная переменная
local t = { a = 1, [2] = "two" } -- таблица (и массив, и хэш одновременно)
function foo(a, ...) return a end
if cond then ... elseif ... else ... end
for i = 1, 10 do end
for k, v in pairs(t) do end
x = x or default                -- элвис-оператор
print(tostring(1) .. " " .. 3)  -- конкатенация .., всё приводится вручную
```

Важно: **нет `!=`** (только `~=`), **нет `++`**, `nil` — пусто, `&&/||`
не работать (только `and/or`).

## Хуки (главный механизм)

```lua
-- shared.lua / server.lua
hook.Add("PlayerSpawn", "MyAddonSpawn", function(ply)
    ply:SetHealth(200)
end)

hook.Remove("PlayerSpawn", "MyAddonSpawn")   -- обязательно при перезагрузке!
```

Имена хуков: `PlayerSpawn`, `PlayerDeath`, `Think`, `Tick`, `HUDPaint`,
`PlayerSay`, `Initialize`, `PostCleanupMap`, `EntityTakeDamage`...
Полный список: в игре `lua_run print(hook.GetTable())` или wiki.

Свой хук:

```lua
hook.Run("MyEvent", arg1)                       -- вызвать
hook.Add("MyEvent", "id", function(a) end)      -- слушать
```

## Таймеры

```lua
timer.Simple(2, function() print("через 2 сек") end)

timer.Create("MyLoop", 1, 0, function() end)    -- каждую секунду, 0 = вечно
timer.Remove("MyLoop")
```

## Консольные команды и чат

```lua
-- server.lua
concommand.Add("my_heal", function(ply, cmd, args)
    if not IsValid(ply) then return end         -- dedicated server = NULL
    ply:SetHealth(tonumber(args[1]) or 200)
end)

hook.Add("PlayerSay", "my_chat", function(ply, text)
    if text == "!heal" then ply:SetHealth(200) return "" end  -- "" = скрыть
end)
```

## Сетевые сообщения (клиент ↔ сервер)

```lua
-- shared.lua: объявление ОБЯЗАТЕЛЬНО до первого use
util.AddNetworkString("my_addon_ping")          -- серверная сторона

-- сервер → клиент
net.Start("my_addon_ping")
    net.WriteUInt(ply:UserID(), 32)
    net.WriteString("привет")
net.Send(ply)

-- клиент: приём
net.Receive("my_addon_ping", function()
    local id = net.ReadUInt(32)
    local msg = net.ReadString()
    chat.AddText("Сервер говорит: " .. msg)
end)
```

Типы: `WriteUInt/ReadUInt(bits)`, `WriteString`, `WriteFloat`, `WriteBool`,
`WriteEntity`, `WriteVector` (Vector — не таблица! `net.WriteVector(v)`).

## Работа с сущностями

```lua
local e = ents.Create("prop_physics")          -- SENT/класс из игры
if not IsValid(e) then return end
e:SetModel("models/props_junk/wood_crate01a.mdl")
e:SetPos(Vector(0, 0, 100))
e:Spawn()
e:Activate()

local door = ents.FindByName("door1")[1]       -- найти по targetname карты
if IsValid(door) then
    door:Fire("Open", "", 0)                   -- ВХОД из I/O (как в VMF!)
    door:Fire("Toggle")
end

-- смотреть, что карта послала тебе (например, lua_run в карте):
--   Code: my_addon_on_map_event()
```

**Карта → Lua**: `lua_run` (вход `RunCode`, ключ `Code`) или `lua_run` с
параметром через `RunPassedCode`. **Lua → карта**: `ent:Fire("Input")` —
работает для любых входов из FGD.

## Типы данных, которые ломают новичков

```lua
Vector(1, 2, 3)          -- НЕ {1,2,3}; Angle(p, y, r) отдельный тип
LocalToWorld(v)          -- преобразование локальных координат
IsValid(x)               -- вместо x != nil (entity/ply могут быть NULL)
istserver                -- глобальное: true на сервере
util.TraceLine({ start = a, end = b, filter = ent })  -- трассировка
```

## Отладка

- `print(...)` → консоль сервера (F6 / dedicated-лог) или `MsgN`.
- Ошибки Lua видны сразу: `lua_run` в консоли, красный текст с номером строки.
- `debug.Trace()` — стек вызовов.
- Перезагрузка аддона без рестарта: изменённый `autorun` требует
  `changelevel` или рестарта; для быстрой итерации — `include("...")` вручную.
- Клиентский код не видит серверные переменные — только через net/hooks.

## Типичная архитектура аддона-плагина

```lua
-- shared.lua
MyAddon = MyAddon or {}               -- глобальный namespace (аккуратно с именами)
MyAddon.Config = { damage = 10 }

-- server.lua
hook.Add("EntityTakeDamage", "MyAddonDmg", function(tgt, dmg)
    dmg:SetDamage(dmg:GetDamage() * MyAddon.Config.damage)
end)
```
