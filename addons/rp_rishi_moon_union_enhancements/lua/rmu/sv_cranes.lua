-- =============================================================================
--  2) CRANES  -- grab & lift LFS / vehicle tech (press E near a crane)
-- =============================================================================
RMU = RMU or {}
RMU.CraneEnts = RMU.CraneEnts or {}
RMU._craneHook = RMU._craneHook or false

local function SpawnCrane(pos)
    local e = ents.Create("prop_dynamic")
    if RMU.Cranes.Model and RMU.Cranes.Model ~= "" then
        e:SetModel(RMU.Cranes.Model)
    else
        e:SetModel("models/props_junk/TrashDumpster01a.mdl") -- placeholder
    end
    e:SetPos(pos); e:Spawn(); e:Activate()
    e.RMU_Held = nil
    table.insert(RMU.CraneEnts, e)
    return e
end

function RMU.InitCranes()
    if #RMU.Cranes.ExistingTargetnames > 0 then
        for _, name in ipairs(RMU.Cranes.ExistingTargetnames) do
            local e = ents.FindByName(name)[1]
            if IsValid(e) then e.RMU_Held = nil; table.insert(RMU.CraneEnts, e) end
        end
    else
        for _, p in ipairs(RMU.Cranes.Positions) do SpawnCrane(p) end
    end

    if not RMU._craneHook then
        RMU._craneHook = true
        hook.Add("KeyPress", "RMU_CraneKey", function(ply, key)
            if key ~= IN_USE then return end
            local near
            for _, c in ipairs(RMU.CraneEnts) do
                if IsValid(c) and ply:GetPos():Distance(c:GetPos()) < 400 then near = c; break end
            end
            if not near then return end

            if IsValid(near.RMU_Held) then
                near.RMU_Held = nil
                ply:ChatPrint("[Кран] техника отпущена.")
            else
                local best, bestd = nil, RMU.Cranes.Reach
                for _, v in ipairs(ents.GetAll()) do
                    if not RMU.IsVehicleLike(v) then continue end
                    local d = ply:GetPos():Distance(v:GetPos())
                    if d < bestd then best, bestd = v, d end
                end
                if IsValid(best) then
                    near.RMU_Held = best
                    ply:ChatPrint("[Кран] захвачена техника, поднимаю...")
                else
                    ply:ChatPrint("[Кран] рядом нет техники для захвата.")
                end
            end
        end)
    end

    timer.Create("RMU_CraneLift", 0.1, 0, function()
        for _, c in ipairs(RMU.CraneEnts) do
            if IsValid(c) and IsValid(c.RMU_Held) then
                local target = c:GetPos() + Vector(0, 0, RMU.Cranes.LiftHeight)
                c.RMU_Held:SetPos(LerpVector(0.12, c.RMU_Held:GetPos(), target))
            end
        end
    end)
end
