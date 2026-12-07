-- cl_hud.lua — HUD: статус ПВО (готовность/перезарядка/перегрузка 10G),
-- подсказки крана, хинты панелей, уведомления, рисунок ракет, свет фрегата.

if not SERVER then RMU = RMU or {} end
RMU = RMU or {}

local snowNotify = nil

net.Receive("rmu_notify", function()
	local msg = net.ReadString()
	chat.AddText(Color(120, 200, 255), "[Риши] ", color_white, msg)
end)

-- ============================================================
-- HUDPaint
-- ============================================================
hook.Add("HUDPaint", "RMU_HUD", function()
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	local w = ScrW()

	-- ---- ПВО: статус рядом с консолью вышки ----
	local cfg = RMU.Config.AA
	if cfg then
		local dist = ply:GetPos():DistToSqr(cfg.ConsolePos)
		if dist < 600 * 600 then
			local world = game.GetWorld()
			local on = world:GetNWBool("rmu_aa_on", false)
			local reloadEnd = world:GetNWFloat("rmu_aa_reload_end", 0)
			local nextShot = world:GetNWFloat("rmu_aa_next", 0)
			local overload = world:GetNWFloat("rmu_aa_overload", 0)

			local state, col
			if not on then
				state = "ВЫКЛ (ручное отключение)"
				col = Color(255, 70, 70)
			elseif reloadEnd > CurTime() then
				state = string.format("ПЕРЕЗАРЯДКА %dс", math.ceil(reloadEnd - CurTime()))
				col = Color(255, 170, 40)
			else
				state = string.format("ГОТОВ | пуск через %dс", math.max(0, math.ceil(nextShot - CurTime())))
				col = Color(70, 255, 110)
			end

			local x, y = w * 0.5 - 170, ScrH() * 0.62
			draw.RoundedBox(8, x - 10, y - 10, 360, 86, Color(0, 0, 0, 160))
			draw.SimpleText("ПВО — ПУНКТ УПРАВЛЕНИЯ (ВЫШКА)", "DermaDefaultBold", x + 170, y, color_white, TEXT_ALIGN_CENTER)
			draw.SimpleText(state, "DermaDefaultBold", x + 170, y + 24, col, TEXT_ALIGN_CENTER)
			if overload > CurTime() then
				draw.SimpleText(string.format("ПЕРЕГРУЗКА %d G", cfg.OverloadG),
					"DermaDefaultBold", x + 170, y + 48, Color(255, 60, 60), TEXT_ALIGN_CENTER)
			end
		end
	end

	-- ---- Кран: подсказки управления ----
	if ply:GetNWBool("rmu_crane_ctrl", false) then
		local x, y = w * 0.5, ScrH() * 0.80
		draw.RoundedBox(8, x - 230, y - 8, 460, 64, Color(0, 0, 0, 170))
		draw.SimpleText("КРАН — ТРЕТЬЕ ЛИЦО", "DermaDefaultBold", x, y + 4, Color(120, 220, 120), TEXT_ALIGN_CENTER)
		draw.SimpleText("W/S — подъём/опуск  |  ЛКМ — захват/отпуск  |  E — выход", "DermaDefault", x, y + 26, color_white, TEXT_ALIGN_CENTER)
	end

	-- ---- Хинт панели под прицелом ----
	local tr = ply:GetEyeTrace()
	if IsValid(tr.Entity) and tr.Entity:GetClass() == "rmu_panel" and tr.HitPos:DistToSqr(ply:GetEyePos()) < 160 * 160 then
		local label = tr.Entity:GetPanelLabel() or "Панель"
		draw.SimpleText("[E] " .. label, "DermaDefaultBold", w * 0.5, ScrH() * 0.55, Color(255, 230, 120), TEXT_ALIGN_CENTER)
	end
end)

-- ============================================================
-- Рисунок ракет (SENT без модели): спрайт + шлейф
-- ============================================================
local trail = {} -- [ent] = { {pos, t}, ... }

hook.Add("Think", "RMU_RocketTrail", function()
	for _, e in ipairs(ents.FindByClass("rmu_rocket")) do
		local list = trail[e] or {}
		list[#list + 1] = { pos = e:GetPos(), t = CurTime() }
		-- держим ~20 точек
		while #list > 20 do table.remove(list, 1) end
		-- чистим протухшие
		for i = #list, 1, -1 do
			if CurTime() - list[i].t > 0.6 then table.remove(list, i) end
		end
		trail[e] = list
	end
	-- чистка удалённых
	for e in pairs(trail) do
		if not IsValid(e) then trail[e] = nil end
	end
end)

hook.Add("PreDrawTranslucentRenderables", "RMU_RocketDraw", function()
	local matHead = Material("sprites/light_glow02_add")
	local matTrail = Material("trails/smoke")
	render.SetMaterial(matHead)
	for e, list in pairs(trail) do
		if IsValid(e) then
		local pos = e:GetPos()
		render.DrawSprite(pos, 26, 26, Color(255, 200, 120))
		if #list >= 2 then
			render.SetMaterial(matTrail)
			for i = 2, #list do
				local a, b = list[i - 1], list[i]
				local fade = i / #list
				render.DrawLine(a.pos, b.pos, Color(255, 160, 60, 180 * fade), true)
			end
			render.SetMaterial(matHead)
		end
		end
	end
end)

-- ============================================================
-- Динамический свет фрегата (клиентский, пока он в небе)
-- ============================================================
hook.Add("Think", "RMU_FrigateGlow", function()
	if RMU.FrigateLightNext and CurTime() < RMU.FrigateLightNext then return end
	RMU.FrigateLightNext = CurTime() + 0.25
	local mdl = RMU.Config.Frigate.Model
	local found
	for _, e in ipairs(ents.FindByModel(mdl)) do
		if IsValid(e) then
			found = e
			break
		end
	end
	if IsValid(found) then
		local d = DynamicLight(found:EntIndex())
		if d then
			local p = found:GetPos()
			d.pos = p + Vector(0, 0, -100)
			d.r, d.g, d.b = 255, 150, 50
			d.brightness = 2
			d.size = 900
			d.decay = 0
			d.dietime = CurTime() + 0.4
		end
	end
end)
