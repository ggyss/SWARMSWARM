--!nonstrict
--[[
	Hopstorm - global leaderboards (OrderedDataStore) + lobby boards.
	Boards: Wins, Best height (m), Rank Points.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared").Config)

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

function LeaderboardService.start(boardParts)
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
