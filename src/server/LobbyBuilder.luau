--!nonstrict
--[[
	Hopstorm - builds a simple placeholder Basecamp lobby at runtime so the
	place works straight from Rojo. Replace with the maps thread's Basecamp
	model later: keep a SpawnLocation and three parts named Board_Wins,
	Board_Height and Board_RP (each with a "Board" SurfaceGui is optional;
	one is added if missing).
]]

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config)

local LobbyBuilder = {}

local function part(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		p[k] = v
	end
	return p
end

local function makeBoardGui(boardPart)
	if boardPart:FindFirstChild("Board") then
		return
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Board"
	gui.Face = Enum.NormalId.Back
	gui.CanvasSize = Vector2.new(400, 500)
	gui.Parent = boardPart
	local frame = Instance.new("Frame")
	frame.Name = "Frame"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.fromHex("#241E4E")
	frame.Parent = gui
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.new(1, 0, 0, 60)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.TextColor3 = Color3.fromHex("#FFD93D")
	title.Text = "LEADERBOARD"
	title.Parent = frame
	for i = 1, 10 do
		local row = Instance.new("TextLabel")
		row.Name = "Row" .. i
		row.Position = UDim2.new(0, 16, 0, 60 + (i - 1) * 43)
		row.Size = UDim2.new(1, -32, 0, 40)
		row.BackgroundTransparency = 1
		row.Font = Enum.Font.GothamBold
		row.TextScaled = true
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.TextColor3 = Color3.fromHex("#EDEFF7")
		row.Text = ""
		row.Parent = frame
	end
end

function LobbyBuilder.build()
	local existing = workspace:FindFirstChild("Lobby")
	local boards = {}
	if existing then
		for _, k in { "Wins", "Height", "RP" } do
			local b = existing:FindFirstChild("Board_" .. k, true)
			if b then
				makeBoardGui(b)
				boards[k] = b
			end
		end
		return boards
	end

	local o = Config.LobbyOrigin
	local lobby = Instance.new("Model")
	lobby.Name = "Lobby"

	if not workspace:FindFirstChild("Baseplate") then
		part({ Name = "Ground", Size = Vector3.new(120, 2, 120), Position = o + Vector3.new(0, -1, 0), Color = Color3.fromHex("#A8E6A1"), Material = Enum.Material.Grass, Parent = lobby })
	end
	local spawn = Instance.new("SpawnLocation")
	spawn.Anchored = true
	spawn.Size = Vector3.new(12, 1, 12)
	spawn.Position = o + Vector3.new(0, 0.5, 20)
	spawn.Color = Color3.fromHex("#FFF4E0")
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = lobby

	-- practice bounce pads (decor; the real bouncing happens in matches)
	for i = -1, 1 do
		part({ Name = "Pad", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 8, 8), CFrame = CFrame.new(o + Vector3.new(i * 18, 0.5, -10)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromHex("#6BCB77"), Parent = lobby })
	end

	for i, k in { "Wins", "Height", "RP" } do
		local b = part({
			Name = "Board_" .. k,
			Size = Vector3.new(16, 20, 1),
			Position = o + Vector3.new((i - 2) * 20, 10, -40),
			Color = Color3.fromHex("#1B1F3B"),
			Parent = lobby,
		})
		makeBoardGui(b)
		boards[k] = b
	end

	local sign = part({ Name = "Sign", Size = Vector3.new(30, 6, 1), Position = o + Vector3.new(0, 26, -40), Color = Color3.fromHex("#241E4E"), Parent = lobby })
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.Parent = sign
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.fromHex("#FFD93D")
	label.Text = "HOPSTORM"
	label.Parent = gui

	lobby.Parent = workspace
	return boards
end

return LobbyBuilder
