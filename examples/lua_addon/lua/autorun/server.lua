--[[ server.lua — только сервер.
	 Отвечает на события карты (lua_run из demo_map.vmf) и даёт команды. ]]

if not SERVER then return end

-- порядок загрузки autorun не гарантирован: подстрахуемся общим кодом
if not MyAddon then include("autorun/shared.lua") end

util.AddNetworkString("my_addon_ping")   -- без этого клиент не сможет читать net

-- Карта demo_map.vmf вызывает в lua_run:
--   Code: my_addon_on_map_event()
-- т.е. каждое срабатывание lua_run.RunCode приходит сюда.
-- Параметр RunPassedCode (если используется) приходит аргументом.

function my_addon_on_map_event()
	MyAddon.Log("событие из карты (lua_run)")
	hook.Run("CartaUnionMapEvent")
end

-- аргументная версия: вход RunPassedCode("...")
function my_addon_on_map_event_arg(arg)
	MyAddon.Log("событие из карты: " .. tostring(arg))
end

-- команда: my_addon_status  — статус двери/кнопки на текущей карте
concommand.Add("my_addon_status", function(ply)
	local door = ents.FindByName("door1")[1]
	if IsValid(door) then
		MyAddon.Log("door1: open=" .. tostring(door:GetInternalVariable("m_toggle_state", 0)))
	else
		MyAddon.Log("door1 не найдена (карта без demo-двери?)")
	end
end)

-- команда: my_addon_open — дверь из карты, как если бы нажали кнопку
concommand.Add("my_addon_open", function(ply)
	local door = ents.FindByName("door1")[1]
	if IsValid(door) then
		door:Fire("Open", "", 0)          -- вход из FGD, тот же канал, что I/O в VMF
		MyAddon.Log("door1: Open отправлен")
	end
end)

-- логика на событие двери: тот же targetname, что в connections VMF
MyAddon.Hook("CartaUnionMapEvent", function()
	MyAddon.Log("дверь отработала — включаем 'свой' эффект")
	for _, ply in ipairs(player.GetAll()) do
		ply:SetHealth(math.min(ply:Health() + 25, ply:GetMaxHealth()))
		net.Start("my_addon_ping")
			net.WriteString("дверь сработала, +25 HP")
		net.Send(ply)
	end
end)
