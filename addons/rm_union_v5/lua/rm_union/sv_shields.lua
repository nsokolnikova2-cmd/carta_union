-- sv_shields.lua — щиты Акламатора и аванпостов + генератор у каждого.
-- Связь генератор → щит: уничтожен генератор — щит падает.
-- Блок урона: снаружи щита → внутрь не проходит.
-- Визуал — существующие func_brush щитов карты (вкл/выкл из Lua).

if not SERVER then return end

local cfg = RMU.Config.Shields
RMU.ShieldStates = RMU.ShieldStates or {}

local function inVolume(pos, s)
	local c = s.center
	local dz = math.abs(pos.z - c.z)
	return dz <= s.height * 0.5 and (Vector(pos.x, pos.y, c.z) - c):Length() <= s.radius
end

local function setShieldVisual(s, on)
	for _, b in ipairs(s.brushes) do
		if IsValid(b) then
			b:SetNoDraw(not on)
			b:SetNotSolid(not on)
		end
	end
end

local function shieldOff(s, reason)
	if not s.active then return end
	s.active = false
	setShieldVisual(s, false)
	if s.snd then s.snd:Stop() s.snd = nil end  -- гул генератора стоп
	RMU.Log(string.format("Щит %s: ВЫКЛ (%s)", s.name, reason or "?"))
end

local function spawnGenerator(sc)
	-- ставим трассой на землю/палубу под XY
	local ground = RMU.TraceDown(sc.gen + Vector(0, 0, 2500), 8000) or sc.gen
	local gen = ents.Create("prop_physics")
	if not IsValid(gen) then return nil end
	gen:SetModel(cfg.GeneratorModel)
	local scale = sc.genScale or 1
	if scale ~= 1 then gen:SetModelScale(scale, 0) end
	gen:SetPos(ground + Vector(0, 0, 1100 * scale))
	gen:SetKeyValue("health", "999999") -- событие урона всегда приходит; свой HP считаем сами
	gen:SetKeyValue("gmod_allowphysgun", "0")
	gen:Spawn()
	local phys = gen:GetPhysicsObject()
	if IsValid(phys) then phys:EnableMotion(false) end
	return gen
end

RMU.RegisterSetup("shields", function()
	if not cfg.Enabled then
		RMU.Log("Щиты: отключены конфигом")
		return
	end

	for _, sc in ipairs(cfg.List) do
		local s = {
			name = sc.name,
			center = sc.center,
			radius = sc.radius,
			height = sc.height,
			brushes = {},
			gen = nil,
			genHP = cfg.GeneratorHealth,
			active = sc.defaultOn ~= false,
		}

		-- существующие кисти щита по targetname
		for _, tn in ipairs(sc.brushes or {}) do
			for _, b in ipairs(ents.FindByName(tn)) do
				table.insert(s.brushes, b)
			end
		end

		-- генератор: занимаем существующий prop_physics-дефлектор рядом или спавним свой
		local gen
		for _, e in ipairs(ents.FindInSphere(sc.gen, 350)) do
			if e:GetModel() == cfg.GeneratorModel and e:GetClass() == "prop_physics" then
				gen = e
				break
			end
		end
		if not IsValid(gen) then
			-- рядом уже стоит декоративный дефлектор (prop_static/dynamic) — ставим рабочий рядом
			local near = #ents.FindInSphere(sc.gen, 350) > 0
			local place = near and (sc.gen + Vector(260, 0, 0)) or sc.gen
			local g2 = spawnGenerator({ gen = place, genScale = sc.genScale })
			gen = g2
		end
		if IsValid(gen) then
			s.gen = gen
			gen.RMUShieldGen = s.name
			-- гул генератора, пока щит активен
			if s.active then
				local hum = RMU.FirstSound(RMU.Config.Sounds.genHum or {})
				if hum then
					s.snd = CreateSound(gen, hum)
					if s.snd then s.snd:Play() end
				end
			end
		end

		setShieldVisual(s, s.active)
		table.insert(RMU.ShieldStates, s)

		RMU.Log(string.format("Щит %s: центр %.0f %.0f %.0f R=%.0f | кистей %d | генератор %s",
			s.name, s.center.x, s.center.y, s.center.z, s.radius,
			#s.brushes, IsValid(gen) and gen:GetClass() or "НЕ НАЙДЕН"))
	end

	-- урон: генератор копит наш HP; блок «снаружи → внутрь»
	hook.Add("EntityTakeDamage", "RMU_ShieldDamage", function(ent, dmg)
		if not IsValid(ent) then return end

		-- генератор
		if ent.RMUShieldGen then
			local s
			for _, st in ipairs(RMU.ShieldStates) do
				if st.name == ent.RMUShieldGen then s = st break end
			end
			if s then
				local attacker = dmg:GetAttacker()
				local src = IsValid(attacker) and attacker:GetPos() or nil
				-- внутри активного щита по генератору не бьют (кроме своих внутри)
				if src and s.active and inVolume(src, s) then
					dmg:SetDamage(0)
					return true
				end
				s.genHP = (s.genHP or cfg.GeneratorHealth) - dmg:GetDamage()
				if s.genHP <= 0 then
					shieldOff(s, "генератор уничтожен")
					local ex = ents.Create("env_explosion")
					if IsValid(ex) then
						ex:SetPos(ent:GetPos())
						ex:SetKeyValue("iMagnitude", "150")
						ex:SetKeyValue("spawnflags", "1")
						ex:Spawn()
						ex:Fire("Explode", "", 0)
						timer.Simple(0.5, function() if IsValid(ex) then ex:Remove() end end)
					end
					pcall(function() ent:SetNoDraw(true) end)
					pcall(function() ent:SetSolid(SOLID_NONE) end)
					RMU.NotifyAll("Генератор щита (" .. s.name .. ") уничтожен — щит не работает!")
				end
				return -- урон генератору проходит дальше (наш учёт)
			end
		end

		-- цель внутри активного щита, атакующий снаружи → блок
		local pos = ent:GetPos()
		local att = dmg:GetAttacker()
		for _, s in ipairs(RMU.ShieldStates) do
			if s.active and inVolume(pos, s) then
				if IsValid(att) and not inVolume(att:GetPos(), s) then
					dmg:SetDamage(0)
					return true
				end
			end
		end
	end)
end)
