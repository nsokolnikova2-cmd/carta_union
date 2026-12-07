-- sh_utils.lua — общие хелперы (сервер+клиент)

RMU = RMU or {}

-- Безопасный вызов с логом ошибок (сервер)
function RMU.Safe(fn, ...)
	if not isfunction(fn) then return false end
	local ok, err = xpcall(fn, debug.traceback, ...)
	if not ok then
		ErrorNoHalt("[RMU] " .. tostring(err) .. "\n")
		if RMU.Log then RMU.Log("ERROR: " .. tostring(err)) end
	end
	return ok
end

-- Есть ли звук в контенте (пак карты/базовый GMod)
function RMU.SoundExists(path)
	if not path or path == "" then return false end
	return file.Exists("sound/" .. path, "GAME")
end

-- Первый существующий из списка
function RMU.FirstSound(list)
	for _, s in ipairs(list or {}) do
		if RMU.SoundExists(s) then return s end
	end
	return nil
end

-- Проиграть звук с проверкой существования
function RMU.PlaySound(ent, list, level, pitch, volume)
	local snd = RMU.FirstSound(list)
	if not snd then return false end
	if IsValid(ent) then
		ent:EmitSound(snd, level or 75, pitch or 100, volume or 1)
	else
		sound.Play(snd, Vector(0, 0, 0), level or 75, pitch or 100, volume or 1)
	end
	return true
end

-- Техника ли это (LFS/vehicle/по классу из конфига)
function RMU.IsVehicleLike(ent)
	if not IsValid(ent) or ent:IsPlayer() then return false end
	if ent.IsLFS then return true end
	if ent:IsVehicle() then return true end
	local cls = string.lower(ent:GetClass() or "")
	for _, pat in ipairs(RMU.Config and RMU.Config.AA and RMU.Config.AA.AllowClasses or {}) do
		if string.find(cls, pat) then return true end
	end
	-- LFS-SENT обычно имеют признаки полёта
	if isfunction(ent.GetAmmo) and isfunction(ent.GetVelocity) and ent:IsSolid() then
		-- слабый признак — не используем как единственный критерий
	end
	return false
end

-- Фракция сущности (несколько типичных полей SWRP-серверов)
function RMU.GetFaction(ent)
	if not IsValid(ent) then return nil end
	local f = ent.Faction
	if isstring(f) and f ~= "" then return string.upper(f) end
	if isfunction(ent.GetFaction) then
		local ok, res = pcall(ent.GetFaction, ent)
		if ok and isstring(res) and res ~= "" then return string.upper(res) end
	end
	local kv = ent.GetNWString and ent:GetNWString("Faction", "") or ""
	if kv ~= "" then return string.upper(kv) end
	kv = ent.GetNWString and ent:GetNWString("faction", "") or ""
	if kv ~= "" then return string.upper(kv) end
	return nil
end

-- КНС-цель? (nil = нет данных)
function RMU.IsTargetFaction(ent)
	local cfg = RMU.Config.AA
	local f = RMU.GetFaction(ent)
	if not f then return nil end -- нет данных
	for _, ex in ipairs(cfg.ExcludeFactions or {}) do
		if f == string.upper(ex) then return false end
	end
	for _, tg in ipairs(cfg.TargetFactions or {}) do
		if f == string.upper(tg) then return true end
	end
	return false
end

-- Ближайшая точка на земле под pos (для установки объектов). nil если не нашли
function RMU.TraceDown(pos, dist)
	local tr = util.TraceLine({
		start = pos,
		endpos = pos - Vector(0, 0, dist or 4000),
		mask = MASK_SOLID_BRUSHONLY,
	})
	if tr.Hit then return tr.HitPos, tr end
	return nil, tr
end

-- Найти свободное место рядом с pos (не в геометрии), спиралью в горизонтали
function RMU.FindFreeSpot(pos, maxRadius, step)
	maxRadius = maxRadius or 300
	step = step or 50
	local function free(p)
		local tr = util.TraceHull({
			start = p + Vector(0, 0, 2),
			endpos = p + Vector(0, 0, 2),
			mins = Vector(-16, -16, -2),
			maxs = Vector(16, 16, 34),
			mask = MASK_SOLID_BRUSHONLY,
		})
		return not tr.StartSolid
	end
	if free(pos) then return pos end
	for r = step, maxRadius, step do
		for a = 0, 360, 30 do
			local rad = math.rad(a)
			local p = pos + Vector(math.cos(rad) * r, math.sin(rad) * r, 0)
			if free(p) then return p end
		end
	end
	return nil
end

-- Угол из A в B по горизонтали
function RMU.YawTo(from, to)
	return (to - from):Angle().y
end

-- Округление до int для логов
function RMU.R(v)
	return math.Round(v)
end
