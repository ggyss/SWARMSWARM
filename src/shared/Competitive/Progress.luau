--!nonstrict
--[[
	Hopstorm - "I could be the best" progress report (Shared/Competitive/Progress)

	Pure functions, no Roblox services (tested outside Roblox with
	tests/progress_test.py). Written in the Lua 5.1 subset of Luau on purpose.

	After every match each player gets a report that shows them moving
	forward, even on a bad game:
	  * rank snapshot before/after, RP bar to the next division, promotion
	  * personal bests (height, finish, win streak, peak rank, above average)
	  * near misses ("1.4 m from 2nd", "12 RP to Gale III")
	  * one positive headline

	Used by MatchService (server) to build the report and by the client to
	draw the lobby rank bar.
]]

local Progress = {}

local DIVISIONS = { "III", "II", "I" }

Progress.RECENT_COUNT = 10

local function ordinal(n)
	local s = "th"
	local m100 = n % 100
	if m100 < 11 or m100 > 13 then
		local m10 = n % 10
		if m10 == 1 then
			s = "st"
		elseif m10 == 2 then
			s = "nd"
		elseif m10 == 3 then
			s = "rd"
		end
	end
	return tostring(n) .. s
end
Progress.ordinal = ordinal

local function fmt1(x)
	-- one decimal, no trailing ".0"
	local r = math.floor(x * 10 + 0.5) / 10
	if r == math.floor(r) then
		return tostring(math.floor(r))
	end
	return string.format("%.1f", r)
end
Progress.fmt1 = fmt1

-- Personal record table stored on the profile (DataService reconciles it).
function Progress.newPersonal()
	return {
		BestPlace = 0, -- 0 = no match yet
		WinStreak = 0,
		BestWinStreak = 0,
		Recent = {}, -- last RECENT_COUNT heights (m)
		ClosestSquallM = 0, -- 0 = never; smaller is more clutch
		TodayDay = 0, -- os.time() // 86400
		TodayBestM = 0,
	}
end

--[[
	Where a player stands on the ladder.
	cc = CompetitiveConfig
	returns {
		placing = bool, placementsLeft,
		tier, division, label ("Gale II"),
		rp, floor, ceil (RP range of the current step), frac (0..1 through it),
		nextLabel ("Gale I" / "Tempest III" / "Stormbringer"), rpToNext
	}
]]
function Progress.rankSnapshot(rp, placementsLeft, cc, isTop500)
	rp = math.max(0, math.floor(rp or 0))
	local per = cc.RpPerDivision
	local tiers = cc.Tiers
	local snap = { rp = rp, placementsLeft = placementsLeft or 0, placing = (placementsLeft or 0) > 0 }

	local idx = 1
	for i, t in ipairs(tiers) do
		if rp >= t.minRp then
			idx = i
		end
	end
	local t = tiers[idx]
	local topTier = idx == #tiers
	local stormMin = cc.Stormbringer.minRp

	if isTop500 and rp >= stormMin then
		snap.tier, snap.division, snap.label = "Stormbringer", nil, "Stormbringer"
		snap.floor, snap.ceil, snap.frac = stormMin, stormMin, 1
		snap.nextLabel, snap.rpToNext = nil, 0
		return snap
	end

	local step = math.floor((rp - t.minRp) / per)
	if step > 2 then
		step = 2
	end
	snap.tier = t.name
	snap.division = DIVISIONS[step + 1]
	snap.label = t.name .. " " .. snap.division
	snap.floor = t.minRp + step * per
	snap.ceil = snap.floor + per

	if topTier and step == 2 then
		-- Cyclone I: the next goal is Stormbringer
		snap.ceil = stormMin
		snap.nextLabel = "Stormbringer"
	elseif step < 2 then
		snap.nextLabel = t.name .. " " .. DIVISIONS[step + 2]
	else
		snap.nextLabel = tiers[idx + 1].name .. " " .. DIVISIONS[1]
	end
	local span = snap.ceil - snap.floor
	if rp >= snap.ceil then
		-- above 1,500 RP but not (yet) top 500
		snap.frac = 1
		snap.rpToNext = 0
		snap.nextLabel = "Stormbringer (top " .. cc.Stormbringer.topN .. ")"
	else
		snap.frac = span > 0 and (rp - snap.floor) / span or 1
		snap.rpToNext = snap.ceil - rp
	end
	return snap
