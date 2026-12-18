--!nonstrict
--[[
	Hopstorm - draws one Hopper (Client/HopperView)

	Pocket-sized cloud sprites with skin-specific crests, cream masks and
	springy little feet. All motion is cosmetic. Faces point toward -Z.

	Effects follow the cosmetics rules: trails <= 1.0 s and <= 40% opacity
	and <= 6 studs long; landing puffs <= 0.35 s; opponents drawn
	semi-transparent. "mode" = "Full" | "Lite" (reduced variant) | "Off".
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cosmetics = require(Shared.Cosmetics)
local Looks = require(Shared.Cosmetics.Looks)
local Accessories = require(script.Parent.Accessories)
local Motion = require(script.Parent.Motion)

local HopperView = {}
HopperView.__index = HopperView

local RULES = Cosmetics.Rules or {}
local TRAIL_LIFE = math.min(0.5, RULES.trailMaxLifetime or 1.0)
local TRAIL_OPACITY = RULES.trailMaxOpacity or 0.4
local TRAIL_LEN = RULES.trailMaxLengthStuds or 6
local PUFF_TIME = RULES.landingPuffMaxDuration or 0.35
local REDUCED = RULES.reducedVariant or { maxOpacity = 0.25, durationScale = 0.5 }

local function ball(parent, size, color, name)
	local p = Instance.new("Part")
	p.Name = name or "Ball"
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.one * size
	p.Color = color
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end

local V = Vector3.new
local cream = Color3.fromHex("#FFF6E4")
local blush = Color3.fromHex("#FF7184")
local snow = Color3.fromHex("#FFFEF7")
-- Eye width, height, smile width and height. The eye centres stay fixed
-- so the same blink and jump animation works across the collection.
local moods = {
	joy = {0.385, 0.54, 0.41, 0.28},
	awed = {0.45, 0.53, 0.21, 0.24},
	chill = {0.34, 0.36, 0.31, 0.14},
	bold = {0.36, 0.46, 0.48, 0.23},
}
local expressions = {
	hop_crystal = moods.bold, hop_jelly = moods.awed,
	hop_pip = moods.awed, hop_glim = moods.awed, hop_drizzle = moods.awed, hop_nova = moods.awed,
	hop_moss = moods.chill, hop_crumb = moods.chill, hop_vesper = moods.chill, hop_tock = moods.chill,
	hop_dynamo = moods.bold, hop_rumble = moods.bold, hop_quill = moods.bold, hop_starcrest = moods.bold,
}

local function sculpt(model, id, look, detailed)
	local function oval(name, color, x, y, z, w, h, d, tilt)
		local p = ball(model, 1, color, name)
		p.Shape = Enum.PartType.Block
		p.Size = V(w, h, d)
		p.CFrame = CFrame.new(x, y, z) * CFrame.Angles(0, 0, math.rad(tilt or 0))
		local mesh = Instance.new("SpecialMesh")
		mesh.Name = "Mesh"
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
		return p
	end

	local body = oval("Body", look.body, 0, 0, 0, 2.5, 2.18, 1.92)
	model.PrimaryPart = body
	local mood = expressions[id] or moods.joy
	local sole = look.body:Lerp(Looks.Outline, 0.43)
	local face = {eyes = {}, wings = {}, glints = {}, boots = {}, toes = {}}
	-- The darker rim holds the face together against pale skies. Reserve the
	-- extra lining and specular details for the local player and shop display.
	if detailed then
		oval("Hood", sole, 0, -0.10, -0.67, 2.23, 1.62, 0.92)
		oval("Sheen", look.body:Lerp(snow, 0.66), 0.59, 0.72, -0.54, 0.38, 0.12, 0.14, -30)
	end
	oval("Mask", cream, 0, -0.115, -0.75, 2.10, 1.49, 0.94)
	for _, side in { -1, 1 } do
		local boot = oval("Boot", sole, side * 0.54, -0.97, -0.22, 0.8, 0.46, 0.8, side * 10)
		table.insert(face.boots, boot.Mesh)
		local wing = oval("Flipper", look.body, side * 1.14, -0.28, -0.26, 0.52, 0.82, 0.59, side * 43)
		table.insert(face.wings, wing.Mesh)
		local eye = oval("Eye", Looks.Outline, side * 0.435, 0.015, -1.155, mood[1], mood[2], 0.25)
		table.insert(face.eyes, eye.Mesh)
		if detailed then
			local glint = oval("Gleam", snow, side * 0.435 + 0.053, 0.111, -1.264, 0.145, 0.155, 0.08)
			table.insert(face.glints, glint.Mesh)
			oval("Flush", blush, side * 0.70, -0.236, -1.093, 0.35, 0.18, 0.14, -side * 8)
			local toe = oval("Toe", look.accent, side * 0.56, -1.015, -0.56, 0.43, 0.18, 0.15, side * 10)
			table.insert(face.toes, toe.Mesh)
			if mood == moods.bold then
				oval("Brow", sole, side * 0.43, 0.34, -1.09, 0.30, 0.085, 0.1, side * 15)
			end
		end
		-- Keep the large silhouette cues on rivals, but skip fine detailing.
		if id == "hop_crystal" then
			local shard = oval("Shard", look.accent, side * 0.52, 1.03, 0, 0.43, 0.43, 0.36, 45)
			shard.Mesh.MeshType = Enum.MeshType.Brick
		elseif id == "hop_sun" then
			oval("Sunbeam", look.accent, side * 0.63, 1.07, 0, 0.36, 0.75, 0.39, -side * 34)
			oval("Sunbeam", look.accent, side * 1.09, 0.56, 0, 0.32, 0.68, 0.38, -side * 65)
		elseif id == "hop_jelly" then
			oval("Dollop", look.body, side * 0.32, 0.99, 0, 0.78, 0.56, 0.59)
		elseif id == "hop_budlight" or id == "hop_glim" then
			local x = id == "hop_glim" and 0.73 or 0.35
			oval("Stem", sole, side * x * 0.82, 1.04, 0, 0.13, 0.57, 0.17, -side * 24)
			oval("Lantern", look.accent, side * x, 1.29, 0, 0.44, 0.44, 0.44)
			if detailed then oval("Spark", snow, side * x + 0.05, 1.36, -0.19, 0.12, 0.12, 0.09) end
		elseif id == "hop_pip" or id == "hop_crumb" then
			local pip = id == "hop_pip"
			local x, y = side * (pip and 0.74 or 0.94), pip and 0.93 or 0.68
			oval("Bud", pip and look.body or sole, x, y, 0, 0.8, 0.78, 0.63)
			oval("Dot", look.accent, x, y + 0.04, -0.26, 0.39, 0.39, 0.16)
		elseif id == "hop_moss" or id == "hop_marmalade" then
			oval("Leaf", side == 1 and look.accent or look.body, side * 0.32, 1.15, 0, 0.42, 0.87, 0.39, -side * 57)
		elseif id == "hop_dawnwing" or id == "hop_vesper" then
			local tilt = id == "hop_vesper" and 24 or 58
			oval("Plume", look.accent, side * 0.85, 0.86, 0, 0.38, 0.96, 0.39, -side * tilt)
			oval("Pinion", look.body, side * 0.99, 0.64, -0.07, 0.33, 0.77, 0.36, -side * (tilt + 24))
		elseif id == "hop_tock" then
			oval("Windup", look.accent, side * 0.25, 1.19, 0, 0.64, 0.64, 0.4)
			oval("Keyhole", sole, side * 0.27, 1.2, -0.16, 0.26, 0.26, 0.13)
		elseif id == "hop_dynamo" then
			oval("Terminal", sole, side * 0.56, 1.05, 0, 0.33, 0.66, 0.36, -side * 10)
			oval("Cap", look.accent, side * 0.60, 1.27, 0, 0.49, 0.22, 0.4, side * 10)
		elseif id == "hop_starcrest" or id == "hop_nova" then
			local tilt = id == "hop_nova" and 45 or 0
			oval("Ray", look.accent, 0, 1.10, -0.28, 0.23, 0.91, 0.33, tilt + (side == 1 and 90 or 0))
			if id == "hop_starcrest" then
				oval("Satellite", look.accent, side * 0.61, 1.01, -0.18, 0.23, 0.34, 0.23, -side * 28)
			end
		elseif id == "hop_quill" or id == "hop_rumble" or id == "hop_drizzle" then
			local tilt = id == "hop_quill" and 41 or -side * 24
			local width = id == "hop_drizzle" and 0.74 or 0.42
			oval("Tuft", look.body, side * 0.47, 0.99, 0, width, 0.69, 0.42, tilt)
		else
			local whisk = id == "hop_whisk"
			local x = side * (whisk and 0.8 or 0.5)
			local tilt = whisk and -side * 32 or (side == 1 and -46 or 12)
			oval("Ear", look.body, x, 1, 0, whisk and 0.69 or 0.53, whisk and 0.71 or 1.07, 0.46, tilt)
			if detailed then
				oval("Lining", look.accent, x, 1.05, -0.17, 0.27, whisk and 0.35 or 0.60, 0.16, tilt)
				if whisk then oval("Whisker", sole, side * 0.99, -0.25, -0.95, 0.53, 0.07, 0.09, side * 10) end
			end
		end
	end
	if id == "hop_crystal" then
		local gem = oval("Gem", look.accent, 0, 1.13, -0.23, 0.61, 0.61, 0.4, 45)
		gem.Mesh.MeshType = Enum.MeshType.Brick
	elseif id == "hop_jelly" then
		oval("Cherry", look.accent, 0, 1.29, -0.15, 0.55, 0.55, 0.55)
	elseif id == "hop_sun" then
		oval("Sunbeam", look.accent, 0, 1.17, 0, 0.38, 0.78, 0.39)
	elseif id == "hop_quill" or id == "hop_rumble" then
		oval("Quiff", look.accent, 0, 1.16, -0.1, 0.48, 0.83, 0.48, id == "hop_quill" and 41 or 0)
	elseif id == "hop_marmalade" then
		oval("Fruit", look.body, 0, 1.21, -0.22, 0.63, 0.65, 0.59)
	elseif id == "hop_drizzle" then
		oval("Cloud", look.body, 0, 1.13, 0, 0.91, 0.83, 0.54)
	end
	face.smile = oval("Smile", Looks.Outline, 0, -0.245, -1.203, mood[3], mood[4], 0.128).Mesh
	if detailed and mood ~= moods.chill then
		face.tongue = oval("Tongue", blush, 0, -0.305, -1.255, mood[3] * 0.59, 0.105, 0.065).Mesh
	end
	return body, face
end

local rushSkins = { "hop_budlight", "hop_dawnwing", "hop_starcrest" }

-- Each wing has its own tapered wake, leaving the centre clear for
-- the equipped trail. Reuse both ribbons when the chain changes tier.
local function wingRibbon(body, side)
	local ribbon = Instance.new("Trail")
	ribbon.Name = "WindRibbon"
	ribbon.Enabled = false
	for i = 0, 1 do
		local anchor = Instance.new("Attachment")
		anchor.Position = V(side * (0.94 + 0.39 * i), -0.29, 0)
		anchor.Parent = body
		ribbon["Attachment" .. i] = anchor
	end
	ribbon.WidthScale = NumberSequence.new(1, 0)
	ribbon.Transparency = NumberSequence.new(1 - math.min(0.38, TRAIL_OPACITY), 1)
	ribbon.FaceCamera = true
	ribbon.LightEmission = 0.45
	ribbon.Parent = body
	return ribbon
end

function HopperView:setRush(chain)
	local tier = math.clamp(math.floor((chain or 0) / 5), 0, 3)
	if not self.isLocal or self.rushTier == tier then return end
	local look = tier > 0 and Looks.hopper(rushSkins[tier])
	for part, original in self.rushParts do
		local accent = part.Name == "Flipper" or part.Name == "Boot"
		if look then
			part.Color = accent and look.accent or original:Lerp(look.body, 0.38 + tier * 0.11)
		else
			part.Color = original
		end
		part.Material = look and accent and self.canAnimate and Enum.Material.Neon or Enum.Material.SmoothPlastic
	end
	if self.canAnimate then
		if look and not self.ribbons then
			self.ribbons = { wingRibbon(self.body, -1), wingRibbon(self.body, 1) }
		end
		if self.ribbons then
			for _, ribbon in self.ribbons do
				if look then
					ribbon.Color = ColorSequence.new(look.accent, look.body)
					ribbon.Lifetime = math.min(TRAIL_LIFE, 0.07 + tier * 0.045)
					ribbon.MaxLength = math.min(TRAIL_LEN, 1.5 + tier * 1.4)
				else
					ribbon:Clear()
				end
				ribbon.Enabled = tier > 0
			end
		end
		if tier > self.rushTier then
			self.puffEmitter.Color = ColorSequence.new(look.accent, look.body)
			self.puffEmitter:Emit(6 + tier * 2)
			self.puffEmitter.Color = self.puffColor
		end
	end
	self.rushTier = tier
end

-- opts: {name, title, tier, equipped, isLocal, mode, parent}
function HopperView.new(opts)
	local self = setmetatable({}, HopperView)
	local equipped = opts.equipped or {}
	local mode = opts.isLocal and "Full" or (opts.mode or "Full")
	self.mode = mode
	self.isLocal = opts.isLocal
	local hopperId = (mode == "Off") and "hop_boing" or equipped.Hopper
	local look = Looks.hopper(hopperId)

	local model = Instance.new("Model")
	model.Name = "Hopper_" .. tostring(opts.name)
	local body, face = sculpt(model, hopperId, look, opts.isLocal)
	self.body = body
	self.rushTier = 0
	self.rushParts = {}
	if opts.isLocal then
		for _, part in model:GetChildren() do
			if part == body or part.Name == "Boot" or part.Name == "Flipper" then
				self.rushParts[part] = part.Color
			end
		end
	end
	self.face = face
	self.canAnimate = not opts.reduce and mode == "Full"
	self.visible = true
	self.bounceAt = -1
	self.baseTransparency = opts.isLocal and 0 or 0.5 -- rivals are semi-transparent (rule 9.3)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.Transparency = self.baseTransparency
		end
	end

	-- trail
	local trailId = equipped.BounceTrail
	if mode ~= "Off" and trailId then
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0.5, 0, 0)
		a0.Parent = body
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(-0.5, 0, 0)
		a1.Parent = body
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = a0, a1
		local colors = Looks.effectColors(trailId)
		local opacity = TRAIL_OPACITY
		local life = TRAIL_LIFE
		if mode == "Lite" or opts.reduce then
			colors = { colors[1] }
			opacity = math.min(opacity, REDUCED.maxOpacity or 0.25)
			life *= (REDUCED.durationScale or 0.5)
		end
		trail.Color = Looks.colorSequence(colors)
		trail.Transparency = NumberSequence.new(1 - opacity, 1)
		trail.Lifetime = life
		trail.MaxLength = TRAIL_LEN
		trail.LightEmission = 0.3
		trail.FaceCamera = true
		trail.Parent = body
		self.trail = trail
	end

	-- name plate
	local bb = Instance.new("BillboardGui")
	bb.Size = opts.isLocal and UDim2.fromOffset(122, 31) or UDim2.fromOffset(94, 25)
	bb.StudsOffset = Vector3.new(0, 2.6, 0)
	bb.AlwaysOnTop = true
	bb.Enabled = not opts.isLocal
	bb.Parent = body
	local plateId = (mode ~= "Off") and equipped.NamePlate or nil
	local name = Instance.new("TextLabel")
	name.Size = UDim2.new(1, 0, 0.6, 0)
	name.BackgroundTransparency = (plateId and plateId ~= "plate_default") and 0.4 or 1
	name.BackgroundColor3 = plateId and Looks.effectColors(plateId)[1] or Color3.new(0, 0, 0)
	name.Font = Enum.Font.FredokaOne
	name.TextScaled = true
	name.TextColor3 = Color3.new(1, 1, 1)
	name.TextStrokeTransparency = 0.4
	name.Text = opts.name or ""
	name.Parent = bb
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.4, 0)
	corner.Parent = name
	local sub = Instance.new("TextLabel")
	sub.Position = UDim2.fromScale(0, 0.6)
	sub.Size = UDim2.new(1, 0, 0.4, 0)
	sub.BackgroundTransparency = 1
	sub.Font = Enum.Font.GothamBold
	sub.TextScaled = true
	sub.TextColor3 = Color3.fromHex("#FFD93D")
	sub.TextStrokeTransparency = 0.5
	local titleItem = equipped.Title and Cosmetics.get(equipped.Title)
	sub.Text = table.concat({ opts.tier or "", titleItem and titleItem.name or "" }, (opts.tier and titleItem) and " - " or "")
	sub.Parent = bb
	self.billboard = bb

	-- landing puff + poof emitters
	local puffColors = Looks.effectColors(equipped.LandingPuff)
	local poofColors = Looks.effectColors(equipped.PoofEffect)
	self.puffEmitter = self:_emitter(body, puffColors, PUFF_TIME, 12)
	self.puffColor = self.puffEmitter.Color
	self.poofEmitter = self:_emitter(body, poofColors, 0.9, 18)
	self.allowParticles = mode == "Full" and not opts.reduce

	-- shield bubble (gameplay state, always visible)
	local bubble = ball(model, 3.4, Color3.fromHex("#8FE3FF"), "Bubble")
	bubble.Material = Enum.Material.ForceField
	bubble.Transparency = 1
	self.bubble = bubble

	model.Parent = opts.parent or workspace
	self.model = model
	self.lastBounces = nil
	Motion.new(self)
	Accessories.attach(self, equipped, opts.previewTrail)
	return self
