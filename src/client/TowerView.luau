--!nonstrict
--[[
	Hopstorm - draws the tower locally from the seed (Client/TowerView)

	Nothing about the tower is replicated: every client generates the same
	tower from the match seed and animates moving platforms / hazards on the
	shared race clock. Only the part of the tower near the camera exists as
	Instances (streamed in and out), so tall towers stay cheap.

	Crumble / Fake / pickups are instanced per player, so this view hides
	the ones the LOCAL player's simulation state says are used.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Sim = require(Shared.Sim)
local BiomeConfig = require(Shared.Maps.BiomeConfig)
local TowerGenerator = require(Shared.Maps.TowerGenerator)

local PlatformArt = require(script.Parent.PlatformArt)
local TowerView = {}
TowerView.__index = TowerView

local HALF = Config.Physics.PlayWidth / 2
local STREAM_BELOW, STREAM_ABOVE = 45, 70
local GC = BiomeConfig.GameplayColors
local function hex(s, fallback)
	if type(s) == "string" and string.sub(s, 1, 1) == "#" then
		return Color3.fromHex(s)
	end
	return fallback
end

local KIND_COLOR = {
	Leaf = hex(GC.Leaf),
	Pop = hex(GC.Pop),
	Drifter = hex(GC.Drifter),
	Crumble = hex(GC.Crumble),
	Fake = hex(GC.Fake),
	Mud = hex(GC.Mud),
	Springpad = hex(GC.Springpad),
	Lift = hex(GC.Lift),
	Blinker = Color3.fromHex("#BFF6FF"),
}
local LETHAL = hex(GC.LethalHazard, Color3.fromRGB(255, 75, 75))
local POWER = hex(GC.PowerUp, Color3.fromRGB(255, 217, 61))
local PickupArt = require(script.Parent.PickupArt)

local function newPart(parent, props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		p[k] = v
	end
	p.Parent = parent
	return p
end

function TowerView.new(world)
	local self = setmetatable({}, TowerView)
	self.world = world
	self.gen = world.gen
	self.origin = Config.TowerOrigin
	self.folder = Instance.new("Folder")
	self.folder.Name = "TowerView"
	self.platforms = {} -- [id] = part
	self.hazards = {}
	self.items = {}
	self.sparks = {}
	self.lastRange = nil
	self:_buildStatic()
	self.folder.Parent = workspace
	return self
end

function TowerView:toWorld(x, y, z)
	return self.origin + Vector3.new(x, y, z or 0)
end

function TowerView:setRecord(metres)
	if metres <= 0 then return end
	local y = (metres + 1) * Config.STUDS_PER_METRE
	local marker = newPart(self.folder, {
		Name = "PersonalTarget",
		Size = Vector3.new(0.25, 0.25, 0.25),
		Position = self:toWorld(-HALF + 3, y, 1),
		Transparency = 1,
	})
	local flag = Instance.new("BillboardGui")
	flag.Size = UDim2.fromOffset(100, 23)
	flag.Parent = marker
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1,1)
	text.BackgroundColor3 = Color3.fromHex("#302B61")
	text.TextColor3 = Color3.fromHex("#FFDA61")
	text.Font = Enum.Font.FredokaOne
	text.TextSize = 14
	text.Text = "BEAT  " .. metres .. " m"
	text.Parent = flag
	Instance.new("UICorner", text)
	for i = -4, 4 do
		newPart(self.folder, {
			Name = "RecordDash", Position = self:toWorld(i * 4, y, 2),
			Size = Vector3.new(1.8, 0.1, 0.1), Material = Enum.Material.Neon,
			Color = text.TextColor3, Transparency = 0.42,
		})
	end
	self.recordFlag = flag
	self.recordY = y
end

function TowerView:_buildStatic()
	local o = self.origin
	local panel = newPart(self.folder, {
		Name = "Sky",
		Size = Vector3.new(384, 120, 0.2),
		Color = Color3.fromHex("#99D6FF"),
	})
	self.sky = require(script.Parent.Sky).new(panel, o, BiomeConfig.Biomes, BiomeConfig.STUDS_PER_METRE)
	self.edges = {}
	for _, side in {-1, 1} do
		-- A fine glass rail marks the wrap seam without hiding the scenery.
		local edge = newPart(self.folder, {
			Name = "Seam",
			Size = Vector3.new(0.12, 220, 0.2),
			Color = Color3.fromHex("#E7FFFF"),
			Transparency = 0.36,
			Material = Enum.Material.Neon,
		})
		self.edges[side] = edge
	end
	-- the Squall
	self.squall = newPart(self.folder, {
		Name = "Squall",
		Size = Vector3.new(200, 400, 30),
		Color = hex(GC.Squall, Color3.fromHex("#4B3F72")),
		Material = Enum.Material.Neon,
		Transparency = 0.15,
	})
	self.crest = newPart(self.folder, {
		Name = "StormLimit", Size = Vector3.new(210, 0.19, 0.3),
		Color = Color3.fromHex("#FFABBC"), Material = Enum.Material.Neon,
	})
	self.billows = {}
	for i = -16,16 do
		local d = 6 + (i * 7 % 5)
		self.billows[i] = newPart(self.folder, {
			Position = self:toWorld(0,-500,0),
			Name = "Billow", Shape = Enum.PartType.Ball,
			Size = Vector3.new(d,d,3),
			Color = i%2 == 0 and Color3.fromHex("#584A99") or Color3.fromHex("#7860BD"),
			Material = Enum.Material.SmoothPlastic,
		})
	end
end

function TowerView:_makePlatform(p)
	local model = PlatformArt.new(self.folder, p, KIND_COLOR[p.kind] or KIND_COLOR.Leaf)
	if p.portal then
		local gate = Instance.new("BillboardGui")
		gate.Name = "Gate"
		gate.Size = UDim2.fromScale(4.8, 4.8)
		gate.StudsOffsetWorldSpace = Vector3.new(0, 2.85, 1.5)
		gate.LightInfluence = 0
		gate.Parent = model.Lip
		local tint = Color3.fromHex(p.portal == "Crystal" and "EDB4FF" or "75FFEA")
		for i = 1, 2 do
			local ring = Instance.new("Frame")
			ring.AnchorPoint = Vector2.new(0.5,0.5)
			ring.Position = UDim2.fromScale(0.5,0.5)
			local size = i == 1 and 0.94 or 0.5
			ring.Size = UDim2.fromScale(size,size)
			ring.BackgroundColor3 = Color3.fromHex("482B81")
			ring.BackgroundTransparency = i == 1 and 0.46 or 0.82
			ring.Rotation = 45
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(i == 1 and 0.5 or 0.08,0)
			corner.Parent = ring
			local edge = Instance.new("UIStroke")
			edge.Color, edge.Thickness = tint, i == 1 and 3 or 2
			edge.Parent = ring
			ring.Parent = gate
		end
	end
	return model
end

function TowerView:perfect(state, chain, reduced)
	local marker = newPart(self.folder, {
		Name = "Precision", Transparency = 1, Size = Vector3.one * 0.1,
		Position = self:toWorld(state.x, state.y - 2.7, -2),
	})
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(166, 20)
	board.AlwaysOnTop = true
	board.Parent = marker
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1,1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBlack
	text.TextSize = 14
	text.TextColor3 = Color3.fromHex("FFDF71")
	text.TextStrokeColor3 = Color3.fromHex("392856")
	text.TextStrokeTransparency = 0.12
	text.Text = chain > 1 and ("PERFECT x" .. chain) or "PERFECT"
	if state.perfect <= 10 then text.Text ..= "  " .. state.perfect .. "/10" end
	text.Parent = board
	if not reduced then
		game:GetService("TweenService"):Create(text,TweenInfo.new(0.4,Enum.EasingStyle.Quad,Enum.EasingDirection.In),{
			TextTransparency=1, TextStrokeTransparency=1,
		}):Play()
	end
	game:GetService("Debris"):AddItem(marker,0.42)
end

function TowerView:_makeHazard(h)
	local def = BiomeConfig.HazardKinds[h.kind]
	local model
	if def.shape == "column" then
		model = newPart(self.folder, { Name = h.kind, Size = Vector3.new(def.halfWidth * 2, h.span, 2), Color = LETHAL, Material = Enum.Material.Neon, Transparency = 1 })
	elseif def.shape == "band" then
		model = newPart(self.folder, { Name = h.kind, Size = Vector3.new(h.halfWidth * 2, def.height, 1), Color = Color3.fromHex("#DDF3FF"), Material = Enum.Material.ForceField, Transparency = 0.4 })
	else
		local r = def.radius or 1.5
		model = newPart(self.folder, { Name = h.kind, Shape = Enum.PartType.Ball, Size = Vector3.one * r * 2, Color = LETHAL, Material = Enum.Material.Neon })
		if h.kind == "BlackHoleBurr" then
			model.Color = Color3.fromHex("#120A22")
			local ring = newPart(model, { Name = "Pull", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, def.pullRadius * 2, def.pullRadius * 2), Color = LETHAL, Transparency = 0.85 })
			ring:SetAttribute("Offset", Vector3.zero)
			ring:SetAttribute("Rot", true)
		elseif h.kind == "Zapper" then
			local ring = newPart(model, { Name = "Ring", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, r * 3, r * 3), Color = POWER, Material = Enum.Material.Neon, Transparency = 0.4 })
			ring:SetAttribute("Offset", Vector3.zero)
			ring:SetAttribute("Rot", true)
		elseif h.kind == "GustGremlin" then
			for _, sx in { -1, 1 } do
				local eye = newPart(model, { Name = "Eye", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.6, Color = Color3.new(1, 1, 1) })
				eye:SetAttribute("Offset", Vector3.new(sx * 0.5, 0.3, -r * 0.94))
				local pupil = newPart(model,{Name="Pupil", Shape=Enum.PartType.Ball, Size=Vector3.one*0.33, Color=Color3.fromHex("281B47")})
				pupil:SetAttribute("Offset",Vector3.new(sx*0.42,0.24,-r*0.94-0.23))
			end
		end
	end
	return model
