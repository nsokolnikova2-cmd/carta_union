-- =============================================================================
--  Shared helpers
-- =============================================================================
RMU = RMU or {}

-- Is this entity a flyable / drivable vehicle we might want to target or lift?
function RMU.IsVehicleLike(ent)
    if not IsValid(ent) then return false end
    if ent:IsVehicle() then return true end
    local cls = ent:GetClass():lower()
    if cls:find("lfs") or cls:find("vehicle") or cls:find("sent_") then return true end
    if ent.LFS or ent.GetVehicleClass then return true end
    return false
end

-- Best-effort faction read for KNS identification.
function RMU.GetFaction(ent)
    if not IsValid(ent) then return nil end
    if ent.GetFaction then
        local ok, f = pcall(ent.GetFaction, ent)
        if ok and f and f ~= "" then return f end
    end
    local f = ent:GetNWString("Faction", "")
    if f == "" and ent.LFS and ent.LFS.Faction then f = ent.LFS.Faction end
    return f ~= "" and f or nil
end

-- AA targeting decision (the "can tell them apart" logic).
function RMU.AA_ShouldShoot(ent)
    if not RMU.IsVehicleLike(ent) then return false end
    if not ent:GetPos():IsValid() then return false end
    local fac = RMU.GetFaction(ent)
    if fac and table.HasValue(RMU.AA.TargetFactions, fac) then return true end
    if not fac and RMU.AA.TargetUnknownFaction then return true end
    return false
end

-- Point inside an AABB.
function RMU.InBox(pos, box)
    return pos.x >= box.min.x and pos.x <= box.max.x
       and pos.y >= box.min.y and pos.y <= box.max.y
       and pos.z >= box.min.z and pos.z <= box.max.z
end

-- True when there is open sky above the point (i.e. it is OUTDOORS).
function RMU.IsExposed(pos)
    local tr = util.TraceLine({
        start = pos,
        endpos = pos + Vector(0, 0, 16384),
        mask   = MASK_SOLID_BRUSHONLY,
    })
    return tr.HitSky or (not tr.Hit)
end

-- Distance helper.
function RMU.Dist2D(a, b)
    return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
end

-- Vector lerp (GMod has no built-in LerpVector).
function LerpVector(t, a, b)
    return Vector(Lerp(t, a.x, b.x), Lerp(t, a.y, b.y), Lerp(t, a.z, b.z))
end
