--!nonstrict
--[[
	Hopstorm - live highlight moments (Shared/Competitive/Highlights)

	Pure logic, no Roblox services (tested by tests/progress_test.py).
	MatchService feeds it the race standings a few times a second; it returns
	moments worth shouting about:

	  lead      (everyone)  "Mia took the lead!"
	  final3    (everyone)  "FINAL 3: Mia, Leo, Sam"
	  final2    (everyone)  "FINAL 2: Mia vs Leo"
	  overtake  (personal)  "You passed Leo - now 2nd"
	  clutch    (personal)  "CLUTCH! 0.8 m from the Squall"

	At the end, playOfMatch() picks one moment for the results screen.
]]

local Highlights = {}
Highlights.__index = Highlights

Highlights.Config = {
	minRaceTime = 8, -- no lead calls in the opening seconds
	leadMargin = 1, -- metres ahead before a new leader is announced
	leadCooldown = 4, -- seconds between lead calls
	overtakeCooldown = 4, -- per racer
	overtakeTopN = 3, -- personal overtake calls only into the top N
	clutchCloseM = 1.5, -- Squall this close (m) ...
	clutchClearM = 6, -- ... then this far again = clutch escape
}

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

function Highlights.new(rosterCount)
	local self = setmetatable({}, Highlights)
	self.n = rosterCount or 0
	self.leader = nil
	self.lastLeadAt = -100
	self.leadChanges = 0
	self.lastAlive = rosterCount or 0
	self.rank = {} -- [id] = last standing among alive racers by height
	self.lastOvertakeAt = {}
	self.squallClose = {} -- [id] = closest distance in the current close call
	self.closest = {} -- [id] = closest escape (m) this match
	self.worstRank = {} -- [id] = worst standing after the opening, for comeback calls
	self.names = {}
	return self
end

--[[
	t      race time (s)
	rows   { {id, name, heightM (current, can be fractional), alive, distSquallM} }
	returns list of { kind, text, id (personal target or nil), global = bool }
]]
function Highlights:update(t, rows)
	local C = Highlights.Config
	local out = {}
	local alive = {}
	for _, r in ipairs(rows) do
		self.names[r.id] = r.name
		if r.alive then
			table.insert(alive, r)
		end
	end
	table.sort(alive, function(a, b)
		if a.heightM ~= b.heightM then
			return a.heightM > b.heightM
		end
		return tostring(a.id) < tostring(b.id)
	end)

	-- lead change
	local top, second = alive[1], alive[2]
	if top and second and t >= C.minRaceTime and self.n >= 2 then
		if self.leader ~= top.id and top.heightM - second.heightM >= C.leadMargin and t - self.lastLeadAt >= C.leadCooldown then
			if self.leader ~= nil then
				self.leadChanges = self.leadChanges + 1
			end
			self.leader = top.id
			self.lastLeadAt = t
			table.insert(out, { kind = "lead", text = top.name .. " took the lead!", id = top.id, global = true })
		end
	end

	-- final 3 / final 2
	local count = #alive
	if self.n >= 4 and count == 3 and self.lastAlive > 3 then
		table.insert(out, { kind = "final3", text = "FINAL 3: " .. alive[1].name .. ", " .. alive[2].name .. ", " .. alive[3].name, global = true })
	elseif self.n >= 3 and count == 2 and self.lastAlive > 2 then
		table.insert(out, { kind = "final2", text = "FINAL 2: " .. alive[1].name .. " vs " .. alive[2].name, global = true })
	end
	self.lastAlive = count

	-- personal overtakes into the top N + comeback tracking
	for i, r in ipairs(alive) do
		local prev = self.rank[r.id]
		if prev and i < prev and i <= C.overtakeTopN and t >= C.minRaceTime and count >= 3 then
			if t - (self.lastOvertakeAt[r.id] or -100) >= C.overtakeCooldown then
				self.lastOvertakeAt[r.id] = t
				local passed = alive[i + 1]
				local text = i == 1 and "You're in the lead!" or ("You passed " .. (passed and passed.name or "a rival") .. " - now " .. ordinal(i))
				table.insert(out, { kind = "overtake", text = text, id = r.id, global = false })
			end
		end
		self.rank[r.id] = i
		if t >= 20 then
			self.worstRank[r.id] = math.max(self.worstRank[r.id] or 0, i)
		end
	end

	-- clutch Squall escapes
	for _, r in ipairs(alive) do
		local d = r.distSquallM
		if d then
			local close = self.squallClose[r.id]
			if d <= C.clutchCloseM then
				if close == nil or d < close then
					self.squallClose[r.id] = math.max(0, d)
				end
			elseif close and d >= C.clutchClearM then
				self.squallClose[r.id] = nil
				if self.closest[r.id] == nil or close < self.closest[r.id] then
					self.closest[r.id] = close
				end
				local shown = math.floor(close * 10 + 0.5) / 10
				table.insert(out, { kind = "clutch", text = "CLUTCH! " .. shown .. " m from the Squall", id = r.id, global = false, value = close })
			end
		end
	end
	return out
end

-- closest completed Squall escape for a racer this match (m) or nil
function Highlights:closestEscape(id)
	return self.closest[id]
end

--[[
	Pick one moment for the results screen.
	order = { {id, name}, ... } final placements
]]
function Highlights:playOfMatch(order)
	-- 1. comeback: was last-ish mid race, finished on the podium
	local best, bestSwing = nil, 0
	for place, r in ipairs(order) do
		local worst = self.worstRank[r.id]
		if worst and place <= 3 and self.n >= 4 then
			local swing = worst - place
			if swing >= 3 and swing > bestSwing then
				best, bestSwing = r, swing
			end
		end
	end
	if best then
		return best.name .. " came back from " .. ordinal(self.worstRank[best.id]) .. " to finish " .. ordinal(self:placeOf(order, best.id))
	end
	-- 2. tightest Squall escape
	local cid, cval = nil, nil
	for id, v in pairs(self.closest) do
		if cval == nil or v < cval then
			cid, cval = id, v
		end
	end
	if cid and cval < 1 then
		return (self.names[cid] or "Someone") .. " escaped the Squall by " .. (math.floor(cval * 10 + 0.5) / 10) .. " m"
	end
	-- 3. a real fight for first
	if self.leadChanges >= 3 and order[1] then
		return "The lead changed " .. self.leadChanges .. " times before " .. order[1].name .. " took it"
	end
	return nil
end

function Highlights:placeOf(order, id)
	for i, r in ipairs(order) do
		if r.id == id then
			return i
		end
	end
	return 0
end

return Highlights
