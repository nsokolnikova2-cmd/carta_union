-- =============================================================================
-- NOTE: retargeting to V5; re-extracting from current Drive file to compare with v2.
--  RP Rishi Moon Union - Enhancements  ::  shared configuration
--  All coordinates below are REAL, extracted from rp_rishi_moon_union_v2.bsp.
--  GMod Vector(x, y, z) maps 1:1 to the BSP "x y z" origin.
--
--  >>> TUNE HERE <<<   Everything uncertain (frigate model, KNS faction name,
--  crane model, sound paths) is a config knob so you can adjust on your server
--  without touching logic.
-- =============================================================================
RMU = RMU or {}

-- Center of the Acclamator (inferred from the 24 acclamator_door* cluster).
RMU.Acclamator = Vector(850, 2290, 14500)

-- Jedi Temple bounds -> snow is suppressed inside this box.
RMU.JediTempleBox = {
    min = Vector(-9450, 0,     -12800),
    max = Vector(-8250, 3400,  -10800),
}

-- Outpost / base anchors (from biggeroutpost_gate1, smalloutpost_forcefield_1/_7, base hangars).
RMU.Outposts = {
    Vector( 9661,  6938,  4812),
    Vector( 9484, -10459, 4772),
    Vector(10226, -12298, 4786),
    Vector(-4900, -13000, 4770),
}

-- -----------------------------------------------------------------------------
-- 1) ANTI-AIR  ( shoots "KNS" vehicles by themselves )
-- -----------------------------------------------------------------------------
RMU.AA = {
    Range    = 6000,        -- detection / engagement radius (units)
    FireRate = 0.40,        -- seconds between shots per turret
    Damage   = 25,          -- damage per shot
    Sound    = "ambient/energy/zap1.wav",   -- laser bolt (base GMod, reliable)
    -- Visual turret pieces (present in this map's asset set):
    TurretBase   = "models/kingpommes/starwars/emperors_tower/surface_turret_base.mdl",
    TurretHead   = "models/kingpommes/starwars/emperors_tower/surface_turret_head.mdl",
    TurretBarrel = "models/kingpommes/starwars/emperors_tower/surface_turret_barrel.mdl",

    -- Factions the AA is ALLOWED to engage. Set to your KNS faction name, e.g. {"KNS"}.
    TargetFactions = { "KNS" },
    -- If a vehicle exposes no faction, shoot it anyway (set false to only shoot known KNS).
    TargetUnknownFaction = true,

    -- Turret emplacements: 4 existing Emperor's-Tower turret bases + coverage
    -- over the Acclamator and the outposts.
    Turrets = {
        Vector(-9585,  -8942, 5653),
        Vector(-9705,  -8469, 5653),
        Vector(-9686, -11042, 5654),
        Vector(-9555, -10569, 5654),
        Vector( 850,    2290, 14520),   -- on the Acclamator
        Vector( 9661,   6938, 4830),    -- bigger outpost
        Vector( 9484, -10459, 4790),    -- small outpost 1
        Vector(10226, -12298, 4800),    -- small outpost 7
    },
}

-- -----------------------------------------------------------------------------
-- 2) CRANES  ( lift LFS / vehicle tech )
-- -----------------------------------------------------------------------------
RMU.Cranes = {
    -- Placeholder model: replace with your real crane prop. Left blank = no model
    -- (logic still works, just invisible). The map had no named "crane" props.
    Model       = "models/props_building_details/Storefront_Template001a.mdl",
    LiftHeight  = 1400,        -- how high the magnet raises the grabbed vehicle
    Reach       = 1800,        -- grab radius around the crane
    Positions   = {
        Vector(-5500, -12000, 5000),  -- base hangar
        Vector( 850,   2290, 14520),  -- Acclamator bay
        Vector( 9661,  6938,  4830),  -- outpost
        Vector( 9484, -10459, 4790),  -- outpost
    },
    -- OPTIONAL: if your map's cranes are real props, list their targetnames here
    -- and the addon will attach lift-control to them instead of spawning new ones.
    ExistingTargetnames = {},
}

-- -----------------------------------------------------------------------------
-- 3) SNOW  ( everywhere except indoors and the Jedi Temple )
-- -----------------------------------------------------------------------------
RMU.Snow = {
    Enabled           = true,
    Density           = 1.0,   -- emitter rate multiplier
    ExcludeJediTemple = true,  -- suppress inside RMU.JediTempleBox
    ExcludeIndoors    = true,  -- suppress when a world brush is above the player
}

-- -----------------------------------------------------------------------------
-- 4) FRIGATE "SHCHEDRY" fly-in  ( sized like the Acclamator )
-- -----------------------------------------------------------------------------
RMU.Frigate = {
    -- VERIFY this path on your server. Defaults to the Acclamator-class hull
    -- already present in this map's assets (models/mymodels/kamino/acclamator_engine.mdl
    -- is confirmed present; the full hull is almost certainly alongside it).
    Model   = "models/mymodels/kamino/acclamator.mdl",
    Start   = Vector( 850,  24000, 18500),   -- far away, high altitude
    End     = Vector( 850,   9000, 15300),   -- hovering near the Acclamator
    FlyTime = 45,                            -- seconds to fly in
    Sound   = "ambient/machines/engine1.wav",
    Loop    = true,                          -- re-run the fly-in on a timer
    Interval= 600,                           -- seconds between fly-ins when Loop
}

-- -----------------------------------------------------------------------------
-- 5) SHIELDS + GENERATORS  ( Acclamator + outposts )
-- -----------------------------------------------------------------------------
RMU.Shields = {
    Radius         = 2600,
    Height         = 2200,
    GeneratorModel = "models/props/starwars/tech/imperial_deflector.mdl", -- present on map
    ShieldSound    = "ambient/energy/force_field_loop1.wav",
    GeneratorSound = "ambient/machines/generator_loop1.wav",
    Centers = {  -- Acclamator + all outposts
        Vector( 850,   2290, 14500),
        Vector( 9661,  6938,  4812),
        Vector( 9484, -10459, 4772),
        Vector(10226, -12298, 4786),
        Vector(-4900, -13000, 4770),
    },
}
