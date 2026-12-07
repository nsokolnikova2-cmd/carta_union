--[[ shared.lua — выполняется и на сервере, и на клиенте.
	 Здесь — конфиг и общие утилиты. ]]
MyAddon = MyAddon or {}

MyAddon.PrintPrefix = "[CartaUnion] "

-- безопасный вывод: сервер пишет в консоль, клиент — в чат/консоль
function MyAddon.Log(msg)
	if SERVER then
		print(MyAddon.PrintPrefix .. msg)
	else
		chat.AddText(Color(120, 200, 255), MyAddon.PrintPrefix, color_white, msg)
	end
end

-- хуки должны регистрироваться с уникальным id, чтобы hook.Remove работал
MyAddon.Hooks = {}

function MyAddon.Hook(name, fn)
	local id = "MyAddon." .. name
	hook.Remove(name, id)
	hook.Add(name, id, fn)
	table.insert(MyAddon.Hooks, name)
end