end

function HopperView:_emitter(parent, colors, life, speed)
	local pe = Instance.new("ParticleEmitter")
	pe.Enabled = false
	pe.Color = Looks.colorSequence(colors)
	pe.Lifetime = NumberRange.new(life * 0.6, life)
	pe.Speed = NumberRange.new(speed * 0.5, speed)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Size = NumberSequence.new(0.6, 0)
	pe.Transparency = NumberSequence.new(0.3, 1)
	pe.LightEmission = 0.4
	pe.Parent = parent
	return pe
end

-- pos = world Vector3, vx for facing, flags = bitfield (1 fly, 2 shield, 4 coil)
function HopperView:set(pos, vx, flags, squash)
	local steer = math.clamp((vx or 0) / 30, -1, 1)
	local lean = self.canAnimate and steer * -0.14 or 0
	self.model:PivotTo(CFrame.new(pos) * CFrame.Angles(0, -steer * 0.28, lean))

	-- Quick compression and slower rebound. Preserve the simulation centre.
	local age = os.clock() - self.bounceAt
	if self.canAnimate and (age < 0.24 or self.resetPose or squash) then
		local phase = math.clamp(age / 0.24, 0, 1)
		local s = squash or (1 - 0.16 * math.cos(phase * math.pi * 2) * (1 - phase))
		self.body.Mesh.Scale = V(1 / math.sqrt(s), s, 1)
		-- Local eyes and flippers are posed once by Motion.update below.
		if not self.motion then
			local face = self.face
			local blink = math.min(1, 0.17 + phase * 3.7)
			local spring = math.sin(phase * math.pi)
			for i, eye in face.eyes do
				eye.Scale = V(1, blink, 1)
				local side = i == 1 and -1 or 1
				face.wings[i].Offset = V(side * 0.19, 0.17, 0) * spring
			end
			face.smile.Scale = V(1, 1 + 0.35 * spring, 1)
		end
		self.resetPose = phase < 1 or squash ~= nil
	end
	local shield = flags and bit32.band(flags, 2) ~= 0
	self.bubble.Transparency = shield and 0.2 or 1
	Motion.update(self, pos, vx, flags)
	Accessories.update(self, pos, vx)
