-- sh_config.lua — все координаты и параметры V5 (единая точка правки)
-- Координаты сверены с декомпиляцией rp_rishi_moon_union_v5.bsp (см. README).

RMU = RMU or {}
RMU.Config = {

	LogDir = "rmu_v5",
	LogFile = "rmu_v5/log.txt",

	-- ============================================================
	-- 1. ПВО (4 позиции по краям + двухствольная пушка в центре)
	-- ============================================================
	AA = {
		Enabled = true,          -- стартует включённым (цикл до ручного выключения)
		AdminOnly = true,        -- пользоваться консолью ПВО могут только админы
		FireInterval = 120,      -- выстрел каждые 2 минуты (сек)
		ReloadTime = 60,         -- перезарядка 1 минута (сек)
		OverloadG = 10,          -- перегрузка при пуске (показывается в HUD)
		RocketDamage = 250,      -- урон ракеты по технике
		RocketSpeed = 3500,      -- скорость ракеты (юнитов/сек)
		RocketLife = 12,         -- макс. время полёта (сек)

		-- Дальность: nil → авто = дальний угол BaseAABB + 100 м (3937 юн.≈ 100 м)
		Range = nil,
		BaseAABB = { Vector(-15500, -14000, 4400), Vector(-4500, -2000, 6500) },

		-- Центральная двухствольная пушка (между 4 турелями, над machinery balmorra_stuff_18)
		GunPos = Vector(-9633, -9755, 6260),
		GunModels = {
			base   = "models/kingpommes/starwars/emperors_tower/surface_turret_base.mdl",
			head   = "models/kingpommes/starwars/emperors_tower/surface_turret_head.mdl",
			barrel = "models/kingpommes/starwars/emperors_tower/surface_turret_barrel.mdl",
		},

		-- Существующие 4 турели (prop_dynamic base+head без targetname) — для доворота на цель
		Turrets = {
			Vector(-9584.7, -8942.5, 5653.1),
			Vector(-9704.9, -8469.4, 5653.1),
			Vector(-9685.8, -11042.0, 5654.2),
			Vector(-9555.0, -10568.9, 5653.6),
		},

		-- Консоль управления в вышке штаба (верхняя комната, рядом с VK_seat)
		ConsolePos = Vector(-9450, -9768, 5530),
		ConsoleModel = "models/bananakin/rp_venator_roadside_v1_3_3/brig_console_doodad.mdl",
		IndicatorPos = Vector(-9450, -9768, 5640),

		-- Фракции: бьём только КНС; Республику/своих — никогда
		TargetFactions = { "KNS", "CIS", "КНС" },
		ExcludeFactions = { "Republic", "REPUBLIC", "GAR", "СР", "REPUBLIC NAVY", "GRAND ARMY" },
		RequireFaction = true,   -- true: без данных о фракции не стреляем (не бить своих)
		AllowClasses = { "^lfs_", "^prop_vehicle_", "aircraft", "speeder" }, -- доп. признаки техники ( patterns )
		RequireLOS = true,       -- не стрелять сквозь геометрию
	},

	-- ============================================================
	-- 2. Краны (2 шт., позиции фиксированы ТЗ)
	-- ============================================================
	Cranes = {
		Enabled = true,
		AdminOnly = true,
		LiftSpeed = 100,        -- скорость подъёма/опускания (юн/сек)
		GrabRadius = 420,       -- радиус захвата техники у магнита
		MaxCarryTime = 180,     -- макс. время удержания (сек) — авто-сброс
		PanelModel = "models/bananakin/rp_venator_roadside_v1_3_3/brig_console_doodad.mdl",
		MastModel = "models/rp_anaxes/rp_anaxes_bigoutpost_pillars1.mdl",
		MagnetModel = "models/reizer_props/srsp/sci_fi/crate_01/crate_01.mdl",
		List = {
			{
				name = "Кран 1 (ВПП/склады)",
				pos = Vector(-8500, -10000, 4571),      -- у ВПП за ангарами у складов
				console = Vector(-14565, -11530, 4611),  -- админ-зона, у кнопки землетрясения
				yaw = 90,
			},
			{
				name = "Кран 2 (штаб/гигантский ангар)",
				pos = Vector(-6100, -12150, 4561),       -- у огромного открывающегося ангара
				console = Vector(-14565, -11430, 4611),  -- админ-зона
				yaw = 270,
			},
		},
	},

	-- ============================================================
	-- 5. Щиты: Акламатор + аванпосты, у каждого генератор
	-- ============================================================
	Shields = {
		Enabled = true,
		GeneratorModel = "models/props/starwars/tech/imperial_deflector.mdl",
		GeneratorHealth = 1000,
		List = {
			{
				name = "acclamator",
				center = Vector(850, 2290, 14500),
				radius = 3800, height = 2300,
				brushes = { "hullforce" },               -- 3 существующих func_brush
				gen = Vector(1500, 2290, 15700),         -- палуба (z подставится трассой)
				genScale = 0.35,
				defaultOn = true,
			},
			{
				name = "cis_brig",
				center = Vector(11583, 10029, 5392),
				radius = 2600, height = 2200,
				brushes = { "main_cisbrig_forcefield_1" },
				gen = Vector(11080, 9620, 5400),
				genScale = 0.5,
				defaultOn = true,
			},
			{
				name = "smalloutpost1",
				center = Vector(9485, -10459, 4772),
				radius = 1900, height = 1700,
				brushes = { "smalloutpost_forcefield_1" },
				gen = Vector(11048, -10173, 5300),       -- существует имперский дефлектор — использовать
				genScale = 0.5,
				defaultOn = true,
			},
			{
				name = "smalloutpost7",
				center = Vector(10226, -12299, 4787),
				radius = 1600, height = 1600,
				brushes = { "smalloutpost_forcefield_7" },
				gen = Vector(10640, -11880, 4800),
				genScale = 0.5,
				defaultOn = true,
			},
		},
	},

	-- ============================================================
	-- 4. Прилёт фрегата «Щедрый» (габариты ≈ Акламатор)
	-- ============================================================
	Frigate = {
		Enabled = true,
		Model = "models/props/swrp/titan/ship/propship_body2.mdl", -- hull ≈ 6785×2153×1481
		Scale = 1.05,                                  -- ≈ 7124 в длину ≈ Акламатор (7100)
		Start = Vector(850, 24000, 18500),
		End = Vector(850, 9000, 15300),                -- севернее Акламатора, без пересечений
		FlyTime = 45,                                  -- время захода (сек)
		HoldTime = 90,                                 -- висение (сек)
		DepartTime = 45,                               -- уход (сек)
		FirstDelay = 120,                              -- первый прилёт через N сек после старта
		Interval = 1800,                               -- период повтора (сек), 0 = только вручную
		AdminCommand = true,                           -- rmu_frigate (админ)
		Announce = "Фрегат «Щедрый» входит в атмосферу Риши!",
	},

	-- ============================================================
	-- 3. Снег: VMF-объёмы func_precipitation (основной режим),
	--    Lua-фолбэк — только если на карте нет поверхностных объёмов
	-- ============================================================
	Snow = {
		LuaFallback = true,
		Density = 1.0,            -- множитель плотности Lua-снега
		Radius = 1400,            -- радиус вокруг игрока (юн)
		MaxParticles = 350,
		-- Храм джедаев: XY-исключение (как в VMF), любая высота
		TempleBox = { Vector(-12100, -100, -15000), Vector(-6400, 5000, -10000) },
	},

	-- ============================================================
	-- Звуки: списки-кандидаты, играет первый существующий в контенте
	-- (пак карты + базовый GMod); нет файла → работает молча
	-- ============================================================
	Sounds = {
		rocketFire = {
			"weapons/rpg/rocket_fire1.wav",
			"weapons/rocket_fire1.wav",
			"weapons/missile_fire1.wav",
			"ambient/energy/rocket1.wav",
		},
		explosion = {
			"ambient/explode1.wav",
			"ambient/explode2.wav",
			"weapons/explode1.wav",
			"weapons/explode3.wav",
			"ambient/explosions/explosion1.wav",
			"ambient/explosions/explosion2.wav",
		},
		craneMotor = {
			"plats/elevator_move_loop1.wav",          -- пак карты
			"ambient/machines/floodgate_stop1.wav",   -- пак карты
			"doors/door_metal_gate_move1.wav",        -- пак карты
		},
		panel = { "buttons/button10.wav" },           -- пак карты
		frigate = {
			"ambient/atmosphere/cargo_hold2.wav",     -- пак карты (гул трюма)
			"ambient/machines/engine1.wav",
			"ambient/machines/engine2.wav",
			"ambient/ambience/ambience2.wav",
		},
		frigateHorn = {
			"mysounds/starwars/door_huge_start.mp3",  -- пак карты (глубокий гудок)
			"ambient/alarms/klaxon1.wav",
			"ambient/alarms/combine_alarm_loop1.wav",
		},
		genHum = {
			"ambient/energy/force_field_loop1.wav",
			"ambient/energy/zap1.wav",
		},
	},

	-- ============================================================
	-- 6. Телепорты: валидация назначений, логи
	-- ============================================================
	Teleports = {
		FixDestinations = true,   -- вытаскивать info_teleport_destination из геометрии
		LogTriggers = true,       -- логировать триггеры с битой целью
	},
}
