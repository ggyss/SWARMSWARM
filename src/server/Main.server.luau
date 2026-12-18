--!nonstrict
--[[
	Hopstorm - server entry point (ServerScriptService/Server/Main)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes) -- creates the remotes

local DataService = require(script.Parent.DataService)
local LeaderboardService = require(script.Parent.LeaderboardService)
local LobbyBuilder = require(script.Parent.LobbyBuilder)
local MatchService = require(script.Parent.MatchService)
local ShopService = require(script.Parent.ShopService)
local RetentionService = require(script.Parent.RetentionService)

local boards = LobbyBuilder.build()

DataService.start()
ShopService.start()
RetentionService.start()
MatchService.start()
LeaderboardService.start(boards)

-- Handshake: clients on a different physics version would desync from the
-- server's simulation, so they are asked to rejoin (COMPETITIVE_DESIGN 8.5).
Remotes.GetInit.OnServerInvoke = function(player, hello)
	local version = type(hello) == "table" and hello.physicsVersion or nil
	if version ~= Config.PHYSICS_VERSION then
		player:Kick("Hopstorm updated. Please rejoin to get the latest version.")
		return nil
	end
	local data = DataService.await(player, 20)
	return {
		match = MatchService.publicState(),
		profile = data and DataService.view(data) or nil,
		serverTime = workspace:GetServerTimeNow(),
	}
end

-- Report button on the results screen: logged for review (v1).
local lastReport = {}
Remotes.Report.OnServerEvent:Connect(function(player, req)
	if type(req) ~= "table" or type(req.userId) ~= "number" then
		return
	end
	if lastReport[player] and os.clock() - lastReport[player] < 10 then
		return
	end
	lastReport[player] = os.clock()
	warn(string.format("[Hopstorm] REPORT from %d about %d: %s", player.UserId, req.userId, tostring(req.reason):sub(1, 60)))
end)
Players.PlayerRemoving:Connect(function(p)
	lastReport[p] = nil
end)

print(string.format("[Hopstorm] server ready (physics v%d, DataStore %s)", Config.PHYSICS_VERSION, DataService.MemoryMode and "in-memory" or "on"))
