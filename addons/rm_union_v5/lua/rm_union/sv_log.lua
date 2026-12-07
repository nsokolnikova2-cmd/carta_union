-- sv_log.lua — логирование + статус-команда

if not SERVER then return end

RMU = RMU or {}
RMU.State = RMU.State or {
	teleFixed = 0,
	teleBrokenTriggers = 0,
	setupErrors = {},
}

file.CreateDir(RMU.Config.LogDir)

function RMU.Log(msg)
	local line = os.date("[%Y-%m-%d %H:%M:%S] ") .. tostring(msg)
	print("[RMU] " .. tostring(msg))
	local ok = pcall(file.Append, RMU.Config.LogFile, line .. "\n")
	if not ok then
		-- файл ещё нет/каталог — создаём
		pcall(file.Write, RMU.Config.LogFile, line .. "\n")
	end
end

-- Запуск setup-функций модулей с логом
function RMU.RunSetups()
	local setups = RMU.Setups or {}
	for name, fn in pairs(setups) do
		local ok, err = xpcall(fn, debug.traceback)
		if ok then
			RMU.Log("setup OK: " .. name)
		else
			RMU.Log("setup FAIL: " .. name .. " — " .. tostring(err))
			table.insert(RMU.State.setupErrors, name)
			ErrorNoHalt("[RMU] setup " .. name .. ": " .. tostring(err) .. "\n")
		end
	end
end

function RMU.RegisterSetup(name, fn)
	RMU.Setups = RMU.Setups or {}
	RMU.Setups[name] = fn
end

hook.Add("InitPostEntity", "RMU_RunSetups", function()
	-- даём карте доспавниться
	timer.Simple(1, function()
		RMU.RunSetups()
	end)
end)

-- ============================================================
-- rmu_status — состояние всех систем (только админ)
-- ============================================================
concommand.Add("rmu_status", function(ply)
	if IsValid(ply) and not ply:IsAdmin() then
		ply:ChatPrint("[RMU] Только для админов.")
		return
	end
	local lines = { "=== RMU V5 status ===" }

	local aa = RMU.AA
	if aa then
		local state = "n/a"
		if game.GetWorld():GetNWBool("rmu_aa_on", false) then
			local re = game.GetWorld():GetNWFloat("rmu_aa_reload_end", 0)
			if re > CurTime() then
				state = string.format("ПЕРЕЗАРЯДКА %.0fс", re - CurTime())
			else
				state = "ГОТОВ"
			end
		else
			state = "ВЫКЛ"
		end
		table.insert(lines, string.format("ПВО: %s | дальность %.0f юн (%.0f м) | след. пуск через %.0fс",
			state, aa.Range or -1, (aa.Range or 0) / 39.37,
			math.max(0, (aa.nextShot or 0) - CurTime())))
	else
		table.insert(lines, "ПВО: не инициализирован")
	end

	if RMU.Cranes then
		for i, c in ipairs(RMU.Cranes) do
			local ctrl = IsValid(c.ctrl) and c.ctrl:Nick() or "—"
			table.insert(lines, string.format("Кран %d: магнит z=%.0f | управляет: %s",
				i, c.magnet and c.magnet:GetPos().z or 0, ctrl))
		end
	end

	if RMU.ShieldStates then
		for _, s in ipairs(RMU.ShieldStates) do
			table.insert(lines, string.format("Щит %s: %s | генератор HP %d | кистей %d",
				s.name, s.active and "ВКЛ" or "ВЫКЛ", s.genHP or -1, #s.brushes))
		end
	end

	if RMU.FrigateState then
		table.insert(lines, "Фрегат: фаза=" .. tostring(RMU.FrigateState.phase) ..
			" следующий через " .. tostring(math.max(0, math.floor((RMU.FrigateState.nextAt or 0) - CurTime()))) .. "с")
	end

	table.insert(lines, "Снег: " .. (RMU.SnowLua and "Lua-фолбэк" or "VMF-объёмы func_precipitation"))
	table.insert(lines, string.format("Телепорты: исправлено назначений=%d | битых триггеров=%d",
		RMU.State.teleFixed or 0, RMU.State.teleBrokenTriggers or 0))

	if #RMU.State.setupErrors > 0 then
		table.insert(lines, "ОШИБКИ SETUP: " .. table.concat(RMU.State.setupErrors, ", "))
	end

	for _, l in ipairs(lines) do
		if IsValid(ply) then ply:ChatPrint(l) else print(l) end
		RMU.Log("[status] " .. l)
	end
end)

-- Уведомления клиентам (фрегат и т.п.)
function RMU.NotifyAll(msg)
	net.Start("rmu_notify")
		net.WriteString(tostring(msg))
	net.Broadcast()
end
