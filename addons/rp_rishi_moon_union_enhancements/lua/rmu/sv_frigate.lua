-- =============================================================================
--  4) FRIGATE "SHCHEDRY"  -- flies in, sized like the Acclamator
-- =============================================================================
RMU = RMU or {}

local function FlyIn()
    local mdl = RMU.Frigate.Model
    if mdl == "" then return end

    local frig = ents.Create("prop_dynamic")
    frig:SetModel(mdl)
    frig:SetPos(RMU.Frigate.Start)
    frig:Spawn(); frig:Activate()
    frig:EmitSound(RMU.Frigate.Sound, 0, 100, 0.6)

    local startT = CurTime()
    local s, e = RMU.Frigate.Start, RMU.Frigate.End
    timer.Create("RMU_FrigateMove", 0.1, 0, function()
        if not IsValid(frig) then timer.Remove("RMU_FrigateMove"); return end
        local k = math.Clamp((CurTime() - startT) / RMU.Frigate.FlyTime, 0, 1)
        frig:SetPos(LerpVector(k, s, e))
        frig:SetAngles(Angle(0, 90, 0))
        if k >= 1 then timer.Remove("RMU_FrigateMove") end
    end)
end

function RMU.InitFrigate()
    FlyIn()
    if RMU.Frigate.Loop then
        timer.Create("RMU_FrigateLoop", RMU.Frigate.Interval, 0, function()
            for _, e in ipairs(ents.FindByModel(RMU.Frigate.Model)) do SafeRemoveEntity(e) end
            FlyIn()
        end)
    end
end
