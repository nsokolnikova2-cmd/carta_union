-- =============================================================================
--  SNOW (client) -- particle snowfall, suppressed indoors and in the Jedi Temple
-- =============================================================================
RMU = RMU or {}

if CLIENT then
    local emitter = nil
    local mat = Material("sprites/smoke") -- reliable HL2 sprite, tinted white

    net.Receive("rmu_snow", function()
        local on = net.ReadBool()
        RMU.Snow.ClientDensity = net.ReadFloat()
        if on then
            if not IsValid(emitter) then
                emitter = ParticleEmitter(Vector(0, 0, 0))
            end
        else
            if IsValid(emitter) then emitter:Finish() end
            emitter = nil
        end
    end)

    hook.Add("Think", "RMU_SnowThink", function()
        if not IsValid(emitter) or not IsValid(LocalPlayer()) then return end
        local ply = LocalPlayer()
        local pos = ply:GetPos()

        -- Exclusion 1: Jedi Temple box
        if RMU.Snow.ExcludeJediTemple and RMU.InBox(pos, RMU.JediTempleBox) then return end
        -- Exclusion 2: indoors (a world brush above the player's head)
        if RMU.Snow.ExcludeIndoors and not RMU.IsExposed(pos + Vector(0, 70, 0)) then return end

        emitter:SetPos(pos + Vector(0, 0, 220))
        local n = math.max(1, math.floor(3 * (RMU.Snow.ClientDensity or 1)))
        for i = 1, n do
            local o = Vector(math.Rand(-650, 650), math.Rand(-650, 650), math.Rand(-120, 420))
            local p = emitter:Add(mat, pos + o)
            if p then
                p:SetVelocity(Vector(math.Rand(-10, 10), math.Rand(-10, 10), math.Rand(-70, -35)))
                p:SetDieTime(math.Rand(4, 8))
                p:SetStartSize(math.Rand(2, 4))
                p:SetEndSize(math.Rand(2, 4))
                p:SetColor(255, 255, 255)
                p:SetAlpha(210)
            end
        end
    end)
end
