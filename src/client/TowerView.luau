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
	Drifter = hex(GC.Drifter),
	Crumble = hex(GC.Crumble),
	Fake = hex(GC.Fake),
	Mud = hex(GC.Mud),
	Springpad = hex(GC.Springpad),
	Lift = hex(GC.Lift),
	Blinker = Color3.fromHex("#BFF6FF"),
}
local KIND_MATERIAL = {
	Leaf = Enum.Material.SmoothPlastic,
	Drifter = Enum.Material.SmoothPlastic,
	Crumble = Enum.Material.Cobblestone,
	Fake = Enum.Material.Slate,
	Mud = Enum.Material.Mud,
	Springpad = Enum.Material.SmoothPlastic,
	Lift = Enum.Material.Wood,
	Blinker = Enum.Material.Neon,
}
local LETHAL = hex(GC.LethalHazard, Color3.fromRGB(255, 75, 75))
local POWER = hex(GC.PowerUp, Color3.fromRGB(255, 217, 61))
local POWER_LABEL = {
	CoilBoots = "COIL",
	PuffCopter = "COPTER",
	RocketPack = "ROCKET",
	BubbleShield = "SHIELD",
	Featherfall = "FEATHER",
	MagnetCharm = "MAGNET",
}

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

function TowerView:_buildStatic()
	local o = self.origin
	-- sky backdrop: one panel per biome, tinted with its palette
	local top = Config.Match.PrebuildM * BiomeConfig.STUDS_PER_METRE + 200
	for _, b in BiomeConfig.Biomes do
		local y0 = b.from * BiomeConfig.STUDS_PER_METRE
		local y1 = math.min(top, (b.to == math.huge) and top or b.to * BiomeConfig.STUDS_PER_METRE)
		local panel = newPart(self.folder, {
			Name = "Sky_" .. b.id,
			Size = Vector3.new(260, y1 - y0 + (y0 == 0 and 200 or 0), 1),
			Position = o + Vector3.new(0, (y0 + y1) / 2 - (y0 == 0 and 100 or 0), 40),
			Color = hex(b.palette and b.palette.skyBottom, Color3.fromRGB(160, 210, 255)),
			Material = Enum.Material.SmoothPlastic,
		})
		local grad = Instance.new("SurfaceGui")
		grad.Face = Enum.NormalId.Front
		grad.Parent = panel
		local f = Instance.new("Frame")
		f.Size = UDim2.fromScale(1, 1)
		f.BorderSizePixel = 0
		f.BackgroundColor3 = Color3.new(1, 1, 1)
		f.Parent = grad
		local g = Instance.new("UIGradient")
		g.Rotation = -90
		g.Color = ColorSequence.new(
			hex(b.palette and b.palette.skyBottom, Color3.fromRGB(200, 230, 255)),
			hex(b.palette and b.palette.skyTop, Color3.fromRGB(120, 190, 255))
		)
		g.Parent = f
	end
	-- wrap edges
	for _, side in { -1, 1 } do
		newPart(self.folder, {
			Name = "Edge",
			Size = Vector3.new(0.6, top + 200, 4),
			Position = o + Vector3.new(side * (HALF + 0.3), top / 2 - 100, 0),
			Color = Color3.fromHex("#1B1F3B"),
			Transparency = 0.6,
			Material = Enum.Material.Neon,
		})
		newPart(self.folder, {
			Name = "Shade",
			Size = Vector3.new(80, top + 200, 1),
			Position = o + Vector3.new(side * (HALF + 40.6), top / 2 - 100, -2),
			Color = Color3.fromHex("#1B1F3B"),
			Transparency = 0.35,
		})
	end
	-- the Squall
	self.squall = newPart(self.folder, {
		Name = "Squall",
		Size = Vector3.new(200, 400, 30),
		Color = hex(GC.Squall, Color3.fromHex("#4B3F72")),
		Material = Enum.Material.Neon,
		Transparency = 0.15,
	})
	local cloudTop = newPart(self.squall, {
		Name = "Crest",
		Size = Vector3.new(200, 3, 31),
		Color = Color3.fromHex("#8E86C9"),
		Material = Enum.Material.Neon,
		Transparency = 0.3,
	})
	self.squallCrest = cloudTop
