--!nonstrict
--[[
	Hopstorm - global leaderboards (OrderedDataStore) + lobby boards.
	Boards: Wins, Best height (m), Rank Points.

	Small boards so everyone can top something (GetBoards remote):
	  This server, Friends, Country, My tier, Today, Global.
	Each comes back with the player's own position, or how far they are
	from the next spot / from getting on the board.
]]

local DataStoreService = game:GetService("DataStoreService")
local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local CompetitiveConfig = require(Shared.Competitive.CompetitiveConfig)
local Progress = require(Shared.Competitive.Progress)

local LeaderboardService = {}

local BOARDS = {
	{ key = "Wins", title = "MOST WINS", store = Config.DataStore.LeaderboardWins, value = function(d)
		return d.Stats.Wins
	end },
	{ key = "Height", title = "BEST HEIGHT (m)", store = Config.DataStore.LeaderboardHeight, value = function(d)
		return d.Stats.BestHeightM
	end },
	{ key = "RP", title = "RANK POINTS", store = Config.DataStore.LeaderboardRP, value = function(d)
		local sq = d.Competitive.squall
		return (sq.placementsLeft or 0) == 0 and sq.rp or 0
	end },
}

local stores = {}
local ok = pcall(function()
	for _, b in BOARDS do
		stores[b.key] = DataStoreService:GetOrderedDataStore(b.store)
	end
end)
if not ok then
	stores = {}
end

local lastWritten = {} -- [userId][boardKey] = value
local nameCache = {}

local function today()
	return os.time() // 86400
end

local scopedStores = {} -- [storeName] = OrderedDataStore
local function scoped(name)
	if scopedStores[name] == nil then
		local okStore, st = pcall(function()
			return DataStoreService:GetOrderedDataStore(name)
		end)
		scopedStores[name] = okStore and st or false
	end
	return scopedStores[name] or nil
end

local function writeScoped(lw, cacheKey, storeName, uid, v)
	if v <= 0 or lw[cacheKey] == v then
		return
	end
	local st = scoped(storeName)
	if not st then
		return
	end
	local success = pcall(function()
		st:SetAsync(tostring(uid), v)
	end)
	if success then
		lw[cacheKey] = v
	end
end

-- called by DataService after a successful save
function LeaderboardService.submit(entry)
	local d = entry.data
	if (d.Suspicion or 0) >= 100 then
		return -- held for review (COMPETITIVE_DESIGN 8.2)
	end
	lastWritten[entry.userId] = lastWritten[entry.userId] or {}
	local lw = lastWritten[entry.userId]
	for _, b in BOARDS do
		local s = stores[b.key]
		local v = math.floor(b.value(d))
		if s and v > 0 and lw[b.key] ~= v then
			local success = pcall(function()
				s:SetAsync(tostring(entry.userId), v)
			end)
			if success then
				lw[b.key] = v
			end
		end
	end

	-- today's best height, and best height in the player's country
	local personal = d.Personal
	if personal and personal.TodayDay == today() then
		local day = today()
		writeScoped(lw, "Day" .. day, Config.DataStore.LeaderboardDailyPrefix .. day, entry.userId, math.floor(personal.TodayBestM or 0))
	end
	local player = Players:GetPlayerByUserId(entry.userId)
	local country = player and player:GetAttribute("Country")
	if type(country) == "string" and #country == 2 then
		writeScoped(lw, "Country" .. country, Config.DataStore.LeaderboardCountryPrefix .. country, entry.userId, math.floor(d.Stats.BestHeightM or 0))
	end
end

local function nameOf(uid)
	if nameCache[uid] then
		return nameCache[uid]
	end
	local okName, name = pcall(Players.GetNameFromUserIdAsync, Players, uid)
	nameCache[uid] = okName and name or ("#" .. uid)
	return nameCache[uid]
end

local function render(boardPart, title, rows)
	local gui = boardPart:FindFirstChild("Board")
	if not gui then
		return
	end
	local frame = gui.Frame
	frame.Title.Text = title
	for i = 1, 10 do
		local row = frame:FindFirstChild("Row" .. i)
		if row then
			local r = rows[i]
			row.Text = r and string.format("%d. %s  -  %d", i, r.name, r.value) or ""
		end
	end
end

--------------------------------------------------------------------------
-- Small boards (GetBoards)
--------------------------------------------------------------------------
local B = Config.Boards
local globalCache = {} -- [cacheKey] = {t, rows}
local friendsCache = {} -- [userId] = {t, rows}
local lastAsk = {} -- [player] = {t, result}

local function topOf(store, cacheKey, minValue, maxValue)
	local c = globalCache[cacheKey]
	if c and os.clock() - c.t < B.GlobalCacheSeconds then
		return c.rows
	end
	local rows = {}
	if store then
		local success, page = pcall(function()
			return store:GetSortedAsync(false, B.Size, minValue, maxValue):GetCurrentPage()
		end)
		if success then
			for _, item in page do
				local uid = tonumber(item.key)
				table.insert(rows, { id = uid, name = nameOf(uid), value = item.value })
			end
		end
	end
	globalCache[cacheKey] = { t = os.clock(), rows = rows }
	return rows
end