end

function HopperView:puff()
	self.bounceAt = os.clock()
	-- The first interpolated frame can still be descending on contact.
	if self.motion then
		self.motion.y = nil
		self.motion.speed = 0
	end
	if self.allowParticles then
		self.puffEmitter:Emit(8)
	end
end

function HopperView:poof()
	if self.allowParticles then
		self.poofEmitter:Emit(24)
	end
end

function HopperView:setVisible(on: boolean)
	if self.visible == on then return end
	self.visible = on
	if not on then self:setRush(0) end
	if not on then self.bubble.Transparency = 1 end
	if self.trail then
		self.trail.Enabled = on
		if not on then self.trail:Clear() end
	end
	if not on and self.motion then
		self.motion.y, self.motion.speed, self.motion.look = nil, 0, 0
	end
	for _, p in self.model:GetDescendants() do
		if p:IsA("BasePart") and p.Name ~= "Bubble" then
			p.Transparency = on and self.baseTransparency or 1
		end
	end
	self.billboard.Enabled = on and not self.isLocal
end

function HopperView:destroy()
	self:setRush(0)
	if self.trail then
		self.trail.Enabled = false
		self.trail:Clear()
	end
	self.billboard.Enabled = false
	local m = self.model
	Debris:AddItem(m, 1)
	self.model = nil
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.Transparency = 1
		end
	end
end

return HopperView