end

function TowerView:_makePlatform(p)
	local h = (p.kind == "Mud") and 1.6 or 1
	local part = newPart(self.folder, {
		Name = "P" .. p.id,
		Size = Vector3.new(p.w, h, 4),
		Color = KIND_COLOR[p.kind] or KIND_COLOR.Leaf,
		Material = KIND_MATERIAL[p.kind] or Enum.Material.SmoothPlastic,
	})
	part:SetAttribute("TopOffset", h / 2)
	if p.kind == "Springpad" then
		local coil = newPart(part, { Name = "Coil", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.2, 2, 2), Color = Color3.fromHex("#FFF4E0"), Material = Enum.Material.Metal })
		coil:SetAttribute("Offset", Vector3.new(0, h / 2 + 0.6, 0))
	elseif p.kind == "Lift" then
		for _, sx in { -1, 1 } do
			local post = newPart(part, { Name = "Post", Size = Vector3.new(0.3, 3, 0.3), Color = Color3.fromHex("#7A5C3E") })
			post:SetAttribute("Offset", Vector3.new(sx * (p.w / 2 - 0.3), 1.5, 0))
		end
	elseif p.kind == "Fake" then
		part.Transparency = 0.15
	elseif p.kind == "Drifter" then
		part.Shape = Enum.PartType.Block
	end
	return part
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
				eye:SetAttribute("Offset", Vector3.new(sx * 0.5, 0.3, -r * 0.8))
			end
		end
	end
	return model
end

function TowerView:_makeItem(pu)
	local part = newPart(self.folder, { Name = pu.kind, Shape = Enum.PartType.Ball, Size = Vector3.one * 2.2, Color = POWER, Material = Enum.Material.Neon })
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(90, 24)
	bb.StudsOffset = Vector3.new(0, 2.2, 0)
	bb.AlwaysOnTop = true
	bb.Parent = part
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Text = POWER_LABEL[pu.kind] or pu.kind
	label.Parent = bb
	return part
end

function TowerView:_makeSpark()
	return newPart(self.folder, { Name = "Spark", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.9, Color = Color3.fromHex("#8FE3FF"), Material = Enum.Material.Neon })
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
function TowerView:update(t, camY, localState)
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
		return self:_makeItem(pu)
	end)
	stream(self.sparks, sparks, function()
		return self:_makeSpark()
	end)

	local broken = localState and localState.broken or {}
	for _, p in platforms do
		local part = self.platforms[p.id]
		local x, y, solid = TowerGenerator.SamplePlatform(p, t)
		local top = part:GetAttribute("TopOffset") or 0.5
		place(part, CFrame.new(self:toWorld(Sim.wrap(x), y - top, 0)))
		if broken[p.id] then
			part.Transparency = 1
		elseif p.kind == "Blinker" then
			part.Transparency = solid and 0.1 or 0.85
		elseif p.kind ~= "Fake" then
			part.Transparency = 0
		end
		for _, c in part:GetChildren() do
			if c:IsA("BasePart") then
				c.Transparency = part.Transparency
			end
		end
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
	local bob = math.sin(t * 3) * 0.3
	for _, pu in items do
		local part = self.items[pu.id]
		local x, y = Sim.itemPos(self.world, pu, t)
		place(part, CFrame.new(self:toWorld(x, y + bob, 0)))
		part.Transparency = taken[pu.id] and 1 or 0
		part:FindFirstChildOfClass("BillboardGui").Enabled = not taken[pu.id]
	end

	local got = localState and localState.got or {}
	for _, sp in sparks do
		local part = self.sparks[sp.id]
		local x, y = Sim.itemPos(self.world, sp, t)
		place(part, CFrame.new(self:toWorld(x, y, 0)))
		part.Transparency = got[sp.id] and 1 or 0
	end

	local sy = Sim.squallY(t)
	self.squall.CFrame = CFrame.new(self:toWorld(0, sy - 200, 3))
	self.squallCrest.CFrame = CFrame.new(self:toWorld(0, sy, 3)) * CFrame.new(0, math.sin(t * 2) * 0.4, 0)
end

function TowerView:destroy()
	self.folder:Destroy()
end

return TowerView
