--!nonstrict
-- Local costume geometry. Everything follows HopperView's existing pivot,
-- visibility and lifetime. Only the player's own costume needs articulation.
local Looks = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Cosmetics.Looks)
local Accessories = {}
local V, C, R = Vector3.new, CFrame.new, CFrame.Angles
local pearl = Color3.fromHex("#FFF9E4")

local function piece(view, name, color, size, cf, flat)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.Material = Enum.Material.SmoothPlastic
	p.Color = color
	p.Transparency = view.baseTransparency
	p.Size = size
	p.CFrame = view.body.CFrame * cf
	if not flat then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end
	p.Parent = view.model
	return p
end

local function headwear(view, id)
	local colors = Looks.effectColors(id)
	local base, jewel = colors[1], colors[2]
	if id == "hat_reed" then
		local center = C(0, 0.94, 0) * R(0.06, 0, -0.10)
		piece(view, "LilyRim", jewel, V(3.34, 0.16, 2.8), center)
		local tiers = view.isLocal and 6 or 3
		for i = 0, tiers - 1 do
			local t = i / tiers
			local tint = base:Lerp(pearl, t * 0.34)
			piece(view, "WovenReeds", tint, V(3.32 - 2.74*t, 1.34/tiers + 0.1, 2.79 - 2.3*t),
				center * C(0, 0.09 + 0.68*t, 0))
		end
		piece(view, "LilyHeart", jewel, V(0.43, 0.3, 0.43), center * C(0, 0.76, 0))
		local pin = center * C(1.34, 0.04, -0.72) * R(0, 0, 0.10)
		piece(view, "ReedCord", jewel, V(0.06, 0.48, 0.06), pin * C(0, -0.23, 0), true)
		piece(view, "DewBell", jewel, V(0.23, 0.29, 0.23), pin * C(0, -0.5, 0))
		if view.isLocal then
			for i = -1, 1 do
				piece(view, "WaterLily", pearl, V(0.18, 0.44, 0.19),
					pin * R(0, 0, i * 0.82) * C(0, 0.17, 0))
			end
		end
	elseif id == "hat_halo" then
		local center = C(0, 1.71, 0) * R(-0.19, 0, -0.08)
		local n = view.isLocal and 14 or 8
		local width = 1.52 * math.tan(math.pi / n) + 0.02
		for i = 1, n do
			local cf = center * R(0, i * 2 * math.pi / n, 0) * C(0, 0, -0.76)
			piece(view, "Sunring", i % 2 == 0 and base or base:Lerp(jewel, 0.32),
				V(width, 0.105, 0.105), cf, true)
		end
		piece(view, "Daystar", jewel, V(0.22, 0.22, 0.16), center * C(0, 0, -0.78) * R(0, 0, math.pi/4), true)
	elseif id == "hat_crown" then
		local center = C(0, 1.01, -0.43) * R(0, 0, -0.12)
		piece(view, "Circlet", base, V(1.19, 0.36, 0.68), center)
		for i = -1, 1 do
			local cf = center * C(i * 0.4, 0.19, 0) * R(0, 0, -i * 0.38)
			local h = i == 0 and 0.78 or 0.56
			piece(view, "CrownPoint", base, V(0.38, h, 0.42), cf)
			if view.isLocal then
				piece(view, "CrownPearl", pearl, V(0.16, 0.16, 0.16), cf * C(0, h/2, 0))
			end
		end
		piece(view, "Ruby", jewel, V(0.24, 0.24, 0.13), center * C(0, 0.09, -0.32) * R(0, 0, math.pi/4), true)
	end
end

local function panel(view, pivot, side)
	local rest = {}
	if view.canAnimate and view.isLocal then
		table.insert(view.costume, {pivot = pivot, parts = rest, side = side})
	end
	return function(name, color, size, offset, flat)
		local p = piece(view, name, color, size, pivot * offset, flat)
		rest[p] = offset
	end
end