end

function TowerView:_badge(kind)
	local anchor = newPart(self.folder, { Name = kind, Size = Vector3.one * 0.1 })
	return PickupArt.attach(anchor, kind)
end

local function place(part, cf)
	part.CFrame = cf
	for _, c in part:GetChildren() do
		if c:IsA("BasePart") then
			local off = c:GetAttribute("Offset") or Vector3.zero
			local rot = c:GetAttribute("Rot") and CFrame.Angles(0, math.rad(90), 0) or CFrame.identity
			c.CFrame = cf * CFrame.new(off) * rot
		end
	end
end

local function stream(map, list, make, keep)
	local seen = {}
	for _, item in list do
		seen[item.id] = true
		if not map[item.id] then
			map[item.id] = make(item)
		end
	end
	for id, part in map do
		if not seen[id] then
			part:Destroy()
			map[id] = nil
		end
	end
end

-- t = race time (s), camY = camera centre (studs), local state may be nil
function TowerView:update(t, camY, localState, reduced)
	if self.recordFlag then
		self.recordFlag.Enabled = localState ~= nil and localState.alive and localState.maxY < self.recordY
	end
	local gen = self.gen
	local y0, y1 = camY - STREAM_BELOW, camY + STREAM_ABOVE
	local platforms = gen:PlatformsBetween(y0 - 5, y1)
	local hazards = gen:HazardsBetween(y0 - 70, y1)
	local items = gen:PowerUpsBetween(y0, y1)
	local sparks = gen:SparksBetween(y0, y1)

	stream(self.platforms, platforms, function(p)
		return self:_makePlatform(p)
	end)
	stream(self.hazards, hazards, function(h)
		return self:_makeHazard(h)
	end)
	stream(self.items, items, function(pu)
		return self:_badge(pu.kind)
	end)
	stream(self.sparks, sparks, function()
		return self:_badge("Spark")
	end)

	local broken = localState and localState.broken or {}
	for _, p in platforms do
		local part = self.platforms[p.id]
		local x, y, solid = TowerGenerator.SamplePlatform(p, t)
		local alpha = 0
		if broken[p.id] then
			if not reduced and BiomeConfig.PlatformKinds[p.kind].singleUse and part:GetAttribute("Intact") then
				-- A short, downward burst, never a second landing surface.
				local origin = self:toWorld(x,y-0.48,-0.8)
				for i = -2,2 do
					local chip = newPart(self.folder, {
						Name="Chip", Size=Vector3.new(0.48,0.46,0.32),
						Position=origin+Vector3.new(i*p.w*0.16,0,0),
						Color=KIND_COLOR[p.kind],
					})
					game:GetService("TweenService"):Create(chip,TweenInfo.new(0.28,Enum.EasingStyle.Quad,Enum.EasingDirection.In),{
						CFrame=CFrame.new(chip.Position+Vector3.new(i*0.55,-2.6-(i%3)*0.54,0))*CFrame.Angles(0,0,i*1.2),
						Transparency=1,
					}):Play()
					game:GetService("Debris"):AddItem(chip,0.31)
				end
				part:SetAttribute("Intact",nil)
			end
			alpha = 1
		elseif BiomeConfig.PlatformKinds[p.kind].singleUse then
			if not part:GetAttribute("Intact") then part:SetAttribute("Intact",true) end
		elseif p.kind == "Blinker" then
			-- Warn before turning intangible. Leave a faint trace for the return.
			local cycle = (t / p.period + p.phase) % 1
			local remaining = (p.solidFraction - cycle) * p.period
			if not solid then
				alpha = 0.94
			elseif remaining < 0.38 then
				alpha = 0.12 + 0.38 * (1 - remaining / 0.38)
			else
				alpha = 0.06
			end
		elseif p.kind == "Fake" then
			alpha = 0.15
		end
		if p.portal then part.Lip.Gate.Enabled = not localState or p.y > localState.portalY end
		PlatformArt.place(part, self:toWorld(Sim.wrap(x), y, 0), alpha)
	end

	local stomped = localState and localState.stomped or {}
	for _, h in hazards do
		local part = self.hazards[h.id]
		local def = BiomeConfig.HazardKinds[h.kind]
		local x, y, state = TowerGenerator.SampleHazard(h, t)
		if def.shape == "column" then
			place(part, CFrame.new(self:toWorld(x, y + h.span / 2, 0)))
			part.Transparency = (state == "active") and 0.1 or (state == "warning" and 0.7 or 1)
		elseif def.shape == "band" then
			place(part, CFrame.new(self:toWorld(x, y + def.height / 2, 1)))
		else
			place(part, CFrame.new(self:toWorld(Sim.wrap(x), y, 0)))
			local hidden = stomped[h.id] and 1 or 0
			part.Transparency = hidden
			for _, c in part:GetChildren() do
				if c:IsA("BasePart") then
					c.Transparency = hidden == 1 and 1 or (c.Name == "Pull" and 0.85 or (c.Name == "Ring" and 0.4 or 0))
				end
			end
		end
	end

	local taken = localState and localState.taken or {}
	local bob = reduced and 0 or math.sin(t * 3) * 0.22
	for _, pu in items do
		local part = self.items[pu.id]
		local x, y = Sim.itemPos(self.world, pu, t)
		part.Position = self:toWorld(x, y + bob, 0)
		part.Badge.Enabled = not taken[pu.id]
	end

	local got = localState and localState.got or {}
	for _, sp in sparks do
		local part = self.sparks[sp.id]
		local x, y = Sim.itemPos(self.world, sp, t)
		part.Position = self:toWorld(x, y, 0)
		part.Badge.Enabled = not got[sp.id]
	end

	local sy = Sim.squallY(t)
	self.sky:update(t,camY,reduced,localState and localState.alive and localState.realm or nil)
	for side, edge in self.edges do
		edge.Position = self:toWorld(side * HALF, camY, 0)
	end
	self.squall.Position = self:toWorld(0, sy - 200, 3)
	self.crest.Position = self:toWorld(0, sy, -16)
	if sy > camY - 100 or self.wasVisible then
		self.wasVisible = sy > camY - 100
		for i, puff in self.billows do
			local wave = math.sin(t*2.2 + i*1.35)
			puff.Position = self:toWorld(i*4.5, sy - puff.Size.Y/2 - 0.52 + wave*0.5, -13-i%2)
		end
	end
end

function TowerView:destroy()
	self.folder:Destroy()
end

return TowerView
