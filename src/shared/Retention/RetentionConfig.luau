--!nonstrict
--[[
	Hopstorm - brainrot + comeback tuning (ReplicatedStorage/Shared/Retention/RetentionConfig)

	Design: /mnt/project-files/retention/RETENTION_DESIGN.md
	Pure data (no Roblox services) so tests can load it headlessly.

	Guardrails (do not break when tuning):
	  * nothing here is ever sold for Robux (no streak repair, reroll or skip)
	  * rewards are Sparks, XP, free Sky Crates and earn-only cosmetics only
	  * missing days never removes anything already earned
]]

local RetentionConfig = {}

--------------------------------------------------------------------------
-- Calendar (UTC). day = whole days since 1970-01-01, week starts Monday.
--------------------------------------------------------------------------
function RetentionConfig.dayOf(t: number): number
	return t // 86400
end

function RetentionConfig.weekOf(day: number): number
	return (day + 3) // 7 -- 1970-01-01 was a Thursday
end

-- yyyymmdd for TowerGenerator.DailySeed (UTC)
function RetentionConfig.yyyymmdd(t: number): number
	local d = os.date("!*t", t)
	return d.year * 10000 + d.month * 100 + d.day
end

--------------------------------------------------------------------------
-- Daily streak
--------------------------------------------------------------------------
RetentionConfig.Streak = {
	-- reward for streak day N uses Cycle[((N - 1) % 7) + 1]
	Cycle = {
		{ sparks = 25 },
		{ sparks = 35 },
		{ sparks = 50 },
		{ sparks = 60 },
		{ sparks = 75 },
		{ sparks = 100 },
		{ sparks = 150, crates = 1 },
	},
	StartFreezes = 1,
	FreezeEvery = 7, -- +1 freeze every 7 streak days
	MaxFreezes = 2,
	KeepOnBreak = 0.5, -- a broken streak keeps half instead of dropping to 0
	Milestones = { 3, 7, 14, 30, 60, 100 },
}

RetentionConfig.FirstWinSparks = 100

RetentionConfig.WelcomeBack = {
	{ awayDays = 14, sparks = 500, crates = 2 },
	{ awayDays = 3, sparks = 200, crates = 1 },
	CooldownDays = 14,
}

RetentionConfig.DailyTowerEvery = 4 -- every Nth unranked match uses today's seed

RetentionConfig.Revenge = { sparks = 50 } -- once per friend per day

RetentionConfig.BreakNudgeMinutes = 90

--------------------------------------------------------------------------
-- Quests. `stat` names a per-match number from RetentionService.matchStats:
--   races, heightM, sparks, stomps, powerups, top3, wins, survived,
--   bestCombo, bounces
-- kind "sum" adds the stat each match; kind "max" needs one match >= target.
--------------------------------------------------------------------------
RetentionConfig.Daily = {
	Count = 3,
	Rerolls = 1,
	Reward = { sparks = 60, xp = 40 },
	AllDoneBonus = { sparks = 100 },
	Pool = {
		{ id = "d_play3", text = "Play 3 races", stat = "races", kind = "sum", target = 3, easy = true },
		{ id = "d_height150", text = "Reach 150 m in one race", stat = "heightM", kind = "max", target = 150, easy = true },
		{ id = "d_sparks25", text = "Collect 25 Sparks", stat = "sparks", kind = "sum", target = 25, easy = true },
		{ id = "d_stomp3", text = "Stomp 3 Gust Gremlins", stat = "stomps", kind = "sum", target = 3 },
		{ id = "d_power4", text = "Grab 4 power-ups", stat = "powerups", kind = "sum", target = 4, easy = true },
		{ id = "d_top3", text = "Finish top 3", stat = "top3", kind = "sum", target = 1 },
		{ id = "d_survive", text = "Survive a full race", stat = "survived", kind = "sum", target = 1 },
		{ id = "d_combo10", text = "Hit a x10 combo", stat = "bestCombo", kind = "max", target = 10 },
		{ id = "d_win", text = "Win a race", stat = "wins", kind = "sum", target = 1, hard = true },
		{ id = "d_climb600", text = "Climb 600 m total", stat = "heightM", kind = "sum", target = 600 },
		{ id = "d_height300", text = "Reach 300 m in one race", stat = "heightM", kind = "max", target = 300 },
		{ id = "d_bounce150", text = "Bounce 150 times", stat = "bounces", kind = "sum", target = 150, easy = true },
	},
}

