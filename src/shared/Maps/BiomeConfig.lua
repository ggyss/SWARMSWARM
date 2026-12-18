--[[
	Hopstorm - BiomeConfig (ModuleScript)
	Suggested location: ReplicatedStorage/Shared/Maps/BiomeConfig

	Every tunable number for the tower lives here: physics assumptions,
	biome bands, difficulty curve, platform / hazard / pickup weights.
	TowerGenerator only reads this table.

	Units: heights for designers are in METRES (1 m = 5 studs, as in the
	core design doc). Geometry inside Curve is in STUDS.

	Bump GENERATOR_VERSION whenever a change would alter the layout an
	existing seed produces (records, replays and Daily Climb store it).
]]

local BiomeConfig = {}

BiomeConfig.GENERATOR_VERSION = 3
BiomeConfig.STUDS_PER_METRE = 5

--------------------------------------------------------------------------
-- Physics. MUST match the movement controller (core design doc sec. 3).
-- The generator uses these to prove every route gap is jumpable.
--------------------------------------------------------------------------
BiomeConfig.Physics = {
	BounceVelocity = 60, -- studs/s up off a Leaf
	Gravity = 120, -- studs/s^2 (custom, not Workspace gravity)
	AirSpeed = 30, -- horizontal top speed, studs/s
	AirAccel = 180, -- horizontal accel, studs/s^2
	PlayWidth = 40, -- X wraps at +/- 20
	MaxRouteGap = 12.5, -- hard cap on vertical route step (doc: < ~13)
	ReachSafety = 0.72, -- only plan with 72% of theoretical sideways reach
}
-- Derived: apex = v^2 / 2g = 15 studs.

--------------------------------------------------------------------------
-- Platform kinds (names from the core design doc).
--   bounce   multiplier on apex height
--   unlockM  first height (m) the kind may appear
--   route    may sit on the guaranteed route
--   waitable you can bounce on it repeatedly in place (needed before a
--            timing challenge, see TowerGenerator rules)
--   moveX / moveY  slides sideways / up-down
--------------------------------------------------------------------------
BiomeConfig.PlatformKinds = {
	Leaf = { bounce = 1.0, unlockM = 0, route = true, waitable = true },
	Springpad = { bounce = 2.5, unlockM = 0, route = true, waitable = false },
	Drifter = { bounce = 1.0, unlockM = 12, route = true, waitable = true, moveX = true },
	Pop = { bounce = 1.65, unlockM = 40, route = true, waitable = false, singleUse = true },
	Crumble = { bounce = 1.0, singleUse = true, unlockM = 25, route = true, waitable = false },
	Fake = { bounce = 0.0, unlockM = 105, route = false, waitable = false },
	Lift = { bounce = 1.0, unlockM = 80, route = true, waitable = true, moveY = true },
	Blinker = { bounce = 1.0, unlockM = 55, route = true, waitable = false, timing = true },
	Mud = { bounce = 0.6, unlockM = 180, route = true, waitable = true },
}

-- Gameplay colours are fixed per kind in EVERY biome (readability rule,
-- shared with the cosmetics style guide). Biome palettes only tint sky and
-- decor, never platforms or hazards. Shape differs per kind too.
BiomeConfig.IntroOrder = { "Drifter", "Crumble", "Pop", "Blinker", "Lift" }

BiomeConfig.GameplayColors = {
	Leaf = "#6BCB77",
	Drifter = "#4D96FF",
	Crumble = "#D9824B",
	Pop = "#FF65A8",
	Fake = "#7A5C3E", -- darker + dusty texture + crack decal
	Mud = "#7A5C3E", -- glossy blob shape, distinct from Fake
	Springpad = "#FFD93D",
	PowerUp = "#FFD93D",
	Lift = "#6BCB77", -- leaf with rope posts
	Blinker = "neon", -- neon glass, alpha follows the blink cycle
	LethalHazard = "#FF4B4B",
	Squall = "#4B3F72",
}

