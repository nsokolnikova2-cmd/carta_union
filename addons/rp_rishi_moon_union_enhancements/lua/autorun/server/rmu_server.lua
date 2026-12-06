-- =============================================================================
--  Server entry point. Loads config + logic and boots everything after the map
--  has fully spawned. Safe to re-run (cleans up previous instances first).
-- =============================================================================
AddCSLuaFile("rmu/sh_config.lua")
AddCSLuaFile("rmu/sh_utils.lua")
AddCSLuaFile("rmu/cl_weather.lua")

include("rmu/sh_config.lua")
include("rmu/sh_utils.lua")
include("rmu/sv_aa.lua")
include("rmu/sv_cranes.lua")
include("rmu/sv_weather.lua")
include("rmu/sv_frigate.lua")
include("rmu/sv_shields.lua")

local function Cleanup()
    for _, t in ipairs(RMU.AATurrets or {}) do
        for _, e in pairs(t) do if IsEntity(e) then SafeRemoveEntity(e) end end
    end
    RMU.AATurrets = {}

    for _, c in ipairs(RMU.CraneEnts or {}) do SafeRemoveEntity(c) end
    RMU.CraneEnts = {}

    for _, f in ipairs(RMU.ShieldFields or {}) do
        SafeRemoveEntity(f.gen); SafeRemoveEntity(f.shield)
    end
    RMU.ShieldFields = {}

    timer.Remove("RMU_AA")
    timer.Remove("RMU_CraneLift")
    timer.Remove("RMU_FrigateMove")
    timer.Remove("RMU_FrigateLoop")
end

local function Boot()
    Cleanup()
    RMU.InitAA()
    RMU.InitCranes()
    RMU.InitWeather()
    RMU.InitFrigate()
    RMU.InitShields()
    print("[RMU] enhancements loaded: AA, cranes, snow, frigate, shields.")
end

hook.Add("InitPostEntity", "RMU_Boot", Boot)
hook.Add("PostCleanupMap", "RMU_Boot2", Boot)
