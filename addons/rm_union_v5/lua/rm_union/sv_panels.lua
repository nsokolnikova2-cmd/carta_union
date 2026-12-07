-- sv_panels.lua — интерактивные панели/консоли (SENT rmu_panel)
-- Одна сущность — много действий: action = ключ таблицы RMU.PanelActions

if not SERVER then return end

RMU.PanelActions = RMU.PanelActions or {}

local ENT = {}

ENT.Type = "anim"
ENT.Base = "base_gmodentity"
ENT.PrintName = "RMU Panel"
ENT.Category = "RMU"

function ENT:SetupDataTables()
	-- action/label — сетевые строки панели
	self:NetworkVar("String", 0, "PanelAction")
	self:NetworkVar("String", 1, "PanelLabel")
end

function ENT:Initialize()
	if SERVER then
		self:SetModel(self.PanelModelOverride or "models/bananakin/rp_venator_roadside_v1_3_3/brig_console_doodad.mdl")
		self:SetSolid(SOLID_BBOX)
		self:SetUseType(SIMPLE_USE)
		self:PhysicsInit(SOLID_NONE)
		self:SetMoveType(MOVETYPE_NONE)
		self:SetCollisionGroup(COLLISION_GROUP_NONE)
		local mins, maxs = self:GetModelBounds()
		-- панель стоит на полу: опустим bbox по модели
		self:SetCollisionBounds(mins, maxs)
	end
end

function ENT:Use(activator)
	if not IsValid(activator) or not activator:IsPlayer() then return end
	local action = self:GetPanelAction()
	local fn = RMU.PanelActions[action]
	RMU.PlaySound(self, { "buttons/button10.wav" }, 65, 110, 0.6)
	if isfunction(fn) then
		local ok, err = xpcall(fn, debug.traceback, activator, self)
		if not ok then
			RMU.Log("panel action FAIL: " .. tostring(action) .. " — " .. tostring(err))
		end
	else
		RMU.Log("panel action не найдена: " .. tostring(action))
	end
end

function ENT:OnTakeDamage()
	return true -- панели не ломаются
end

scripted_ents.Register(ENT, "rmu_panel")

-- Спавн панели; возвращает entity
function RMU.SpawnPanel(pos, action, label, model, yaw)
	local spot = RMU.FindFreeSpot(pos, 250, 50) or pos
	local e = ents.Create("rmu_panel")
	if not IsValid(e) then return nil end
	e:SetPos(spot)
	e:SetAngles(Angle(0, yaw or 0, 0))
	e.PanelModelOverride = model
	e:Spawn()
	e:SetPanelAction(action)
	e:SetPanelLabel(label or action)
	e:SetKeyValue("gmod_allowphysgun", "0")
	e:SetKeyValue("gmod_allowplayeruse", "1")
	-- физика не нужна, но bbox должен стоять на месте
	e:SetPos(spot)
	RMU.Log(string.format("панель '%s' @ %.0f %.0f %.0f", action, spot.x, spot.y, spot.z))
	return e
end

-- Блок урона/физгана по панелям и элементам ПВО
hook.Add("EntityTakeDamage", "RMU_Indestructible", function(ent)
	if not IsValid(ent) then return end
	local cls = ent:GetClass()
	if cls == "rmu_panel" or cls == "rmu_rocket" then return true end
	if ent.RMUProtected then return true end
end)

hook.Add("EntityPhysgunPickup", "RMU_NoPhysgun", function(ply, ent)
	if not IsValid(ent) then return end
	if ent:GetClass() == "rmu_panel" or ent.RMUProtected then return false end
end)