--------------------------------------------------------------------------
-- Hazards (core design doc sec. 5). The Squall is mode logic, not map data.
--   lethal   touching ends the run (Bubble Shield saves once)
--   timed    dangerous only part of the time; route steps it crosses must
--            start on a waitable platform
--------------------------------------------------------------------------
BiomeConfig.HazardKinds = {
	GustGremlin = { unlockM = 35, lethal = true, timed = true, shape = "patrol",
		radius = 1.6, patrol = { 6, 12 }, period = { 4.0, 2.6 }, stompable = true },
	PocketOfWind = { unlockM = 80, lethal = false, shape = "band",
		height = 16, push = { 10, 20 } }, -- studs/s sideways while inside
	Zapper = { unlockM = 115, lethal = true, shape = "point", radius = 1.8 },
	ThunderStrike = { unlockM = 170, lethal = true, timed = true, shape = "column",
		halfWidth = 3, span = 40, period = { 5.0, 3.5 }, telegraph = 1.5, strike = 0.35 },
	BlackHoleBurr = { unlockM = 290, lethal = true, shape = "point",
		radius = 1.4, pullRadius = 11, pull = 14 },
}

--------------------------------------------------------------------------
-- Biomes, bottom to top. from/to in metres. The last biome runs forever.
--   difficulty  {start, end} on 0..1 (smoothstepped across the biome)
--   route / decoy  platform kind -> weight (kinds below unlockM are skipped)
--   hazards     kind -> expected count per 100 m at difficulty 1
--------------------------------------------------------------------------
BiomeConfig.Biomes = {
	{
		id = "LullabyMeadow",
		name = "Lullaby Meadow",
		from = 0,
		to = 65,
		difficulty = { 0.00, 0.34 },
		palette = { skyTop = "#9ED8FF", skyBottom = "#E9F8FF", decor = "#A8E6A1", accent = "#F7A8C4" },
		music = "meadow",
		route = { Leaf = 62, Drifter = 10, Crumble = 9, Pop = 5, Blinker = 5, Lift = 5, Springpad = 4 },
		decoy = { Leaf = 55, Drifter = 12, Springpad = 6, Pop = 6, Crumble = 10, Blinker = 7, Fake = 4 },
		hazards = { GustGremlin = 3.0 },
	},
	{
		id = "PuffcloudShoals",
		name = "Puffcloud Shoals",
		from = 65,
		to = 155,
		difficulty = { 0.34, 0.62 },
		palette = { skyTop = "#F6B7D7", skyBottom = "#FFE7C2", decor = "#FFFFFF", accent = "#8FE3FF" },
		music = "clouds",
		route = { Leaf = 40, Drifter = 14, Crumble = 13, Pop = 6, Blinker = 10, Lift = 8, Springpad = 5, Mud = 4 },
		decoy = { Leaf = 25, Drifter = 25, Crumble = 25, Fake = 20, Springpad = 5 },
		hazards = { GustGremlin = 3.5, PocketOfWind = 3.5, Zapper = 3.0 },
	},
	{
		id = "ThunderheadHeights",
		name = "Thunderhead Heights",
		from = 155,
		to = 270,
		difficulty = { 0.62, 0.84 },
		palette = { skyTop = "#2E2650", skyBottom = "#5B5A8C", decor = "#8E86C9", accent = "#C9B8FF" },
		music = "thunder",
		route = { Leaf = 26, Drifter = 18, Lift = 13, Blinker = 14, Crumble = 14, Pop = 5, Springpad = 4, Mud = 6 },
		decoy = { Fake = 35, Drifter = 15, Lift = 15, Blinker = 20, Crumble = 15 },
		hazards = { GustGremlin = 3.0, Zapper = 4.0, ThunderStrike = 4.0, PocketOfWind = 2.0 },
	},
	{
		id = "EyeOfTheStorm",
		name = "Eye of the Storm",
		from = 270,
		to = math.huge,
		difficulty = { 0.84, 1.00 },
		difficultySpanM = 130, -- reaches 1.0 at 400 m, then Overdrive
		palette = { skyTop = "#07061A", skyBottom = "#1B1446", decor = "#3A3570", accent = "#B98CFF" },
		music = "eye",
		route = { Leaf = 18, Drifter = 18, Lift = 15, Blinker = 17, Crumble = 15, Pop = 5, Springpad = 4, Mud = 8 },
		decoy = { Fake = 40, Drifter = 15, Blinker = 20, Mud = 10, Lift = 15 },
		hazards = { Zapper = 4.0, ThunderStrike = 3.5, BlackHoleBurr = 2.0, GustGremlin = 2.5, PocketOfWind = 1.5 },
	},
}