RetentionConfig.Weekly = {
	Count = 5,
	Reward = { sparks = 250, xp = 150 },
	AllDoneBonus = { sparks = 0, crates = 1 },
	Pool = {
		{ id = "w_play20", text = "Play 20 races", stat = "races", kind = "sum", target = 20 },
		{ id = "w_climb4000", text = "Climb 4,000 m total", stat = "heightM", kind = "sum", target = 4000 },
		{ id = "w_stomp25", text = "Stomp 25 Gust Gremlins", stat = "stomps", kind = "sum", target = 25 },
		{ id = "w_win3", text = "Win 3 races", stat = "wins", kind = "sum", target = 3 },
		{ id = "w_top10", text = "Finish top 3 ten times", stat = "top3", kind = "sum", target = 10 },
		{ id = "w_sparks200", text = "Collect 200 Sparks", stat = "sparks", kind = "sum", target = 200 },
		{ id = "w_combo20", text = "Hit a x20 combo", stat = "bestCombo", kind = "max", target = 20 },
		{ id = "w_survive5", text = "Survive 5 full races", stat = "survived", kind = "sum", target = 5 },
		{ id = "w_power30", text = "Grab 30 power-ups", stat = "powerups", kind = "sum", target = 30 },
	},
}

--------------------------------------------------------------------------
-- Weekly events, 4-week rotation. Modifiers are fair (same for everyone)
-- and never touch physics: sparkMult only changes the currency reward.
--------------------------------------------------------------------------
RetentionConfig.Events = {
	{
		id = "spark_monsoon",
		name = "Spark Monsoon",
		blurb = "Every Spark is worth DOUBLE. It's raining money (fake money).",
		mods = { sparkMult = 2 },
		quest = { text = "Collect 150 Sparks", stat = "sparks", kind = "sum", target = 150 },
		reward = { sparks = 300 },
	},
	{
		id = "gremlin_gala",
		name = "Gremlin Gala",
		blurb = "The Gremlins threw a party. You are the bouncer. Stomps count double.",
		mods = { stompQuestMult = 2, gremlinParty = true },
		quest = { text = "Stomp 30 Gust Gremlins", stat = "stomps", kind = "sum", target = 30 },
		reward = { sparks = 300 },
	},
	{
		id = "honk_week",
		name = "Honk Week",
		blurb = "Sir Honkalot has taken over. Every bounce honks. HONK.",
		mods = { honkBounces = true },
		quest = { text = "Bounce 2,000 times", stat = "bounces", kind = "sum", target = 2000 },
		reward = { sparks = 300 },
	},
	{
		id = "rainbow_squall",
		name = "Rainbow Squall",
		blurb = "Lord Drizzlebottom dyed himself rainbow. He is still hungry.",
		mods = { rainbowSquall = true },
		quest = { text = "Survive 5 full races", stat = "survived", kind = "sum", target = 5 },
		reward = { sparks = 300 },
	},
}

