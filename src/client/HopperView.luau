--!nonstrict
--[[
	Hopstorm - draws one Hopper (Client/HopperView)

	Placeholder art: sphere body + eyes + accent belly, coloured by the
	equipped Hopper skin. Visual-only: the hitbox is the shared simulation
	sphere, and the visual never exceeds hitbox + 0.4 studs.

	Effects follow the cosmetics rules: trails <= 1.0 s and <= 40% opacity
	and <= 6 studs long; landing puffs <= 0.35 s; opponents drawn
	semi-transparent. "mode" = "Full" | "Lite" (reduced variant) | "Off".
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Debris = game:GetService("Debris")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cosmetics = require(Shared.Cosmetics)
local Looks = require(Shared.Cosmetics.Looks)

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
	local body = ball(model, look.radius * 2, look.body, "Body")
	model.PrimaryPart = body
	local belly = ball(model, look.radius * 1.2, look.accent, "Belly")
	local eyes = {}
	for _, sx in { -1, 1 } do
		local eye = ball(model, 0.55, Color3.new(1, 1, 1), "Eye")
		local pupil = ball(model, 0.3, Looks.Outline, "Pupil")
		table.insert(eyes, { eye, pupil, sx })
	end
	self.parts = { body = body, belly = belly, eyes = eyes }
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
		a0.Position = Vector3.new(0, 0.5, 0)
		a0.Parent = body
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, -0.5, 0)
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
	end

	-- name plate
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(160, 40)
	bb.StudsOffset = Vector3.new(0, 2.6, 0)
	bb.AlwaysOnTop = true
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
	local facing = (vx or 0) < -0.5 and -1 or ((vx or 0) > 0.5 and 1 or 0)
	local body = self.parts.body
	local s = squash or 1
	body.CFrame = CFrame.new(pos)
	self.parts.belly.CFrame = CFrame.new(pos + Vector3.new(facing * 0.2, -0.35, -0.6))
	for _, e in self.parts.eyes do
		local eye, pupil, sx = e[1], e[2], e[3]
		local ep = pos + Vector3.new(sx * 0.45 + facing * 0.25, 0.35 * s, -1.05)
		eye.CFrame = CFrame.new(ep)
		pupil.CFrame = CFrame.new(ep + Vector3.new(facing * 0.1, 0, -0.2))
	end
	local shield = flags and bit32.band(flags, 2) ~= 0
	self.bubble.CFrame = CFrame.new(pos)
	self.bubble.Transparency = shield and 0.2 or 1
end

function HopperView:puff()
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
	for _, p in self.model:GetDescendants() do
		if p:IsA("BasePart") and p.Name ~= "Bubble" then
			p.Transparency = on and self.baseTransparency or 1
		end
	end
	self.billboard.Enabled = on
end

function HopperView:destroy()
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
