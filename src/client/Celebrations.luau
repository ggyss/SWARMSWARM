--!nonstrict
--[[
	Hopstorm - "I could be the best" moments on screen (Client/Celebrations)

	* Highlight banners during a race (left side, right of the progress bar):
	  lead changes, Final 3, your overtakes, clutch Squall escapes, and
	  "New personal best height!" the moment you pass your record.
	* "Your match" card on the results screen: positive headline, animated
	  RP bar to the next division, personal-best chips, near-miss lines.
	* Full-screen rank-up celebration on promotion / rank reveal.
	* Lobby rank card: RP bar, "45 RP to Tempest III", streak and today's best.

	Reduce Effects (settings) turns off confetti and screen-wide flashes.
	Upper-middle of the screen belongs to the retention callouts (Brainrot.luau).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)

local Celebrations = {}

local player = Players.LocalPlayer
local NAVY = Color3.fromHex("#1B1F3B")
local MIDNIGHT = Color3.fromHex("#241E4E")
local YELLOW = Color3.fromHex("#FFD93D")
local PEARL = Color3.fromHex("#EDEFF7")
local MINT = Color3.fromHex("#9EE6CF")
local ORANGE = Color3.fromHex("#FF9F43")
local GOLD = Color3.fromHex("#FFC83D")

Celebrations.TierColors = {
	Pebble = Color3.fromHex("#A7A9B4"),
	Breeze = Color3.fromHex("#7FE0B8"),
	Gale = Color3.fromHex("#6EC6FF"),
	Tempest = Color3.fromHex("#A98BFF"),
	Cyclone = Color3.fromHex("#FF6FB5"),
	Stormbringer = GOLD,
}

local gui
local el = {}
local profile = nil
local reduceEffects = false
local pbAnnounced = false
local inLobby = true

--------------------------------------------------------------------------
-- helpers
--------------------------------------------------------------------------
local function make(className, props, children)
	local o = Instance.new(className)
	for k, v in props or {} do
		if k ~= "Parent" then
			o[k] = v
		end
	end
	for _, c in children or {} do
		c.Parent = o
	end
	if props and props.Parent then
		o.Parent = props.Parent
	end
	return o
end

local function corner(r)
	return make("UICorner", { CornerRadius = UDim.new(0, r or 10) })
end

local function label(props)
	props.BackgroundTransparency = props.BackgroundTransparency or 1
	props.Font = props.Font or Enum.Font.FredokaOne
	props.TextColor3 = props.TextColor3 or PEARL
	props.TextScaled = props.TextScaled ~= false
	props.TextStrokeTransparency = props.TextStrokeTransparency or 0.6
	return make("TextLabel", props)
end

local function tierColor(tier)
	return Celebrations.TierColors[tier] or YELLOW
end

local function tween(o, t, props, style)
	local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props)
	tw:Play()
	return tw
end

--------------------------------------------------------------------------
-- Build
--------------------------------------------------------------------------
function Celebrations.init()
	gui = make("ScreenGui", { Name = "HopstormCelebrations", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 5, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })

	-- in-race highlight stack (left, right of the progress bar)
	el.highlights = make("Frame", { Name = "Highlights", Parent = gui, Position = UDim2.new(0, 44, 0.3, 0), Size = UDim2.fromOffset(340, 140), BackgroundTransparency = 1 }, {
		make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
	})

	-- lobby rank card (under the lobby bar, top right)
	el.lobbyCard = make("Frame", { Name = "RankCard", Parent = gui, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 122), Size = UDim2.fromOffset(300, 62), BackgroundColor3 = MIDNIGHT, BackgroundTransparency = 0.15, Visible = false }, { corner(12) })
	el.lobbyBarBg = make("Frame", { Parent = el.lobbyCard, Position = UDim2.fromOffset(12, 10), Size = UDim2.new(1, -24, 0, 10), BackgroundColor3 = NAVY }, { corner(5) })
	el.lobbyBarFill = make("Frame", { Parent = el.lobbyBarBg, Size = UDim2.fromScale(0, 1), BackgroundColor3 = YELLOW }, { corner(5) })
	el.lobbyNext = label({ Parent = el.lobbyCard, Position = UDim2.fromOffset(12, 22), Size = UDim2.new(1, -24, 0, 18), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold, Text = "" })
	el.lobbyStats = label({ Parent = el.lobbyCard, Position = UDim2.fromOffset(12, 40), Size = UDim2.new(1, -24, 0, 16), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.Gotham, TextColor3 = MINT, Text = "" })

	-- rank-up overlay
	el.overlay = make("Frame", { Name = "RankUp", Parent = gui, Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, Visible = false, ZIndex = 20, Active = true })
	el.overlayKicker = label({ Parent = el.overlay, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.34), Size = UDim2.fromOffset(520, 44), Text = "PROMOTED", ZIndex = 21, TextColor3 = PEARL })
	el.overlayTier = label({ Parent = el.overlay, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.46), Size = UDim2.fromOffset(640, 120), Text = "", ZIndex = 21, TextStrokeTransparency = 0 })
	el.overlaySub = label({ Parent = el.overlay, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.58), Size = UDim2.fromOffset(520, 30), Font = Enum.Font.GothamBold, Text = "", ZIndex = 21 })
	el.overlay.InputBegan:Connect(function(io)
		if io.UserInputType == Enum.UserInputType.MouseButton1 or io.UserInputType == Enum.UserInputType.Touch then
			el.overlay.Visible = false
		end
	end)

	gui.Parent = player:WaitForChild("PlayerGui")