local function wings(view, id)
	if id ~= "wings_ember" and id ~= "wings_fairy" and id ~= "wings_eclipse" then return end
	local colors = Looks.effectColors(id)
	local ember = id == "wings_ember"
	for _, side in {-1, 1} do
		local add = panel(view, C(side * 0.88, 0, 0.32), side)
		if id == "wings_eclipse" then
			-- Sweep the feathers around an open crescent of sky.
			add("Umbra", colors[1], V(1.68, 0.61, 0.31), C(side * 0.57, -0.03, 0) * R(0, 0, side * 0.17))
			add("Arc", colors[1], V(0.58, 1.29, 0.26), C(side * 1.18, 0.44, 0) * R(0, 0, -side * 0.41))
			add("Horn", colors[1], V(0.34, 0.96, 0.22), C(side * 1.33, 1.02, 0) * R(0, 0, side * 0.22))
			local tip = C(side * 1.24, 1.43, 0)
			add("NorthStar", colors[2], V(0.23, 0.23, 0.15), tip * R(0, 0, math.pi/4), true)
			if view.isLocal then
				add("StarRay", pearl, V(0.085, 0.52, 0.09), tip * C(0, 0, -0.08))
				add("MoonDust", colors[2], V(0.15, 0.15, 0.1), C(side * 0.84, 0.7, 0))
				add("Penumbra", colors[1]:Lerp(Color3.fromHex("#A781FF"), 0.58),
					V(0.24, 1.16, 0.14), C(side * 0.89, 0.16, -0.15) * R(0, 0, -side * 1.04))
			end
			continue
		end
		local angle = ember and 0.55 or 0.83
		local tip = C(side * 0.76, 0.48, 0) * R(0, 0, -side * angle)
		add("Pinion", colors[1], V(ember and 0.52 or 0.8, 1.84, 0.29), tip)
		add("Fan", colors[2], V(0.51, 1.32, 0.25), C(side * 0.61, -0.09, 0.03) * R(0, 0, -side * 1.65))
		if view.isLocal then
			add("Inlay", colors[2]:Lerp(pearl, 0.35), V(0.25, 1.15, 0.12), tip * C(0, -0.05, -0.12))
			add("Dew", pearl, V(0.18, 0.18, 0.11), tip * C(0, 0.68, -0.11))
			if ember then
				add("Flame", colors[1], V(0.29, 1.1, 0.22), C(side * 0.98, 0.26, 0.08) * R(0, 0, -side * 1.28))
			end
		end
	end
end

local function cape(view, id)
	if id ~= "cape_night" and id ~= "cape_sun" and id ~= "cape_blossom" then return end
	local colors = Looks.effectColors(id)
	local add = panel(view, C(0, -0.22, 0.69))
	if id == "cape_blossom" then
		add("PetalCape", colors[1], V(2.94, 1.16, 0.36), C(0, -0.35, 0.15))
		for _, side in {-1, 1} do
			local edge = C(side * 1.21, -0.41, 0) * R(0, 0, side * 0.83)
			add("Scallop", colors[2], V(0.83, 1.35, 0.24), edge)
			add("Petal", colors[1], V(0.76, 1.23, 0.29), edge * C(0, 0.07, -0.04))
			add("SilkTail", colors[1], V(0.28, 0.97, 0.16), C(side * 1.19, -0.75, 0.15) * R(0, 0, side * 0.56))
			if view.isLocal then
				add("SilkTip", colors[2], V(0.18, 0.18, 0.14), C(side * 1.43, -1.13, 0.12) * R(0, 0, math.pi/4), true)
				piece(view, "BowLoop", colors[1], V(0.48, 0.3, 0.2), C(side * 0.23, -0.8, -1) * R(0, 0, side * 0.26))
			end
		end
		piece(view, "BowKnot", colors[2], V(0.26, 0.26, 0.26), C(0, -0.8, -1.08))
		return
	end
	add("Mantle", colors[1], V(2.38, 1.28, 0.42), C(0, -0.42, 0.2))
	for _, side in {-1, 1} do
		local fold = C(side * 0.99, -0.55, 0.09) * R(-0.28, 0, side * 0.58)
		add("Hem", colors[2], V(0.84, 1.89, 0.27), fold)
		add("Fold", colors[1], V(0.79, 1.8, 0.32), fold * C(0, 0.11, -0.04))
		if view.isLocal then
			add("Embroidery", colors[2], V(0.2, 0.2, 0.08), fold * C(0, -0.49, -0.19) * R(0, 0, math.pi/4), true)
		end
	end
	piece(view, "Clasp", colors[2], V(0.36, 0.31, 0.22), C(0, -0.8, -0.98))
