--!nonstrict
--[[
	Hopstorm - remote definitions (ReplicatedStorage/Shared/Remotes)
	The server creates them; clients wait for them.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EVENTS = {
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
	"Hype", -- S->C  streak / quest / sticker / revenge callouts (RetentionService)
	"RetentionAction", -- C->S  {op = "reroll", slot}
	"Highlight", -- S->C  live moments {kind, text, id, global} (Competitive/Highlights)
	"Progress", -- S->C  own post-match progress report (Competitive/Progress)
}
local UNRELIABLE = {
	"World", -- S->C  everyone's positions, 10 Hz
}
local FUNCTIONS = {
	"GetInit", -- C->S  handshake (physics version) -> match state + profile
	"GetBoards", -- C->S  small leaderboards: server, friends, country, tier, today, global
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
