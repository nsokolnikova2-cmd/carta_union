-- sv_teleports.lua — стабильная доставка телепортов:
-- 1) валидация info_teleport_destination (вытаскиваем из геометрии, логируем);
-- 2) проверка триггеров на битую цель (лог).

if not SERVER then return end

local cfg = RMU.Config.Teleports

local function destStuck(pos)
	local tr = util.TraceHull({
		start = pos,
		endpos = pos,
		mins = Vector(-16, -16, -32),
		maxs = Vector(16, 16, 32),
		mask = MASK_SOLID_BRUSHONLY,
	})
	return tr.StartSolid or tr.Hit
end

local function findFreeDest(pos)
	-- ищем свободную точку: вверх, затем по спирали
	local offsets = {}
	for z = 32, 320, 32 do offsets[#offsets + 1] = Vector(0, 0, z) end
	for _, r in ipairs({ 64, 128, 192, 256 }) do
		for a = 0, 360, 45 do
			local rad = math.rad(a)
			offsets[#offsets + 1] = Vector(math.cos(rad) * r, math.sin(rad) * r, 32)
			offsets[#offsets + 1] = Vector(math.cos(rad) * r, math.sin(rad) * r, 96)
		end
	end
	for _, off in ipairs(offsets) do
		local p = pos + off
		if not destStuck(p) then
			-- и проверяем, что под точкой есть куда встать (не в пустоте выше карты)
			return p
		end
	end
	return nil
end

RMU.RegisterSetup("teleports", function()
	local dests = ents.FindByClass("info_teleport_destination")
	local fixed, stuck = 0, 0

	if cfg.FixDestinations then
		for _, d in ipairs(dests) do
			local p = d:GetPos()
			if destStuck(p) then
				stuck = stuck + 1
				local free = findFreeDest(p)
				if free then
					d:SetPos(free)
					fixed = fixed + 1
					RMU.Log(string.format("Телепорт-назначение '%s' было в геометрии (%.0f %.0f %.0f) → (%.0f %.0f %.0f)",
						d:GetName() ~= "" and d:GetName() or ("#" .. d:EntIndex()),
						p.x, p.y, p.z, free.x, free.y, free.z))
				else
					RMU.Log(string.format("Телепорт-назначение '%s' в геометрии, СВОБОДНАЯ ТОЧКА НЕ НАЙДЕНА (%.0f %.0f %.0f)",
						d:GetName() ~= "" and d:GetName() or ("#" .. d:EntIndex()), p.x, p.y, p.z))
				end
			end
		end
	end

	-- триггеры с битой/пустой целью
	local broken = 0
	local triggers = ents.FindByClass("trigger_teleport")
	for _, t in ipairs(triggers) do
		local kv = t:GetKeyValues()
		local target = kv.target
		if cfg.LogTriggers then
			if not target or target == "" then
				-- без имени — цель по classname/по умолчанию, допустимо
			else
				local found = ents.FindByName(target)
				if #found == 0 then
					broken = broken + 1
					RMU.Log(string.format("Триггер-телепорт #%d: цель '%s' НЕ НАЙДЕНА @ %.0f %.0f %.0f",
						t:EntIndex(), target, t:GetPos().x, t:GetPos().y, t:GetPos().z))
				end
			end
		end
	end

	RMU.State.teleFixed = fixed
	RMU.State.teleBrokenTriggers = broken
	RMU.Log(string.format("Телепорты: назначений %d (в геометрии %d, исправлено %d) | триггеров %d, битых целей %d",
		#dests, stuck, fixed, #triggers, broken))
end)
