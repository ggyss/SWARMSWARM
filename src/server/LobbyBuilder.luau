--!nonstrict
-- Hopstorm's floating launch garden. Built once per server.
-- Authored Lobby models take precedence; keep the three board names and
-- Board.Frame.{Title,Row1..Row10} in sync with LeaderboardService.
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config)
local LobbyBuilder = {}

local v, hex = Vector3.new, Color3.fromHex
local ink, cream, gold = "21204B", "FFFAED", "FFCF54"
local accents = { gold, "66F6D1", "FFA3C8" }
local keys = { "Wins", "Height", "RP" }

local function surface(part, width, height)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(width, height)
	gui.LightInfluence = 0
	gui.MaxDistance = 180
	gui.Parent = part
	return gui
end

local function makeBoardGui(board, accent)
	if board:FindFirstChild("Board") then
		return
	end
	local gui = surface(board, 400, 500)
	gui.Name = "Board"
	local frame = Instance.new("Frame")
	frame.Name = "Frame"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = hex(ink)
	frame.BorderSizePixel = 0
	frame.Parent = gui

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Position = UDim2.fromOffset(8, 6)
	title.Size = UDim2.new(1, -16, 0, 48)
	title.BackgroundColor3 = hex(accent)
	title.BorderSizePixel = 0
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.TextColor3 = hex(ink)
	title.Text = "LEADERBOARD"
	title.Parent = frame
	Instance.new("UICorner", title)

	for i = 1, 10 do
		local row = Instance.new("TextLabel")
		row.Name = "Row" .. i
		row.Position = UDim2.fromOffset(8, 60 + (i - 1) * 43)
		row.Size = UDim2.new(1, -16, 0, 40)
		row.BackgroundColor3 = hex(i % 2 == 1 and "363264" or "2A2755")
		row.BorderSizePixel = 0
		row.Font = Enum.Font.GothamBold
		row.TextScaled = true
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.TextColor3 = hex(i == 1 and gold or cream)
		row.Text = ""
		row.Parent = frame
		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0, 9)
		padding.PaddingRight = UDim.new(0, 9)
		padding.Parent = row
		Instance.new("UITextSizeConstraint", row).MaxTextSize = 29
	end
end

