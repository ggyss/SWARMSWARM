--!nonstrict
--[[
	Hopstorm - game-wide config (ReplicatedStorage/Shared/Config)

	Physics numbers come from Maps/BiomeConfig.Physics (the tower generator
	proves every gap against those same numbers), so there is ONE source of
	truth for movement. Competitive numbers come from Competitive/CompetitiveConfig.
	Everything else that a designer might want to tune lives here.
]]

local BiomeConfig = require(script.Parent.Maps.BiomeConfig)
local CompetitiveConfig = require(script.Parent.Competitive.CompetitiveConfig)

local P = BiomeConfig.Physics

local Config = {}

Config.GameName = "Hopstorm"
Config.PHYSICS_VERSION = CompetitiveConfig.PHYSICS_VERSION
Config.STUDS_PER_METRE = BiomeConfig.STUDS_PER_METRE

-- One shared physics profile for every player. Cosmetics never touch this.
Config.Physics = table.freeze({
	BounceVelocity = P.BounceVelocity, -- 60 studs/s
	Gravity = P.Gravity, -- 120 studs/s^2
	AirSpeed = P.AirSpeed, -- 30 studs/s
	AirAccel = P.AirAccel, -- 180 studs/s^2
	PlayWidth = P.PlayWidth, -- 40 studs, wraps
	HitRadius = 1.2, -- shared hitbox (sphere) for every Hopper
	PickupRadius = 1.6,
	SparkRadius = 1.0,
	MagnetRadius = 9,
	CoilMultiplier = 1.6, -- height multiplier
	CoilBounces = 5,
	CopterSpeed = 35,
	CopterTime = 3,
	RocketSpeed = 70,
	RocketTime = 2.5,
	ShieldTime = 15,
	FeatherfallTime = 20,
	MagnetTime = 8,
	InvulnAfterShield = 1.0,
})

Config.TickRate = 60 -- fixed simulation rate (client and server)

-- Side-view camera. Visible half-height at the tower plane is HalfHeight.
Config.Camera = {
	Distance = 72,
	HalfHeight = 30,
	LookAhead = 6, -- camera centre sits this far above the highest point reached
	DeathBelow = 24, -- falling this far below the highest point = off the bottom of the screen
}

-- The Squall: rising storm. Position is a pure function of race time.
Config.Squall = {
	StartY = -30,
	Delay = 5, -- seconds before it starts rising
	BaseSpeed = 3, -- studs/s
	RampEvery = 30, -- seconds
	RampAdd = 1.5, -- studs/s added every RampEvery
	SuddenDeathAt = 150, -- seconds
	SuddenDeathAccel = 4, -- studs/s^2 after SuddenDeathAt
}

Config.Match = {
	Mode = "SquallRace",
	MinPlayers = 1, -- set to 2+ for live servers; 1 lets you test solo in Studio
	Intermission = 15,
	Countdown = 3,
	Duration = 180,
	Results = 10,
	PrebuildM = BiomeConfig.Modes.SquallRace.prebuildM,
	SnapshotHz = 10, -- authoritative state to the owning client
	WorldHz = 10, -- everyone's positions to everyone
	InputBatchTicks = 3, -- client sends inputs every 3 ticks (20 Hz)
	MaxLagTicks = 30, -- if inputs are this late, the server fills with the last input
	MaxLeadTicks = 12, -- inputs this far in the future are dropped (speed hacks)
	AfkStartSec = CompetitiveConfig.Behaviour.afkStartSec,
	RecordReplayHz = CompetitiveConfig.AntiCheat.replayHz,
}

Config.TowerOrigin = Vector3.new(0, 0, 3000)
Config.LobbyOrigin = Vector3.new(0, 0, 0)

Config.Rewards = {
	BaseSparks = 15,
	SparksPerPlaceAhead = 5, -- per player you finished ahead of
	WinBonusSparks = 25,
	SparksPerTenMetres = 1,
	SparksPerPickup = 1,
	BaseXP = 20,
	XPPerPlaceAhead = 5,
	XPPerFiveMetres = 1,
	XPPerLevel = 250, -- flat curve: level = 1 + floor(XP / XPPerLevel)
}

Config.Ranked = {
	Enabled = true,
	MinPlayers = CompetitiveConfig.Modes.squall.minPlayers,
	RequireEligibility = true, -- level + account age (CompetitiveConfig.Eligibility)
}

Config.DataStore = {
	Profiles = "HopstormProfiles_v1",
	LeaderboardWins = "Hopstorm_LB_Wins_v1",
	LeaderboardHeight = "Hopstorm_LB_BestHeight_v1",
	LeaderboardRP = "Hopstorm_LB_RP_v1",
	LeaderboardDailyPrefix = "Hopstorm_LB_Day_v1_", -- + day number: best height today
	LeaderboardCountryPrefix = "Hopstorm_LB_Country_v1_", -- + country code: best height
	AutosaveSeconds = 90,
	SessionLockSeconds = 300,
}

-- Small leaderboards so everyone can top something (LeaderboardService.getBoards)
Config.Boards = {
	Size = 10,
	GlobalCacheSeconds = 60,
	FriendsCacheSeconds = 600,
	MaxFriends = 25, -- friend lookups cost DataStore budget; cap them
	PlayerCooldownSeconds = 10,
}

Config.Shop = {
	CratePriceSparks = 400,
	-- Developer products with no ID yet are granted for free in Studio so you
	-- can test the flow. Never active in a live server.
	StudioGrantsUnsetProducts = true,
}

return Config
