--!nonstrict
--[[
	Hopstorm - remote definitions (ReplicatedStorage/Shared/Remotes)
	The server creates them; clients wait for them.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EVENTS = {
	"QueueAction", -- join, leave or play solo
	"LobbyStatus", -- public queue and active race counts
	"DailyVote", -- C->S preference for the next race, boolean only
	"Input", -- C->S  {t = firstTick, c = {codes...}}
	"Snapshot", -- S->C  authoritative own state (serialized Sim state)
	"MatchState", -- S->C  phase, seed, timings, roster
	"Results", -- S->C  final placements and rewards
	"Feed", -- S->C  elimination feed and toasts
	"ProfileUpdate", -- S->C  own profile view
	"ShopAction", -- C->S  {op, id}
	"ShopResult", -- S->C  {ok, message, granted}
	"SettingsUpdate", -- C->S  {ReduceEffects, OpponentCosmetics}
	"Report", -- C->S  {userId, reason} after a match
}
local UNRELIABLE = {
	"World", -- S->C  everyone's positions, 10 Hz
}
local FUNCTIONS = {
	"GetInit", -- C->S  handshake (physics version) -> match state + profile
}

local Remotes = {}

local folder
if RunService:IsServer() then
	folder = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
	folder.Name = "Remotes"
	folder.Parent = ReplicatedStorage
	local function make(className, name)
		local r = folder:FindFirstChild(name) or Instance.new(className)
		r.Name = name
		r.Parent = folder
		Remotes[name] = r
	end
	for _, n in EVENTS do
		make("RemoteEvent", n)
	end
	for _, n in UNRELIABLE do
		make("UnreliableRemoteEvent", n)
	end
	for _, n in FUNCTIONS do
		make("RemoteFunction", n)
	end
else
	folder = ReplicatedStorage:WaitForChild("Remotes")
	for _, list in { EVENTS, UNRELIABLE, FUNCTIONS } do
		for _, n in list do
			Remotes[n] = folder:WaitForChild(n)
		end
	end
end

return Remotes
