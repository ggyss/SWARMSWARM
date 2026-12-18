--!nonstrict
--[[
	Hopstorm - Squall Race match loop (ServerScriptService/Server/MatchService)

	Waiting -> Intermission -> Countdown -> Racing -> Results -> Waiting

	Authority model:
	  * The server picks a fresh 32-bit seed per match; clients build the
	    same tower from it (TowerGenerator is deterministic).
	  * Clients send ONLY per-tick inputs. The server re-simulates every
	    racer with Shared/Sim at 60 Hz. Heights, pickups, eliminations and
	    placements come from the server's simulation, never from the client.
	  * Late inputs (> MaxLagTicks) are filled with the last input so a
	    lagging/lag-switching client cannot freeze time; inputs too far in the
	    future (speed hacks) are dropped. Either way the client is corrected
	    by the next snapshot.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Sim = require(Shared.Sim)
local Remotes = require(Shared.Remotes)
local CompetitiveConfig = require(Shared.Competitive.CompetitiveConfig)
local Rating = require(Shared.Competitive.Rating)
local Progress = require(Shared.Competitive.Progress)
local Highlights = require(Shared.Competitive.Highlights)

local DataService = require(script.Parent.DataService)
local RetentionService = require(script.Parent.RetentionService)
local TowerGenerator = require(Shared.Maps.TowerGenerator)

local COMBO_WINDOW_TICKS = math.floor(require(Shared.Retention.RetentionConfig).ComboWindowSec * Config.TickRate)

local MatchService = {}

local M = Config.Match
local TICK = Config.TickRate
local DURATION_TICKS = M.Duration * TICK

local match = {
	phase = "Waiting",
	endsAt = 0,
	seed = nil,
	goTime = nil,
	world = nil,
	racers = {}, -- [userId] = racer
	order = {}, -- userIds in join order
	eliminated = {}, -- { {userId, tick, height} } in elimination order
	ranked = false,
	dailyTower = false,
	id = 0,
	highlights = nil, -- Competitive/Highlights tracker for the current race
}

local function now()
	return workspace:GetServerTimeNow()
end

local function isPrivateServer(): boolean
	return game.PrivateServerId ~= "" and game.PrivateServerOwnerId ~= 0
end

local function publicState()
	local roster = {}
	for _, uid in match.order do
		local r = match.racers[uid]
		table.insert(roster, { userId = uid, name = r.name })
	end
	return {
		phase = match.phase,
		endsAt = match.endsAt,
		seed = match.seed,
		goTime = match.goTime,
		roster = roster,
		ranked = match.ranked,
		mode = M.Mode,
		matchId = match.id,
		physicsVersion = Config.PHYSICS_VERSION,
		duration = M.Duration,
		dailyTower = match.dailyTower,
	}
end
MatchService.publicState = publicState

local function setPhase(phase, endsAt)
	match.phase = phase
	match.endsAt = endsAt or 0
	Remotes.MatchState:FireAllClients(publicState())
end

local function feed(text, kind)
	Remotes.Feed:FireAllClients({ text = text, kind = kind or "info" })
end

--------------------------------------------------------------------------
-- Characters: parked (anchored) in the lobby during a race. The race
-- itself is drawn by each client from simulation state.
--------------------------------------------------------------------------
local function setFrozen(player, frozen: boolean)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root then
		root.Anchored = frozen
	end
end

--------------------------------------------------------------------------
-- Inputs
--------------------------------------------------------------------------
local lastInputAt = {} -- [player] = os.clock(), for rate limiting
local inputBudget = {}

local function onInput(player, packet)
	-- rate limit: ~20 packets/s expected; allow bursts up to 40/s
	local t = os.clock()
	local b = inputBudget[player] or 40
	b = math.min(40, b + (t - (lastInputAt[player] or t)) * 40)
	lastInputAt[player] = t
	if b < 1 then
		inputBudget[player] = b
		return
	end
	inputBudget[player] = b - 1

	if match.phase ~= "Racing" then
		return
	end
	local r = match.racers[player.UserId]
	if not r or not r.state.alive then
		return
	end
	if type(packet) ~= "table" or type(packet.t) ~= "number" or type(packet.c) ~= "table" then
		return
	end
	local first = packet.t
	if first ~= first or first % 1 ~= 0 or first < 0 or #packet.c > 30 then
		return
	end
	local serverTick = math.floor((now() - match.goTime) * TICK)
	for i, code in packet.c do
		local tk = first + i - 1
		if Sim.validCode(code) and tk >= r.state.tick and tk <= serverTick + M.MaxLeadTicks then
			r.inputs[tk] = code
			if code ~= Sim.NEUTRAL then
				r.everActive = true
			end
		end
	end
end

--------------------------------------------------------------------------
-- Race
--------------------------------------------------------------------------
local function eliminate(r, reason)
	if r.state.alive then
		Sim.kill(r.state, reason)
	end
	if r.recorded then
		return
	end
	r.recorded = true
	table.insert(match.eliminated, { userId = r.userId, tick = r.state.deathTick or r.state.tick, height = r.state.maxY })
	local why = ({
		Squall = "was swallowed by the Squall",
		Fell = "fell off the screen",
		Left = "left the match",
		AFK = "was removed for being AFK",
	})[reason] or ("hit a " .. string.gsub(tostring(reason), "^Hazard:", ""))
	feed(string.format("%s %s at %d m", r.name, why, Sim.heightMetres(r.state)), "elim")
end

local function aliveCount()
	local n = 0
	for _, r in match.racers do
		if r.state.alive then
			n += 1
		end
	end
	return n
end

-- advance one racer's authoritative simulation up to serverTick
local function advance(r, serverTick, force)
	local s = r.state
	while s.alive and s.tick < serverTick do
		local code = r.inputs[s.tick]
		if code == nil then
			if force or serverTick - s.tick > M.MaxLagTicks then
				code = r.lastCode
				r.filled += 1
			else
				break -- wait for this player's inputs
			end
		end
		r.inputs[s.tick] = nil
		r.lastCode = bit32.band(code, 31) -- never repeat an Action press
		local events = Sim.step(match.world, s, code)
		if events then
			for _, e in events do
				local kind = e[1]
				if kind == "dead" then
					eliminate(r, e[2])
				elseif kind == "bounce" then
					-- server-side combo (quests/stickers): new platform within the window
					if e[2] ~= r.lastBouncePlat and s.tick - r.lastBounceTick <= COMBO_WINDOW_TICKS then
						r.combo += 1
					elseif e[2] ~= r.lastBouncePlat then
						r.combo = 1
					end
					r.lastBouncePlat = e[2]
					r.lastBounceTick = s.tick
					if r.combo > r.bestCombo then
						r.bestCombo = r.combo
					end
				elseif kind == "power" then
					r.powerups += 1
				end
			end
		end
		-- 10 Hz replay record (anti-cheat evidence / ghosts)
		if s.tick % (TICK // M.RecordReplayHz) == 0 then
			table.insert(r.replay, { s.tick, math.round(s.x * 100) / 100, math.round(s.y * 100) / 100 })
		end
	end
	-- AFK at the start (core rule 6)
	if s.alive and not r.everActive and serverTick >= M.AfkStartSec * TICK then
		Sim.kill(s, "AFK")
		eliminate(r, "AFK")
	end
end

local function worldPacket(serverTick)
	local list = {}
	for _, uid in match.order do
		local r = match.racers[uid]
		local s = r.state
		local flags = (s.flyT > 0 and 1 or 0) + (s.shieldT > 0 and 2 or 0) + (s.coil > 0 and 4 or 0)
		table.insert(list, {
			uid,
			s.tick,
			math.round(s.x * 100) / 100,
			math.round(s.y * 100) / 100,
			s.alive and 1 or 0,
			flags,
			s.bounces,
			Sim.heightMetres(s),
		})
	end
	return { tk = serverTick, p = list }
end

-- live highlight moments ("X took the lead", Final 3, overtakes, clutch escapes)
local SPM = Config.STUDS_PER_METRE
local HIT_R = Config.Physics.HitRadius
local function updateHighlights(serverTick)
	local hl = match.highlights
	if not hl then
		return
	end
	local rows = {}
	for _, uid in match.order do
		local r = match.racers[uid]
		local s = r.state
		table.insert(rows, {
			id = uid,
			name = r.name,
			heightM = s.maxY / SPM,
			alive = s.alive,
			distSquallM = s.alive and (s.y - HIT_R - Sim.squallY(s.tick / TICK)) / SPM or nil,
		})
	end
	for _, e in hl:update(serverTick / TICK, rows) do
		local packet = { kind = e.kind, text = e.text, id = e.id, global = e.global }
		if e.global then
			Remotes.Highlight:FireAllClients(packet)
		else
			local r = match.racers[e.id]
			if r and r.player.Parent then
				Remotes.Highlight:FireClient(r.player, packet)
			end
		end
	end
end

local function runRace()
	local snapEvery = 1 / M.SnapshotHz
	local worldEvery = 1 / M.WorldHz
	local highlightEvery = 0.2
	local nextSnap, nextWorld, nextHighlight = 0, 0, 0
	while true do
		RunService.Heartbeat:Wait()
		local serverTick = math.min(DURATION_TICKS, math.floor((now() - match.goTime) * TICK))
		local timeUp = serverTick >= DURATION_TICKS
		for _, r in match.racers do
			if r.state.alive then
				advance(r, serverTick, timeUp)
			end
		end
		local t = os.clock()
		if t >= nextSnap then
			nextSnap = t + snapEvery
			for _, r in match.racers do
				if r.player.Parent and (r.state.alive or not r.sentFinal) then
					r.sentFinal = not r.state.alive
					Remotes.Snapshot:FireClient(r.player, Sim.serialize(r.state))
				end
			end
		end
		if t >= nextWorld then
			nextWorld = t + worldEvery
			Remotes.World:FireAllClients(worldPacket(serverTick))
		end
		if t >= nextHighlight then
			nextHighlight = t + highlightEvery
			updateHighlights(serverTick)
		end
		local alive = aliveCount()
		local count = #match.order
		if timeUp or alive == 0 or (count > 1 and alive <= 1) then
			return
		end
	end
end

--------------------------------------------------------------------------
-- Results, rewards, rating
--------------------------------------------------------------------------
local function placements()
	local survivors, out = {}, {}
	for _, uid in match.order do
		local r = match.racers[uid]
		if r.state.alive then
			table.insert(survivors, r)
		end
	end
	table.sort(survivors, function(a, b)
		return a.state.maxY > b.state.maxY
	end)
	for _, r in survivors do
		table.insert(out, r)
	end
	-- eliminated: later is better; same tick -> higher is better
	local elim = table.clone(match.eliminated)
	table.sort(elim, function(a, b)
		if a.tick ~= b.tick then
			return a.tick > b.tick
		end
		return a.height > b.height
	end)
	for _, e in elim do
		table.insert(out, match.racers[e.userId])
	end
	return out
end

local function rankedEligible(r, data)
	if not Config.Ranked.RequireEligibility then
		return true
	end
	local E = CompetitiveConfig.Eligibility
	local ageOk = (r.accountAge or 0) >= E.minAccountAgeDays
	return ageOk and DataService.level(data) >= E.minAccountLevel
end

local function finishMatch()
	local order = placements()
	local n = #order
	local rewardsOn = not isPrivateServer()
	local RW = Config.Rewards
	local results = {}
	local retentionOpts = RetentionService.beginResults(order)

	-- gap to the player one place above, for near-miss lines
	local elimTick = {}
	local endTick = 0
	for _, e in match.eliminated do
		elimTick[e.userId] = e.tick
	end
	for _, r in order do
		endTick = math.max(endTick, r.state.tick)
	end
	local function aboveGap(place)
		if place <= 1 then
			return nil
		end
		local me, above = order[place], order[place - 1]
		if me.state.alive and above.state.alive then
			return { kind = "height", value = (above.state.maxY - me.state.maxY) / Config.STUDS_PER_METRE }
		end
		local myTick = elimTick[me.userId] or endTick
		local aboveTick = above.state.alive and endTick or (elimTick[above.userId] or endTick)
		if aboveTick > myTick then
			return { kind = "time", value = (aboveTick - myTick) / TICK }
		end
		-- same tick: decided on height
		return { kind = "height", value = (above.state.maxY - me.state.maxY) / Config.STUDS_PER_METRE }
	end

	-- gap to the player one place above, for near-miss lines
	local elimTick = {}
	local endTick = 0
	for _, e in match.eliminated do
		elimTick[e.userId] = e.tick
	end
	for _, r in order do
		endTick = math.max(endTick, r.state.tick)
	end
	local function aboveGap(place)
		if place <= 1 then
			return nil
		end
		local me, above = order[place], order[place - 1]
		if me.state.alive and above.state.alive then
			return { kind = "height", value = (above.state.maxY - me.state.maxY) / Config.STUDS_PER_METRE }
		end
		local myTick = elimTick[me.userId] or endTick
		local aboveTick = above.state.alive and endTick or (elimTick[above.userId] or endTick)
		if aboveTick > myTick then
			return { kind = "time", value = (aboveTick - myTick) / TICK }
		end
		-- same tick: decided on height
		return { kind = "height", value = (above.state.maxY - me.state.maxY) / Config.STUDS_PER_METRE }
	end

	-- rating (ranked only, eligible players only)
	local updates = {}
	local rankBefore = {}
	if match.ranked and rewardsOn then
		local entries = {}
		for place, r in order do
			local data = DataService.get(r.userId)
			if data and rankedEligible(r, data) then
				local sq = data.Competitive.squall
				rankBefore[r.userId] = { rp = sq.rp, placementsLeft = sq.placementsLeft, peakRp = sq.peakRp or 0 }
				table.insert(entries, {
					id = r.userId,
					mu = sq.mu,
					sigma = sq.sigma,
					rp = sq.rp,
					placement = place,
					shieldMatches = sq.shieldMatches,
					placementsLeft = sq.placementsLeft,
				})
			end
		end
		if #entries >= 2 then
			updates = Rating.updateMatch(entries, CompetitiveConfig.Rating, CompetitiveConfig.RpPerDivision, CompetitiveConfig.Shield)
		end
	end

	for place, r in order do
		local s = r.state
		local heightM = Sim.heightMetres(s)
		local ahead = n - place
		local sparks, xp = 0, 0
		if rewardsOn then
			sparks = RW.BaseSparks + ahead * RW.SparksPerPlaceAhead + math.floor(heightM / 10) * RW.SparksPerTenMetres + s.sparks * RW.SparksPerPickup
			xp = RW.BaseXP + ahead * RW.XPPerPlaceAhead + math.floor(heightM / 5) * RW.XPPerFiveMetres
			if place == 1 and n > 1 then
				sparks += RW.WinBonusSparks
			end
		end
		local row = {
			userId = r.userId,
			name = r.name,
			place = place,
			heightM = heightM,
			reason = s.alive and "Survived" or s.reason,
			sparks = sparks,
			xp = xp,
			rpDelta = nil,
			newlyUnlocked = {},
		}
		local data = DataService.get(r.userId)
		local bestHeightBefore = data and data.Stats.BestHeightM or 0
		if data and rewardsOn then
			data.Sparks += sparks
			data.XP += xp
			local st = data.Stats
			st.Played += 1
			st.Stomps += s.stomps
			st.SparksCollected += s.sparks
			st.BestHeightM = math.max(st.BestHeightM, heightM)
			if place == 1 and n > 1 then
				st.Wins += 1
			end
			if s.alive and s.tick >= DURATION_TICKS then
				st.SurvivedFull += 1
			end
			local u = updates[r.userId]
			if u then
				local sq = data.Competitive.squall
				sq.mu, sq.sigma, sq.rp = u.mu, u.sigma, u.rp
				sq.shieldMatches, sq.placementsLeft = u.shieldMatches, u.placementsLeft
				sq.peakRp = math.max(sq.peakRp or 0, u.rp)
				sq.played += 1
				if place == 1 then
					sq.wins += 1
				end
				sq.lastPlayedAt = os.time()
				row.rpDelta = u.rpDelta
			end
			if r.filled > TICK * 10 then
				data.Suspicion = (data.Suspicion or 0) + 5 -- heavy input loss; flag, don't punish
			end
			-- streaks, quests, events, stickers, revenge (never touches rating)
			local survived = (s.alive and s.tick >= DURATION_TICKS) and 1 or 0
			local top3 = ((n >= 4 and place <= 3) or (n >= 2 and n < 4 and place == 1)) and 1 or 0
			RetentionService.onMatch(r.userId, data, {
				races = 1,
				heightM = heightM,
				sparks = s.sparks,
				stomps = s.stomps,
				powerups = r.powerups,
				top3 = top3,
				wins = (place == 1 and n > 1) and 1 or 0,
				survived = survived,
				bestCombo = r.bestCombo,
				bounces = s.bounces,
				dailyTower = match.dailyTower,
			}, retentionOpts[r.userId])
			row.bestCombo = r.bestCombo
			row.newlyUnlocked = DataService.grantEarned(data)

			-- "I could be the best": progress report for this player
			local u2 = updates[r.userId]
			local sq = data.Competitive.squall
			local report, personal = Progress.build({
				ranked = u2 ~= nil,
				rankBefore = rankBefore[r.userId],
				rankAfter = u2 and { rp = sq.rp, placementsLeft = sq.placementsLeft, peakRp = sq.peakRp } or nil,
				place = place,
				n = n,
				heightM = heightM,
				bestHeightBefore = bestHeightBefore,
				aboveGap = aboveGap(place),
				closestSquallM = match.highlights and match.highlights:closestEscape(r.userId) or nil,
				personal = data.Personal,
				today = os.time() // 86400,
			}, CompetitiveConfig)
			data.Personal = personal
			report.sparks, report.xp = sparks, xp
			report.unlocked = row.newlyUnlocked
			if r.player.Parent then
				Remotes.Progress:FireClient(r.player, report)
			end
			DataService.changed(r.userId)
		end
		table.insert(results, row)
	end
	local playOfMatch = nil
	if match.highlights and n >= 2 then
		local list = {}
		for _, r in order do
			table.insert(list, { id = r.userId, name = r.name })
		end
		playOfMatch = match.highlights:playOfMatch(list)
	end
	Remotes.Results:FireAllClients({ matchId = match.id, ranked = match.ranked, rewards = rewardsOn, rows = results, playOfMatch = playOfMatch })
	for _, r in order do
		task.spawn(function()
			DataService.saveNow(r.userId)
			DataService.unpin(r.userId)
		end)
	end
end

--------------------------------------------------------------------------
-- Loop
--------------------------------------------------------------------------
local function readyPlayers()
	local list = {}
	for _, p in Players:GetPlayers() do
		if DataService.isLoaded(p) then
			table.insert(list, p)
		end
	end
	return list
end

local function resetMatch()
	match.racers = {}
	match.order = {}
	match.eliminated = {}
	match.seed = nil
	match.goTime = nil
	match.world = nil
	match.ranked = false
<<<<<<< HEAD
	match.dailyTower = false
=======
>>>>>>> origin/competitive-best-feel-main
	match.highlights = nil
end

local function runOnce()
	-- Waiting
	resetMatch()
	setPhase("Waiting")
	while #readyPlayers() < M.MinPlayers do
		task.wait(1)
	end

	-- Intermission
	setPhase("Intermission", now() + M.Intermission)
	while now() < match.endsAt do
		task.wait(0.25)
		if #readyPlayers() < M.MinPlayers then
			return
		end
	end

	-- Build the match
	match.id += 1
	local entrants = readyPlayers()
	match.ranked = Config.Ranked.Enabled and not isPrivateServer() and #entrants >= Config.Ranked.MinPlayers
	-- Daily Tower: every Nth unranked match is today's worldwide seed; ranked is always fresh
	match.dailyTower = RetentionService.useDailyTower(match.ranked)
	match.seed = match.dailyTower and TowerGenerator.DailySeed(RetentionService.todayKey()) or Random.new():NextInteger(1, 2 ^ 31 - 1)
	match.world = Sim.newWorld(match.seed)
	for _, p in entrants do
		local r = {
			player = p,
			userId = p.UserId,
			name = p.DisplayName,
			accountAge = p.AccountAge,
			state = Sim.newState(),
			inputs = {},
			lastCode = Sim.NEUTRAL,
			everActive = false,
			filled = 0,
			replay = {},
			recorded = false,
			sentFinal = false,
			combo = 0,
			bestCombo = 0,
			lastBouncePlat = nil,
			lastBounceTick = -1000,
			powerups = 0,
		}
		match.racers[p.UserId] = r
		table.insert(match.order, p.UserId)
		DataService.pin(p.UserId)
		setFrozen(p, true)
	end
<<<<<<< HEAD
	RetentionService.prefetchFriends(match.order)
=======
	match.ranked = Config.Ranked.Enabled and not isPrivateServer() and #match.order >= Config.Ranked.MinPlayers
>>>>>>> origin/competitive-best-feel-main
	match.highlights = Highlights.new(#match.order)

	-- Countdown (input locked: the simulation starts at GO)
	match.goTime = now() + M.Countdown
	setPhase("Countdown", match.goTime)
	task.wait(M.Countdown)

	-- Race
	setPhase("Racing", match.goTime + M.Duration)
	runRace()
	-- anyone still alive at the end gets one last authoritative update
	for _, r in match.racers do
		if r.player.Parent then
			Remotes.Snapshot:FireClient(r.player, Sim.serialize(r.state))
		end
	end

	-- Results
	setPhase("Results", now() + M.Results)
	finishMatch()
	task.wait(M.Results)

	for _, r in match.racers do
		if r.player.Parent then
			setFrozen(r.player, false)
		end
	end
end

function MatchService.start()
	Remotes.Input.OnServerEvent:Connect(onInput)

	Players.PlayerRemoving:Connect(function(player)
		lastInputAt[player] = nil
		inputBudget[player] = nil
		local r = match.racers[player.UserId]
		if r and (match.phase == "Racing" or match.phase == "Countdown") and r.state.alive then
			eliminate(r, "Left") -- core rule 5: disconnect = eliminated at current height
		end
	end)

	-- respawning mid-race keeps the avatar parked
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			if match.racers[player.UserId] and (match.phase == "Countdown" or match.phase == "Racing") then
				task.wait(0.2)
				setFrozen(player, true)
			end
		end)
	end)

	task.spawn(function()
		while true do
			local ok, err = pcall(runOnce)
			if not ok then
				warn("[Hopstorm] match loop error:", err)
				for _, r in match.racers do
					DataService.unpin(r.userId)
					if r.player.Parent then
						setFrozen(r.player, false)
					end
				end
				task.wait(3)
			end
		end
	end)
end

return MatchService
