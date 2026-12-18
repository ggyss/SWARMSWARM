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

	local singleUse = kind == "Crumble" or kind == "Pop"
	local depth = singleUse and 1.22 or 0.78
	local surface = kind == "Blinker" and Enum.Material.Neon or smooth
	if kind == "Fake" then
		-- The false ledge never supports a jump. Break its silhouette and
		-- stamp a pale X in the gap so it cannot read as a one-use pad.
		local span = (w - 1.26) / 2
		for _, side in {-1, 1} do
			local x = side * (half - span / 2)
			shape("Husk", hue, V(span, 0.72, 1.7), x, -0.36, 0)
			shape("Dust", glint, V(span * 0.67, 0.15, 0.09), x, -0.13, -0.87)
			shape("Warning", cream, V(1.25, 0.26, 0.13), 0, -0.5, -0.92, side * 45)
		end
	else
		shape("Undercut", shadow, V(w - 0.6, 0.78, 1.65), 0, -depth, 0)
		shape("Lip", hue, V(w, depth, 2), 0, -depth / 2, 0, 0, surface)
		shape("Dew", glint, V(w - 0.18, 0.13, 0.08), 0, -0.11, -1.01)
	end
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
	elseif singleUse then
		-- Both pads break after one landing. Keep the fault lines on the
		-- camera-facing wall, high contrast even on a narrow late-game pad.
		for _, side in { -1, 1 } do
			local function fault(x1, y1, x2, y2, thickness)
				local dx, dy = side * (x2 - x1), y2 - y1
				local length = math.sqrt(dx * dx + dy * dy)
				shape("Fault", ink, V(length + 0.09, thickness, 0.08),
					side * (w * 0.26 + (x1 + x2) / 2), (y1 + y2) / 2, -1.105,
					math.deg(math.atan2(dy, dx)))
			end
			fault(0.23, -0.14, -0.20, -0.49, 0.25)
			fault(-0.20, -0.49, 0.13, -0.72, 0.24)
			fault(0.13, -0.72, -0.25, -1.23, 0.24)
			fault(0.13, -0.72, 0.62, -0.52, 0.18)
			local x = side * w * 0.26
			if kind == "Crumble" then
				shape("Shard", shadow, V(0.53, 0.53, 0.65), x, -1.57, 0, 45)
			else
				shape("Bubble", hue, V(0.76, 0.76, 0.76), x, -1.36, -0.6, 0, smooth, true)
			end
		end
		if kind == "Pop" then
			for _, angle in {0, 60, -60} do
				shape("Burst", cream, V(0.22, 1.02, 0.12), 0, -0.66, -1.1, angle)
			end
		end
	elseif kind == "Mud" then
		for i = -1, 1 do
			shape("Drip", hue, V(w * 0.2, 1.22 + ((p.id + i) % 3) * 0.39, 0.72), i * w * 0.31, -1.01, -0.69, 0, smooth, true)
		end
		shape("Gloss", glint, V(w * 0.28, 0.18, 0.13), -w * 0.18, -0.43, -1.08, 0, smooth, true)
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
