# Source SDK (C++) для Garry's Mod — когда и как

GMod — движок Source 1 (sdk2013-подобная база). 95% моддинга — Lua
(см. `gmod-lua.md`). C++ нужен, когда Lua не хватает: производительность,
прямой доступ к движку, новые консольные команды на низком уровне, отладка.

## Как устроен исходник

База: <https://github.com/ValveSoftware/source-sdk-2013> (GPLv3).

```
src/
├── public/            // общие заголовки (mathlib, tier1, interface.h)
├── game/
│   ├── server/        // CServerGameDLL — серверная логика (ваш код сюда)
│   │   ├── doors.cpp  // func_door — как считаются pos1/pos2, travel, lip
│   │   ├── buttons.cpp// func_button — DONTMOVE/USE_ACTIVATES, Press()
│   │   └── ...
│   ├── client/        // CClientGameDLL — клиентская отрисовка/HUD
│   └── shared/        // shared-классы (сущности, видимые обеим сторонам)
├── mathlib/           // Vector/Angle, AngleVectors, трассировка
└── utils/vbsp/        // компилятор карт: map.cpp — парсер VMF (виндинг
                       // plane: PlaneFromPoints, map.cpp:2759)
```

Ключевые идеи:

- **CBaseEntity** и наследники (`CBaseDoor`, `CBaseButton`) — сервер;
  **C_BaseEntity** — клиент. Общая часть в `shared/`.
- Виртуальные хуки: `Spawn()`, `Precache()`, `Think()`, `Use()`,
  `StartTouch()`, `Event_Killed()`, `KeyValue()`, `GetCapability()`...
- I/O реализовано в `CBaseEntity::FireOutput`/`AcceptInput` —
  входы из VMF-connections попадают в `AcceptInput(inputName, activator, ...)`.

## Сборка (Windows)

1. Установить Visual Studio (2019/2022) с C++ workload, Git, Python 3.
2. `git clone https://github.com/ValveSoftware/source-sdk-2013.git`
3. Запустить `src/vpc_scripts/...` — в SDK2013: `createallprojects.bat`
   (или `vs2013.bat` для старого VS; для 2022 нужен патч-скрипт из сообщества).
4. Собрать решение `everything` (vpc генерирует .sln из .vpc-файлов).
5. Результат — библиотеки `server.dll` / `client.dll` в `game/mod`-каталоге.

> GMod **не подменяет** ваши server.dll/client.dll из SDK как есть: свои
> C++-модули для GMod собираются как **стендлонговые DLL-модули**
> (interface-фреймворк `tier1/interface.h`) и подключаются через
> `require`-механизм модулей или engine-команды. Полноценная замена
> server.dll GMod невозможна (закрытая часть движка).

## Типовой C++ модуль (интерфейс)

```cpp
// mymodule.cpp — минимальный скелет
#include "interface.h"
#include "convar.h"

class IMyModule : public IBaseInterface
{
public:
    virtual void Ping() = 0;
};

class CMyModule : public IMyModule
{
public:
    void Ping() override { Msg("pong from C++\n"); }
};

static CMyModule g_MyModule;
EXPOSE_INTERFACE(CMyModule, IMyModule, "MyModule001");
```

- `EXPOSE_INTERFACE` регистрирует класс под именем-версией интерфейса.
- Потребитель: `CreateInterface("MyModule001", nullptr)`.
- Команды: `CON_COMMAND(my_ping, "desc") { ... }`, `ConVar cv("my_cv", "1");`

## Полезные C++-приметы (из реального кода SDK)

```cpp
// doors.cpp: направление движения двери из movedir (yaw/pitch/roll)
Vector moveDir;
AngleVectors(angMoveDir, &moveDir);           // mathlib: углы → единичный вектор

// doors.cpp: ход двери = проекция габарита на moveDir минус lip
Vector vecOBB = m_vecBounds - Vector(2, 2, 2);
m_flSpeed = ...; // travel = DotProductAbs(moveDir, vecOBB) - m_flLip
                 // (полный код: src/game/server/doors.cpp:268)

// buttons.cpp: флаги spawnflags
#define SF_BUTTON_DONTMOVE       1    // не двигать (position2 = position1)
#define SF_BUTTON_USE_ACTIVATES  1024 // только E-использование активирует
```

Это именно то, что отражено в FGD/spawnflags карточек дверей и кнопок —
при сомнениях «что делает флаг» — смотреть исходник, а не wiki.

## Компиляция карт для отладки C++/движка

- vbsp/vvis/vrad из SDK (utils/) собираются вместе с решением.
- GMod принимает готовые .bsp; для C++-отладки карту компилируют тем же
  vbsp, что и игра (версия карты 19/21 — GMod совместим).
- Правило виндинга plane (как vbsp читает `plane` из VMF):
  `map.cpp PlaneFromPoints` — три точки обходятся **по часовой снаружи**.

## Когда брать C++, а когда Lua

| Задача                          | Берём        |
|---------------------------------|--------------|
| Игровая логика, HUD, UI, веб    | Lua          |
| Работа с картой/сущностями      | Lua (`Fire`) |
| Новая сверхбыстрая механика     | C++ модуль   |
| Доступ к engine-интерфейсам     | C++ модуль   |
| Оптимизация горячего цикла      | сначала Lua, потом C++ |
| Полная замена сервера движка    | невозможно в GMod |

## Порядок изучения в этом репозитории

1. `docs/vmf.md` — текст карты.
2. `docs/entities-io.md` — логика карты.
3. `docs/gmod-lua.md` + `examples/lua_addon/` — основной моддинг GMod.
4. `docs/fgd.md` — свои сущности в Hammer.
5. Настоящий документ — точка входа в C++ только при необходимости.
