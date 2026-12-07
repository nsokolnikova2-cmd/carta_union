-- rm_union_init.lua — точка входа аддона RP-карты rp_rishi_moon_union_v5
-- Сервер и клиент: сначала shared, затем realm-специфичные файлы.

local shared = {
	"rm_union/sh_config.lua",
	"rm_union/sh_utils.lua",
}

local server = {
	"rm_union/sv_log.lua",
	"rm_union/sv_panels.lua",
	"rm_union/sv_aa.lua",
	"rm_union/sv_cranes.lua",
	"rm_union/sv_shields.lua",
	"rm_union/sv_frigate.lua",
	"rm_union/sv_teleports.lua",
	"rm_union/sv_weather.lua",
}

local client = {
	"rm_union/cl_hud.lua",
	"rm_union/cl_snow.lua",
}

for _, f in ipairs(shared) do
	if SERVER then include(f) end
	AddCSLuaFile(f)
end

if SERVER then
	for _, f in ipairs(server) do
		local ok, err = pcall(include, f)
		if not ok then
			ErrorNoHalt("[RMU] ошибка загрузки " .. tostring(f) .. ": " .. tostring(err) .. "\n")
		end
	end
	for _, f in ipairs(client) do
		AddCSLuaFile(f)
	end
	util.AddNetworkString("rmu_snow")
	util.AddNetworkString("rmu_notify")
else
	for _, f in ipairs(shared) do
		-- уже добавлены выше через AddCSLuaFile; на клиенте include не нужен (autorun shared выполняется)
	end
end

-- Клиентские файлы: на клиенте autorun выполняется сам, добавляем include
if CLIENT then
	for _, f in ipairs(shared) do
		include(f)
	end
	for _, f in ipairs(client) do
		include(f)
	end
end
