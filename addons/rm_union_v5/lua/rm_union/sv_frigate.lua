-- sv_frigate.lua — прилёт фрегата «Щедрый» (габариты ≈ Акламатор).
-- Выразительный заход: плавное ускорение/торможение, крен, двигатели,
-- объявление в чат. Без коллизий: SOLID_NONE + маршрут высоко над картой.

if not SERVER then return end

local cfg = RMU.Config.Frigate

RMU.FrigateState = RMU.FrigateState or {
	phase = "idle",   -- idle | fly | hold | depart
	nextAt = 0,
	ent = nil,
}

local function spawnFrigate()
	local e = ents.Create("prop_dynamic")
	if not IsValid(e) then return nil end
	e:SetModel(cfg.Model)
	if cfg.Scale and cfg.Scale ~= 1 then
		e:SetModelScale(cfg.Scale, 0)
	end
	e:SetPos(cfg.Start)
	e:SetAngles((cfg.End - cfg.Start):Angle()) -- нос по маршруту
	e:Spawn()
	e:SetSolid(SOLID_NONE)
	e:SetMoveType(MOVETYPE_NONE)
	e:SetKeyValue("gmod_allowphysgun", "0")
	e:SetKeyValue("gmod_allowplayeruse", "0")
	e.RMUProtected = true
	e:SetNotSolid(true)

	-- двигатели: два спрайта сзади (хвост = -Y при yaw 90? хвост против направления)
	local dir = (cfg.End - cfg.Start):GetNormalized()
	local tail = -dir
	for _, off in ipairs({ Vector(-260, 0, -80), Vector(260, 0, -80) }) do
		local spr = ents.Create("env_sprite")
		if IsValid(spr) then
			spr:SetPos(e:GetPos()) -- позиция пересчитается parenting'ом
			spr:SetKeyValue("model", "sprites/light_glow02_add.vmt")
			spr:SetKeyValue("scale", "1.6")
			spr:SetKeyValue("rendermode", "5")
			spr:SetKeyValue("rendercolor", "255 160 60")
			spr:SetKeyValue("renderamt", "230")
			spr:Spawn()
			spr:SetParent(e)
			spr:SetLocalPos(off + tail * 3400)
		end
	end

	-- звук захода (если есть в контенте)
	RMU.PlaySound(e, RMU.Config.Sounds.frigate or {
		"ambient/machines/engine1.wav",
		"ambient/machines/engine2.wav",
		"ambient/ambience/ambience2.wav",
	}, 80, 90, 0.9)

	return e
end

local function flightThink(e, fromPos, toPos, dur, onDone)
	local t0 = CurTime()
	local yaw = (toPos - fromPos):Angle().y
	local dir = (toPos - fromPos):GetNormalized()
	timer.Create("RMU_FrigateFlight", 0.05, 0, function()
		if not IsValid(e) then
			timer.Remove("RMU_FrigateFlight")
			onDone(false)
			return
		end
		local t = CurTime() - t0
		local u = math.Clamp(t / dur, 0, 1)
		-- плавное ease-in-out
		local s = u * u * (3 - 2 * u)
		local pos = LerpVector(s, fromPos, toPos)
		-- лёгкая тяга/качка для выразительности
		pos = pos + Vector(0, 0, math.sin(u * math.pi * 2) * 40)
		e:SetPos(pos)
		local bank = math.sin(u * math.pi) * 8          -- крен на манёвре
		local pitch = (1 - s) * 6 - s * 3               -- нос вверх на заходе
		e:SetAngles(Angle(pitch, yaw, bank))
		if u >= 1 then
			timer.Remove("RMU_FrigateFlight")
			onDone(true)
		end
	end)
end

local function cleanupFrigate()
	if IsValid(RMU.FrigateState.ent) then
		RMU.FrigateState.ent:Remove()
	end
	RMU.FrigateState.ent = nil
	timer.Remove("RMU_FrigateFlight")
end

local function scheduleNext(delay)
	RMU.FrigateState.nextAt = CurTime() + delay
end

function RMU.LaunchFrigate(ply)
	local st = RMU.FrigateState
	if st.phase ~= "idle" then
		if IsValid(ply) then ply:ChatPrint("[Фрегат] «Щедрый» уже в небе.") end
		return false
	end
	st.phase = "fly"
	st.ent = spawnFrigate()
	if not IsValid(st.ent) then
		st.phase = "idle"
		RMU.Log("Фрегат: ОШИБКА спавна")
		return false
	end
	RMU.NotifyAll(cfg.Announce)
	RMU.Log(string.format("Фрегат: заход Start(%.0f %.0f %.0f) → End(%.0f %.0f %.0f), %.0f сек",
		cfg.Start.x, cfg.Start.y, cfg.Start.z, cfg.End.x, cfg.End.y, cfg.End.z, cfg.FlyTime))

	local e = st.ent
	flightThink(e, cfg.Start, cfg.End, cfg.FlyTime, function(ok)
		if not ok or not IsValid(e) then
			cleanupFrigate()
			st.phase = "idle"
			return
		end
		st.phase = "hold"
		RMU.PlaySound(e, RMU.Config.Sounds.frigateHorn, 95, 100, 1)  -- гудок при прилёте
		RMU.Log("Фрегат: висение у Акламатора")
		timer.Create("RMU_FrigateHold", cfg.HoldTime, 1, function()
			if not IsValid(e) then
				st.phase = "idle"
				return
			end
			st.phase = "depart"
			RMU.Log("Фрегат: уходит")
			flightThink(e, cfg.End, cfg.Start, cfg.DepartTime, function()
				cleanupFrigate()
				st.phase = "idle"
				if cfg.Interval and cfg.Interval > 0 then
					scheduleNext(cfg.Interval)
				end
			end)
		end)
	end)
	return true
end

RMU.RegisterSetup("frigate", function()
	if not cfg.Enabled then
		RMU.Log("Фрегат: отключён конфигом")
		return
	end
	scheduleNext(cfg.FirstDelay or 120)

	timer.Create("RMU_FrigateSchedule", 5, 0, function()
		local st = RMU.FrigateState
		if st.phase == "idle" and st.nextAt > 0 and CurTime() >= st.nextAt then
			st.nextAt = 0
			RMU.LaunchFrigate(nil)
		end
	end)

	RMU.Log(string.format("Фрегат: готов | первый прилёт через %d сек | период %d сек",
		cfg.FirstDelay or 120, cfg.Interval or 0))
end)

-- Админская команда
if cfg.AdminCommand then
	concommand.Add("rmu_frigate", function(ply)
		if IsValid(ply) and not ply:IsAdmin() then
			ply:ChatPrint("[Фрегат] Только для админов.")
			return
		end
		RMU.LaunchFrigate(ply)
	end)
end
