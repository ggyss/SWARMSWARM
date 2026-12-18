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

local DataService = require(script.Parent.DataService)

local MatchService = {}
local analytics = game:GetService("AnalyticsService")
local attempts = {}
local Daily = require(Shared.Daily)
local votes = {}
local function measure(player, name, value)
	if RunService:IsStudio() or not player.Parent then return end
	task.defer(function()
		if not player.Parent then return end
		local ok, err = pcall(function()
			analytics:LogCustomEvent(player, name, value)
		end)
		if not ok then warn("[Hopstorm] Analytics skipped", err) end
	end)
end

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
	id = 0,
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
		table.insert(roster, { userId = uid, name = r.name, bestM = r.bestM })
	end
	return {
		phase = match.phase,
		endsAt = match.endsAt,
		seed = match.seed,
		goTime = match.goTime,
		roster = roster,
		ranked = match.ranked,
		mode = match.daily and "DailySummit" or M.Mode,
		daily = match.daily == true,
		matchId = match.id,
		physicsVersion = Config.PHYSICS_VERSION,
		duration = M.Duration,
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
		Outpaced = "fell behind the red line",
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
				if e[1] == "bounce" and s.highestPad > 0 and not r.landed then
					r.landed = true
					measure(r.player, "FirstLandingSeconds", s.tick / TICK)
				elseif e[1] == "dead" then
					eliminate(r, e[2])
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

local function runRace()
	local snapEvery = 1 / M.SnapshotHz
	local worldEvery = 1 / M.WorldHz
	local nextSnap, nextWorld = 0, 0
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

	-- rating (ranked only, eligible players only)
	local updates = {}
	if match.ranked and rewardsOn then
		local entries = {}
		for place, r in order do
			local data = DataService.get(r.userId)
			if data and rankedEligible(r, data) then
				local sq = data.Competitive.squall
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
		measure(r.player, "RunHeightM", heightM)
		measure(r.player, "BestLandingChain", s.peakChain)
		if s.reason == "Outpaced" then measure(r.player, "ScrollElimination", 1) end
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
			peakChain = s.peakChain,
			reason = s.alive and "Survived" or s.reason,
			sparks = sparks,
			xp = xp,
			rpDelta = nil,
			newlyUnlocked = {},
		}
		local data = DataService.get(r.userId)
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
			if match.daily then
				row.dailyBestM = Daily.record(st, match.day, heightM)
				measure(r.player, "DailySummitHeight", heightM)
			end
			local level, unlocked = DataService.applyMastery(data, s.peakChain)
			row.mastery = level
			row.newlyUnlocked = unlocked
			for _, id in DataService.grantEarned(data) do
				table.insert(row.newlyUnlocked, id)
			end
			DataService.changed(r.userId)
		end
		table.insert(results, row)
	end
	Remotes.Results:FireAllClients({ matchId = match.id, ranked = match.ranked, rewards = rewardsOn, rows = results })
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
	match.daily, match.day = false, nil
	match.ranked = false
end

local function runOnce()
	-- Waiting
	resetMatch()
	setPhase("Waiting")
	while #readyPlayers() < M.MinPlayers do
		task.wait(1)
	end

	-- Intermission
	setPhase("Intermission", now() + (#readyPlayers() == 1 and M.SoloIntermission or M.Intermission))
	while now() < match.endsAt do
		task.wait(0.25)
		if #readyPlayers() < M.MinPlayers then
			return
		end
	end

	-- Build the match
	match.id += 1
	local entrants = readyPlayers()
	match.daily = Daily.selected(entrants, votes)
	if match.daily then
		match.day, match.seed = Daily.course(os.time())
	else
		match.seed = Random.new():NextInteger(1, 2 ^ 31 - 1)
	end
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
		}
		match.racers[p.UserId] = r
		table.insert(match.order, p.UserId)
		DataService.pin(p.UserId)
		local profile = DataService.get(p.UserId)
		r.bestM = profile and (match.daily and Daily.best(profile.Stats, match.day) or profile.Stats.BestHeightM) or 0
		setFrozen(p, true)
	end
	match.ranked = not match.daily and Config.Ranked.Enabled and not isPrivateServer() and #match.order >= Config.Ranked.MinPlayers

	-- Countdown (input locked: the simulation starts at GO)
	match.goTime = now() + M.Countdown
	setPhase("Countdown", match.goTime)
	task.wait(M.Countdown)

	-- Race
	setPhase("Racing", match.goTime + M.Duration)
	for _, racer in match.racers do
		local p = racer.player
		if p.Parent then
			attempts[p] = (attempts[p] or 0) + 1
			if attempts[p] == 1 then measure(p, "SessionFirstRun", 1) end
			if attempts[p] == 2 then measure(p, "SessionSecondRun", 1) end
		end
	end
	runRace()
	-- anyone still alive at the end gets one last authoritative update
	for _, r in match.racers do
		if r.player.Parent then
			Remotes.Snapshot:FireClient(r.player, Sim.serialize(r.state))
		end
	end

	-- Results
	local resultTime = #match.order == 1 and M.SoloResults or M.Results
	setPhase("Results", now() + resultTime)
	finishMatch()
	task.wait(resultTime)

	for _, r in match.racers do
		if r.player.Parent then
			setFrozen(r.player, false)
		end
	end
end

function MatchService.start()
	Remotes.Input.OnServerEvent:Connect(onInput)
	Remotes.DailyVote.OnServerEvent:Connect(function(player, enabled)
		-- The roster and course are locked at the end of intermission.
		if type(enabled) == "boolean" then votes[player] = enabled end
	end)

	Players.PlayerRemoving:Connect(function(player)
		votes[player] = nil
		attempts[player] = nil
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
