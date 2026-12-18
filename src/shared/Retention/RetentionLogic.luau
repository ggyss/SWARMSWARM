--!nonstrict
--[[
	Hopstorm - streaks, quests, events, stickers (ReplicatedStorage/Shared/Retention/RetentionLogic)

	Pure functions over the profile's `Retention` table. No Roblox services,
	so tests/retention_test.luau runs it headlessly. RetentionService (server)
	is the only caller that mutates real profiles; the client only reads the
	summary from DataService.view.

	Every function takes `now` (unix seconds) so tests can time-travel.
]]

local Cfg = require(script.Parent.RetentionConfig)

local Logic = {}

--------------------------------------------------------------------------
-- deterministic RNG from (userId, day, salt): quests survive server hops
--------------------------------------------------------------------------
local function mix(a: number, b: number): number
	local h = bit32.bxor(a % 4294967296, bit32.lrotate(b % 4294967296, 13))
	h = bit32.bxor(h, bit32.rshift(h, 16))
	h = (h * 0x45d9f3b) % 4294967296
	h = bit32.bxor(h, bit32.rshift(h, 16))
	h = (h * 0x45d9f3b) % 4294967296
	return bit32.bxor(h, bit32.rshift(h, 16))
end

local function rng(seed: number)
	local state = seed % 4294967296
	if state == 0 then
		state = 0x9E3779B9
	end
	return function(n: number): number -- 1..n
		state = bit32.bxor(state, bit32.lshift(state, 13))
		state = bit32.bxor(state, bit32.rshift(state, 17))
		state = bit32.bxor(state, bit32.lshift(state, 5))
		return (state % n) + 1
	end
end

local function seedFor(userId: number, period: number, salt: number): number
	return mix(mix(userId, period), salt)
end

--------------------------------------------------------------------------
-- schema
--------------------------------------------------------------------------
function Logic.newState()
	return {
		Version = 1,
		streak = 0,
		bestStreak = 0,
		lastPlayDay = -1, -- last UTC day a race was finished
		freezes = Cfg.Streak.StartFreezes,
		lastSeenAt = 0, -- for welcome-back
		lastWelcomeDay = -100,
		firstWinDay = -1,
		daily = { day = -1, quests = {}, rerolls = 0, bonusPaid = false },
		weekly = { week = -1, quests = {}, bonusPaid = false },
		event = { week = -1, id = "", progress = 0, done = false },
		revenge = {}, -- [friendUserId] = day last paid
		dailyBest = { day = -1, m = 0 },
		stickers = {}, -- [stickerId] = true
		pagesPaid = {}, -- [pageIndex as string] = true
		totals = {
			races = 0,
			stomps = 0,
			wins = 0,
			survived = 0,
			powerups = 0,
			quests = 0,
			bestHeightM = 0,
			climbedM = 0,
			bestCombo = 0,
			revenges = 0,
			dailyTowers = 0,
			events = {}, -- [eventId] = true (ever completed)
		},
	}
end

--------------------------------------------------------------------------
-- quest rolling
--------------------------------------------------------------------------
local function questEntry(def)
	return { id = def.id, progress = 0, done = false }
end

local function defById(pool, id)
	for _, d in pool do
		if d.id == id then
			return d
		end
	end
	return nil
end
Logic.defById = defById

-- Pick `count` distinct quests. A hard quest is always paired with easy ones.
function Logic.pickQuests(pool, count: number, seed: number, exclude)
	local roll = rng(seed)
	local order = {}
	for i, d in pool do
		if not (exclude and exclude[d.id]) then
			table.insert(order, d)
		end
	end
	for i = #order, 2, -1 do
		local j = roll(i)
		order[i], order[j] = order[j], order[i]
	end
	local picked, hasHard = {}, false
	for _, d in order do
		if #picked >= count then
			break
		end
		if d.hard then
			if not hasHard then
				hasHard = true
				table.insert(picked, d)
			end
		else
			table.insert(picked, d)
		end
	end
	if hasHard then
		-- swap non-easy companions for easy ones where possible
		local used = {}
		for _, d in picked do
			used[d.id] = true
		end
		for i, d in picked do
			if not d.hard and not d.easy then
				for _, e in order do
					if e.easy and not used[e.id] then
						used[e.id] = true
						picked[i] = e
						break
					end
				end
			end
		end
	end
	return picked
