--!nonstrict
-- Session-only personal bests. The replay is a local visual reference;
-- only the results packet decides which completed run to keep.
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config)
local Ghost = {}
local WIDTH = Config.Physics.PlayWidth
local RATE = Config.TickRate
local STRIDE = math.max(1, math.round(RATE / 10))
local records = {}
local seed, recording, rival, model
local cursor = 1
local reduced = false

local function sprite()
	local m = Instance.new("Model")
	m.Name = "PersonalBest"
	local function oval(name, size, offset, color, transparency)
		local part = Instance.new("Part")
		part.Name = name
		part.Shape = Enum.PartType.Ball
		part.Material = Enum.Material.SmoothPlastic
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
		part.Color = color
		part.Transparency = transparency
		part.Size = size
		part.Position = offset
		part.Parent = m
		return part
	end
	local cyan = Color3.fromRGB(147, 245, 255)
	local ice = Color3.fromRGB(235, 255, 255)
	local body = oval("Echo", Vector3.new(2.25, 2.1, 1.7), Vector3.zero, cyan, 0.62)
	m.PrimaryPart = body
	for _, side in { -1, 1 } do
		oval("Ear", Vector3.new(0.56, 0.94, 0.5), Vector3.new(side * 0.58, 0.98, 0), cyan, 0.64)
		oval("Eye", Vector3.new(0.22, 0.44, 0.16), Vector3.new(side * 0.36, 0.08, -0.82), ice, 0.2)
	end
	local badge = Instance.new("BillboardGui")
	badge.Size = UDim2.fromOffset(86, 18)
	badge.StudsOffset = Vector3.new(0, 2.05, 0)
	badge.Parent = body
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = "YOUR BEST"
	label.TextColor3 = ice
	label.TextStrokeColor3 = Color3.fromRGB(29, 61, 92)
	label.TextStrokeTransparency = 0.25
	label.Font = Enum.Font.GothamBold
	label.TextSize = 11
	label.Parent = badge
	return m
end

local function hide()
	if model and model.Parent then
		model.Parent = nil
	end
end

function Ghost.clear()
	if model then
		model:Destroy()
	end
	seed, recording, rival, model = nil, nil, nil, nil
	cursor = 1
end

function Ghost.setSettings(settings)
	reduced = settings and settings.ReduceEffects == true
	if reduced then
		hide()
	end
end

function Ghost.begin(newSeed, _view, settings)
	Ghost.clear()
	Ghost.setSettings(settings)
	seed = newSeed
	rival = records[newSeed]
	recording = {}
end

function Ghost.bestHeight()
	local best = records[seed]
	return best and best.height
end

function Ghost.finish(resultSeed, confirmedHeightM)
	if seed == nil or seed ~= resultSeed or not recording then
		return
	end
	if #recording >= 6 and type(confirmedHeightM) == "number" and confirmedHeightM > 0
		and (not rival or confirmedHeightM > rival.height) then
		records[seed] = { height = confirmedHeightM, points = recording }
	end
	recording = nil
	hide()
end

function Ghost.update(t, state, view)
	if not recording or not state or not state.alive or t <= 0 then
		hide()
		return
	end
	-- Flat tick/x/y triples keep allocation low. Store actual simulation ticks,
	-- so an occasional slow render frame never shifts the rest of the trace.
	local n = #recording
	if n == 0 or state.tick >= recording[n - 2] + STRIDE then
		recording[n + 1] = state.tick
		recording[n + 2] = state.x
		recording[n + 3] = state.y
	end
	if reduced or not rival then
		return
	end
	local points = rival.points
	local tickNow = t * RATE
	while cursor > 1 and points[cursor] > tickNow do
		cursor -= 3
	end
	while cursor + 3 <= #points and points[cursor + 3] <= tickNow do
		cursor += 3
	end
	if tickNow < points[cursor] or cursor + 3 > #points then
		hide()
		return
	end
	local span = points[cursor + 3] - points[cursor]
	local x, y = points[cursor + 1], points[cursor + 2]
	local dy = points[cursor + 5] - y
	-- Don't invent a path across a stall or a Featherfall rescue.
	if span > RATE * 0.35 or math.abs(dy) > span / RATE * 110 + 1 then
		hide()
		return
	end
	local alpha = (tickNow - points[cursor]) / span
	local half = WIDTH / 2
	local dx = (points[cursor + 4] - x + half) % WIDTH - half
	x = (x + dx * alpha + half) % WIDTH - half
	y += dy * alpha
	-- Keep the player's silhouette clear when both runs take the same route.
	if math.abs(y - state.camY) > 52 or (x - state.x)^2 + (y - state.y)^2 < 6.25 then
		hide()
		return
	end
	if not model then
		model = sprite()
	end
	model:PivotTo(CFrame.new(view:toWorld(x, y, -0.6)))
	if not model.Parent then
		model.Parent = workspace
	end
end

return Ghost
