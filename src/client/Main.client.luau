--!nonstrict
--[[
	Hopstorm - client entry point (StarterPlayerScripts/Client/Main)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local Sim = require(Shared.Sim)
local regions = require(Shared.Maps.BiomeConfig).Biomes

local Input = require(script.Parent.Input)
local RaceClient = require(script.Parent.RaceClient)
local UI = require(script.Parent.UI)
local Music = require(script.Parent.Music)

local dailyVote = false
local racing = false
UI.init({
	onDaily = function(enabled)
		dailyVote = enabled
		Remotes.DailyVote:FireServer(enabled)
	end,
	onAction = function()
		Input.queueAction()
	end,
	onSettings = function(settings)
		RaceClient.setSettings(settings)
	end,
})
RaceClient.start()

Remotes.MatchState.OnClientEvent:Connect(function(ms)
	racing = ms.phase == "Racing"
	RaceClient.onMatchState(ms)
	UI.onMatchState(ms)
	Music.onMatchState(ms)
end)
Remotes.Results.OnClientEvent:Connect(RaceClient.onResults)
Remotes.Results.OnClientEvent:Connect(UI.onResults)
Remotes.Feed.OnClientEvent:Connect(UI.onFeed)
Remotes.ProfileUpdate.OnClientEvent:Connect(UI.setProfile)
Remotes.ShopResult.OnClientEvent:Connect(UI.onShopResult)

local POWER_TEXT = {
	CoilBoots = "Coil Boots! Next 5 bounces go higher",
	PuffCopter = "Puff Copter!",
	RocketPack = "Rocket Pack!",
	BubbleShield = "Bubble Shield - press Action to use",
	Featherfall = "Featherfall - saves you once if you fall",
	MagnetCharm = "Magnet Charm!",
}
local DEATH_TEXT = {
	Squall = "Swallowed by the Squall!",
	Fell = "You fell!",
	Outpaced = "Keep climbing above the red line!",
	AFK = "Removed for being AFK",
}
RaceClient.onEvent(function(kind, arg)
	Music.onEvent(kind, arg)
	if kind == "realm" then
		UI.toast((arg == "Crystal" and "Prism Grotto" or "Moonpool") .. "  +1 per Spark", 2)
	elseif kind == "chain" then
		UI.toast(string.format("%d in a row!  •  Sky streak", arg), 1.2)
	elseif kind == "power" then
		UI.toast(POWER_TEXT[arg] or arg, 2)
	elseif kind == "shieldPop" then
		UI.toast("Shield saved you!", 1.5)
	elseif kind == "feather" then
		UI.toast("Featherfall saved you!", 1.5)
	elseif kind == "dead" then
		local text = DEATH_TEXT[arg] or ("Hit a " .. string.gsub(tostring(arg), "^Hazard:", "") .. "!")
		UI.flashCenter(text, Color3.fromHex("#FFB3B3"), 3)
	end
end)

-- spectate cycling
UserInputService.InputBegan:Connect(function(io, processed)
	if processed then
		return
	end
	if io.KeyCode == Enum.KeyCode.Q or io.KeyCode == Enum.KeyCode.ButtonL1 then
		RaceClient.cycleSpectate(-1)
	elseif io.KeyCode == Enum.KeyCode.E or io.KeyCode == Enum.KeyCode.ButtonR1 then
		RaceClient.cycleSpectate(1)
	end
end)

RunService.RenderStepped:Connect(function()
	local s = RaceClient.localState()
	Music.setRush(racing and s and s.alive and s.chain or 0)
	local region = 1
	if s then
		for i = 2,#regions do
			if s.maxY >= regions[i].from * Config.STUDS_PER_METRE then region = i end
		end
	end
	Music.update(RaceClient.squallDistance(), regions[region].music)
	UI.update({
		state = s,
		region = regions[region],
		storm = RaceClient.storm,
		ghostBestM = RaceClient.ghostBestM,
		dailyVote = dailyVote,
		heights = RaceClient.heights,
		spectating = RaceClient.spectating,
		squallDistance = RaceClient.squallDistance(),
		squallY = Sim.squallY(RaceClient.raceTime()),
	})
end)

-- handshake
task.spawn(function()
	local init
	for _ = 1, 5 do
		local ok, res = pcall(function()
			return Remotes.GetInit:InvokeServer({ physicsVersion = Config.PHYSICS_VERSION })
		end)
		if ok and res then
			init = res
			break
		end
		task.wait(2)
	end
	if not init then
		UI.toast("Couldn't reach the server. Try rejoining.", 10, true)
		return
	end
	if init.profile then
		UI.setProfile(init.profile)
	end
	if init.match then
		racing = init.match.phase == "Racing"
		RaceClient.onMatchState(init.match)
		UI.onMatchState(init.match)
		Music.onMatchState(init.match)
	end
end)
