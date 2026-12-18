--!nonstrict
-- The lobby is persistent. A player belongs to at most one running heat.
local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local Queue = require(Shared.RaceQueue)
local Heat = require(script.Parent.Heat)
local DataService = require(script.Parent.DataService)
local M = Config.Match
local queue = Queue.new(M.MinPlayers, M.HeatSize, M.Intermission)
local active, votes, attempts, lastAction, again = {}, {}, {}, {}, {}
local nextId, heatCount = 0, 0
local dirty = true
local MatchService = {}

local function now()
	return workspace:GetServerTimeNow()
end

function MatchService.publicState(player)
	local heat = active[player]
	if heat then return heat.state() end
	return {phase = "Waiting", matchId = 0, roster = {}, endsAt = 0, ranked = false, daily = false}
end

local function broadcast()
	local names, ids, dailyCount, racing = {}, {}, 0, 0
	for i, player in queue.players do
		if i > M.HeatSize then break end
		names[i] = player.DisplayName
		ids[i] = player.UserId
		if votes[player] then dailyCount += 1 end
	end
	local leaders, seen = {}, {}
	for _, heat in active do
		racing += 1
		if not seen[heat] then
			seen[heat] = true
			local leader = heat.leader()
			if leader then table.insert(leaders, leader) end
		end
	end
	table.sort(leaders, function(a,b) return a.height > b.height end)
	local lobby = workspace:FindFirstChild("Lobby")
	local ticker = lobby and lobby:FindFirstChild("LiveStandings", true)
	if ticker then
		local best = leaders[1]
		ticker.Text = best and string.format("LIVE   •   %s     %d m     •     %d racing", best.name, best.height, racing)
			or string.format("PUBLIC RACE     %d / %d     •     %d online", #names, M.HeatSize, #Players:GetPlayers())
	end
	local players = Players:GetPlayers()
	for _, player in players do
		if not active[player] then
			Remotes.LobbyStatus:FireClient(player, {
				queued = table.find(queue.players, player) ~= nil,
				names = names, ids = ids, dailyCount = dailyCount, endsAt = queue.deadline,
				racing = racing, heats = heatCount, online = #players,
			})
		end
	end
	dirty = false
end

local function launch(group)
	nextId += 1
	local heat = Heat.new(nextId, group, votes, attempts)
	heatCount += 1
	for _, player in group do active[player] = heat end
	dirty = true
	task.spawn(function()
		local ok, err = xpcall(heat.run, debug.traceback)
		if not ok then warn("[Hopstorm] race failed", err) end
		local closed, reason = pcall(heat.close)
		if not closed then warn("[Hopstorm] cleanup failed", reason) end
		heatCount -= 1
		for _, player in group do
			if active[player] == heat then
				active[player] = nil
				if player.Parent == Players then
					if ok and again[player] then queue:join(player, now()) end
					Remotes.MatchState:FireClient(player, MatchService.publicState(player))
					if not ok then
						Remotes.Feed:FireClient(player, {kind="info", text="Race interrupted. Please join again."})
					end
				end
				again[player] = nil
			end
		end
		dirty = true
	end)
end

local function handleAction(player, action)
	if not DataService.isLoaded(player) or player.Parent ~= Players then return end
	local stamp = os.clock()
	if stamp - (lastAction[player] or -1) < 0.15 then return end
	lastAction[player] = stamp
	local heat = active[player]
	if heat then
		if action == "again" and heat.state().phase == "Results" then
			again[player] = not again[player]
			Remotes.QueueAction:FireClient(player, again[player])
		end
		return
	end
	if action == "join" then
		queue:join(player, now())
	elseif action == "leave" then
		queue:leave(player, now())
	elseif action == "solo" then
		queue:leave(player, now())
		launch({player})
	else
		return
	end
	dirty = true
end

local function watch(player)
	dirty = true
	player.CharacterAdded:Connect(function(character)
		local root = character:WaitForChild("HumanoidRootPart", 8)
		local heat = active[player]
		if root and heat and player.Character == character then heat.freeze(player) end
	end)
end

function MatchService.start()
	Remotes.QueueAction.OnServerEvent:Connect(handleAction)
	Remotes.Input.OnServerEvent:Connect(function(player, packet)
		local heat = active[player]
		if heat then heat.input(player, packet) end
	end)
	Remotes.DailyVote.OnServerEvent:Connect(function(player, enabled)
		if not active[player] and type(enabled) == "boolean" then
			votes[player] = enabled
			dirty = true
		end
	end)
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do watch(player) end
	Players.PlayerRemoving:Connect(function(player)
		queue:leave(player, now())
		local heat = active[player]
		if heat then heat.leave(player) end
		active[player], votes[player], attempts[player], lastAction[player], again[player] = nil, nil, nil, nil, nil
		dirty = true
	end)
	task.spawn(function()
		local nextSync = 0
		while true do
			task.wait(0.15)
			local group = queue:take(now())
			while group do
				launch(group)
				group = queue:take(now())
			end
			if dirty or now() >= nextSync then
				broadcast()
				nextSync = now() + 1.5
			end
		end
	end)
end

return MatchService