local function friendsOf(player, myBest)
	local c = friendsCache[player.UserId]
	local rows
	if c and os.clock() - c.t < B.FriendsCacheSeconds then
		rows = c.rows
	else
		rows = {}
		local heightStore = stores.Height
		local success, pages = pcall(function()
			return Players:GetFriendsAsync(player.UserId)
		end)
		if success and pages then
			local count = 0
			while count < B.MaxFriends do
				for _, f in pages:GetCurrentPage() do
					if count >= B.MaxFriends then
						break
					end
					count += 1
					local value = 0
					local online = Players:GetPlayerByUserId(f.Id)
					local onlineData = online and require(script.Parent.DataService).get(online)
					if onlineData then
						value = onlineData.Stats.BestHeightM
					elseif heightStore then
						local okGet, v = pcall(function()
							return heightStore:GetAsync(tostring(f.Id))
						end)
						value = okGet and tonumber(v) or 0
					end
					if value > 0 then
						table.insert(rows, { id = f.Id, name = f.DisplayName or f.Username, value = value })
					end
				end
				if pages.IsFinished or count >= B.MaxFriends then
					break
				end
				local okNext = pcall(function()
					pages:AdvanceToNextPageAsync()
				end)
				if not okNext then
					break
				end
			end
		end
		friendsCache[player.UserId] = { t = os.clock(), rows = rows }
	end
	-- the player themselves is always on their friends board
	local out = {}
	for _, r in rows do
		table.insert(out, r)
	end
	table.insert(out, { id = player.UserId, name = player.DisplayName, value = myBest })
	table.sort(out, function(a, b)
		return a.value > b.value
	end)
	while #out > B.Size do
		table.remove(out)
	end
	return out
end

local function serverBoard()
	local DataService = require(script.Parent.DataService)
	local rows = {}
	for _, p in Players:GetPlayers() do
		local d = DataService.get(p)
		if d then
			table.insert(rows, { id = p.UserId, name = p.DisplayName, value = d.Stats.BestHeightM })
		end
	end
	table.sort(rows, function(a, b)
		return a.value > b.value
	end)
	while #rows > B.Size do
		table.remove(rows)
	end
	return rows
end

local function board(key, title, unit, rows, uid, myValue)
	local pos, gap = Progress.boardPosition(rows, uid, myValue, B.Size)
	for _, r in rows do
		r.me = r.id == uid
	end
	return { key = key, title = title, unit = unit, rows = rows, pos = pos, gap = gap, mine = myValue }
end

function LeaderboardService.getBoards(player)
	local last = lastAsk[player]
	if last and os.clock() - last.t < B.PlayerCooldownSeconds then
		return last.result
	end
	local DataService = require(script.Parent.DataService)
	local d = DataService.get(player)
	if not d then
		return nil
	end
	local uid = player.UserId
	local best = d.Stats.BestHeightM
	local out = {}

	table.insert(out, board("server", "THIS SERVER", "m", serverBoard(), uid, best))
	table.insert(out, board("friends", "FRIENDS", "m", friendsOf(player, best), uid, best))

	local country = player:GetAttribute("Country")
	if type(country) == "string" and #country == 2 then
		local rows = topOf(scoped(Config.DataStore.LeaderboardCountryPrefix .. country), "Country" .. country)
		table.insert(out, board("country", "BEST IN " .. country, "m", rows, uid, best))
	end

	local sq = d.Competitive.squall
	if (sq.placementsLeft or 0) == 0 then
		local snap = Progress.rankSnapshot(sq.rp, 0, CompetitiveConfig)
		local tierMin, tierMax = 0, nil
		for i, t in CompetitiveConfig.Tiers do
			if t.name == snap.tier then
				tierMin = t.minRp
				local nextTier = CompetitiveConfig.Tiers[i + 1]
				tierMax = nextTier and (nextTier.minRp - 1) or nil
			end
		end
		local rows = topOf(stores.RP, "Tier" .. snap.tier, tierMin, tierMax)
		table.insert(out, board("tier", "TOP " .. string.upper(snap.tier), "RP", rows, uid, sq.rp))
	end

	local day = today()
	local todayBest = (d.Personal and d.Personal.TodayDay == day) and d.Personal.TodayBestM or 0
	table.insert(out, board("today", "TODAY", "m", topOf(scoped(Config.DataStore.LeaderboardDailyPrefix .. day), "Day" .. day), uid, todayBest))
	table.insert(out, board("global", "WORLD", "m", topOf(stores.Height, "GlobalHeight"), uid, best))

	local result = { boards = out }
	lastAsk[player] = { t = os.clock(), result = result }
	return result
end

function LeaderboardService.start(boardParts)
	Remotes.GetBoards.OnServerInvoke = function(player)
		local okBoards, result = pcall(LeaderboardService.getBoards, player)
		return okBoards and result or nil
	end
	local function lookupCountry(player)
		local okCountry, code = pcall(function()
			return LocalizationService:GetCountryRegionForPlayerAsync(player)
		end)
		if okCountry and type(code) == "string" then
			player:SetAttribute("Country", code)
		end
	end
	Players.PlayerAdded:Connect(lookupCountry)
	for _, p in Players:GetPlayers() do
		task.spawn(lookupCountry, p)
	end
	Players.PlayerRemoving:Connect(function(p)
		lastAsk[p] = nil
		friendsCache[p.UserId] = nil
	end)

	task.spawn(function()
		while true do
			for _, b in BOARDS do
				local part = boardParts and boardParts[b.key]
				if part then
					local rows = {}
					local s = stores[b.key]
					if s then
						local success, page = pcall(function()
							return s:GetSortedAsync(false, 10):GetCurrentPage()
						end)
						if success then
							for _, item in page do
								table.insert(rows, { name = nameOf(tonumber(item.key)), value = item.value })
							end
						end
					end
					if #rows == 0 then
						rows = { { name = "No scores yet", value = 0 } }
					end
					render(part, b.title, rows)
				end
			end
			task.wait(120)
		end
	end)
end

return LeaderboardService
