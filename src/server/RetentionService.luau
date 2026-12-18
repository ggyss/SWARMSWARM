--!nonstrict
--[[
	Hopstorm - comeback hooks (ServerScriptService/Server/RetentionService)

	Streaks, daily/weekly quests, weekly events, welcome-back gifts, Sticker
	Book, friend revenge and the Daily Tower cadence. The rules live in
	Shared/Retention/RetentionLogic (pure, tested); this file wires them to
	profiles, remotes and the match loop.

	Every reward here is Sparks, XP, free Sky Crates or earn-only cosmetics.
	Nothing is sold, nothing can be skipped with Robux.
	Design: /mnt/project-files/retention/RETENTION_DESIGN.md
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local RetentionConfig = require(Shared.Retention.RetentionConfig)
local Logic = require(Shared.Retention.RetentionLogic)

local DataService = require(script.Parent.DataService)

local RetentionService = {}

local unrankedMatches = 0
local friendCache = {} -- ["a:b"] = bool
local lastBeatenBy = {} -- [userId] = { userId = friendId, name = displayName }

--------------------------------------------------------------------------
-- friends (in-server rivalry)
--------------------------------------------------------------------------
local function pairKey(a, b)
	if a > b then
		a, b = b, a
	end
	return a .. ":" .. b
end

local function areFriends(a: number, b: number): boolean
	local cached = friendCache[pairKey(a, b)]
	return cached == true
end

-- warm the cache at countdown so results never wait on a web call
function RetentionService.prefetchFriends(userIds)
	for i, a in userIds do
		for j = i + 1, #userIds do
			local b = userIds[j]
			local k = pairKey(a, b)
			if friendCache[k] == nil then
				friendCache[k] = false
				task.spawn(function()
					local pa = Players:GetPlayerByUserId(a)
					if not pa then
						friendCache[k] = nil
						return
					end
					local ok, res = pcall(function()
						return pa:IsFriendsWith(b)
					end)
					friendCache[k] = ok and res == true
				end)
			end
		end
	end
end

--------------------------------------------------------------------------
-- match hooks (called by MatchService)
--------------------------------------------------------------------------

-- Daily Tower: every Nth unranked match uses today's worldwide seed.
-- Ranked always gets a fresh random seed (competitive spec).
function RetentionService.useDailyTower(ranked: boolean): boolean
	if ranked then
		return false
	end
	unrankedMatches += 1
	return unrankedMatches % RetentionConfig.DailyTowerEvery == 0
end

function RetentionService.todayKey(): number
	return RetentionConfig.yyyymmdd(os.time())
end

-- `order` = racers best-first (each has .userId, .name). Returns
-- [userId] = { revengeOn, revengeName } and remembers who beat whom.
function RetentionService.beginResults(order)
	local placeOf = {}
	for place, r in order do
		placeOf[r.userId] = place
	end
	local opts = {}
	for place, r in order do
		local o = {}
		local target = lastBeatenBy[r.userId]
		if target and placeOf[target.userId] and placeOf[target.userId] > place then
			o.revengeOn = target.userId
			o.revengeName = target.name
		end
		opts[r.userId] = o
	end
	-- the best-placed friend above you becomes your next Revenge Target
	for place, r in order do
		lastBeatenBy[r.userId] = nil
		for above = 1, place - 1 do
			local f = order[above]
			if areFriends(r.userId, f.userId) then
				lastBeatenBy[r.userId] = { userId = f.userId, name = f.name }
				break
			end
		end
	end
	return opts
end

function RetentionService.revengeTarget(userId)
	return lastBeatenBy[userId]
end

--[[
	Apply one finished race to a profile. Mutates data (Sparks, XP, free
	crates, Retention) and returns the summary; the caller calls
	DataService.changed afterwards. stats: see RetentionLogic.applyMatch.
]]
function RetentionService.onMatch(userId: number, data, stats, opts)
	local ret = data.Retention
	if not ret then
		return nil
	end
	local acc = Logic.applyMatch(ret, userId, os.time(), stats, opts)
	data.Sparks += acc.sparks
	data.XP += acc.xp
	data.Crate.free += acc.crates
	local player = Players:GetPlayerByUserId(userId)
	if player and #acc.lines > 0 then
		Remotes.Hype:FireClient(player, {
			kind = "results",
			lines = acc.lines,
			sparks = acc.sparks,
			crates = acc.crates,
			stickers = acc.stickers,
		})
	end
	return acc
end

--------------------------------------------------------------------------
-- start
--------------------------------------------------------------------------
local lastAction = {}

function RetentionService.start()
	DataService.ProfileLoaded:Connect(function(player, data)
		if data.Retention then
			data.Retention.uid = player.UserId
			Logic.refresh(data.Retention, player.UserId, os.time())
			-- revenge target carried over if they rejoin this server
			local t = lastBeatenBy[player.UserId]
			if t then
				task.delay(3, function()
					if player.Parent then
						Remotes.Hype:FireClient(player, { kind = "revenge", name = t.name })
					end
				end)
			end
		end
	end)

	Remotes.RetentionAction.OnServerEvent:Connect(function(player, req)
		if type(req) ~= "table" then
			return
		end
		if lastAction[player] and os.clock() - lastAction[player] < 1 then
			return
		end
		lastAction[player] = os.clock()
		local data = DataService.get(player)
		if not data or not data.Retention then
			return
		end
		if req.op == "reroll" and type(req.slot) == "number" then
			local ok, msg = Logic.reroll(data.Retention, player.UserId, os.time(), math.floor(req.slot))
			Remotes.Hype:FireClient(player, { kind = "toast", text = msg, ok = ok })
			if ok then
				DataService.changed(player)
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(p)
		lastAction[p] = nil
	end)

	-- roll new quests for everyone online at UTC midnight
	task.spawn(function()
		local lastDay = RetentionConfig.dayOf(os.time())
		while true do
			task.wait(30)
			local day = RetentionConfig.dayOf(os.time())
			if day ~= lastDay then
				lastDay = day
				for _, p in Players:GetPlayers() do
					local data = DataService.get(p)
					if data and data.Retention then
						Logic.refresh(data.Retention, p.UserId, os.time())
						DataService.changed(p)
						Remotes.Hype:FireClient(p, { kind = "toast", text = "New day, new quests! Gus is VIBRATING.", ok = true })
					end
				end
			end
		end
	end)
end

return RetentionService
