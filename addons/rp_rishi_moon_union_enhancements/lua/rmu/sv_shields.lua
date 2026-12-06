-- =============================================================================
--  5) SHIELDS + GENERATORS  -- Acclamator + outposts
-- =============================================================================
RMU = RMU or {}
RMU.ShieldFields = RMU.ShieldFields or {}

function RMU.InitShields()
    for _, c in ipairs(RMU.Shields.Centers) do
        local gen = ents.Create("prop_dynamic")
        gen:SetModel(RMU.Shields.GeneratorModel)
        gen:SetPos(c + Vector(RMU.Shields.Radius * 0.7, 0, 0))
        gen:Spawn(); gen:Activate()
        gen:EmitSound(RMU.Shields.GeneratorSound, 0, 100, 0.4)

        local shield = ents.Create("prop_dynamic")
        shield:SetModel("models/props_junk/prop_sphere_geometry.mdl")
        shield:SetPos(c)
        shield:SetModelScale(RMU.Shields.Radius / 30, 0)
        shield:Spawn(); shield:Activate()
        shield:SetRenderMode(RENDERMODE_TRANSALPHA)
        shield:SetColor(Color(120, 180, 255, 40))
        shield:EmitSound(RMU.Shields.ShieldSound, 0, 100, 0.3)

        table.insert(RMU.ShieldFields, { center = c, gen = gen, shield = shield, active = true })
    end

    -- Block damage to anything inside an active shield field.
    hook.Add("EntityTakeDamage", "RMU_ShieldBlock", function(ent, dmg)
        if not IsValid(ent) then return end
        local pos = ent:GetPos()
        for _, f in ipairs(RMU.ShieldFields) do
            if not f.active then continue end
            if pos:DistToSqr(f.center) <= RMU.Shields.Radius * RMU.Shields.Radius
               and math.abs(pos.z - f.center.z) <= RMU.Shields.Height then
                dmg:SetDamage(0)
                return
            end
        end
    end)
end