end

local function tierIndexOf(name, cc)
	for i, t in ipairs(cc.Tiers) do
		if t.name == name then
			return i
		end
	end
	if name == "Stormbringer" then
		return #cc.Tiers + 1
	end
	return 0
end

local function average(list)
	if #list == 0 then
		return nil
	end
	local s = 0
	for _, v in ipairs(list) do
		s = s + v
	end
	return s / #list
end

--[[
	Build one player's report and the updated personal record.

	a = {
		ranked = bool,             -- did this match change their rating
		rankBefore = {rp, placementsLeft, peakRp}, rankAfter = {rp, placementsLeft, peakRp},
		place, n,                  -- placement and lobby size
		heightM,
		bestHeightBefore,          -- Stats.BestHeightM before this match
		aboveGap = {kind = "height"|"time", value, name} or nil
		                           -- gap to the player one place above
		closestSquallM,            -- closest the Squall got while they lived (m), or nil
		personal,                  -- profile Personal table (not mutated)
		today,                     -- os.time() // 86400
	}
	returns report, newPersonal
]]
function Progress.build(a, cc)
	local p = a.personal or Progress.newPersonal()
	local np = {
		BestPlace = p.BestPlace or 0,
		WinStreak = p.WinStreak or 0,
		BestWinStreak = p.BestWinStreak or 0,
		Recent = {},
		ClosestSquallM = p.ClosestSquallM or 0,
		TodayDay = p.TodayDay or 0,
		TodayBestM = p.TodayBestM or 0,
	}
	for i, v in ipairs(p.Recent or {}) do
		np.Recent[i] = v
	end

	local place, n, h = a.place, a.n, a.heightM
	local won = place == 1 and n > 1
	local pbs, near = {}, {}
	local report = {
		place = place,
		n = n,
		heightM = h,
		beat = n - place,
		ranked = a.ranked and true or false,
		pbs = pbs,
		nearMisses = near,
		promoted = false,
		demoted = false,
		tierUp = false,
	}

	-- rank
	if a.ranked and a.rankBefore and a.rankAfter then
		local before = Progress.rankSnapshot(a.rankBefore.rp, a.rankBefore.placementsLeft, cc)
		local after = Progress.rankSnapshot(a.rankAfter.rp, a.rankAfter.placementsLeft, cc)
		report.rankBefore, report.rankAfter = before, after
		report.rpDelta = after.rp - before.rp
		if before.placing and not after.placing then
			report.revealed = true -- placements just finished
			report.promoted = true
			report.tierUp = true
		elseif not before.placing then
			if after.rp >= before.ceil and after.label ~= before.label then
				report.promoted = true
				report.tierUp = tierIndexOf(after.tier, cc) > tierIndexOf(before.tier, cc)
			elseif after.rp < before.floor then
				report.demoted = true
			end
		end
		if not after.placing and (a.rankAfter.rp or 0) > (a.rankBefore.peakRp or 0) and (a.rankBefore.peakRp or 0) > 0 then
			table.insert(pbs, { kind = "peak", text = "New peak rank: " .. after.label })
		end
		if after.placing then
			table.insert(near, after.placementsLeft .. " placement " .. (after.placementsLeft == 1 and "match" or "matches") .. " until your rank is revealed")
		elseif not report.promoted and after.rpToNext and after.rpToNext > 0 and after.rpToNext <= 25 then
			table.insert(near, after.rpToNext .. " RP to " .. after.nextLabel)
		end
	end

	-- height personal best
	local bestBefore = a.bestHeightBefore or 0
	if h > bestBefore and h > 0 then
		local text = "New best height: " .. h .. " m"
		if bestBefore > 0 then
			text = text .. " (+" .. (h - bestBefore) .. ")"
		end
		table.insert(pbs, { kind = "height", text = text })
	elseif bestBefore >= 20 and h >= bestBefore * 0.9 then
		table.insert(near, (bestBefore - h) .. " m off your best height (" .. bestBefore .. " m)")
	end

	-- best finish
	if n > 1 then
		if np.BestPlace == 0 or place < np.BestPlace then
			if won then
				table.insert(pbs, { kind = "firstWin", text = (np.BestPlace == 0) and "Won your first match!" or "First win!" })
			elseif np.BestPlace ~= 0 then
				table.insert(pbs, { kind = "place", text = "Best finish ever: " .. ordinal(place) })
			end
			np.BestPlace = place
		end
		-- win streak
		if won then
			np.WinStreak = np.WinStreak + 1
			if np.WinStreak >= 2 and np.WinStreak > np.BestWinStreak then
				table.insert(pbs, { kind = "streak", text = "Longest win streak: " .. np.WinStreak })
			end
			if np.WinStreak > np.BestWinStreak then
				np.BestWinStreak = np.WinStreak
			end
		else
			np.WinStreak = 0
		end
	end

	-- above your own average (needs some history)
	local avg = average(np.Recent)
	if avg and #np.Recent >= 3 and h >= avg * 1.15 and h - avg >= 5 then
		report.aboveAverageM = math.floor(h - avg + 0.5)
		table.insert(pbs, { kind = "average", text = report.aboveAverageM .. " m above your average" })
	end
	table.insert(np.Recent, h)
	while #np.Recent > Progress.RECENT_COUNT do
		table.remove(np.Recent, 1)
	end

	-- today's best
	local today = a.today or 0
	if np.TodayDay ~= today then
		np.TodayDay = today
		np.TodayBestM = 0
	end
	if h > np.TodayBestM then
		if np.TodayBestM > 0 then
			table.insert(pbs, { kind = "today", text = "Best climb today: " .. h .. " m" })
		end
		np.TodayBestM = h
	end

	-- clutch record
	local c = a.closestSquallM
	if c and c >= 0 and c < 3 and (np.ClosestSquallM == 0 or c < np.ClosestSquallM) then
		table.insert(pbs, { kind = "clutch", text = "Closest Squall escape ever: " .. fmt1(c) .. " m" })
		np.ClosestSquallM = math.max(0.05, c)
	end

	-- near miss to the place above
	local g = a.aboveGap
	if g and place > 1 then
		if g.kind == "height" and g.value <= 5 then
			table.insert(near, 1, fmt1(g.value) .. " m from " .. ordinal(place - 1))
		elseif g.kind == "time" and g.value <= 5 then
			table.insert(near, 1, "Outlasted by " .. fmt1(g.value) .. " s for " .. ordinal(place - 1))
		end
	end

	-- headline: always find the win in it
	local headline
	if report.revealed then
		headline = "RANK REVEALED: " .. string.upper(report.rankAfter.label)
	elseif report.promoted then
		headline = "PROMOTED TO " .. string.upper(report.rankAfter.label) .. "!"
	elseif won then
		headline = "VICTORY!"
	elseif #pbs > 0 and pbs[1].kind == "height" then
		headline = "NEW PERSONAL BEST!"
	elseif place <= 3 and n >= 4 then
		headline = "PODIUM! " .. string.upper(ordinal(place))
	elseif #pbs > 0 then
		headline = string.upper(pbs[1].text)
	elseif report.beat > 0 then
		headline = "You outlasted " .. report.beat .. (report.beat == 1 and " Hopper" or " Hoppers")
	elseif #near > 0 then
		headline = "So close: " .. near[1]
	else
		headline = "Climbed " .. h .. " m"
	end
	report.headline = headline
	return report, np
end

--[[
	Rank of `me` inside a small board, plus how far from the next spot up.
	rows = { {id, value}, ... } sorted best first (higher value is better)
	returns position (or nil), gapToNext (value to beat the row above, or to
	enter the board when off it)
]]
function Progress.boardPosition(rows, me, myValue, size)
	for i, r in ipairs(rows) do
		if r.id == me then
			if i == 1 then
				return 1, 0
			end
			return i, rows[i - 1].value - r.value + 1
		end
	end
	size = size or 10
	if #rows < size then
		return nil, 0
	end
	return nil, math.max(0, rows[#rows].value - (myValue or 0) + 1)
end

return Progress
