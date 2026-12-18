--!nonstrict
--[[
	Hopstorm - the brainrot layer (Client/Brainrot)

	Loud, silly, presentation-only hype: Gus the Gust's callouts, combo
	meter, Lord Drizzlebottom's near-miss lines, milestones, screen shake,
	confetti, Honk Week honks and the Rainbow Squall. Nothing here touches
	the simulation, inputs or results.

	Reduce Effects (Settings) turns off shake, flashes and confetti and
	shrinks the text, for comfort and photosensitivity.

	Layout: callouts sit upper-middle; the competitive highlight banners own
	the left side under the height counter, so the two never overlap.
	Lines and tuning: Shared/Retention/RetentionConfig.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local RC = require(Shared.Retention.RetentionConfig)

local V = RC.Voice
local player = Players.LocalPlayer

local Brainrot = {}

local gui, calloutHolder, comboLabel, vignette, confettiLayer
local reduce = false
local mods = {}
local shake = 0 -- current shake strength (studs)

local race = {
	combo = 0,
	lastPlat = nil,
	lastBounceAt = 0,
	nextComboLine = 1,
	milestone = 0,
	lastNearMiss = 0,
}

local PALETTE = {
	Color3.fromHex("#FFD93D"),
	Color3.fromHex("#FF6F61"),
	Color3.fromHex("#4DA3FF"),
	Color3.fromHex("#9EE6CF"),
	Color3.fromHex("#B8A1FF"),
	Color3.fromHex("#FF9F45"),
}

local function pick(list)
	if type(list) ~= "table" then
		return list
	end
	return list[math.random(1, #list)]
end

local function make(className, props)
	local o = Instance.new(className)
	for k, v in props do
		if k ~= "Parent" then
			o[k] = v
		end
	end
	o.Parent = props.Parent
	return o
end

--------------------------------------------------------------------------
-- sound (silent until original audio is uploaded into RetentionConfig)
--------------------------------------------------------------------------
local soundCache = {}
local function play(name, pitch)
	local id = V.sounds[name]
	if not id or id == "" then
		return
	end
	local s = soundCache[name]
	if not s then
		s = make("Sound", { Name = "Brainrot_" .. name, SoundId = id, Volume = 0.6, Parent = SoundService })
		soundCache[name] = s
	end
	s.PlaybackSpeed = pitch or 1
	SoundService:PlayLocalSound(s)
end

--------------------------------------------------------------------------
-- building blocks
--------------------------------------------------------------------------
function Brainrot.init()
	gui = make("ScreenGui", {
		Name = "HopstormBrainrot",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 5,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	})
	calloutHolder = make("Frame", {
		Name = "Callouts",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.16),
		Size = UDim2.new(0.6, 0, 0.3, 0),
		Parent = gui,
	})
	make("UIListLayout", {
		Parent = calloutHolder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Top,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 4),
	})
	comboLabel = make("TextLabel", {
		Name = "Combo",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.86),
		Size = UDim2.fromOffset(320, 60),
		Font = Enum.Font.FredokaOne,
		TextScaled = true,
		TextColor3 = PALETTE[1],
		TextStrokeTransparency = 0,
		Text = "",
		Visible = false,
		Parent = gui,
	})
	vignette = make("Frame", {
		Name = "Vignette",
		BackgroundColor3 = Color3.fromHex("#FF4B4B"),
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 0,
		Parent = gui,
	})
	confettiLayer = make("Frame", { Name = "Confetti", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = gui })

	-- screen shake runs after RaceClient's camera
	RunService:BindToRenderStep("HopstormBrainrotShake", Enum.RenderPriority.Camera.Value + 5, function(dt)
		if shake <= 0.01 then
			shake = 0
			return
		end
		local cam = workspace.CurrentCamera
		if cam.CameraType == Enum.CameraType.Scriptable then
			local r = Random.new()
			cam.CFrame *= CFrame.new(r:NextNumber(-1, 1) * shake, r:NextNumber(-1, 1) * shake, 0)
		end
		shake *= math.exp(-dt * 9)
	end)
end

function Brainrot.setProfile(p)
	if not p then
		return
	end
	reduce = p.Settings and p.Settings.ReduceEffects == true
	mods = (p.Retention and p.Retention.event and p.Retention.event.mods) or {}
end

function Brainrot.setReduceEffects(on: boolean)
	reduce = on
end

function Brainrot.shake(amount)
	if not reduce then
		shake = math.max(shake, amount)
	end
end

function Brainrot.confetti(count)
	if reduce or not confettiLayer then
		return
	end
	for _ = 1, count or 40 do
		local x = math.random()
		local piece = make("Frame", {
			BackgroundColor3 = PALETTE[math.random(1, #PALETTE)],
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(math.random(6, 12), math.random(10, 18)),
			Position = UDim2.fromScale(x, -0.05),
			Rotation = math.random(0, 360),
			Parent = confettiLayer,
		})
		local t = 1.2 + math.random() * 1.2
		TweenService:Create(piece, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = UDim2.fromScale(x + (math.random() - 0.5) * 0.3, 1.05),
			Rotation = piece.Rotation + math.random(-540, 540),
		}):Play()
		task.delay(t, function()
			piece:Destroy()
		end)
	end
end

local order = 0
-- opts: color, size (px), seconds, shake, sound, pitch, confetti, voice ("gus" | "drizzle" | "honk")
function Brainrot.callout(text, opts)
	if not calloutHolder or not text then
		return
	end
	opts = opts or {}
	order += 1
	local h = opts.size or 54
	if reduce then
		h = math.floor(h * 0.7)
	end
	local prefix = ""
	if opts.voice == "drizzle" then
		prefix = "LORD DRIZZLEBOTTOM: "
	elseif opts.voice == "honk" then
		prefix = "SIR HONKALOT: "
	end
	local lbl = make("TextLabel", {
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, h),
		Font = Enum.Font.FredokaOne,
		TextScaled = true,
		Text = prefix .. text,
		TextColor3 = opts.color or PALETTE[math.random(1, #PALETTE)],
		TextStrokeTransparency = 0,
		TextStrokeColor3 = Color3.fromHex("#1B1F3B"),
		Rotation = reduce and 0 or math.random(-6, 6),
		Parent = calloutHolder,
	})
	make("UIStroke", { Parent = lbl, Thickness = 3, Color = Color3.fromHex("#1B1F3B") })
	if not reduce then
		-- pop + wobble
		local scale = make("UIScale", { Parent = lbl, Scale = 1.8 })
		TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		TweenService:Create(lbl, TweenInfo.new(0.12, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 5, true), { Rotation = -lbl.Rotation }):Play()
	end
	local seconds = opts.seconds or 1.6
	task.delay(seconds, function()
		if lbl.Parent then
			TweenService:Create(lbl, TweenInfo.new(0.3), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			task.wait(0.3)
			lbl:Destroy()
		end
	end)
	-- keep the stack short
	local kids = {}
	for _, c in calloutHolder:GetChildren() do
		if c:IsA("TextLabel") then
			table.insert(kids, c)
		end
	end
	if #kids > 3 then
		table.sort(kids, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		for i = 1, #kids - 3 do
			kids[i]:Destroy()
		end
	end
	if opts.shake then
		Brainrot.shake(opts.shake)
	end
	if opts.sound then
		play(opts.sound, opts.pitch)
	end
	if opts.confetti then
		Brainrot.confetti(opts.confetti)
	end
end

local function honk(world)
	if reduce or not gui then
		return
	end
	local lbl = make("TextLabel", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.35 + math.random() * 0.3, 0.45 + math.random() * 0.25),
		Size = UDim2.fromOffset(120, 40),
		Font = Enum.Font.FredokaOne,
		TextScaled = true,
		Text = V.honk,
		TextColor3 = Color3.fromHex("#FFFFFF"),
		TextStrokeTransparency = 0,
		Rotation = math.random(-20, 20),
		Parent = gui,
	})
	TweenService:Create(lbl, TweenInfo.new(0.6), { Position = lbl.Position - UDim2.fromScale(0, 0.06), TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(0.6, function()
		lbl:Destroy()
	end)
	play("honk", 0.9 + math.random() * 0.3)
end

--------------------------------------------------------------------------
-- race hooks
--------------------------------------------------------------------------
local function resetRace()
	race.combo = 0
	race.lastPlat = nil
	race.lastBounceAt = 0
	race.nextComboLine = 1
	race.milestone = 0
	race.lastNearMiss = os.clock()
	if comboLabel then
		comboLabel.Visible = false
	end
end

local function showCombo()
	if race.combo < 3 then
		comboLabel.Visible = false
		return
	end
	comboLabel.Visible = true
	comboLabel.Text = string.format("x%d COMBO", race.combo)
	comboLabel.TextColor3 = PALETTE[(race.combo % #PALETTE) + 1]
	if not reduce then
		comboLabel.Size = UDim2.fromOffset(380, 72)
		TweenService:Create(comboLabel, TweenInfo.new(0.15, Enum.EasingStyle.Back), { Size = UDim2.fromOffset(320, 60) }):Play()
	end
end

-- RaceClient.onEvent(kind, arg): predicted local events
function Brainrot.onRaceEvent(kind, arg)
	if kind == "bounce" then
		local now = os.clock()
		if arg ~= race.lastPlat and now - race.lastBounceAt <= RC.ComboWindowSec then
			race.combo += 1
		elseif arg ~= race.lastPlat then
			race.combo = 1
		end
		race.lastPlat = arg
		race.lastBounceAt = now
		showCombo()
		local nextLine = RC.ComboLines[race.nextComboLine]
		if nextLine and race.combo >= nextLine.at then
			race.nextComboLine += 1
			Brainrot.callout(nextLine.text, { shake = 0.15 + race.nextComboLine * 0.08, sound = "combo", pitch = 1 + race.nextComboLine * 0.1, confetti = race.combo >= 25 and 30 or nil })
		end
		if mods.honkBounces then
			honk()
		end
	elseif kind == "stomp" then
		local line = mods.gremlinParty and pick(V.gremlinParty) or pick(V.stomp)
		Brainrot.callout(line, { shake = 0.35, sound = "stomp" })
	elseif kind == "power" then
		Brainrot.callout(V.power[arg] or tostring(arg), { shake = 0.25, sound = "power", size = 48 })
	elseif kind == "shieldPop" then
		Brainrot.callout(pick(V.shieldPop), { shake = 0.6 })
	elseif kind == "feather" then
		Brainrot.callout(pick(V.feather), { shake = 0.5 })
	elseif kind == "dead" then
		comboLabel.Visible = false
		local why = tostring(arg)
		local line
		if string.sub(why, 1, 7) == "Hazard:" then
			local name = string.gsub(string.sub(why, 8), "(%l)(%u)", "%1 %2")
			line = string.format(pick(V.death.Hazard), name)
		else
			line = pick(V.death[why] or V.death.Fell)
		end
		Brainrot.callout(line, { color = Color3.fromHex("#FFB3B3"), seconds = 2.6, shake = 0.8, voice = why == "Squall" and "drizzle" or nil })
	end
end

-- per frame, from Main (same info table UI.update gets)
local rainbowHue = 0
function Brainrot.update(info, dt)
	local s = info.state
	local racing = s ~= nil and s.alive
	if racing then
		-- combo times out
		if race.combo > 0 and os.clock() - race.lastBounceAt > RC.ComboWindowSec * 1.5 then
			race.combo = 0
			comboLabel.Visible = false
		end
		-- milestones
		local m = math.floor(s.maxY / Config.STUDS_PER_METRE)
		local step = math.floor(m / 100) * 100
		if step > race.milestone then
			race.milestone = step
			local text = V.milestone[step] or string.format("%d m! GUS NEEDS A LIE DOWN", step)
			Brainrot.callout(text, { color = PALETTE[1], confetti = step >= 500 and 60 or 25, shake = 0.3 })
		end
		-- Lord Drizzlebottom near miss: Squall within 2 m of your feet
		local d = info.squallDistance
		if d and d < 2 * Config.STUDS_PER_METRE and os.clock() - race.lastNearMiss > 6 then
			race.lastNearMiss = os.clock()
			Brainrot.callout(pick(V.nearMiss), { voice = "drizzle", color = Color3.fromHex("#B8A1FF"), size = 40, sound = "nearMiss" })
			if not reduce then
				vignette.BackgroundTransparency = 0.6
				TweenService:Create(vignette, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
			end
		end
	end
	-- Rainbow Squall week (the Squall stays a solid, readable wall)
	if mods.rainbowSquall then
		local tv = workspace:FindFirstChild("TowerView")
		local sq = tv and tv:FindFirstChild("Squall")
		if sq then
			rainbowHue = (rainbowHue + (dt or 0) * (reduce and 0.02 or 0.12)) % 1
			sq.Color = Color3.fromHSV(rainbowHue, 0.55, 0.85)
		end
	end
end

function Brainrot.onMatchState(ms)
	if not ms then
		return
	end
	if ms.phase == "Countdown" then
		resetRace()
		if ms.dailyTower then
			Brainrot.callout("DAILY TOWER! Same tower for the whole world today", { color = PALETTE[4], seconds = 3, size = 44 })
		end
	elseif ms.phase == "Intermission" and mods and next(mods) then
		-- weekly event hype is shown by RetentionUI's banner; Gus just yells
		Brainrot.callout("EVENT WEEK IS ON. GUS IS NOT OKAY.", { size = 36, seconds = 2.5 })
	end
end

function Brainrot.onResults(res)
	for _, row in res.rows or {} do
		if row.userId == player.UserId then
			if row.place == 1 and #res.rows > 1 then
				Brainrot.callout(pick(V.win), { color = PALETTE[1], size = 72, seconds = 3, confetti = 120, shake = 0.4, sound = "win" })
			elseif (row.bestCombo or 0) >= 10 then
				Brainrot.callout(string.format("Best combo: x%d. Gus wrote it down.", row.bestCombo), { size = 36, seconds = 3 })
			end
		end
	end
end

return Brainrot