end

-- Width along the ribbon, from the hopper to the fading end. One Trail
-- per look, including the scalloped and dashed designs. No new emitters.
local profiles = {
	trail_breeze_line = {0.53, 0.42, 0.26, 0},
	trail_opal = {0.65, 1, 0.34, 0.5, 0},
	trail_sunray = {1.15, 0},
	trail_dandelion_fluff = {0.29, 0.37, 0.58, 0.91, 0.77, 0},
	trail_confetti_ribbon = {0.9, 0.15, 0.79, 0.09, 0.64, 0.07, 0.47, 0},
	trail_bubble_stream = {0.1, 1, 0.1, 0.78, 0.08, 0.5, 0},
	trail_paper_planes = {0.17, 1.1, 0, 0.13, 0.79, 0},
	trail_music_notes = {0.8, 0.22, 0.22, 0.94, 0.16, 0.16, 0.54, 0},
	trail_stardust = {0.5, 0.11, 0.88, 0.09, 0.36, 0.08, 0.56, 0},
	trail_rainbow_arc = {0.91, 1, 1, 0.95, 0.68, 0},
	trail_pixel_squares = {0.93, 0.93, 0.03, 0.03, 0.76, 0.76, 0.02, 0.02, 0.5, 0.5, 0},
	trail_leaf_swirl = {0.14, 0.84, 0.57, 0, 0.64, 0.38, 0},
	trail_ink_drip = {0.85, 0.24, 0.17, 0.2, 0.71, 0.69, 0},
	trail_comet_tail = {1.1, 0.73, 0.43, 0.21, 0.09, 0},
}

local function trailStyle(view, id, preview)
	local trail = view.body:FindFirstChildOfClass("Trail")
	if not trail then return end
	local widths = profiles[id]
	if widths and view.canAnimate then
		local keypoints = {}
		for i, width in widths do
			keypoints[i] = NumberSequenceKeypoint.new((i-1)/(#widths-1), width)
		end
		trail.WidthScale = NumberSequence.new(keypoints)
	elseif not view.canAnimate then
		trail.WidthScale = NumberSequence.new(0.62, 0)
	end
	-- Show every colour stop, including intermediate rainbow bands, as a
	-- static ribbon below the longest cape. No particle motion in previews.
	if preview then
		local colors = Looks.effectColors(id)
		local segments = 12
		for i = 0, segments do
			local t = i / segments
			local k = t * (#colors - 1)
			local a = math.floor(k) + 1
			local color = colors[a]:Lerp(colors[a+1] or colors[a], k % 1)
			local width = 0.65
			if widths then
				local w = t * (#widths - 1)
				local j = math.floor(w) + 1
				width = widths[j] + ((widths[j+1] or widths[j]) - widths[j]) * (w % 1)
			end
			local cf = C((t - 0.5) * 2.8, -1.98, -0.45)
			piece(view, "Swatch", color, V(0.21, 0.09 + width * 0.35, 0.1), cf, true)
		end
	end
end

function Accessories.attach(view, equipped, previewTrail)
	if view.mode == "Off" then return end
	view.costume = {}
	headwear(view, equipped.Headwear)
	wings(view, equipped.Wings)
	cape(view, equipped.Cape)
	trailStyle(view, equipped.BounceTrail, previewTrail)
end

function Accessories.update(view, _pos, vx)
	if not view.costume or #view.costume == 0 or not view.visible then return end
	local age = os.clock() - view.bounceAt
	local beat = math.sin(math.clamp(age / 0.42, 0, 1) * math.pi)
	local steer = math.clamp((vx or 0) / 30, -1, 1)
	for _, group in view.costume do
		local side = group.side
		local turn = if side then R(0, -side * beat * 0.4, side * beat * 0.24)
			else R(-beat * 0.46, 0, -steer * 0.28)
		local pivot = view.body.CFrame * group.pivot * turn
		for part, offset in group.parts do
			part.CFrame = pivot * offset
		end
	end
end

return Accessories