function RetentionConfig.eventForWeek(week: number)
	local list = RetentionConfig.Events
	return list[(week % #list) + 1]
end

--------------------------------------------------------------------------
-- Sticker Book. `check(t)` gets the lifetime totals table (Retention.totals
-- plus streakBest and events). 4 pages x 6.
--------------------------------------------------------------------------
RetentionConfig.Stickers = {
	-- Firsts
	{ id = "s_first_race", page = 1, name = "Baby's First Bounce", check = function(t) return t.races >= 1 end },
	{ id = "s_first_stomp", page = 1, name = "Bonk Certificate", check = function(t) return t.stomps >= 1 end },
	{ id = "s_first_win", page = 1, name = "W Collector", check = function(t) return t.wins >= 1 end },
	{ id = "s_first_survive", page = 1, name = "Storm Dodger", check = function(t) return t.survived >= 1 end },
	{ id = "s_first_power", page = 1, name = "Power Snacker", check = function(t) return t.powerups >= 1 end },
	{ id = "s_first_quest", page = 1, name = "Quest Gremlin", check = function(t) return t.quests >= 1 end },
	-- Heights
	{ id = "s_h100", page = 2, name = "Touched Grass (Once)", check = function(t) return t.bestHeightM >= 100 end },
	{ id = "s_h250", page = 2, name = "Cloud Licker", check = function(t) return t.bestHeightM >= 250 end },
	{ id = "s_h500", page = 2, name = "Certified Sky Goblin", check = function(t) return t.bestHeightM >= 500 end },
	{ id = "s_h700", page = 2, name = "Eye Contact With The Storm", check = function(t) return t.bestHeightM >= 700 end },
	{ id = "s_h1000", page = 2, name = "Are You Even Real", check = function(t) return t.bestHeightM >= 1000 end },
	{ id = "s_climb10k", page = 2, name = "Ten Thousand Boings", check = function(t) return t.climbedM >= 10000 end },
	-- Chaos
	{ id = "s_combo10", page = 3, name = "Boing Storm", check = function(t) return t.bestCombo >= 10 end },
	{ id = "s_combo25", page = 3, name = "Spring Goblin", check = function(t) return t.bestCombo >= 25 end },
	{ id = "s_combo40", page = 3, name = "Physics Left The Chat", check = function(t) return t.bestCombo >= 40 end },
	{ id = "s_stomp100", page = 3, name = "Gremlin Menace", check = function(t) return t.stomps >= 100 end },
	{ id = "s_revenge", page = 3, name = "Revenge Arc", check = function(t) return t.revenges >= 1 end },
	{ id = "s_daily_tower", page = 3, name = "Daily Tower Tourist", check = function(t) return t.dailyTowers >= 1 end },
	-- Dedication
	{ id = "s_streak3", page = 4, name = "Habit Forming", check = function(t) return t.streakBest >= 3 end },
	{ id = "s_streak7", page = 4, name = "Certified Hopaholic", check = function(t) return t.streakBest >= 7 end },
	{ id = "s_streak30", page = 4, name = "Unskippable", check = function(t) return t.streakBest >= 30 end },
	{ id = "s_ev_monsoon_gala", page = 4, name = "Party Animal", check = function(t) return t.events.spark_monsoon and t.events.gremlin_gala end },
	{ id = "s_ev_honk_rainbow", page = 4, name = "HONK (Rainbow)", check = function(t) return t.events.honk_week and t.events.rainbow_squall end },
	{ id = "s_races100", page = 4, name = "Touch Grass? Never", check = function(t) return t.races >= 100 end },
}
RetentionConfig.StickerPages = { "Firsts", "Heights", "Chaos", "Dedication" }
RetentionConfig.PageReward = { sparks = 500, crates = 1 }

--------------------------------------------------------------------------
-- Brainrot presentation (client). Text first; SoundId slots stay "" until
-- original audio is uploaded. Never upload audio ripped from other media.
--------------------------------------------------------------------------
RetentionConfig.ComboWindowSec = 1.5 -- next bounce within this many seconds keeps the combo
RetentionConfig.ComboLines = {
	{ at = 5, text = "COMBO x5" },
	{ at = 10, text = "BOING STORM" },
	{ at = 15, text = "SPRING GOBLIN MODE" },
	{ at = 25, text = "GUS IS CRYING" },
	{ at = 40, text = "PHYSICS HAS LEFT THE CHAT" },
}

RetentionConfig.Voice = {
	power = {
		RocketPack = "ROCKET MODE: UNHINGED",
		PuffCopter = "WHIRLYBIRD TIME",
		CoilBoots = "SPRINGS IN YOUR SHOES",
		BubbleShield = "BUBBLE BOY ACTIVATED",
		Featherfall = "FLOATY INSURANCE",
		MagnetCharm = "SPARK HOOVER",
	},
	stomp = { "GREMLIN DELETED", "BONK", "SQUEAK SQUEAK (rip)", "GREMLIN.EXE STOPPED" },
	gremlinParty = { "PARTY FOUL", "BOUNCER ON DUTY", "NO GREMLINS ON THE LIST" },
	shieldPop = { "NOT TODAY, GRAVITY", "BUBBLE SAID NO" },
	feather = { "PLOT ARMOR", "FLOATY INSURANCE PAID OUT" },
	nearMiss = { "I can smell your sneakers...", "So close. SO CLOSE.", "Come back, little snack!", "My lunch is getting away!" },
	milestone = {
		[100] = "100 m! Gus is impressed",
		[200] = "200 m! CLOUD LICKER",
		[300] = "300 m! LEGALLY A BIRD",
		[500] = "500 m! CERTIFIED SKY GOBLIN",
		[700] = "700 m! EYE OF THE STORM",
		[1000] = "1000 m! ARE YOU EVEN REAL",
	},
	death = {
		Squall = { "Lord Drizzlebottom had a snack", "Absorbed by weather", "The Squall said MINE" },
		Fell = { "Gravity said no", "Speedran the ground", "Down bad (literally)" },
		Hazard = { "Bonked by a %s", "%s: 1, You: 0" },
		AFK = { "Gus fell asleep waiting" },
	},
	win = { "W. ABSOLUTE W.", "SKY MONARCH", "UN-SQUALLABLE" },
	honk = "HONK",
	breakNudge = "Gus needs a juice box. Stretch break? (Your streak is safe.)",
	sounds = { -- rbxassetid:// strings; "" = silent
		combo = "",
		stomp = "",
		power = "",
		nearMiss = "",
		honk = "",
		win = "",
		quest = "",
	},
}

return RetentionConfig
