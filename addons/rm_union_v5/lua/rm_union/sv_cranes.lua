-- sv_cranes.lua — 2 крана (позиции фиксированы ТЗ), управление из админ-зоны
-- от третьего лица: игрок садится в «спектатор-камеру» на магните и клавишами
-- поднимает/опускает груз, захватывает/отпускает технику ЛФС.

if not SERVER then return end

local cfg = RMU.Config.Cranes
RMU.PanelActions = RMU.PanelActions or {}
RMU.Cranes = RMU.Cranes or {}

local function isCranePart(e)
	return e.RMUCranePart == true or e:GetClass() == "rmu_panel"
end

local function freezeVehicle(v)
	if not IsValid(v) then return end
	local phys = v:GetPhysicsObject()
	if IsValid(phys) then
		phys:EnableMotion(false)
	end
	v.RMUSavedGroup = v:GetCollisionGroup()
	v:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
	v:SetAbsVelocity(vector_origin)
	v:SetAngularVelocity(vector_origin)
	-- LFS: остановить полёт, если есть API
	if v.IsLFS then
		pcall(function()
			if isfunction(v.DisableFlight) then v:DisableFlight() end
		end)
		pcall(function()
			if isfunction(v.SetThrottle) then v:SetThrottle(0) end
		end)
	end
end

local function unfreezeVehicle(v)
	if not IsValid(v) then return end
	v:SetCollisionGroup(v.RMUSavedGroup or COLLISION_GROUP_NONE)
	local phys = v:GetPhysicsObject()
	if IsValid(phys) then
		-- мягкая посадка: опустить на землю под текущей позицией
		local tr = util.TraceLine({
			start = v:GetPos(),
			endpos = v:GetPos() - Vector(0, 0, 2500),
			mask = MASK_SOLID_BRUSHONLY,
		})
		if tr.Hit then
			local lift = (v:OBBCenter() - v:OBBMins()).z
			v:SetPos(Vector(v:GetPos().x, v:GetPos().y, tr.HitPos.z + lift + 1))
		end
		phys:EnableMotion(true)
		v:SetAbsVelocity(vector_origin)
		v:SetAngularVelocity(vector_origin)
	end
	if v.IsLFS then
		pcall(function()
			if isfunction(v.EnableFlight) then v:EnableFlight() end
		end)
	end
end

local function releaseCarried(c, reason)
	local v = c.carried
	c.carried = nil
	c.offset = nil
	c.carryStart = nil
	if IsValid(v) then
		unfreezeVehicle(v)
		RMU.Log(string.format("Кран: отпуск %s (%.0f %.0f %.0f) — %s",
			v:GetClass(), v:GetPos().x, v:GetPos().y, v:GetPos().z, reason or "?"))
	end
end

local function tryGrab(c)
	local mpos = c.magnet:GetPos()
	local best, bestD
	for _, e in ipairs(ents.FindInSphere(mpos, cfg.GrabRadius)) do
		if not isCranePart(e) and RMU.IsVehicleLike(e) then
			local d = (e:GetPos() - mpos):Length()
			if not bestD or d < bestD then best, bestD = e, d end
		end
	end
	if not best then
		return false, "нет техники в радиусе " .. cfg.GrabRadius .. " юн"
	end
	c.carried = best
	c.offset = best:GetPos() - mpos
	c.carryStart = CurTime()
	freezeVehicle(best)
	RMU.Log(string.format("Кран: захват %s @ %.0f %.0f %.0f",
		best:GetClass(), best:GetPos().x, best:GetPos().y, best:GetPos().z))
	return true, best:GetClass()
end

local function stopControl(c, reason)
	local ply = c.ctrl
	c.ctrl = nil
	if IsValid(ply) then
		ply:UnSpectate()
		ply:UnLock()
		ply:SetNWBool("rmu_crane_ctrl", false)
		ply:SetNWInt("rmu_crane_idx", 0)
		ply:ChatPrint("[Кран] Управление завершено" .. (reason and (" (" .. reason .. ")") or "") .. ".")
	end
	releaseCarried(c, "выход из управления")
end