end

--------------------------------------------------------------------------
-- Profile / lobby card
--------------------------------------------------------------------------
function Celebrations.setProfile(p)
	profile = p
	if not p then
		return
	end
	reduceEffects = p.Settings and p.Settings.ReduceEffects or false
	local snap = p.RankProgress
	local personal = p.Personal or {}
	if snap then
		local color = tierColor(snap.tier)
		el.lobbyBarFill.BackgroundColor3 = color
		if snap.placing then
			el.lobbyBarFill.Size = UDim2.fromScale(0, 1)
			el.lobbyNext.Text = string.format("Placement: %d match%s to reveal your rank", snap.placementsLeft, snap.placementsLeft == 1 and "" or "es")
			el.lobbyNext.TextColor3 = PEARL
		else
			tween(el.lobbyBarFill, 0.6, { Size = UDim2.fromScale(math.clamp(snap.frac or 0, 0, 1), 1) })
			if snap.rpToNext and snap.rpToNext > 0 then
				el.lobbyNext.Text = string.format("%d RP to %s", snap.rpToNext, snap.nextLabel)
			else
				el.lobbyNext.Text = snap.nextLabel and ("Next: " .. snap.nextLabel) or "Top of the sky"
			end
			el.lobbyNext.TextColor3 = color
		end
	end
	local bits = {}
	if (personal.WinStreak or 0) >= 2 then
		table.insert(bits, personal.WinStreak .. " win streak")
	elseif (personal.BestWinStreak or 0) >= 2 then
		table.insert(bits, "Best streak " .. personal.BestWinStreak)
	end
	if (personal.TodayBestM or 0) > 0 then
		table.insert(bits, "Today " .. personal.TodayBestM .. " m")
	end
	if p.Stats and (p.Stats.BestHeightM or 0) > 0 then
		table.insert(bits, "Best " .. p.Stats.BestHeightM .. " m")
	end
	el.lobbyStats.Text = table.concat(bits, "   ")
	el.lobbyCard.Visible = inLobby
end

function Celebrations.onMatchState(ms)
	inLobby = ms.phase == "Waiting" or ms.phase == "Intermission"
	el.lobbyCard.Visible = inLobby and profile ~= nil
	if ms.phase == "Countdown" then
		pbAnnounced = false
		for _, c in el.highlights:GetChildren() do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
	end
end

