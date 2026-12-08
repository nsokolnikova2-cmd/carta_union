-- sv_aa.lua — ПВО: 4 турели + центральная двухствольная пушка
-- Цикл: выстрел каждые FireInterval сек, перезарядка ReloadTime сек.
-- Стреляет ТОЛЬКО по технике КНС (см. sh_config), только вверх/по горизонтали,
-- дальность = граница базы + ~100 м. Управление — консоль в вышке штаба.

if not SERVER then return end

local cfg = RMU.Config.AA
RMU.PanelActions = RMU.PanelActions or {}

local function computeRange()
	if cfg.Range then return cfg.Range end
	local mn, mx = cfg.BaseAABB[1], cfg.BaseAABB[2]
	local corners = {
		Vector(mn.x, mn.y, mn.z), Vector(mn.x, mx.y, mn.z),
		Vector(mx.x, mn.y, mn.z), Vector(mx.x, mx.y, mn.z),
		Vector(mn.x, mn.y, mx.z), Vector(mn.x, mx.y, mx.z),
		Vector(mx.x, mn.y, mx.z), Vector(mx.x, mx.y, mx.z),
	}
	local maxD = 0
	for _, c in ipairs(corners) do
		maxD = math.max(maxD, (c - cfg.GunPos):Length())
	end
	return maxD + 3937 -- +100 м
end

local function spawnGun()
	local parts = {}
	local base = ents.Create("prop_dynamic")
	if not IsValid(base) then return nil end
	base:SetModel(cfg.GunModels.base)
	base:SetPos(cfg.GunPos)
	base:SetAngles(Angle(0, 0, 0))
	base:Spawn()
	base:SetSolid(SOLID_NONE)
	base:SetMoveType(MOVETYPE_NONE)
	base:SetKeyValue("gmod_allowphysgun", "0")
	base.RMUProtected = true
	parts.base = base

	local head = ents.Create("prop_dynamic")
	head:SetModel(cfg.GunModels.head)
	head:SetPos(cfg.GunPos + Vector(0, 0, 95))
	head:Spawn()
	head:SetSolid(SOLID_NONE)
	head:SetMoveType(MOVETYPE_NONE)
	head.RMUProtected = true
	head:SetParent(base)
	parts.head = head

	-- два ствола рядом — «двухствольная»
	local barrels = {}
	for _, off in ipairs({ Vector(0, -24, 64), Vector(0, 24, 64) }) do
		local b = ents.Create("prop_dynamic")
		b:SetModel(cfg.GunModels.barrel)
		b:SetPos(cfg.GunPos + off + Vector(0, 0, 95))
		b:SetAngles(Angle(-6, 0, 0))
		b:Spawn()
		b:SetSolid(SOLID_NONE)
		b:SetMoveType(MOVETYPE_NONE)
		b.RMUProtected = true
		b:SetParent(head)
		table.insert(barrels, b)
	end
	parts.barrels = barrels
	return parts
end

local function findTurretHeads()
	local heads = {}
	local all = ents.FindByModel(cfg.GunModels.head)
	for _, pos in ipairs(cfg.Turrets) do
		local best, bestD
		for _, e in ipairs(all) do
			local d = (e:GetPos() - pos):Length()
			if d < 150 and (not bestD or d < bestD) then best, bestD = e, d end
		end
		if best then
			best.RMUProtected = true
			best.RMUHome = best:GetAngles()
			table.insert(heads, best)
		end
	end
	return heads
end

