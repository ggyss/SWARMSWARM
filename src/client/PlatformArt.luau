--!nonstrict
-- Each island is built once in local space. Its pivot is the exact landing plane.
-- Keep the lip and silhouette readable even with colour perception differences.
local PlatformArt = {}
local V = Vector3.new
local ink = Color3.fromHex("#292244")
local cream = Color3.fromHex("#FFFADE")
local smooth = Enum.Material.SmoothPlastic

function PlatformArt.new(parent, p, hue)
	local model = Instance.new("Model")
	model.Name = "P" .. p.id
	model.WorldPivot = CFrame.identity
	local w, kind = p.w, p.kind
	local half = w / 2
	local shadow = hue:Lerp(ink, 0.52)
	local glint = hue:Lerp(cream, 0.64)
	local function shape(name, color, size, x, y, z, angle, material, oval)
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
		part.Material = material or smooth
		part.Color = color
		part.Size = size
		part.CFrame = CFrame.new(x, y, z) * CFrame.Angles(0, 0, math.rad(angle or 0))
		if oval then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = part
		end
		part.Parent = model
	end

	local fragile = kind == "Crumble" or kind == "Fake"
	local surface = fragile and Enum.Material.Slate or kind == "Blinker" and Enum.Material.Neon or smooth
	shape("Undercut", shadow, V(w - 0.6, 0.78, 1.65), 0, -0.78, 0)
	shape("Lip", hue, V(w, 0.78, 2), 0, -0.39, 0, 0, surface)
	shape("Dew", glint, V(w - 0.18, 0.13, 0.08), 0, -0.11, -1.01)
	if kind == "Leaf" or kind == "Lift" then
		-- Hanging scallops, with a pair of folded leaves on alternating sides.
		for i = -1, 1 do
			shape("Scallop", hue, V(w * 0.32, i == 0 and 1.16 or 0.91, 0.4), i * w * 0.31, -0.55, -0.85, 0, smooth, true)
		end
		local x = (p.id % 2 == 0 and -1 or 1) * w * 0.23
		for _, side in { -1, 1 } do
			shape("Leaf", glint, V(0.37, 0.77, 0.15), x + side * 0.27, -0.56, -1.09, -side * 55, smooth, true)
			if kind == "Lift" then
				local edge = side * (half - 0.4)
				shape("Post", shadow, V(0.26, 1.68, 0.32), edge, 0.29, 0)
				shape("Knot", cream, V(0.47, 0.38, 0.46), edge, 0.85, 0)
			end
		end
	elseif fragile then
		for _, side in { -1, 1 } do
			local x = side * w * 0.25
			shape("Fault", ink, V(0.18, 0.58, 0.1), x, -0.25, -1.06, side * 33)
			shape("Fault", ink, V(0.18, 0.46, 0.1), x - side * 0.06, -0.63, -1.06, -side * 28)
			shape("Shard", shadow, V(0.47, 0.47, 0.65), x, -1.16, 0, 45)
		end
	elseif kind == "Mud" then
		for i = -1, 1 do
			shape("Drip", hue, V(w * 0.2, 1.22 + ((p.id + i) % 3) * 0.39, 0.72), i * w * 0.31, -1.01, -0.69, 0, smooth, true)
		end
		shape("Gloss", glint, V(w * 0.28, 0.18, 0.13), -w * 0.18, -0.43, -1.08, 0, smooth, true)
	elseif kind == "Pop" then
		for _, angle in {0, 60, -60} do
			shape("Burst", cream, V(0.21, 1.12, 0.12), 0, -0.59, -1.1, angle)
		end
		for _, side in {-1,1} do
			shape("Bubble", hue, V(0.7,0.7,0.7), side*w*0.28,-0.94,-0.6,0,smooth,true)
		end
	elseif kind == "Blinker" then
		for i = -1, 1 do
			shape("Pulse", ink, V(0.43, 0.43, 0.11), i * 0.84, -0.48, -1.04, 45)
		end
	elseif kind == "Springpad" or kind == "Drifter" then
		for _, side in { -1, 1 } do
			if kind == "Springpad" then
				shape("Launch", ink, V(0.84, 0.23, 0.12), side * 0.31, -0.47, -1.04, -side * 32)
				shape("Spring", cream, V(2.3, 0.17, 0.75), 0, -1.28 + side * 0.19, -0.6, 8)
			else
				for _, arm in { -1, 1 } do
					shape("Arrow", cream, V(0.62, 0.19, 0.11), side * (half - 0.64), -0.45 + arm * 0.17, -1.04, -side * arm * 38)
				end
			end
		end
	end
	model.Parent = parent
	return model
end

function PlatformArt.place(model, position, alpha)
	if model:GetPivot().Position ~= position then
		model:PivotTo(CFrame.new(position))
	end
	if (model:GetAttribute("Fade") or 0) ~= alpha then
		model:SetAttribute("Fade", alpha)
		for _, part in model:GetChildren() do
			part.Transparency = alpha
		end
	end
end

return PlatformArt