--------------------------------------------------------------------------
-- In-race highlights
--------------------------------------------------------------------------
local order = 0
local function banner(text, color, big)
	order += 1
	local l = label({
		Parent = el.highlights,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, big and 36 or 28),
		BackgroundTransparency = 0.25,
		BackgroundColor3 = MIDNIGHT,
		TextColor3 = color or PEARL,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "  " .. text,
		TextStrokeTransparency = 0.3,
	}, nil)
	corner(8).Parent = l
	local pad = make("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 2) })
	pad.Parent = l
	l.Position = UDim2.new(-1, 0, 0, 0)
	local kids = {}
	for _, c in el.highlights:GetChildren() do
		if c:IsA("TextLabel") then
			table.insert(kids, c)
		end
	end
	if #kids > 4 then
		table.sort(kids, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		kids[1]:Destroy()
	end
	task.delay(big and 3.5 or 2.6, function()
		if l.Parent then
			tween(l, 0.3, { TextTransparency = 1, BackgroundTransparency = 1, TextStrokeTransparency = 1 })
			task.delay(0.35, function()
				l:Destroy()
			end)
		end
	end)
end

local KIND_COLOR = {
	lead = ORANGE,
	final3 = YELLOW,
	final2 = YELLOW,
	overtake = MINT,
	clutch = Color3.fromHex("#C9B8FF"),
	pb = GOLD,
}

function Celebrations.onHighlight(e)
	if type(e) ~= "table" or type(e.text) ~= "string" then
		return
	end
	local mine = e.id == player.UserId
	local text = e.text
	if e.kind == "lead" and mine then
		text = "You took the lead!"
	end
	banner(text, KIND_COLOR[e.kind] or PEARL, e.kind == "final3" or e.kind == "final2" or (mine and e.kind == "lead"))
end

-- called every frame with the predicted local state while racing
function Celebrations.raceUpdate(s, phase)
	if phase ~= "Racing" or not s or not s.alive or pbAnnounced or not profile or not profile.Stats then
		return
	end
	local best = profile.Stats.BestHeightM or 0
	if best >= 20 and math.floor(s.maxY / Config.STUDS_PER_METRE) > best then
		pbAnnounced = true
		banner("NEW PERSONAL BEST HEIGHT!", GOLD, true)
	end
end

--------------------------------------------------------------------------
-- Confetti (skipped with Reduce Effects)
--------------------------------------------------------------------------
local CONFETTI = { YELLOW, MINT, ORANGE, Color3.fromHex("#6EC6FF"), Color3.fromHex("#FF6FB5") }
local function confetti(parent, count, zIndex)
	if reduceEffects then
		return
	end
	local rng = Random.new()
	for _ = 1, count do
		local size = rng:NextInteger(6, 12)
		local piece = make("Frame", {
			Parent = parent,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(rng:NextNumber(0.05, 0.95), 0, -0.05, 0),
			Size = UDim2.fromOffset(size, size * 1.6),
			Rotation = rng:NextNumber(0, 360),
			BackgroundColor3 = CONFETTI[rng:NextInteger(1, #CONFETTI)],
			BorderSizePixel = 0,
			ZIndex = zIndex or 22,
		})
		local fall = rng:NextNumber(1.6, 2.8)
		tween(piece, fall, { Position = UDim2.new(piece.Position.X.Scale + rng:NextNumber(-0.12, 0.12), 0, 1.05, 0), Rotation = piece.Rotation + rng:NextNumber(-540, 540) }, Enum.EasingStyle.Sine)
		task.delay(fall, function()
			piece:Destroy()
		end)
	end
end

--------------------------------------------------------------------------
-- Rank-up overlay
--------------------------------------------------------------------------
local function rankUp(report)
	local after = report.rankAfter
	if not after then
		return
	end
	local color = tierColor(after.tier)
	el.overlayKicker.Text = report.revealed and "YOUR RANK" or (report.tierUp and "NEW TIER" or "PROMOTED")
	el.overlayTier.Text = string.upper(after.label)
	el.overlayTier.TextColor3 = color
	if after.nextLabel and after.rpToNext and after.rpToNext > 0 then
		el.overlaySub.Text = string.format("Next up: %s (%d RP)", after.nextLabel, after.rpToNext)
	else
		el.overlaySub.Text = "Keep climbing"
	end
	el.overlay.BackgroundTransparency = 1
	el.overlay.Visible = true
	el.overlayTier.Size = UDim2.fromOffset(200, 40)
	tween(el.overlay, 0.25, { BackgroundTransparency = reduceEffects and 0.5 or 0.35 })
	tween(el.overlayTier, 0.5, { Size = UDim2.fromOffset(640, 120) }, Enum.EasingStyle.Back)
	confetti(el.overlay, report.tierUp and 70 or 40, 22)
	task.delay(3.2, function()
		if el.overlay.Visible then
			tween(el.overlay, 0.3, { BackgroundTransparency = 1 })
			task.delay(0.3, function()
				el.overlay.Visible = false
			end)
		end
	end)
end

--------------------------------------------------------------------------
-- "Your match" card on the results screen
--------------------------------------------------------------------------
function Celebrations.renderCard(card, report)
	for _, c in card:GetChildren() do
		if not c:IsA("UICorner") then
			c:Destroy()
		end
	end
	card.Visible = true
	local y = 6
	label({ Parent = card, Position = UDim2.fromOffset(12, y), Size = UDim2.new(1, -24, 0, 32), Text = report.headline or "", TextColor3 = (report.promoted or report.place == 1) and GOLD or YELLOW, TextStrokeTransparency = 0.2 })
	y += 36

	local after, before = report.rankAfter, report.rankBefore
	if report.ranked and after and not after.placing then
		local color = tierColor(after.tier)
		local bg = make("Frame", { Parent = card, Position = UDim2.fromOffset(12, y), Size = UDim2.new(1, -24, 0, 14), BackgroundColor3 = NAVY }, { corner(7) })
		local startFrac = (before and not before.placing and before.label == after.label) and before.frac or 0
		local fill = make("Frame", { Parent = bg, Size = UDim2.fromScale(math.clamp(startFrac, 0, 1), 1), BackgroundColor3 = color }, { corner(7) })
		task.delay(0.4, function()
			tween(fill, 0.9, { Size = UDim2.fromScale(math.clamp(after.frac or 0, 0, 1), 1) })
		end)
		y += 16
		local delta = report.rpDelta or 0
		local right = (after.rpToNext and after.rpToNext > 0) and string.format("%d RP to %s", after.rpToNext, after.nextLabel) or (after.nextLabel or "")
		label({ Parent = card, Position = UDim2.fromOffset(12, y), Size = UDim2.new(0.5, -12, 0, 18), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold, TextColor3 = color, Text = string.format("%s   %s%d RP", after.label, delta >= 0 and "+" or "", delta) })
		label({ Parent = card, Position = UDim2.new(0.5, 0, 0, y), Size = UDim2.new(0.5, -12, 0, 18), TextXAlignment = Enum.TextXAlignment.Right, Font = Enum.Font.Gotham, Text = right })
		y += 22
		if report.demoted then
			label({ Parent = card, Position = UDim2.fromOffset(12, y), Size = UDim2.new(1, -24, 0, 16), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.Gotham, Text = "Dropped a division. One good climb wins it back." })
			y += 18
		end
	end

	-- personal-best chips
	local chips = make("Frame", { Parent = card, Position = UDim2.fromOffset(12, y), Size = UDim2.new(1, -24, 0, 24), BackgroundTransparency = 1 }, {
		make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6) }),
	})
	local shown = 0
	for _, pb in report.pbs or {} do
		if shown >= 3 then
			break
		end
		shown += 1
		local chip = label({ Parent = chips, Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, TextScaled = false, TextSize = 15, BackgroundTransparency = 0, BackgroundColor3 = GOLD, TextColor3 = NAVY, TextStrokeTransparency = 1, Text = "  " .. pb.text .. "  " })
		corner(12).Parent = chip
	end
	if shown > 0 then
		y += 28
	else
		chips:Destroy()
	end

	-- near misses: the "next time" hook
	local lines = 0
	for _, line in report.nearMisses or {} do
		if lines >= 2 then
			break
		end
		lines += 1
		label({ Parent = card, Position = UDim2.fromOffset(12, y), Size = UDim2.new(1, -24, 0, 18), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold, TextColor3 = MINT, Text = "So close: " .. line })
		y += 20
	end
	if lines == 0 and (report.beat or 0) > 0 and not string.find(report.headline or "", "outlasted") then
		label({ Parent = card, Position = UDim2.fromOffset(12, y), Size = UDim2.new(1, -24, 0, 18), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.Gotham, Text = string.format("You outlasted %d of %d Hoppers", report.beat, report.n - 1) })
	end
end

-- results card + rank-up for the local player's report
function Celebrations.onProgress(report, card)
	if type(report) ~= "table" then
		return
	end
	if card then
		Celebrations.renderCard(card, report)
	end
	if report.promoted then
		rankUp(report)
	elseif report.place == 1 and (report.n or 0) > 1 then
		confetti(gui, 40, 4)
	elseif #(report.pbs or {}) > 0 and report.pbs[1].kind == "height" then
		confetti(gui, 25, 4)
	end
end

return Celebrations