function LobbyBuilder.build()
	local existing = workspace:FindFirstChild("Lobby")
	local boards = {}
	if existing then
		for i, k in keys do
			local b = existing:FindFirstChild("Board_" .. k, true)
			if b then
				makeBoardGui(b, accents[i])
				boards[k] = b
			end
		end
		return boards
	end

	local lobby = Instance.new("Model")
	lobby.Name = "Lobby"
	-- Clear the Studio template without modifying its floor or global lighting.
	local origin = Config.LobbyOrigin + v(0, 150, 0)
	local players = game:GetService("Players")
	local function block(name, pos, size, tint, solid, rotation)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = solid == true
		p.CanQuery = p.CanCollide
		p.CanTouch = false
		p.CastShadow = p.CanCollide
		p.Material = Enum.Material.SmoothPlastic
		p.Color = hex(tint)
		p.Size = size
		p.CFrame = CFrame.new(origin + pos) * (rotation or CFrame.identity)
		p.Parent = lobby
		return p
	end
	local function disc(name, x, y, z, diameter, height, tint, solid)
		local p = block(name, v(x,y,z), v(height,diameter,diameter), tint, solid, CFrame.Angles(0,0,math.pi/2))
		p.Shape = Enum.PartType.Cylinder
		return p
	end
	local function puff(name, pos, size, tint, tilt)
		local p = block(name, pos, size, tint, false, CFrame.Angles(0,0,math.rad(tilt or 0)))
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end

	-- Turquoise turf, two-tone basalt, and a ring of cloud banks below the rim.
	disc("Ground", 0,-1,0, 116,2, "79DEB5", true)
	disc("Rim", 0,-2.4,0, 115,1, "36B999")
	disc("Rock", 0,-5,0, 110,5, "6462A1")
	disc("Rock", 0,-10,0, 89,7, "474475")
	disc("Plaza", 0,0.06,-3, 66,0.14, "46C3B1")
	disc("Plaza", 0,0.13,-3, 63,0.16, "A1F0CE")
	for i = 1, 16 do
		local a = i * math.pi / 8
		local dir = v(math.sin(a), 0, math.cos(a))
		local rot = CFrame.Angles(0,a,0)
		-- Visible rail with a taller clear panel to catch jumps over the edge.
		block("Rail", dir*55 + v(0,2.5,0), v(22,0.5,0.6), cream, false, rot)
		block("Guard", dir*55 + v(0,6,0), v(22.3,12,0.5), cream, true, rot).Transparency = 1
		local post = rot * v(10.94,0,55)
		disc("Beacon", post.X,1.5,post.Z, 1.35,3, ink)
		puff("Lamp", post + v(0,3.5,0), v(2,2,2), gold)
		local cloud = dir * (81 + (i%3)*14) + v(0,-12+(i%4)*5,0)
		puff("Cloud", cloud, v(50,12,34), "E1EDFF")
		puff("Cloud", cloud + v(-4,5,0), v(24,19,23), "FFFAF6")
		puff("Cloud", cloud + v(9,3,0), v(20,13,19), "FFFAF6")
	end

	-- Nest the invisible spawn inside the circular launch mark.
	disc("Launch", 0,0.32,20, 20,0.32, ink, true)
	disc("Launch", 0,0.52,20, 19,0.1, gold)
	disc("Launch", 0,0.60,20, 17.5,0.1, cream)
	local spawn = Instance.new("SpawnLocation")
	spawn.Anchored = true
	spawn.Size = v(11,0.5,11)
	spawn.Position = origin + v(0,0.40,20)
	spawn.Transparency = 1
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = lobby
	for i = 0, 4 do
		for _, side in { -1, 1 } do
			block("Chevron", v(side*1.7,0.24,7-i*7), v(4,0.05,1.3), cream, false,
				CFrame.Angles(0,-side*0.55,0))
		end
	end

	-- Sky lilies. A normal running jump from each centre reaches the next lily.
	-- The lawn below stays open, so missing a step never costs a life.
	local steps = {
		v(16,0.65,16), v(20,3,10), v(24,5.35,4),
		v(21,7.7,-2), v(25,10.05,-8), v(28,12.4,-15),
	}
	local function placard(pos, angle, text, tint)
		local yaw = CFrame.Angles(0,angle,0)
		block("Stem", pos-v(0,1.9,0), v(0.36,3.8,0.36), ink)
		block("Border", pos-yaw*v(0,0,0.16), v(9.6,2.4,0.35), tint, false, yaw)
		local sign = block("PracticeSign", pos, v(9.25,2.05,0.3), ink, false, yaw)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(0.94,0.88)
		label.Position = UDim2.fromScale(0.03,0.06)
		label.TextScaled = true
		label.Text = text
		label.Font = Enum.Font.FredokaOne
		label.TextColor3 = hex(tint)
		label.Parent = surface(sign, 460,100)
	end
	placard(v(23,4,19), -1.12, "PRACTICE  •  JUMP", cream)
	local finish = steps[#steps]
	placard(finish+v(0,3.8,-3.6), -0.2, "FINISH!", gold)
	local goal
	for i, top in steps do
		local nextTop = steps[i+1]
		local diameter = nextTop and 6.3 or 7.6
		local tint = nextTop and (i%2 == 1 and "66F6D1" or "93DCFF") or gold
		local pad = disc("Lily"..i, top.X,top.Y-0.32,top.Z, diameter,0.64, ink, true)
		disc("LilyTrim", top.X,top.Y,top.Z, diameter-0.3,0.08, cream)
		disc("LilyFace", top.X,top.Y+0.05,top.Z, diameter-0.85,0.08, tint)
		for j = 1, 6 do
			local a = j*math.pi/3
			local edge = top+v(math.sin(a),0,math.cos(a))*(diameter/2-0.78)
			puff("Petal", edge-v(0,0.4,0), v(2.2,0.65,2.2), nextTop and "39BCA8" or "FF93BC")
		end
		if nextTop then
			local direction = CFrame.lookAt(top, v(nextTop.X,top.Y,nextTop.Z)).Rotation
			for _, side in {-1,1} do
				block("Aim", top+direction*v(side*0.63,0.11,0), v(1.85,0.05,0.46), ink,
					false, direction*CFrame.Angles(0,-side*0.72,0))
			end
		else
			goal = pad
			block("Star", top+v(0,0.11,0), v(2.8,0.05,2.8), cream, false, CFrame.Angles(0,math.pi/4,0))
		end
	end

	local marker = Instance.new("Attachment")
	-- The cylinder's local X axis points up.
	marker.Position = v(0.5,0,0)
	marker.Parent = goal
	local burst = Instance.new("ParticleEmitter")
	burst.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	burst.Rate = 0
	burst.Color = ColorSequence.new(hex(gold),hex("FF93BC"))
	burst.EmissionDirection = Enum.NormalId.Right
	burst.SpreadAngle = Vector2.new(45,45)
	burst.Speed = NumberRange.new(10,16)
	burst.Acceleration = v(0,-25,0)
	burst.Lifetime = NumberRange.new(0.55,0.9)
	burst.Parent = marker
	local lastBloom = setmetatable({}, {__mode="k"})
	goal.CanTouch = true
	goal.Touched:Connect(function(hit)
		local character = hit.Parent
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") or root.Anchored then return end
		if not character:IsA("Model") or not players:GetPlayerFromCharacter(character) then return end
		local now = os.clock()
		if root.Position.Y < origin.Y+finish.Y or now-(lastBloom[character] or -10) < 3 then return end
		lastBloom[character] = now
		burst:Emit(18)
	end)
	local retry = Instance.new("ProximityPrompt")
	retry.ActionText = "Try again"
	retry.ObjectText = "Sky Lilies"
	retry.MaxActivationDistance = 6
	retry.RequiresLineOfSight = false
	retry.Parent = marker
	-- Prefer the first lily. If occupied, use the approach lawn instead of
	-- stacking avatars (including players anchored during active races).
	local function freeStart()
		local occupied = {}
		for _, other in players:GetPlayers() do
			local root = other.Character and other.Character:FindFirstChild("HumanoidRootPart")
			if root then table.insert(occupied, root.Position) end
		end
		for _, offset in {Vector3.zero, v(-4,0,0), v(0,0,4), v(-4,0,4), v(0,0,8), v(-4,0,8)} do
			local pos = origin+steps[1]+offset+v(0,3.5,0)
			local clear = true
			for _, position in occupied do
				local delta = position-pos
				if math.abs(delta.Y) < 6 and delta.X^2+delta.Z^2 < 16 then
					clear = false
					break
				end
			end
			if clear then return pos end
		end
	end
	retry.Triggered:Connect(function(player)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root or root.Anchored or (root.Position-marker.WorldPosition).Magnitude > 7 then return end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local offset = root.Position-(origin+finish)
		if not humanoid or humanoid.Health <= 0 or offset.Y < 0 or offset.X^2+offset.Z^2 > 16 then return end
		local start = freeStart()
		if not start then return end
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		local target = origin+steps[2]
		character:PivotTo(CFrame.lookAt(start,v(target.X,start.Y,target.Z)))
	end)

	-- Tiered fruit trees with hanging sparks, framing the view from spawn.
	for _, side in { -1, 1 } do
		for i, pos in { v(36,0,-24), v(44,0,1), v(31,0,27) } do
			local x, z = side * pos.X, pos.Z
			local y = 12 + i%2*5
			disc("Planter", x,0.6,z, 13,1.2, "31AB91", true)
			disc("Trunk", x,y/2,z, 3,y, "A96256", true)
			puff("Canopy", v(x,y,z), v(16,13,16), "29B99B")
			puff("Canopy", v(x+2,y+4,z), v(13,12,13), "79EDAA")
			puff("Canopy", v(x-4,y+2,z+3), v(10,9,10), "BCF28F")
			for j = -1, 1 do
				block("Spark", v(x+j*4,y-4+math.abs(j),z+7-math.abs(j)), v(1.7,1.7,1.7),
					gold, false, CFrame.Angles(0,0,math.pi/4))
			end
		end
	end

	for i, k in keys do
		local x = (i-2)*19
		local z = i == 2 and -38 or -34
		local rot = CFrame.Angles(0, -(i-2)*0.24, 0)
		local pos = v(x,11.3,z)
		disc("Podium", x,0.6,z, 17,1.2, ink, true)
		block("Trim", pos + rot*v(0,0,-0.4), v(16.8,20.8,1.5), accents[i], false, rot)
		local b = block("Board_" .. k, pos, v(16,20,1), ink, true, rot)
		makeBoardGui(b, accents[i])
		boards[k] = b
	end

	-- A peeking mascot and a two-colour marquee above the scoreboards.
	puff("Hopper", v(0,32,-40), v(16,13,13), "53DEBA")
	for _, side in { -1, 1 } do
		puff("Tuft", v(side*4.4,38,-40), v(3.8,8,4), "53DEBA", -side*33)
		puff("Eye", v(side*2.6,33,-34), v(1.55,2.5,1.3), ink)
		puff("Glint", v(side*2.6-0.18,33.5,-33.4), v(0.55,0.55,0.55), cream)
		puff("Cheek", v(side*4.4,31.6,-34.7), v(2.1,1,1), "FF97B8")
		puff("Paw", v(side*6,30,-33), v(3.3,3.2,3), "A4F6DA")
		block("Spark", v(side*24,26,-35), v(3,3,3), gold, false, CFrame.Angles(0,0,math.pi/4))
	end
	block("MarqueeTrim", v(0,26,-36), v(41,8.7,1.4), gold)
	local sign = block("Sign", v(0,26,-35.5), v(40,7.7,1), ink)
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = hex(cream)
	label.RichText = true
	label.Text = 'HOP<font color="#FFCF54">STORM</font>'
	label.Parent = surface(sign, 1040, 200)
	local strip = block("LiveBoard", v(0,21.45,-31), v(40,2.2,0.45), ink)
	local ticker = Instance.new("TextLabel")
	ticker.Name = "LiveStandings"
	ticker.Size = UDim2.fromScale(1,1)
	ticker.BackgroundTransparency = 1
	ticker.Font = Enum.Font.GothamBold
	ticker.TextColor3 = hex("66F6D1")
	ticker.TextScaled = true
	ticker.Text = "JOIN A PUBLIC RACE"
	ticker.Parent = surface(strip, 1040, 57)

	lobby.Parent = workspace
	-- Give the new garden priority over Roblox's template SpawnLocation.
	local function setSpawn(player)
		if not player.RespawnLocation then
			player.RespawnLocation = spawn
		end
	end
	players.PlayerAdded:Connect(setSpawn)
	for _, player in players:GetPlayers() do
		setSpawn(player)
	end
	return boards
end

return LobbyBuilder