end

-- roll new daily/weekly quests and the weekly event when the period changes
function Logic.refresh(ret, userId: number, now: number)
	local day = Cfg.dayOf(now)
	local week = Cfg.weekOf(day)
	if ret.daily.day ~= day then
		local qs = {}
		for _, d in Logic.pickQuests(Cfg.Daily.Pool, Cfg.Daily.Count, seedFor(userId, day, 1)) do
			table.insert(qs, questEntry(d))
		end
		ret.daily = { day = day, quests = qs, rerolls = 0, bonusPaid = false }
	end
	if ret.weekly.week ~= week then
		local qs = {}
		for _, d in Logic.pickQuests(Cfg.Weekly.Pool, Cfg.Weekly.Count, seedFor(userId, week, 2)) do
			table.insert(qs, questEntry(d))
		end
		ret.weekly = { week = week, quests = qs, bonusPaid = false }
	end
	if ret.event.week ~= week then
		local ev = Cfg.eventForWeek(week)
		ret.event = { week = week, id = ev.id, progress = 0, done = false }
	end
	return day, week
end

-- swap one unfinished daily quest (free, Rerolls per day). Returns ok, message.
function Logic.reroll(ret, userId: number, now: number, slot: number)
	Logic.refresh(ret, userId, now)
	local d = ret.daily
	local q = d.quests[slot]
	if not q then
		return false, "No quest there."
	end
	if q.done then
		return false, "That one's already done!"
	end
	if d.rerolls >= Cfg.Daily.Rerolls then
		return false, "Reroll used today. New quests tomorrow!"
	end
	local exclude = {}
	for _, other in d.quests do
		exclude[other.id] = true
	end
	local hasHard = false
	for i, other in d.quests do
		local def = defById(Cfg.Daily.Pool, other.id)
		if i ~= slot and def and def.hard then
			hasHard = true
		end
	end
	local candidates = Logic.pickQuests(Cfg.Daily.Pool, #Cfg.Daily.Pool, seedFor(userId, d.day, 100 + d.rerolls), exclude)
	for _, c in candidates do
		if not (hasHard and c.hard) then
			d.quests[slot] = questEntry(c)
			d.rerolls += 1
			return true, "New quest: " .. c.text
		end
	end
	return false, "No other quests left to roll."
end

--------------------------------------------------------------------------
-- streak
--------------------------------------------------------------------------
-- Called when a race is finished. Returns nil if today already counted,
-- else { day = N, reward = {...}, freezesUsed = k, broke = bool, kept = n, freezeEarned = bool }
function Logic.recordPlayDay(ret, now: number)
	local S = Cfg.Streak
	local day = Cfg.dayOf(now)
	if ret.lastPlayDay == day then
		return nil
	end
	local out = { freezesUsed = 0, broke = false, kept = 0, freezeEarned = false }
	if ret.lastPlayDay < 0 or ret.streak == 0 then
		ret.streak = 1
	else
		local missed = day - ret.lastPlayDay - 1
		if missed <= 0 then
			ret.streak += 1
		elseif missed <= ret.freezes then
			ret.freezes -= missed
			out.freezesUsed = missed
			ret.streak += 1
		else
			out.freezesUsed = ret.freezes
			ret.freezes = 0
			out.broke = true
			out.kept = math.floor(ret.streak * S.KeepOnBreak)
			ret.streak = out.kept + 1
		end
	end
	ret.lastPlayDay = day
	ret.bestStreak = math.max(ret.bestStreak, ret.streak)
	if ret.streak % S.FreezeEvery == 0 and ret.freezes < S.MaxFreezes then
		ret.freezes += 1
		out.freezeEarned = true
	end
	out.day = ret.streak
	out.reward = S.Cycle[((ret.streak - 1) % #S.Cycle) + 1]
	return out
end

-- Is the current streak still alive (or saveable by freezes) as of now?
function Logic.streakStatus(ret, now: number)
	local day = Cfg.dayOf(now)
	if ret.lastPlayDay < 0 then
		return { streak = 0, playedToday = false, atRisk = false }
	end
	local missed = day - ret.lastPlayDay - 1
	local alive = missed <= ret.freezes
	return {
		streak = alive and ret.streak or math.floor(ret.streak * Cfg.Streak.KeepOnBreak),
		playedToday = ret.lastPlayDay == day,
		atRisk = not alive,
	}
end

--------------------------------------------------------------------------
-- welcome back
--------------------------------------------------------------------------
function Logic.welcomeBack(ret, now: number)
	local W = Cfg.WelcomeBack
	local day = Cfg.dayOf(now)
	local out = nil
	if ret.lastSeenAt > 0 and day - ret.lastWelcomeDay >= W.CooldownDays then
		local away = day - Cfg.dayOf(ret.lastSeenAt)
		for _, tierDef in ipairs(W) do
			if away >= tierDef.awayDays then
				out = { awayDays = away, sparks = tierDef.sparks, crates = tierDef.crates }
				ret.lastWelcomeDay = day
				break
			end
		end
	end
	ret.lastSeenAt = now
	return out
end

--------------------------------------------------------------------------
-- match results
--------------------------------------------------------------------------
local function advanceQuest(q, def, stats, mult)
	if q.done or not def then
		return false
	end
	local v = (stats[def.stat] or 0) * (mult or 1)
	if def.kind == "max" then
		q.progress = math.max(q.progress, math.min(v, def.target))
	else
		q.progress = math.min(def.target, q.progress + v)
	end
	if q.progress >= def.target then
		q.done = true
		return true
	end
	return false
end

local function addReward(acc, r, times)
	times = times or 1
	if not r then
		return
	end
	acc.sparks += (r.sparks or 0) * times
	acc.xp += (r.xp or 0) * times
	acc.crates += (r.crates or 0) * times
end

local function totalsView(ret)
	local t = table.clone(ret.totals)
	t.streakBest = ret.bestStreak
	return t
end

--[[
	stats = { races=1, heightM, sparks, stomps, powerups, top3 (0/1), wins (0/1),
	          survived (0/1), bestCombo, bounces, dailyTower (bool),
	          revengeOn = friendUserId or nil (beat this friend who beat you last time) }
	Returns a summary:
	{ sparks, xp, crates, lines = { {text, kind} ... } in display order,
	  streak = recordPlayDay result or nil, welcome = ..., stickers = {ids} }
]]
function Logic.applyMatch(ret, userId: number, now: number, stats, opts)
	opts = opts or {}
	local day, week = Logic.refresh(ret, userId, now)
	local ev = Cfg.eventForWeek(week)
	local mods = ev.mods or {}
	local acc = { sparks = 0, xp = 0, crates = 0, lines = {}, stickers = {} }
	local function line(text, kind)
		table.insert(acc.lines, { text = text, kind = kind or "info" })
	end

	-- welcome back (checked first so the party starts the session)
	local wb = Logic.welcomeBack(ret, now)
	if wb then
		addReward(acc, wb)
		acc.welcome = wb
		line(string.format("GUS MISSED YOU! Welcome back gift: +%d Sparks, +%d free Sky Crate%s", wb.sparks, wb.crates, wb.crates == 1 and "" or "s"), "welcome")
	end

	-- streak
	local st = Logic.recordPlayDay(ret, now)
	if st then
		acc.streak = st
		addReward(acc, st.reward)
		if st.freezesUsed > 0 and not st.broke then
			line(string.format("A Streak Freeze saved your streak! Day %d", st.day), "streak")
		elseif st.broke then
			line(string.format("Streak cracked, but you kept %d days. Day %d!", st.kept, st.day), "streak")
		else
			line(string.format("Day %d streak locked in! +%d Sparks%s", st.day, st.reward.sparks, (st.reward.crates or 0) > 0 and " + free Sky Crate" or ""), "streak")
		end
		if st.freezeEarned then
			line("+1 Streak Freeze (miss a day, keep your streak)", "streak")
		end
	end

	-- first win of the day
	if (stats.wins or 0) > 0 and ret.firstWinDay ~= day then
		ret.firstWinDay = day
		acc.sparks += Cfg.FirstWinSparks
		line(string.format("First W of the day! +%d Sparks", Cfg.FirstWinSparks), "win")
	end

	-- event Spark bonus (currency only, same for everyone)
	if mods.sparkMult and mods.sparkMult > 1 and (stats.sparks or 0) > 0 then
		local bonus = math.floor(stats.sparks * (mods.sparkMult - 1))
		acc.sparks += bonus
		line(string.format("%s bonus: +%d Sparks", ev.name, bonus), "event")
	end

	-- revenge
	if opts.revengeOn and opts.revengeName then
		local key = tostring(opts.revengeOn)
		if ret.revenge[key] ~= day then
			ret.revenge[key] = day
			addReward(acc, Cfg.Revenge)
			ret.totals.revenges += 1
			line(string.format("REVENGE SERVED on %s! +%d Sparks", opts.revengeName, Cfg.Revenge.sparks), "revenge")
		end
	end

	-- quests
	local stompMult = mods.stompQuestMult or 1
	local function multFor(def)
		return def.stat == "stomps" and stompMult or 1
	end
	local completed = 0
	for _, q in ret.daily.quests do
		local def = defById(Cfg.Daily.Pool, q.id)
		if advanceQuest(q, def, stats, def and multFor(def)) then
			completed += 1
			addReward(acc, Cfg.Daily.Reward)
			line(string.format("QUEST DONE: %s  +%d Sparks", def.text, Cfg.Daily.Reward.sparks), "quest")
		end
	end
	local allDaily = #ret.daily.quests > 0
	for _, q in ret.daily.quests do
		allDaily = allDaily and q.done
	end
	if allDaily and not ret.daily.bonusPaid then
		ret.daily.bonusPaid = true
		addReward(acc, Cfg.Daily.AllDoneBonus)
		line(string.format("ALL DAILIES DONE! Bonus +%d Sparks", Cfg.Daily.AllDoneBonus.sparks), "quest")
	end
	for _, q in ret.weekly.quests do
		local def = defById(Cfg.Weekly.Pool, q.id)
		if advanceQuest(q, def, stats, def and multFor(def)) then
			completed += 1
			addReward(acc, Cfg.Weekly.Reward)
			line(string.format("WEEKLY DONE: %s  +%d Sparks", def.text, Cfg.Weekly.Reward.sparks), "quest")
		end
	end
	local allWeekly = #ret.weekly.quests > 0
	for _, q in ret.weekly.quests do
		allWeekly = allWeekly and q.done
	end
	if allWeekly and not ret.weekly.bonusPaid then
		ret.weekly.bonusPaid = true
		addReward(acc, Cfg.Weekly.AllDoneBonus)
		line("ALL WEEKLIES DONE! Free Sky Crate", "quest")
	end
	-- event quest
	local e = ret.event
	if not e.done then
		local def = ev.quest
		local fake = { progress = e.progress, done = false }
		if advanceQuest(fake, def, stats, def.stat == "stomps" and stompMult or 1) then
			e.done = true
			completed += 1
			ret.totals.events[ev.id] = true
			addReward(acc, ev.reward)
			line(string.format("%s COMPLETE! +%d Sparks + event reward", string.upper(ev.name), ev.reward.sparks or 0), "event")
		end
		e.progress = fake.progress
	end
	ret.totals.quests += completed

	-- daily tower best
	if stats.dailyTower then
		ret.totals.dailyTowers += 1
		if ret.dailyBest.day ~= day then
			ret.dailyBest = { day = day, m = 0 }
		end
		if (stats.heightM or 0) > ret.dailyBest.m then
			ret.dailyBest.m = stats.heightM
			line(string.format("New Daily Tower best: %d m", stats.heightM), "daily")
		end
	end

	-- lifetime totals
	local t = ret.totals
	t.races += stats.races or 0
	t.stomps += stats.stomps or 0
	t.wins += stats.wins or 0
	t.survived += stats.survived or 0
	t.powerups += stats.powerups or 0
	t.climbedM += stats.heightM or 0
	t.bestHeightM = math.max(t.bestHeightM, stats.heightM or 0)
	t.bestCombo = math.max(t.bestCombo, stats.bestCombo or 0)

	-- stickers + pages
	local tv = totalsView(ret)
	for _, s in Cfg.Stickers do
		if not ret.stickers[s.id] and s.check(tv) then
			ret.stickers[s.id] = true
			table.insert(acc.stickers, s.id)
			line("NEW STICKER: " .. s.name, "sticker")
		end
	end
	for page, pageName in Cfg.StickerPages do
		local key = tostring(page)
		if not ret.pagesPaid[key] then
			local full = true
			for _, s in Cfg.Stickers do
				if s.page == page and not ret.stickers[s.id] then
					full = false
				end
			end
			if full then
				ret.pagesPaid[key] = true
				addReward(acc, Cfg.PageReward)
				line(string.format("STICKER PAGE COMPLETE: %s! +%d Sparks + free Sky Crate", pageName, Cfg.PageReward.sparks), "sticker")
			end
		end
	end
	return acc
end

function Logic.stickerCount(ret): number
	local n = 0
	for _ in ret.stickers do
		n += 1
	end
	return n
end

--------------------------------------------------------------------------
-- client-facing summary (sent inside DataService.view)
--------------------------------------------------------------------------
local function questsView(list, pool)
	local out = {}
	for i, q in list do
		local def = defById(pool, q.id)
		if def then
			table.insert(out, { slot = i, text = def.text, progress = q.progress, target = def.target, done = q.done })
		end
	end
	return out
end

function Logic.view(ret, userId: number, now: number)
	Logic.refresh(ret, userId, now)
	local day = Cfg.dayOf(now)
	local week = Cfg.weekOf(day)
	local ev = Cfg.eventForWeek(week)
	local ss = Logic.streakStatus(ret, now)
	local nextDay = ss.playedToday and ss.streak + 1 or math.max(1, ss.streak + 1)
	local nextReward = Cfg.Streak.Cycle[((nextDay - 1) % #Cfg.Streak.Cycle) + 1]
	local stickers = {}
	for id in ret.stickers do
		table.insert(stickers, id)
	end
	return {
		streak = ss.streak,
		bestStreak = ret.bestStreak,
		playedToday = ss.playedToday,
		freezes = ret.freezes,
		nextStreakDay = nextDay,
		nextStreakReward = nextReward,
		daily = questsView(ret.daily.quests, Cfg.Daily.Pool),
		rerollsLeft = math.max(0, Cfg.Daily.Rerolls - ret.daily.rerolls),
		weekly = questsView(ret.weekly.quests, Cfg.Weekly.Pool),
		event = {
			id = ev.id,
			name = ev.name,
			blurb = ev.blurb,
			mods = ev.mods,
			text = ev.quest.text,
			progress = ret.event.progress,
			target = ev.quest.target,
			done = ret.event.done,
		},
		dailyBest = ret.dailyBest.day == day and ret.dailyBest.m or 0,
		stickers = stickers,
		stickerTotal = #Cfg.Stickers,
		secondsToReset = 86400 - (now % 86400),
	}
end

return Logic