local function findTarget()
	local gunZ = cfg.GunPos.z
	local range = RMU.AA.range
	local candidates = {}
	for _, e in ipairs(ents.GetAll()) do
		if RMU.IsVehicleLike(e) and IsValid(e) then
			local p = e:GetPos()
			if p.z >= gunZ then
				local d = (p - cfg.GunPos):Length()
				if d <= range then
					local fac = RMU.IsTargetFaction(e) -- true/false/nil
					local okF
					if fac == true then okF = true
					elseif fac == false then okF = false
					else okF = not cfg.RequireFaction end
					if okF then
						if cfg.RequireLOS then
							local tr = util.TraceLine({
								start = cfg.GunPos + Vector(0, 0, 60),
								endpos = p,
								mask = MASK_SHOT,
								filter = e,
							})
							if not tr.Hit then
								candidates[#candidates + 1] = { e = e, d = d }
							end
						else
							candidates[#candidates + 1] = { e = e, d = d }
						end
					end
				end
			end
		end
	end
	if #candidates == 0 then return nil end
	table.sort(candidates, function(a, b) return a.d < b.d end)
	return candidates[1].e
end

local function aimTurrets(target)
	if not RMU.AA.turretHeads then return end
	for _, h in ipairs(RMU.AA.turretHeads) do
		if IsValid(h) then
			local ang = (target:GetPos() - h:GetPos()):Angle()
			ang.roll = 0
			h:SetAngles(ang)
		end
	end
end

local function resetTurrets()
	if not RMU.AA.turretHeads then return end
	for _, h in ipairs(RMU.AA.turretHeads) do
		if IsValid(h) and h.RMUHome then h:SetAngles(h.RMUHome) end
	end
end

local function fire()
	local aa = RMU.AA
	local target = findTarget()
	if not target then
		RMU.Log("ПВО: пуск — целей нет (техника КНС вне зоны/не найдена)")
		return false
	end

	local dir = (target:GetPos() - (cfg.GunPos + Vector(0, 0, 120)))
	if dir.z < 0 then dir.z = 0 end -- только вверх/по горизонтали
	dir:Normalize()

	local rocket = ents.Create("rmu_rocket")
	if not IsValid(rocket) then
		RMU.Log("ПВО: ОШИБКА создания ракеты")
		return false
	end
	rocket:SetPos(cfg.GunPos + Vector(0, 0, 130) + dir * 120)
	rocket:Spawn()
	rocket.target = target
	rocket.attacker = aa.gun and aa.gun.base or nil
	rocket.damage = cfg.RocketDamage
	rocket.speed = cfg.RocketSpeed
	rocket.life = cfg.RocketLife
	rocket.vel = dir * cfg.RocketSpeed

	aimTurrets(target)
	timer.Simple(4, resetTurrets)

	-- звук пуска (конфиг Sounds + file-checked фолбэк)
	RMU.PlaySound(aa.gun and aa.gun.base or nil,
		RMU.Config.Sounds.rocketFire or
		{ "weapons/rocket_fire1.wav", "weapons/rpg/rocket_fire1.wav", "weapons/missile_fire1.wav" }, 90)

	aa.reloadEnd = CurTime() + cfg.ReloadTime
	aa.nextShot = CurTime() + cfg.FireInterval
	game.GetWorld():SetNWFloat("rmu_aa_reload_end", aa.reloadEnd)
	game.GetWorld():SetNWFloat("rmu_aa_next", aa.nextShot)
	game.GetWorld():SetNWFloat("rmu_aa_overload", CurTime() + 4)

	local tp = target:GetPos()
	RMU.Log(string.format("ПВО: ПУСК по %s @ %.0f %.0f %.0f, дист %.0f юн, перегрузка %dG",
		target:GetClass(), tp.x, tp.y, tp.z,
		(tp - cfg.GunPos):Length(), cfg.OverloadG))
	return true
end

-- ============================================================
-- Ракета (SENT)
-- ============================================================
local ROCKET = {}
ROCKET.Type = "anim"
ROCKET.Base = "base_entity"
ROCKET.PrintName = "AA Rocket"

function ROCKET:Initialize()
	if SERVER then
		self:SetNoDraw(true)
		self:SetSolid(SOLID_NONE)
		self:SetMoveType(MOVETYPE_NONE)
		self:SetCollisionGroup(COLLISION_GROUP_IN_VEHICLE)
		self.t0 = CurTime()
	end
end

function ROCKET:Think()
	if SERVER then
		local now = CurTime()
		local tgt = self.target
		if not IsValid(tgt) or (now - (self.t0 or now)) > (self.life or 12) then
			self:Remove()
			return
		end
		local aim = tgt:GetPos() - self:GetPos()
		local dist = aim:Length()
		if dist < 220 then
			-- попадание: прямой урон технике (не по площади)
			if IsValid(tgt) then
				tgt:TakeDamage(self.damage or 250, self.attacker, self)
			end
			-- визуальный взрыв без урона по площади (spawnflags 1 = No Damage)
			local ex = ents.Create("env_explosion")
			if IsValid(ex) then
				ex:SetPos(self:GetPos())
				ex:SetKeyValue("iMagnitude", "120")
				ex:SetKeyValue("spawnflags", "1")
				ex:Spawn()
				ex:Fire("Explode", "", 0)
				timer.Simple(0.5, function() if IsValid(ex) then ex:Remove() end end)
			end
			-- звук взрыва из конфига (env_explosion со своим звуком может молчать в контенте)
			RMU.PlaySound(nil, RMU.Config.Sounds.explosion, 100, 100, 1)
			RMU.Log(string.format("ПВО: попадание по %s (%.0f %.0f %.0f)",
				tgt:GetClass(), tgt:GetPos().x, tgt:GetPos().y, tgt:GetPos().z))
			self:Remove()
			return
		end
		-- наведение: плавный разворот, старт всегда вверх/горизонт
		aim:Normalize()
		local desired = aim * (self.speed or 3500)
		self.vel = LerpVector(0.10, self.vel or desired, desired)
		local np = self:GetPos() + self.vel * FrameTime()
		if np.z < self:GetPos().z - 1 then np.z = self:GetPos().z end -- не идём вниз
		self:SetPos(np)
		self:SetAngles(self.vel:Angle())
	elseif CLIENT then
		-- рисунок (спрайт+шлейф) — в cl_hud
	end
	return true
end

scripted_ents.Register(ROCKET, "rmu_rocket")

-- ============================================================
-- Setup
-- ============================================================
RMU.RegisterSetup("aa", function()
	local range = computeRange()
	local gun = spawnGun()
	local heads = findTurretHeads()

	local console = RMU.SpawnPanel(cfg.ConsolePos, "aa", "ПВО: вкл/выкл", cfg.ConsoleModel, 180)

	-- индикатор готовности (env_sprite)
	local ind = ents.Create("env_sprite")
	if IsValid(ind) then
		local spot = RMU.FindFreeSpot(cfg.IndicatorPos, 120, 30) or cfg.IndicatorPos
		ind:SetPos(spot)
		ind:SetKeyValue("model", "sprites/light_glow02_add.vmt")
		ind:SetKeyValue("scale", "0.4")
		ind:SetKeyValue("rendermode", "5")
		ind:SetKeyValue("rendercolor", "0 255 60")
		ind:SetKeyValue("renderamt", "200")
		ind:Spawn()
		ind.RMUProtected = true
		local okc = pcall(function() ind:SetColor(Color(0, 255, 60)) end)
		if not okc then end
	end

	RMU.AA = {
		on = cfg.Enabled,
		range = range,
		gun = gun,
		turretHeads = heads,
		indicator = ind,
		reloadEnd = 0,
		nextShot = CurTime() + cfg.FireInterval,
	}

	game.GetWorld():SetNWBool("rmu_aa_on", cfg.Enabled)
	game.GetWorld():SetNWFloat("rmu_aa_next", RMU.AA.nextShot)
	game.GetWorld():SetNWFloat("rmu_aa_reload_end", 0)
	game.GetWorld():SetNWFloat("rmu_aa_overload", 0)

	RMU.Log(string.format("ПВО: инициализировано | дальность %.0f юн (%.0f м) | турелей найдено %d | консоль %s",
		range, range / 39.37, #heads, IsValid(console) and "OK" or "НЕ НАЙДЕНА"))

	-- цикл: 1-секундный тик
	timer.Create("RMU_AA_Tick", 1, 0, function()
		local aa = RMU.AA
		if not aa then return end
		if not aa.on then return end
		if CurTime() >= (aa.nextShot or 0) then
			local ok = fire()
			if not ok then
				-- целей нет — повтор через интервал
				aa.nextShot = CurTime() + cfg.FireInterval
				game.GetWorld():SetNWFloat("rmu_aa_next", aa.nextShot)
			end
		end
	end)
end)

-- Действие консоли ПВО
RMU.PanelActions["aa"] = function(ply)
	if cfg.AdminOnly and not ply:IsAdmin() then
		ply:ChatPrint("[ПВО] Управление только для администраторов (RP-игроки не управляют ПВО).")
		return
	end
	if not RMU.AA then
		ply:ChatPrint("[ПВО] Система не инициализирована.")
		return
	end
	local newOn = not RMU.AA.on
	-- переключение
	local world = game.GetWorld()
	world:SetNWBool("rmu_aa_on", newOn)
	RMU.AA.on = newOn
	if newOn then
		RMU.AA.nextShot = CurTime() + cfg.FireInterval
		world:SetNWFloat("rmu_aa_next", RMU.AA.nextShot)
		world:SetNWFloat("rmu_aa_reload_end", 0)
		RMU.Log("ПВО: ВКЛ (админ " .. ply:Nick() .. ")")
		ply:ChatPrint("[ПВО] Система ВКЛ. Следующий пуск через " .. cfg.FireInterval .. " сек.")
	else
		world:SetNWFloat("rmu_aa_reload_end", 0)
		RMU.Log("ПВО: ВЫКЛ (админ " .. ply:Nick() .. ")")
		ply:ChatPrint("[ПВО] Система ВЫКЛ. Ручное отключение выполнено.")
	end
	if IsValid(RMU.AA.indicator) then
		pcall(function()
			RMU.AA.indicator:SetColor(newOn and Color(0, 255, 60) or Color(255, 40, 40))
		end)
	end
end
