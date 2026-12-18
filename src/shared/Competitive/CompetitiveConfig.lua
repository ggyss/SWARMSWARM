--!strict
-- Hopstorm competitive tunables. Shared by lobby (matchmaker) and match servers.
-- Source of truth for numbers in COMPETITIVE_DESIGN.md. Change here, not in code.

local CompetitiveConfig = {}

CompetitiveConfig.PHYSICS_VERSION = 1 -- bump when movement constants change; handshake rejects mismatches

CompetitiveConfig.Modes = {
	squall = { ranked = true, minPlayers = 4, targetPlayers = 8, ratingKey = "squall" },
	sprint = { ranked = false, minPlayers = 4, targetPlayers = 8, ratingKey = "sprint", finishMeters = 500, endAfterWinnerSec = 30 }, -- per-course finishM in maps BiomeConfig.SprintCourses wins; 1,000 m only for Sky Cup Marathon final
	duel = { ranked = false, minPlayers = 2, targetPlayers = 2, ratingKey = "duel", unlockRp = 600, rounds = 3 },
}

CompetitiveConfig.Eligibility = {
	minAccountLevel = 10,
	minAccountAgeDays = 7,
}

CompetitiveConfig.Matchmaking = {
	tickSec = 2,
	leaderLeaseSec = 10,
	startWindow = 100, -- MMR
	widenBy = 50,
	widenEverySec = 10,
	maxWindow = 400,
	maxWindowTopTier = 250, -- Cyclone and above
	topTierRp = 1200,
	sameRegionPreferSec = 20,
	-- lobby size fallbacks: after N seconds in queue, accept this many players
	sizeFallback = { { afterSec = 0, size = 8 }, { afterSec = 45, size = 6 }, { afterSec = 90, size = 4 } },
	loadTimeoutSec = 20,
	maxPartySize = 2,
	partyMaxRp = 1199, -- duos only up to Tempest
	partyMmrBonus = 25,
	maxRepeatPairings = 3,
}

CompetitiveConfig.Rating = {
	initialMu = 1500,
	initialSigma = 350,
	minSigma = 60,
	maxSigma = 350,
	sigmaGrowthPerDay = 6, -- uncertainty creeps back when idle
	matchWeight = 3, -- one full lobby counts like ~3 head-to-head games, regardless of size
	rpPerMu = 1.0,
	rpParticipationBonus = 2,
	rpConvergeRange = 300, -- RP gap at which the full catch-up multiplier applies
	rpConvergeMaxBoost = 0.5, -- up to 1.5x gains / 0.5x losses when behind MMR (and vice versa)
	-- target RP from hidden rating: (mu - 2*sigma - offset) * scale
	targetOffset = 700,
	targetScale = 1.2,
	placementMatchesFirstSeason = 5,
	placementMatchesLaterSeasons = 3,
	placementMaxRp = 899, -- placements can land you at most in Gale I
}

CompetitiveConfig.Tiers = {
	{ name = "Pebble", minRp = 0 },
	{ name = "Breeze", minRp = 300 },
	{ name = "Gale", minRp = 600 },
	{ name = "Tempest", minRp = 900 },
	{ name = "Cyclone", minRp = 1200 },
}
CompetitiveConfig.RpPerDivision = 100
CompetitiveConfig.Stormbringer = { minRp = 1500, topN = 500 }

CompetitiveConfig.Shield = { matchesAfterPromotion = 3, noShieldAboveRp = 1200 }

CompetitiveConfig.Decay = { fromRp = 1200, idleDays = 14, rpPerDay = 25, floorRp = 1200 }

CompetitiveConfig.Season = {
	lengthWeeks = 8, -- matches the 8-week, 50-tier Storm Pass (cosmetics thread)
	muCarry = 0.6, -- mu_new = muCarry * mu_old + (1 - muCarry) * initialMu
	sigmaFloorAtReset = 200,
	-- peak-tier rewards, ids filled in by cosmetics thread
	rewards = {
		{ minRp = 600, reward = "season_trail" },
		{ minRp = 900, reward = "season_trail_animated" },
		{ minRp = 1200, reward = "season_title" },
		{ minRp = 1500, reward = "season_frame" },
		{ stormbringer = true, reward = "stormbringer_badge" },
	},
	winsForBounceEffect = 25,
}

CompetitiveConfig.Behaviour = {
	leaverCooldownsSec = { 120, 300, 900, 3600 }, -- escalating within 24h
	dodgeFreePerDay = 1,
	afkStartSec = 10,
	afkMidSec = 20,
	freeDisconnectsPerDay = 1,
}

CompetitiveConfig.AntiCheat = {
	serverTickHz = 60,
	stateReportHz = 20,
	velocityTolerance = 1.10, -- 10% over theoretical max allowed for latency
	positionSlackStuds = 3,
	suspicionVoidThreshold = 100,
	suspicionShadowPoolThreshold = 300,
	shadowPoolMatches = 20,
	replayHz = 10,
	timeTrialVerifyTopN = 100,
}

CompetitiveConfig.Cosmetics = {
	opponentEffectMaxOpacity = 0.4,
	opponentTrailMaxLengthStuds = 6,
}

CompetitiveConfig.SkyCup = {
	weekday = "Saturday",
	qualifierMinutes = 60,
	minRp = 600,
	countBestN = 3,
	points = { 10, 8, 6, 5, 4, 3, 2, 1 },
	bracketSize = 64,
	heatSize = 8,
	advancePerHeat = 4,
	finalRaces = 3,
}

return CompetitiveConfig