local function startControl(ply, idx)
	local c = RMU.Cranes[idx]
	if not c then return end
	if c.ctrl and c.ctrl ~= ply then
		ply:ChatPrint("[Кран] Краном уже управляет " .. c.ctrl:Nick() .. ".")
		return
	end
	c.ctrl = ply
	ply.RMUCraneIdx = idx
	ply:Lock()
	ply:Spectate(OBS_MODE_CHASE)
	ply:SpectateEntity(c.magnet)
	ply:SetNWBool("rmu_crane_ctrl", true)
	ply:SetNWInt("rmu_crane_idx", idx)
	ply:ChatPrint("[Кран] " .. c.name .. ": W/S — подъём/опуск, ЛКМ — захват/отпуск техники, E — выход.")
	RMU.Log(string.format("Кран %d: %s взял управление", idx, ply:Nick()))

	local prevAttack, prevUse = false, false
	timer.Create("RMU_CraneCtrl_" .. idx, 0.05, 0, function()
		if not c.ctrl or not IsValid(c.ctrl) then
			stopControl(c, "игрок недоступен")
			timer.Remove("RMU_CraneCtrl_" .. idx)
			return
		end
		local p = c.ctrl
		if not IsValid(c.magnet) then
			stopControl(c, "магнит удалён")
			timer.Remove("RMU_CraneCtrl_" .. idx)
			return
		end

		-- движение магнита
		local mp = c.magnet:GetPos()
		local moved = false
		if p:KeyDown(IN_FORWARD) then
			mp.z = math.min(mp.z + cfg.LiftSpeed * 0.05, c.maxZ)
			moved = true
		elseif p:KeyDown(IN_BACK) then
			mp.z = math.max(mp.z - cfg.LiftSpeed * 0.05, c.minZ)
			moved = true
		end
		if moved then
			c.magnet:SetPos(mp)
			-- звук мотора (раз в 0.9 с, пока магнит едет)
			c.soundNext = c.soundNext or 0
			if CurTime() >= c.soundNext then
				c.soundNext = CurTime() + 0.9
				RMU.PlaySound(c.magnet, RMU.Config.Sounds.craneMotor, 65, 100, 0.5)
			end
		end

		-- груз едет за магнитом
		if IsValid(c.carried) then
			if c.carryStart and CurTime() - c.carryStart > cfg.MaxCarryTime then
				releaseCarried(c, "лимит времени удержания")
			else
				c.carried:SetPos(mp + c.offset)
				c.carried:SetAbsVelocity(vector_origin)
			end
		elseif c.carried then
			c.carried = nil
		end

		-- ЛКМ: захват/отпуск (edge)
		local atk = p:KeyDown(IN_ATTACK)
		if atk and not prevAttack then
			if IsValid(c.carried) then
				releaseCarried(c, "игрок")
			else
				local ok, msg = tryGrab(c)
				p:ChatPrint("[Кран] " .. (ok and ("захват: " .. tostring(msg)) or ("нет захвата: " .. tostring(msg))))
			end
		end
		prevAttack = atk

		-- E: выход (edge)
		local use = p:KeyDown(IN_USE)
		if use and not prevUse then
			stopControl(c, "выход по E")
			timer.Remove("RMU_CraneCtrl_" .. idx)
			return
		end
		prevUse = use
	end)
end

