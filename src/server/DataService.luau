--!nonstrict
--[[
	Hopstorm - player profiles (ServerScriptService/Server/DataService)

	* DataStore with a light session lock (ProfileStore-style) so two servers
	  can't both write one profile and a purchase or match result can't be
	  lost or doubled.
	* Profiles are keyed by userId. MatchService "pins" racers so a player who
	  leaves mid-race still gets their result (a loss) written before release.
	* In Studio without API access it falls back to an in-memory store and
	  says so in the output.
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Cosmetics = require(Shared.Cosmetics)
local Remotes = require(Shared.Remotes)
local CompetitiveConfig = require(Shared.Competitive.CompetitiveConfig)
local Rating = require(Shared.Competitive.Rating)
<<<<<<< HEAD
local RetentionLogic = require(Shared.Retention.RetentionLogic)
=======
>>>>>>> origin/competitive-best-feel-main
local Progress = require(Shared.Competitive.Progress)

local DataService = {}

local store = nil
local memoryMode = false
do
	local ok, err = pcall(function()
		store = DataStoreService:GetDataStore(Config.DataStore.Profiles)
		-- a cheap read proves API access is on
		store:GetAsync("__probe")
	end)
	if not ok then
		memoryMode = true
		store = nil
		warn(
			"[Hopstorm] DataStores unavailable, using in-memory profiles (nothing will save). "
				.. "In Studio: Game Settings > Security > Enable Studio Access to API Services. ("
				.. tostring(err)
				.. ")"
		)
	end
end
DataService.MemoryMode = memoryMode

local profiles = {} -- [userId] = entry
local loadedSignal = Instance.new("BindableEvent")
DataService.ProfileLoaded = loadedSignal.Event -- (player, data)

--------------------------------------------------------------------------
-- Schema
--------------------------------------------------------------------------
local function newSquall()
	local r = Rating.newPlayer(CompetitiveConfig.Rating)
	r.peakRp = 0
	r.wins = 0
	r.played = 0
	r.lastPlayedAt = 0
	return r
end

local function defaultProfile()
	return {
		Version = 1,
		Sparks = 0,
		XP = 0,
		Owned = Cosmetics.defaultOwned(),
		Equipped = Cosmetics.defaultEquipped(),
		Stats = {
			Wins = 0,
			Played = 0,
			BestHeightM = 0,
			BestEndlessM = 0,
			Stomps = 0,
			SurvivedFull = 0,
			SparksCollected = 0,
		},
		Competitive = { squall = newSquall() },
		Personal = Progress.newPersonal(), -- personal bests for the post-match progress report
		Crate = { sinceEpic = 0, sinceLegendary = 0, free = 0 },
		Flags = {},
		Receipts = {}, -- [purchaseId] = os.time()
		ReceiptOrder = {},
		Settings = { ReduceEffects = false, OpponentCosmetics = "Full" },
		Suspicion = 0,
		Retention = RetentionLogic.newState(), -- streaks, quests, stickers (RetentionService)
	}
end

local function reconcile(data, template)
	for k, v in template do
		if data[k] == nil then
			data[k] = (type(v) == "table") and table.clone(v) or v
		elseif type(v) == "table" and type(data[k]) == "table" and k ~= "Owned" and k ~= "Equipped" and k ~= "Receipts" then
			reconcile(data[k], v)
		end
	end
	return data
end

local function fixDefaults(data)
	for id in Cosmetics.defaultOwned() do
		data.Owned[id] = true
	end
	local defaults = Cosmetics.defaultEquipped()
	for slot in Cosmetics.RequiredSlots do
		local cur = data.Equipped[slot]
		if not cur or not data.Owned[cur] then
			data.Equipped[slot] = defaults[slot]
		end
	end
end

--------------------------------------------------------------------------
-- Derived values
--------------------------------------------------------------------------
function DataService.level(data): number
	return 1 + math.floor(data.XP / Config.Rewards.XPPerLevel)
end

local tierIndex = {}
for i, t in CompetitiveConfig.Tiers do
	tierIndex[t.name] = i
end
tierIndex.Stormbringer = #CompetitiveConfig.Tiers + 1

function DataService.tier(data)
	local sq = data.Competitive.squall
	local name, div = Rating.tierFor(sq.rp, CompetitiveConfig.Tiers, CompetitiveConfig.RpPerDivision, CompetitiveConfig.Stormbringer, false)
	return name, div
end

function DataService.earnStats(data)
	local peakName = Rating.tierFor(data.Competitive.squall.peakRp or 0, CompetitiveConfig.Tiers, CompetitiveConfig.RpPerDivision, nil, false)
	local placed = (data.Competitive.squall.placementsLeft or 0) == 0
	return {
		level = DataService.level(data),
		wins = data.Stats.Wins,
		stomps = data.Stats.Stomps,
		bestHeightM = data.Stats.BestHeightM,
		bestEndlessM = data.Stats.BestEndlessM,
		survivedFull = data.Stats.SurvivedFull,
		peakTierIndex = placed and (tierIndex[peakName] or 0) or 0,
		tierIndex = tierIndex,
		flags = data.Flags,
		bestStreak = data.Retention and data.Retention.bestStreak or 0,
		stickers = data.Retention and RetentionLogic.stickerCount(data.Retention) or 0,
		eventsDone = data.Retention and data.Retention.totals.events or {},
	}
end

-- grant any earn-only cosmetics the player now qualifies for
function DataService.grantEarned(data)
	local new = Cosmetics.newlyEarned(data.Owned, DataService.earnStats(data))
	for _, id in new do
		data.Owned[id] = true
	end
	return new
end

-- what the owning client sees
function DataService.view(data)
	local sq = data.Competitive.squall
	local tier, div = DataService.tier(data)
	return {
		Sparks = data.Sparks,
		XP = data.XP,
		Level = DataService.level(data),
		XPPerLevel = Config.Rewards.XPPerLevel,
		Owned = data.Owned,
		Equipped = data.Equipped,
		Stats = data.Stats,
		Rank = { tier = tier, division = div, rp = sq.rp, placementsLeft = sq.placementsLeft, wins = sq.wins, played = sq.played },
		RankProgress = Progress.rankSnapshot(sq.rp, sq.placementsLeft, CompetitiveConfig),
		Personal = {
			BestPlace = data.Personal.BestPlace,
			WinStreak = data.Personal.WinStreak,
			BestWinStreak = data.Personal.BestWinStreak,
			TodayBestM = (data.Personal.TodayDay == os.time() // 86400) and data.Personal.TodayBestM or 0,
			PeakRp = sq.peakRp or 0,
		},
		FreeCrates = data.Crate.free,
		Flags = data.Flags,
		Settings = data.Settings,
		MemoryMode = memoryMode,
		Retention = data.Retention and RetentionLogic.view(data.Retention, data.Retention.uid or 0, os.time()) or nil,
	}
end

-- public info other clients use to draw this player's Hopper
local function publish(player, data)
	local tier, div = DataService.tier(data)
	player:SetAttribute("Equipped", HttpService:JSONEncode(data.Equipped))
	player:SetAttribute("Tier", tier .. (div and (" " .. div) or ""))
	player:SetAttribute("Level", DataService.level(data))
	local ls = player:FindFirstChild("leaderstats")
	if ls then
		ls.Wins.Value = data.Stats.Wins
		ls.Best.Value = data.Stats.BestHeightM
	end
end

--------------------------------------------------------------------------
-- Access
--------------------------------------------------------------------------
local function entryOf(who)
	local uid = (typeof(who) == "Instance") and who.UserId or who
	return profiles[uid]
end

function DataService.get(who)
	local e = entryOf(who)
	return e and e.data or nil
end

function DataService.isLoaded(player): boolean
	local e = profiles[player.UserId]
	return e ~= nil and e.loaded
end

-- call after any change to push the view and mark dirty
function DataService.changed(who)
	local e = entryOf(who)
	if not e then
		return
	end
	e.dirty = true
	local player = Players:GetPlayerByUserId(e.userId)
	if player then
		publish(player, e.data)
		Remotes.ProfileUpdate:FireClient(player, DataService.view(e.data))
	end
end

--------------------------------------------------------------------------
-- Persistence
--------------------------------------------------------------------------
local function key(uid)
	return "p_" .. uid
end

local function writeLeaderboards(e)
	if memoryMode then
		return
	end
	local LeaderboardService = require(script.Parent.LeaderboardService)
	LeaderboardService.submit(e)
end

-- returns true on success
local function save(e, release: boolean): boolean
	if memoryMode or not store then
		return true
	end
	local data = e.data
	local lost = false
	local ok, err = pcall(function()
		store:UpdateAsync(key(e.userId), function(old)
			if old and old.Lock and old.Lock.job ~= game.JobId and os.time() - (old.Lock.t or 0) < Config.DataStore.SessionLockSeconds then
				lost = true -- another server took the session; never overwrite it
				return nil
			end
			data.Lock = (not release) and { job = game.JobId, t = os.time() } or nil
			return data
		end)
	end)
	if not ok then
		warn("[Hopstorm] save failed for", e.userId, err)
		return false
	end
	if lost then
		warn("[Hopstorm] session lock lost for", e.userId, "- not saving")
		return false
	end
	e.dirty = false
	task.spawn(writeLeaderboards, e)
	return true
end

function DataService.saveNow(who): boolean
	local e = entryOf(who)
	if not e or not e.loaded then
		return false
	end
	return save(e, false)
end

local function loadData(uid)
	if memoryMode or not store then
		return defaultProfile()
	end
	for attempt = 1, 6 do
		local lockedOut = false
		local ok, result = pcall(function()
			return store:UpdateAsync(key(uid), function(old)
				old = old or defaultProfile()
				local lock = old.Lock
				if attempt < 6 and lock and lock.job ~= game.JobId and os.time() - (lock.t or 0) < Config.DataStore.SessionLockSeconds then
					lockedOut = true
					return nil
				end
				old.Lock = { job = game.JobId, t = os.time() }
				return old
			end)
		end)
		if ok and not lockedOut and result then
			return result
		end
		task.wait(lockedOut and 5 or 2)
	end
	return nil
end

local function onPlayerAdded(player)
	local ls = Instance.new("Folder")
	ls.Name = "leaderstats"
	local wins = Instance.new("IntValue")
	wins.Name = "Wins"
	wins.Parent = ls
	local best = Instance.new("IntValue")
	best.Name = "Best"
	best.Parent = ls
	ls.Parent = player

	local uid = player.UserId
	local existing = profiles[uid]
	if existing then
		-- rejoined while still pinned by a match in this server
		existing.leaving = false
		publish(player, existing.data)
		loadedSignal:Fire(player, existing.data)
		return
	end
	local entry = { userId = uid, loaded = false, pinned = false, leaving = false, dirty = false }
	profiles[uid] = entry
	local data = loadData(uid)
	if not player.Parent then
		if data and not memoryMode then
			entry.data = data
			save(entry, true)
		end
		profiles[uid] = nil
		return
	end
	if not data then
		profiles[uid] = nil
		player:Kick("Couldn't load your Hopstorm profile. Please rejoin in a moment.")
		return
	end
	entry.data = reconcile(data, defaultProfile())
	entry.data.Retention.uid = uid
	fixDefaults(entry.data)
	DataService.grantEarned(entry.data)
	entry.loaded = true
	publish(player, entry.data)
	loadedSignal:Fire(player, entry.data)
end

local function release(uid)
	local e = profiles[uid]
	if not e then
		return
	end
	if e.loaded then
		save(e, true)
	end
	profiles[uid] = nil
end

function DataService.pin(uid)
	local e = profiles[uid]
	if e then
		e.pinned = true
	end
end

function DataService.unpin(uid)
	local e = profiles[uid]
	if not e then
		return
	end
	e.pinned = false
	if e.leaving then
		release(uid)
	end
end

local function onPlayerRemoving(player)
	local e = profiles[player.UserId]
	if not e then
		return
	end
	if e.pinned then
		e.leaving = true
		task.spawn(save, e, false)
	else
		release(player.UserId)
	end
end

function DataService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, p in Players:GetPlayers() do
		task.spawn(onPlayerAdded, p)
	end

	task.spawn(function()
		while true do
			task.wait(Config.DataStore.AutosaveSeconds)
			for _, e in profiles do
				if e.loaded and e.dirty then
					task.spawn(save, e, false)
				end
			end
		end
	end)

	game:BindToClose(function()
		local pending = 0
		for uid in profiles do
			pending += 1
			task.spawn(function()
				release(uid)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)

	Remotes.SettingsUpdate.OnServerEvent:Connect(function(player, settings)
		local data = DataService.get(player)
		if not data or type(settings) ~= "table" then
			return
		end
		if type(settings.ReduceEffects) == "boolean" then
			data.Settings.ReduceEffects = settings.ReduceEffects
		end
		local oc = settings.OpponentCosmetics
		if oc == "Full" or oc == "Lite" or oc == "Off" then
			data.Settings.OpponentCosmetics = oc
		end
		DataService.changed(player)
	end)
end

-- wait (briefly) for a player's profile
function DataService.await(player, timeout: number?)
	local deadline = os.clock() + (timeout or 15)
	while player.Parent and os.clock() < deadline do
		if DataService.isLoaded(player) then
			return DataService.get(player)
		end
		task.wait(0.1)
	end
	return DataService.get(player)
end

function DataService.entries()
	return profiles
end

return DataService
