-- Headless test for streaks, quests, events, stickers and welcome-back.
-- Run: python3 tests/bundle.py . tests/retention_test.luau /tmp/rt.luau && luau /tmp/rt.luau
local Cfg = require(SHARED.Retention.RetentionConfig)
local Logic = require(SHARED.Retention.RetentionLogic)

local DAY = 86400
local T0 = 20440 * DAY + 3600 -- some UTC day, 01:00
local UID = 51463176

local function match(over)
	local s = { races = 1, heightM = 40, sparks = 3, stomps = 0, powerups = 0, top3 = 0, wins = 0, survived = 0, bestCombo = 2, bounces = 20, dailyTower = false }
	for k, v in over or {} do
		s[k] = v
	end
	return s
end

-- calendar
assert(Cfg.weekOf(Cfg.dayOf(0)) == 0)
assert(Cfg.yyyymmdd(0) == 19700101)
assert(Cfg.weekOf(4) == 1, "Monday 1970-01-05 starts week 1")

-- quests: deterministic, distinct, hard quest paired with easy ones
for seed = 1, 500 do
	local q = Logic.pickQuests(Cfg.Daily.Pool, 3, seed)
	assert(#q == 3)
	local seen, hard = {}, 0
	for _, d in q do
		assert(not seen[d.id], "duplicate quest")
		seen[d.id] = true
		if d.hard then
			hard += 1
		end
	end
	assert(hard <= 1)
	if hard == 1 then
		for _, d in q do
			assert(d.hard or d.easy, "hard quest must be paired with easy ones (seed " .. seed .. ")")
		end
	end
end
local a, b = Logic.newState(), Logic.newState()
Logic.refresh(a, UID, T0)
Logic.refresh(b, UID, T0 + 3 * 3600)
for i = 1, 3 do
	assert(a.daily.quests[i].id == b.daily.quests[i].id, "same quests across servers on the same day")
end
assert(#a.weekly.quests == Cfg.Weekly.Count)

-- reroll: once per day, never a duplicate
local before = a.daily.quests[1].id
local ok = Logic.reroll(a, UID, T0, 1)
assert(ok and a.daily.quests[1].id ~= before)
assert(a.daily.quests[1].id ~= a.daily.quests[2].id and a.daily.quests[1].id ~= a.daily.quests[3].id)
assert(not Logic.reroll(a, UID, T0, 2), "only one reroll per day")

-- streak with freezes and soft landing
local r = Logic.newState()
local res = Logic.applyMatch(r, UID, T0, match())
assert(r.streak == 1 and res.streak.day == 1 and res.sparks >= Cfg.Streak.Cycle[1].sparks)
assert(Logic.applyMatch(r, UID, T0 + 60, match()).streak == nil, "one streak day per day")
for d = 1, 6 do
	Logic.applyMatch(r, UID, T0 + d * DAY, match())
end
assert(r.streak == 7, "7 days in a row, got " .. r.streak)
assert(r.freezes == 2, "start 1 + earned 1 at day 7")
-- skip 2 days: both freezes used, streak survives
local res9 = Logic.applyMatch(r, UID, T0 + 9 * DAY, match())
assert(res9.welcome and res9.welcome.sparks == 200 and res9.crates >= 1, "welcome-back gift after 3 days away")
assert(r.streak == 8 and r.freezes == 0, "freezes cover two missed days")
-- skip 3 days with no freezes: keep half
local res13 = Logic.applyMatch(r, UID, T0 + 13 * DAY, match())
local st = res13.streak
assert(not res13.welcome, "welcome-back cooldown")
assert(st.broke and st.kept == 4 and r.streak == 5 and r.bestStreak == 8, "soft landing keeps half")
local status = Logic.streakStatus(r, T0 + 20 * DAY)
assert(status.atRisk and status.streak == 2)

-- welcome back: cooldown, then the bigger gift after 14+ days away
assert(not Logic.applyMatch(r, UID, T0 + 20 * DAY, match()).welcome, "cooldown")
local wb = Logic.applyMatch(r, UID, T0 + 40 * DAY, match())
assert(wb.welcome and wb.welcome.sparks == 500 and wb.welcome.crates == 2)

-- quests complete and pay once
local q = Logic.newState()
Logic.refresh(q, UID, T0)
local big = match({ heightM = 900, sparks = 300, stomps = 40, powerups = 40, top3 = 1, wins = 1, survived = 1, bestCombo = 45, bounces = 2500, dailyTower = true })
local out = Logic.applyMatch(q, UID, T0, big)
Logic.applyMatch(q, UID, T0 + 20, big)
out = Logic.applyMatch(q, UID, T0 + 40, big) -- "play 3 races" style quests need 3
for _, e in q.daily.quests do
	assert(e.done, "daily quest " .. e.id .. " should be done")
end
assert(q.daily.bonusPaid)
local first = out.sparks
local again = Logic.applyMatch(q, UID, T0 + 60, big)
for _, l in again.lines do
	assert(not string.find(l.text, "^QUEST DONE") and not string.find(l.text, "^ALL DAILIES"), "daily quests only pay once")
	assert(not string.find(l.text, "^First W"), "first win only once a day")
end
assert(q.dailyBest.m == 900 and q.totals.dailyTowers == 4)
assert(q.stickers.s_first_win and q.stickers.s_combo40 and q.stickers.s_h700)

-- event week rotation covers every event in 4 weeks, and the event quest pays
local seenEv = {}
for w = 0, 3 do
	seenEv[Cfg.eventForWeek(w).id] = true
end
for _, e in Cfg.Events do
	assert(seenEv[e.id])
end
assert(q.event.done and q.totals.events[q.event.id])

-- Spark Monsoon bonus only in its week
local mon
for w = Cfg.weekOf(Cfg.dayOf(T0)), Cfg.weekOf(Cfg.dayOf(T0)) + 3 do
	if Cfg.eventForWeek(w).id == "spark_monsoon" then
		mon = w
	end
end
local monDay = mon * 7 - 3 + 1 -- a day inside that week
local m = Logic.newState()
local mres = Logic.applyMatch(m, UID, monDay * DAY + 100, match({ sparks = 10 }))
local found = false
for _, l in mres.lines do
	if l.kind == "event" and string.find(l.text, "Spark Monsoon bonus") then
		found = true
	end
end
assert(found, "Spark Monsoon doubles Spark pickups")

-- revenge pays once per friend per day
local rv = Logic.newState()
local r1 = Logic.applyMatch(rv, UID, T0, match(), { revengeOn = 99, revengeName = "Pal" })
local r2 = Logic.applyMatch(rv, UID, T0 + 10, match(), { revengeOn = 99, revengeName = "Pal" })
assert(rv.totals.revenges == 1 and rv.stickers.s_revenge)

-- view is serializable-ish and sane
local v = Logic.view(q, UID, T0)
assert(#v.daily == 3 and #v.weekly == 5 and v.event.name and v.stickerTotal == 24)

-- every sticker can be reached
local all = Logic.newState()
all.bestStreak = 100
all.totals = { races = 100, stomps = 100, wins = 1, survived = 1, powerups = 1, quests = 1, bestHeightM = 1000, climbedM = 10000, bestCombo = 40, revenges = 1, dailyTowers = 1, events = { spark_monsoon = true, gremlin_gala = true, honk_week = true, rainbow_squall = true } }
Logic.applyMatch(all, UID, T0, match())
assert(Logic.stickerCount(all) == #Cfg.Stickers, "all stickers reachable, got " .. Logic.stickerCount(all))
for p = 1, 4 do
	assert(all.pagesPaid[tostring(p)])
end

print("retention tests passed")
