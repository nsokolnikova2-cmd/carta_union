-- =============================================================================
--  1) ANTI-AIR  -- auto-targets KNS / enemy vehicles, fires on its own
-- =============================================================================
RMU = RMU or {}
RMU.AATurrets = RMU.AATurrets or {}

local function SpawnTurret(pos)
    local base = ents.Create("prop_dynamic")
    if not IsValid(base) then return end
    base:SetModel(RMU.AA.TurretBase)
    base:SetPos(pos); base:Spawn(); base:Activate()

    local head = ents.Create("prop_dynamic")
    head:SetModel(RMU.AA.TurretHead)
    head:SetParent(base); head:SetLocalPos(Vector(0, 0, 36))
    head:Spawn(); head:Activate()

    local barrel = ents.Create("prop_dynamic")
    barrel:SetModel(RMU.AA.TurretBarrel)
    barrel:SetParent(head); barrel:SetLocalPos(Vector(0, 0, 8))
    barrel:Spawn(); barrel:Activate()

    table.insert(RMU.AATurrets, { base = base, head = head, barrel = barrel, pos = pos, next = 0 })
end

function RMU.InitAA()
    for _, p in ipairs(RMU.AA.Turrets) do SpawnTurret(p) end

    timer.Create("RMU_AA", 0.2, 0, function()
        local now = CurTime()
        for _, t in ipairs(RMU.AATurrets) do
            if not IsValid(t.base) then continue end
            if now < t.next then continue end
            -- acquire nearest valid target
            local best, bestd = nil, RMU.AA.Range
            for _, v in ipairs(ents.GetAll()) do
                if not RMU.AA_ShouldShoot(v) then continue end
                local d = t.pos:Distance(v:GetPos())
                if d < bestd then best, bestd = v, d end
            end
            if IsValid(best) then
                local aim = (best:GetPos() - t.head:GetPos()):Angle()
                t.head:SetAngles(aim)
                t.barrel:SetAngles(aim)
                local muzzle = t.barrel:GetPos() + t.barrel:GetForward() * 60
                t.base:EmitSound(RMU.AA.Sound)
                local eff = EffectData()
                eff:SetStart(muzzle); eff:SetOrigin(best:GetPos())
                util.Effect("Tracer", eff)
                local dmg = DamageInfo()
                dmg:SetDamage(RMU.AA.Damage)
                dmg:SetAttacker(t.base); dmg:SetInflictor(t.base)
                dmg:SetDamageType(DMG_ENERGYBEAM)
                best:TakeDamageInfo(dmg)
                t.next = now + RMU.AA.FireRate
            end
        end
    end)
end