-- Endless past 400 m: geometry stays at d = 1 (gaps never exceed the cap);
-- only hazard density keeps rising, +10% per 100 m, up to +60%.
BiomeConfig.Overdrive = { startM = 400, stepM = 100, stepScale = 0.10, maxScale = 1.6 }

--------------------------------------------------------------------------
-- Difficulty d (0..1) -> geometry. Each pair is {easy, hard}, in studs.
--------------------------------------------------------------------------
BiomeConfig.Curve = {
	GapY = { 4.5, 11.0 }, -- mean vertical route step
	GapJitter = { 1.0, 1.5 }, -- +/- around the mean (still capped)
	MinDx = { 1, 8 }, -- force sideways travel as d rises
	PlatformWidth = { 8.8, 4.6 },
	DecoysPerStep = { 0.95, 0.30 },
	DriftAmp = { 2.5, 7 }, -- Drifter swing each side
	DriftPeriod = { 4.8, 3.1 }, -- seconds per full cycle
	LiftAmp = { 2, 4 }, -- Lift swing up/down
	LiftPeriod = { 4.0, 3.0 },
	BlinkerCycle = 2.0, -- doc: 2 s cycle
	BlinkerSolid = 1.55, -- falls to 1.10 seconds as the tower gets harder
	HazardScale = { 0.35, 1.0 },
	BreatherM = 10, -- no hazard spawns for 10 m after entering a region
	ReachFraction = { 0.48, 1.00 }, -- only require full steering precision late in a run
	LethalClearance = 5, -- extra studs between lethal hazards and route platforms
}

--------------------------------------------------------------------------
-- Pickups. Same spots for everyone; each racer collects their own copy.
--------------------------------------------------------------------------
BiomeConfig.PowerUps = {
	StartM = 18, -- first stable route landing at or above this height
	EveryM = { 24, 48 }, -- spacing between power-up spawns, easy -> hard
	Table = { -- final v1 weights from core design
		{ kind = "CoilBoots", weight = 28 },
		{ kind = "PuffCopter", weight = 20 },
		{ kind = "BubbleShield", weight = 18 },
		{ kind = "MagnetCharm", weight = 14 },
		{ kind = "Featherfall", weight = 12 },
		{ kind = "RocketPack", weight = 8 },
	},
	MinRepeatGapM = 70, -- avoid repeating the same kind within 70 m
}

BiomeConfig.Sparks = {
	ClusterEveryM = { 12, 20 }, -- currency only, never score
	ClusterSize = { 3, 6 },
}

--------------------------------------------------------------------------
-- Mode presets (consumed by the match code).
--------------------------------------------------------------------------
BiomeConfig.Modes = {
	SquallRace = { finishM = nil, prebuildM = 900 }, -- endless, 3:00 timer
	Sprint = { finishM = 500, prebuildM = 600 }, -- see SprintCourses; 1000 m = Marathon variant
	EndlessSolo = { finishM = nil, prebuildM = 600, streamAheadM = 300 },
	DailyClimb = { finishM = nil, prebuildM = 600, streamAheadM = 300 },
}

--------------------------------------------------------------------------
-- Curated Sprint courses (weekly time-trial rotation / Sky Cup Sprint).
-- Picked by tests/scan_sprint_seeds.luau from 3,000 seeds: all have few
-- flight power-ups (<= 4 Rocket/Copter) and springs, so times reflect
-- movement skill. A course is locked to its generator version; if
-- GENERATOR_VERSION changes, keep a frozen copy of the v1 generator for
-- these or re-curate (and reset their leaderboards).
--------------------------------------------------------------------------
BiomeConfig.SprintCourses = {
	{ id = "S1_Flowline", name = "Flowline", seed = 1181457747, version = 1, finishM = 500,
		notes = "Fewest lethal hazards. Rhythm and route reading. Good first time trial." },
	{ id = "S2_Switchback", name = "Switchback", seed = 3747613259, version = 1, finishM = 500,
		notes = "Widest sideways steps. Rewards screen-wrap shortcuts." },
	{ id = "S3_Gauntlet", name = "Gauntlet", seed = 930722048, version = 1, finishM = 500,
		notes = "Most lethal hazards. Shield timing and patience on Gremlin/Thunder steps." },
}

return BiomeConfig
