--!nonstrict
-- Original vector badges. The same gold bezel marks every power-up. Only
-- the invisible anchor moves, so these stay aligned with the sampled platform.
local Art = {}
local C = Color3.fromHex
local ink, paper, gold = C("211B44"), C("FFFAE3"), C("FFCF50")
local coral, mint, blue, pink = C("FF694F"), C("5DEDB9"), C("62D6FF"), C("FF90CC")

-- Coordinates use a 100 x 100 design grid, measured from the top left.
local function brush(gui)
	local depth = 0
	return function(color, x, y, w, h, angle, radius)
		depth += 1
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(x / 100, y / 100)
		f.Size = UDim2.fromScale(w / 100, h / 100)
		f.Rotation = angle or 0
		f.BackgroundColor3 = color
		f.ZIndex = depth
		if radius then
			Instance.new("UICorner", f).CornerRadius = UDim.new(radius, 0)
		end
		f.Parent = gui
		return f
	end
end

local icons = {}

function icons.CoilBoots(p)
	-- Ski boot with a zig-zag spring and an oversized sole.
	p(mint, 43, 35, 26, 27, 0, 0.15)
	p(mint, 52, 49, 46, 17, 0, 0.45)
	p(paper, 42, 25, 32, 8, 0, 0.4)
	p(gold, 50, 64, 31, 6, -18, 0.5)
	p(gold, 50, 71, 31, 6, 18, 0.5)
	p(paper, 50, 79, 32, 6, 0, 0.5)
end

function icons.PuffCopter(p)
	p(gold, 50, 40, 7, 27)
	p(coral, 50, 30, 50, 9, -8, 0.5)
	p(paper, 50, 30, 11, 11, 0, 0.5)
	p(blue, 50, 59, 59, 30, 0, 0.5)
	p(paper, 50, 53, 24, 24, 0, 0.5)
	p(paper, 50, 58, 49, 21, 0, 0.5)
	for _, x in {43, 57} do p(ink, x, 58, 5, 9, 0, 0.5) end
end

function icons.RocketPack(p)
	p(gold, 33, 68, 13, 23, 40, 0.5)
	p(coral, 45, 54, 52, 18, -50, 0.3)
	p(coral, 39, 48, 26, 18, -36)
	p(coral, 54, 61, 18, 26, -36)
	p(paper, 53, 46, 27, 57, 40, 0.5)
	p(coral, 67, 29, 18, 16, 40, 0.45)
	p(ink, 54, 45, 17, 17, 0, 0.5)
	p(blue, 54, 45, 10, 10, 0, 0.5)
end

function icons.BubbleShield(p)
	p(blue, 50, 50, 62, 62, 0, 0.5)
	p(C("4361B8"), 50, 50, 52, 52, 0, 0.5)
	p(paper, 50, 53, 25, 25, 45, 0.18)
	p(paper, 50, 44, 33, 18, 0, 0.2)
	p(mint, 50, 49, 12, 12, 45)
	p(paper, 31, 31, 16, 6, -45, 0.5)
end

function icons.Featherfall(p)
	p(pink, 53, 47, 31, 61, 37, 0.5)
	p(ink, 33, 44, 15, 5, 20)
	p(ink, 61, 60, 15, 5, -8)
	p(paper, 45, 56, 6, 57, 37, 0.5)
end

function icons.MagnetCharm(p)
	p(coral, 50, 53, 52, 52, 0, 0.5)
	p(coral, 50, 43, 52, 25)
	p(ink, 50, 51, 22, 22, 0, 0.5)
	p(ink, 50, 39, 22, 27)
	for _, x in {31, 69} do p(paper, x, 32, 16, 13, 0, 0.12) end
	p(gold, 50, 42, 9, 9, 45)
end

function Art.attach(anchor, kind)
	local spark = kind == "Spark"
	anchor.Transparency = 1
	local gui = Instance.new("BillboardGui")
	gui.Name = "Badge"
	gui.LightInfluence = 0
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Global
	-- Stud sizing plus a small pixel allowance for narrow portrait screens.
	local size, pad = spark and 1.22 or 3.1, spark and 3 or 9
	gui.Size = UDim2.new(size, pad, size, pad)
	local paint = brush(gui)
	if spark then
		paint(ink, 50, 50, 68, 68, 45)
		paint(blue, 50, 50, 52, 52, 45)
		paint(paper, 45, 44, 27, 27, 45)
	else
		paint(ink, 50, 50, 100, 100, 0, 0.5)
		local bezel = paint(gold, 50, 50, 91, 91, 0, 0.5)
		local shine = Instance.new("UIGradient")
		shine.Color = ColorSequence.new(paper, C("FF8437"))
		shine.Rotation = 68
		shine.Parent = bezel
		paint(ink, 50, 50, 77, 77, 0, 0.5)
		local render = icons[kind]
		if render then render(paint) else paint(paper, 50, 50, 29, 29, 45) end
	end
	gui.Parent = anchor
	return anchor
end

return Art
