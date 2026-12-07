-- sv_weather.lua — режим снега.
-- Основной: VMF-объёмы func_precipitation (см. компиляцию карты V5).
-- Фолбэк: если поверхностных объёмов нет (карта не перекомпилирована) —
-- включаем Lua-снег на клиентах (cl_snow.lua).

if not SERVER then return end

local cfg = RMU.Config.Snow

RMU.RegisterSetup("weather", function()
	if not cfg.LuaFallback then
		RMU.SnowLua = false
		RMU.Log("Снег: Lua-фолбэк отключён (только VMF-объёмы)")
		return
	end

	-- считаем func_precipitation с z-макс выше поверхности
	local count = 0
	for _, e in ipairs(ents.FindByClass("func_precipitation")) do
		local zb = e:OBBMaxs()
		local zmax = e:GetPos().z + zb.z
		if zmax > 4000 then count = count + 1 end
	end

	RMU.SnowLua = (count == 0)
	if RMU.SnowLua then
		RMU.Log("Снег: поверхностных func_precipitation не найдено → включён Lua-фолбэк")
	else
		RMU.Log("Снег: найдено поверхностных объёмов " .. count .. " → VMF-режим (Lua выкл)")
	end

	local function send(ply)
		net.Start("rmu_snow")
			net.WriteBool(RMU.SnowLua or false)
		if IsValid(ply) then
			net.Send(ply)
		else
			net.Broadcast()
		end
	end

	timer.Simple(2, function() send(nil) end)
	hook.Add("PlayerInitialSpawn", "RMU_SnowSync", function(ply)
		timer.Simple(5, function()
			if IsValid(ply) then send(ply) end
		end)
	end)
end)
