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

local Input = require(script.Parent.Input)
local RaceClient = require(script.Parent.RaceClient)
local UI = require(script.Parent.UI)
<<<<<<< HEAD
local Brainrot = require(script.Parent.Brainrot)
local RetentionUI = require(script.Parent.RetentionUI)
=======
>>>>>>> origin/competitive-best-feel-main
local Celebrations = require(script.Parent.Celebrations)
local Boards = require(script.Parent.Boards)

UI.init({
	onAction = function()
		Input.queueAction()
	end,
	onSettings = function(settings)
		RaceClient.setSettings(settings)
		Brainrot.setReduceEffects(settings and settings.ReduceEffects == true)
	end,
})
Brainrot.init()
RetentionUI.init()
RaceClient.start()
Celebrations.init()
Boards.init()
local lastPhase = "Waiting"
<<<<<<< HEAD

local function setProfile(p)
	UI.setProfile(p)
	Celebrations.setProfile(p)
	Brainrot.setProfile(p)
	RetentionUI.setProfile(p)
end
=======
>>>>>>> origin/competitive-best-feel-main

Remotes.MatchState.OnClientEvent:Connect(function(ms)
	RaceClient.onMatchState(ms)
	UI.onMatchState(ms)
<<<<<<< HEAD
	Brainrot.onMatchState(ms)
	RetentionUI.onMatchState(ms)
	Celebrations.onMatchState(ms)
	Boards.onMatchState(ms)
	lastPhase = ms.phase
end)
Remotes.Results.OnClientEvent:Connect(function(res)
	UI.onResults(res)
	Brainrot.onResults(res)
	task.spawn(RetentionUI.onResults, res)
=======
	Celebrations.onMatchState(ms)
	Boards.onMatchState(ms)
	lastPhase = ms.phase
>>>>>>> origin/competitive-best-feel-main
end)
Remotes.Feed.OnClientEvent:Connect(UI.onFeed)
<<<<<<< HEAD
Remotes.ProfileUpdate.OnClientEvent:Connect(setProfile)
=======
Remotes.ProfileUpdate.OnClientEvent:Connect(function(p)
	UI.setProfile(p)
	Celebrations.setProfile(p)
end)
>>>>>>> origin/competitive-best-feel-main
Remotes.Highlight.OnClientEvent:Connect(Celebrations.onHighlight)
Remotes.Progress.OnClientEvent:Connect(function(report)
	Celebrations.onProgress(report, UI.resultsCard())
end)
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
	AFK = "Removed for being AFK",
}
RaceClient.onEvent(Brainrot.onRaceEvent)
RaceClient.onEvent(function(kind, arg)
	if kind == "power" then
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

RunService.RenderStepped:Connect(function(dt)
	local s = RaceClient.localState()
	if RaceClient.isRacer() then
		Celebrations.raceUpdate(s, lastPhase)
	end
<<<<<<< HEAD
	local info = {
=======
	UI.update({
>>>>>>> origin/competitive-best-feel-main
		state = s,
		heights = RaceClient.heights,
		spectating = RaceClient.spectating,
		squallDistance = RaceClient.squallDistance(),
		squallY = Sim.squallY(RaceClient.raceTime()),
	}
	UI.update(info)
	Brainrot.update(info, dt)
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
<<<<<<< HEAD
		setProfile(init.profile)
=======
		UI.setProfile(init.profile)
		Celebrations.setProfile(init.profile)
>>>>>>> origin/competitive-best-feel-main
	end
	if init.match then
		RaceClient.onMatchState(init.match)
		UI.onMatchState(init.match)
<<<<<<< HEAD
		Brainrot.onMatchState(init.match)
		RetentionUI.onMatchState(init.match)
=======
>>>>>>> origin/competitive-best-feel-main
		Celebrations.onMatchState(init.match)
		Boards.onMatchState(init.match)
		lastPhase = init.match.phase
	end
end)
