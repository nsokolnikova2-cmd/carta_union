-- cl_snow.lua — Lua-снег (фолбэк, когда на карте нет VMF-объёмов).
-- Только открытые участки (трасса вверх до неба), не в Храме джедаев.
-- Ограничение частиц + лёгкий шаг думиций = малый расход FPS.

if not SERVER then
	RMU = RMU or {}
end
RMU = RMU or {}

RMU.SnowLua = RMU.SnowLua or false
RMU.SnowParts = RMU.SnowParts or {}

local matSnow = Material("sprites/snow")
local nextTrace = 0
local outdoor = false

net.Receive("rmu_snow", function()
	RMU.SnowLua = net.ReadBool()
	if RMU.SnowLua then
		chat.AddText(Color(160, 220, 255), "[Погода] Начинается снегопад.")
	else
		RMU.SnowParts = {}
	end
end)

local function inTempleBox(pos)
	local box = RMU.Config.Snow.TempleBox
	if not box then return false end
	local mn, mx = box[1], box[2]
	return pos.x >= mn.x and pos.x <= mx.x and pos.y >= mn.y and pos.y <= mx.y
end

local function isOutdoor(pos)
	-- трасса вверх: небо/ничего → открытый участок; геометрия над головой → помещение
	local tr = util.TraceLine({
		start = pos + Vector(0, 0, 72),
		endpos = pos + Vector(0, 0, 12000),
		mask = MASK_SOLID_BRUSHONLY,
	})
	if not tr.Hit or tr.HitSky then return true end
	return false
end

hook.Add("Think", "RMU_SnowUpdate", function()
	if not RMU.SnowLua then
		if #RMU.SnowParts > 0 then RMU.SnowParts = {} end
		return
	end

	local cfg = RMU.Config.Snow
	local ply = LocalPlayer()
	if not IsValid(ply) then return end
	local now = CurTime()

	-- определяем «открытость» не чаще 2 раз в секунду
	if now >= nextTrace then
		nextTrace = now + 0.5
		local p = ply:GetPos()
		outdoor = (not inTempleBox(p)) and isOutdoor(p)
	end
	if not outdoor then return end

	local dt = FrameTime()
	local p = ply:GetPos()
	local parts = RMU.SnowParts
	local maxP = math.floor(cfg.MaxParticles * cfg.Density)
	local radius = cfg.Radius

	-- движение + жизненный цикл
	for i = #parts, 1, -1 do
		local pt = parts[i]
		pt.life = pt.life - dt
		pt.pos = pt.pos + pt.vel * dt
		pt.pos = pt.pos + Vector(math.sin((now + pt.seed) * 2) * 12 * dt, math.cos((now + pt.seed) * 1.7) * 12 * dt, 0)
		if pt.life <= 0 or pt.pos.z < p.z - 300 then
			table.remove(parts, i)
		end
	end

	-- пополнение
	local want = math.min(maxP - #parts, math.ceil(30 * cfg.Density))
	for _ = 1, math.max(0, want) do
		local a = math.Rand(0, math.pi * 2)
		local r = math.sqrt(math.random()) * radius
		local x = p.x + math.cos(a) * r
		local y = p.y + math.sin(a) * r
		local z = p.z + math.Rand(350, 900)
		parts[#parts + 1] = {
			pos = Vector(x, y, z),
			vel = Vector(math.Rand(-15, 15), math.Rand(-15, 15), math.Rand(-260, -190)),
			life = math.Rand(4, 7),
			seed = math.Rand(0, 100),
			size = math.Rand(2.2, 4.2),
		}
	end
end)

hook.Add("PreDrawTranslucentRenderables", "RMU_SnowDraw", function()
	if not RMU.SnowLua or #RMU.SnowParts == 0 then return end
	render.SetMaterial(matSnow)
	local col = Color(240, 246, 255, 230)
	for _, pt in ipairs(RMU.SnowParts) do
		render.DrawSprite(pt.pos, pt.size, pt.size, col)
	end
end)
