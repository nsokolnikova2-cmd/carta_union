--[[ client.lua — только клиент.
	 HUD-подсказка и приём net-сообщений от сервера. ]]

if not CLIENT then return end

-- порядок загрузки autorun не гарантирован: подстрахуемся общим кодом
if not MyAddon then include("autorun/shared.lua") end

-- net-строка объявляется на сервере (util.AddNetworkString); клиент может
-- подключиться раньше синхронизации таблицы строк — поэтому pcall + повтор
local function registerPing()
	local ok = pcall(net.Receive, "my_addon_ping", function()
		local msg = net.ReadString()
		MyAddon.Log("сервер: " .. msg)
	end)
	if not ok then
		timer.Simple(1, registerPing)   -- через секунду таблица строк подтянется
	end
end
registerPing()

-- простой HUD-маркер: команда my_addon_hud 0/1
MyAddon.ShowHUD = MyAddon.ShowHUD or false

concommand.Add("my_addon_hud", function(_, _, args)
	MyAddon.ShowHUD = (args[1] == "1")
end)

MyAddon.Hook("HUDPaint", function()
	if not MyAddon.ShowHUD then return end

	local ply = LocalPlayer()
	if not IsValid(ply) then return end

	draw.SimpleText(
		"HP: " .. ply:Health() .. "   " .. MyAddon.PrintPrefix .. "HUD on",
		"DefaultLarge",
		20, ScrH() - 40,
		Color(255, 220, 80),
		TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM
	)
end)