-- ============================================================
-- Setup
-- ============================================================
RMU.RegisterSetup("cranes", function()
	if not cfg.Enabled then
		RMU.Log("Краны: отключены конфигом")
		return
	end

	for i, cc in ipairs(cfg.List) do
		local yaw = cc.yaw or 0
		local fwd = Angle(0, yaw, 0):Forward()

		-- мачта (балка вертикально)
		local mast = ents.Create("prop_dynamic")
		mast:SetModel(cfg.MastModel)
		mast:SetPos(cc.pos + Vector(0, 0, 552))
		mast:SetAngles(Angle(-90, yaw, 0))
		mast:Spawn()
		mast:SetSolid(SOLID_NONE)
		mast:SetMoveType(MOVETYPE_NONE)
		mast:SetKeyValue("gmod_allowphysgun", "0")
		mast.RMUCranePart = true
		mast.RMUProtected = true

		-- горизонтальная стрела
		local jib = ents.Create("prop_dynamic")
		jib:SetModel(cfg.MastModel)
		jib:SetPos(cc.pos + fwd * 552 + Vector(0, 0, 1220))
		jib:SetAngles(Angle(0, yaw, 0))
		jib:Spawn()
		jib:SetSolid(SOLID_NONE)
		jib:SetMoveType(MOVETYPE_NONE)
		jib:SetKeyValue("gmod_allowphysgun", "0")
		jib.RMUCranePart = true
		jib.RMUProtected = true

		-- магнит/крюк
		local magnet = ents.Create("prop_dynamic")
		magnet:SetModel(cfg.MagnetModel)
		local tip = cc.pos + fwd * 1000
		magnet:SetPos(tip + Vector(0, 0, -400))
		magnet:Spawn()
		magnet:SetSolid(SOLID_NONE)
		magnet:SetMoveType(MOVETYPE_NONE)
		magnet:SetKeyValue("gmod_allowphysgun", "0")
		magnet.RMUCranePart = true
		magnet.RMUProtected = true

		-- панель управления в админ-зоне
		local panel = RMU.SpawnPanel(cc.console, "crane" .. i, cc.name, cfg.PanelModel, 180)

		RMU.Cranes[i] = {
			name = cc.name,
			pos = cc.pos,
			mast = mast, jib = jib, magnet = magnet, panel = panel,
			minZ = cc.pos.z + 80,
			maxZ = cc.pos.z + 1104 - 60,
			ctrl = nil, carried = nil, offset = nil, carryStart = nil,
		}

		-- кабель/трос: мачта-балка -> магнит (move_rope Type 2 = жёсткий)
		local okRope = pcall(function()
			local top = cc.pos + fwd * 1000 + Vector(0, 0, 1250)
			local function makeKf(name, pos)
				local kf = ents.Create("keyframe_rope")
				kf:SetPos(pos)
				kf:SetKeyValue("targetname", name)
				kf:SetKeyValue("Width", "6")
				kf:SetKeyValue("TextureScale", "0.4")
				kf:SetKeyValue("Slack", "0")
				kf:SetKeyValue("Subdiv", "4")
				kf:SetKeyValue("RopeMaterial", "cable/cable2")
				kf:Spawn()
				kf.RMUCranePart = true
				return kf
			end
			local kfA = makeKf("rmu_crane" .. i .. "_ropeA", top)
			local kfB = makeKf("rmu_crane" .. i .. "_ropeB", magnet:GetPos())
			kfB:SetParent(magnet)

			local rope = ents.Create("move_rope")
			rope:SetPos(top)
			rope:SetKeyValue("targetname", "rmu_crane" .. i .. "_ropeline")
			rope:SetKeyValue("Keyframe1", "rmu_crane" .. i .. "_ropeA")
			rope:SetKeyValue("Keyframe2", "rmu_crane" .. i .. "_ropeB")
			rope:SetKeyValue("Slack", "0")
			rope:SetKeyValue("Type", "2")
			rope:SetKeyValue("Width", "6")
			rope:SetKeyValue("TextureScale", "0.4")
			rope:SetKeyValue("Subdiv", "4")
			rope:SetKeyValue("PositionInterpolator", "2")
			rope:SetKeyValue("RopeMaterial", "cable/cable2")
			rope:Spawn()
			rope.RMUCranePart = true
			RMU.Cranes[i].rope, RMU.Cranes[i].ropeA, RMU.Cranes[i].ropeB = rope, kfA, kfB
		end)
		RMU.Log(string.format("Кран %d '%s' @ %.0f %.0f %.0f | панель %s | кабель %s",
			i, cc.name, cc.pos.x, cc.pos.y, cc.pos.z,
			IsValid(panel) and "OK" or "НЕ НАЙДЕНА", okRope and "OK" or "НЕ СОЗДАН"))
	end

	-- чистка при отключении игрока
	hook.Add("PlayerDisconnected", "RMU_CraneCleanup", function(ply)
		for i, c in ipairs(RMU.Cranes) do
			if c.ctrl == ply then
				releaseCarried(c, "отключение игрока")
				c.ctrl = nil
			end
		end
	end)
end)

-- Панели управления кранами (локальная копия i на каждую итерацию — замыкание!)
for i = 1, #cfg.List do
	local idx = i
	RMU.PanelActions["crane" .. idx] = function(ply)
		if cfg.AdminOnly and not ply:IsAdmin() then
			ply:ChatPrint("[Кран] Управление кранами — из админ-зоны, только для админов.")
			return
		end
		if not RMU.Cranes or not RMU.Cranes[idx] then return end
		startControl(ply, idx)
	end
end
