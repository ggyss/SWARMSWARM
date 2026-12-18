--!nonstrict
--[[
	Hopstorm - comeback hooks UI (Client/RetentionUI)

	* Streak badge (lobby, top right under Sparks): streak, freezes, what
	  tomorrow pays.
	* QUESTS button + panel: 3 dailies (one free reroll), 5 weeklies, this
	  week's event, Sticker Book count, Daily Tower best, reset timer.
	* "Progress" card next to the results screen: the server's Hype lines
	  (streak, quests, stickers, revenge, welcome-back) pop in one by one,
	  then the closest unfinished quest so there is always a next goal.
	* Break nudge after RetentionConfig.BreakNudgeMinutes of play.

	Display only: every number comes from the server (DataService.view ->
	Retention). The only request it sends is a daily reroll.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local RC = require(Shared.Retention.RetentionConfig)

local Brainrot = require(script.Parent.Brainrot)

local RetentionUI = {}

local player = Players.LocalPlayer
local NAVY = Color3.fromHex("#1B1F3B")
local MIDNIGHT = Color3.fromHex("#241E4E")
local YELLOW = Color3.fromHex("#FFD93D")
local PEARL = Color3.fromHex("#EDEFF7")
local MINT = Color3.fromHex("#9EE6CF")
local CORAL = Color3.fromHex("#FF6F61")
local LILAC = Color3.fromHex("#B8A1FF")

local KIND_COLOR = {
	streak = Color3.fromHex("#FF9F45"),
	quest = MINT,
	sticker = LILAC,
	event = YELLOW,
	revenge = CORAL,
	welcome = YELLOW,
	win = YELLOW,
	daily = MINT,
	info = PEARL,
}

local gui
local el = {}
local view = nil -- profile.Retention
local phase = "Waiting"
local sessionStart = os.clock()
local nudged = false
local revengeName = nil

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
	return make("TextLabel", props)
end

local function button(props, onClick)
	props.Font = props.Font or Enum.Font.FredokaOne
	props.TextScaled = true
	props.AutoButtonColor = true
	props.BackgroundColor3 = props.BackgroundColor3 or YELLOW
	props.TextColor3 = props.TextColor3 or NAVY
	local b = make("TextButton", props, { corner(10) })
	b.Activated:Connect(onClick)
	return b
end

local function clear(frame)
	for _, c in frame:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function fmtReset(sec)
	sec = math.max(0, math.floor(sec))
	return string.format("%dh %02dm", sec // 3600, (sec % 3600) // 60)
end

--------------------------------------------------------------------------
-- build
--------------------------------------------------------------------------
local function buildStreakBadge()
	el.badge = make("Frame", { Name = "Streak", Parent = gui, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 124), Size = UDim2.fromOffset(300, 52), BackgroundColor3 = MIDNIGHT, BackgroundTransparency = 0.15 }, { corner(12) })
	el.badgeTop = label({ Parent = el.badge, Position = UDim2.fromOffset(12, 4), Size = UDim2.new(1, -24, 0, 26), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = KIND_COLOR.streak, Text = "STREAK: -" })
	el.badgeSub = label({ Parent = el.badge, Position = UDim2.fromOffset(12, 30), Size = UDim2.new(1, -24, 0, 18), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold, TextColor3 = PEARL, Text = "" })
end

local function buildQuestButton()
	el.questBtn = button({ Name = "QuestsBtn", Parent = gui, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 272, 1, -16), Size = UDim2.fromOffset(120, 48), Text = "QUESTS", BackgroundColor3 = MINT }, function()
		el.panel.Visible = not el.panel.Visible
		if el.panel.Visible then
			RetentionUI.refreshPanel()
		end
	end)
	el.questDot = make("Frame", { Parent = el.questBtn, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -6, 0, 6), Size = UDim2.fromOffset(16, 16), BackgroundColor3 = CORAL, Visible = false }, { corner(8) })
end

local function buildPanel()
	el.panel = make("Frame", { Name = "Quests", Parent = gui, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(560, 500), BackgroundColor3 = NAVY, Visible = false }, { corner(16) })
	label({ Parent = el.panel, Position = UDim2.fromOffset(16, 8), Size = UDim2.new(1, -80, 0, 40), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = YELLOW, Text = "QUESTS + STREAK" })
	button({ Parent = el.panel, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 10), Size = UDim2.fromOffset(44, 36), Text = "X", BackgroundColor3 = CORAL, TextColor3 = PEARL }, function()
		el.panel.Visible = false
	end)
	el.list = make("ScrollingFrame", { Parent = el.panel, Position = UDim2.fromOffset(16, 56), Size = UDim2.new(1, -32, 1, -72), BackgroundTransparency = 1, ScrollBarThickness = 6, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, {
		make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
end

local function buildProgressCard()
	el.card = make("Frame", { Name = "Progress", Parent = gui, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), Size = UDim2.fromOffset(300, 380), BackgroundColor3 = NAVY, BackgroundTransparency = 0.05, Visible = false }, { corner(16) })
	label({ Parent = el.card, Position = UDim2.fromOffset(12, 8), Size = UDim2.new(1, -24, 0, 34), TextColor3 = YELLOW, Text = "GUS'S HYPE REPORT" })
	el.cardList = make("Frame", { Parent = el.card, Position = UDim2.fromOffset(12, 48), Size = UDim2.new(1, -24, 1, -60), BackgroundTransparency = 1 }, {
		make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
end

local function buildNudge()
	el.nudge = make("Frame", { Name = "BreakNudge", Parent = gui, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 120), Size = UDim2.fromOffset(460, 110), BackgroundColor3 = MIDNIGHT, Visible = false }, { corner(14) })
	label({ Parent = el.nudge, Position = UDim2.fromOffset(14, 10), Size = UDim2.new(1, -28, 0, 50), TextColor3 = PEARL, Text = RC.Voice.breakNudge })
	button({ Parent = el.nudge, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -10), Size = UDim2.fromOffset(180, 36), Text = "GOT IT" }, function()
		el.nudge.Visible = false
	end)
end

function RetentionUI.init()
	gui = make("ScreenGui", { Name = "HopstormRetention", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 3, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
	buildStreakBadge()
	buildQuestButton()
	buildPanel()
	buildProgressCard()
	buildNudge()
	gui.Parent = player:WaitForChild("PlayerGui")

	Remotes.Hype.OnClientEvent:Connect(RetentionUI.onHype)

	-- live reset timer while the panel is open
	task.spawn(function()
		while true do
			task.wait(30)
			if view and el.panel.Visible then
				view.secondsToReset = math.max(0, (view.secondsToReset or 0) - 30)
				RetentionUI.refreshPanel()
			end
		end
	end)
end

--------------------------------------------------------------------------
-- profile view
--------------------------------------------------------------------------
local function anyClaimableSoon()
	if not view then
		return false
	end
	for _, q in view.daily do
		if not q.done then
			return true
		end
	end
	return false
end

function RetentionUI.setProfile(p)
	view = p and p.Retention or nil
	if not view then
		return
	end
	local fire = view.streak > 0 and string.rep("!", math.min(3, 1 + view.streak // 7)) or ""
	el.badgeTop.Text = string.format("STREAK: %d DAY%s%s   %s", view.streak, view.streak == 1 and "" or "S", fire, string.rep("*", view.freezes))
	local r = view.nextStreakReward or {}
	local pays = string.format("%d Sparks%s", r.sparks or 0, (r.crates or 0) > 0 and " + Sky Crate" or "")
	if view.playedToday then
		el.badgeSub.Text = string.format("Locked in today. Tomorrow (day %d): %s", view.nextStreakDay, pays)
	else
		el.badgeSub.Text = string.format("Finish 1 race today for day %d: %s", view.nextStreakDay, pays)
	end
	el.questDot.Visible = anyClaimableSoon()
	if el.panel.Visible then
		RetentionUI.refreshPanel()
	end
end

local rowOrder = 0
local function header(text, color)
	rowOrder += 1
	label({ Parent = el.list, LayoutOrder = rowOrder, Size = UDim2.new(1, -8, 0, 30), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = color or YELLOW, Text = text })
end

local function questRow(q, onReroll)
	rowOrder += 1
	local f = make("Frame", { Parent = el.list, LayoutOrder = rowOrder, Size = UDim2.new(1, -8, 0, 46), BackgroundColor3 = q.done and Color3.fromHex("#2C5A4F") or MIDNIGHT }, { corner(8) })
	label({ Parent = f, Position = UDim2.fromOffset(10, 4), Size = UDim2.new(1, onReroll and -120 or -20, 0, 22), TextXAlignment = Enum.TextXAlignment.Left, Text = (q.done and "DONE  " or "") .. q.text })
	local bar = make("Frame", { Parent = f, Position = UDim2.fromOffset(10, 30), Size = UDim2.new(1, onReroll and -120 or -20, 0, 10), BackgroundColor3 = NAVY }, { corner(5) })
	make("Frame", { Parent = bar, Size = UDim2.fromScale(math.clamp(q.progress / math.max(1, q.target), 0, 1), 1), BackgroundColor3 = q.done and MINT or YELLOW }, { corner(5) })
	label({ Parent = f, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, onReroll and -112 or -10, 0, 4), Size = UDim2.fromOffset(90, 22), TextXAlignment = Enum.TextXAlignment.Right, Font = Enum.Font.GothamBold, TextColor3 = MINT, Text = string.format("%d / %d", math.floor(q.progress), q.target) })
	if onReroll then
		button({ Parent = f, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), Size = UDim2.fromOffset(96, 34), Text = "REROLL", BackgroundColor3 = PEARL }, onReroll)
	end
end

function RetentionUI.refreshPanel()
	clear(el.list)
	rowOrder = 0
	if not view then
		header("Loading...", PEARL)
		return
	end
	header(string.format("STREAK %d  (best %d)   Freezes: %d / %d", view.streak, view.bestStreak, view.freezes, RC.Streak.MaxFreezes), KIND_COLOR.streak)
	header(string.format("DAILY QUESTS   (new in %s)", fmtReset(view.secondsToReset or 0)))
	for _, q in view.daily do
		local canReroll = view.rerollsLeft > 0 and not q.done
		questRow(q, canReroll and function()
			Remotes.RetentionAction:FireServer({ op = "reroll", slot = q.slot })
		end or nil)
	end
	header(string.format("Each daily: +%d Sparks. All 3: +%d bonus.", RC.Daily.Reward.sparks, RC.Daily.AllDoneBonus.sparks), PEARL)
	header("WEEKLY QUESTS  (all 5 = free Sky Crate)")
	for _, q in view.weekly do
		questRow(q)
	end
	local ev = view.event
	if ev then
		header("EVENT: " .. string.upper(ev.name), YELLOW)
		header(ev.blurb, PEARL)
		questRow({ text = ev.text, progress = ev.progress, target = ev.target, done = ev.done })
		header("Event rewards come back every 4 weeks. No rush.", PEARL)
	end
	header(string.format("STICKER BOOK: %d / %d", #view.stickers, view.stickerTotal), LILAC)
	if (view.dailyBest or 0) > 0 then
		header(string.format("Daily Tower best today: %d m", view.dailyBest), MINT)
	end
end

--------------------------------------------------------------------------
-- server hype
--------------------------------------------------------------------------
local function closestQuest()
	if not view then
		return nil
	end
	local best, bestLeft = nil, math.huge
	for _, list in { view.daily, view.weekly } do
		for _, q in list do
			if not q.done then
				local frac = q.progress / math.max(1, q.target)
				local left = 1 - frac
				if left < bestLeft then
					best, bestLeft = q, left
				end
			end
		end
	end
	return best
end

local function cardLine(i, text, color)
	local lbl = label({ Parent = el.cardList, LayoutOrder = i, Size = UDim2.new(1, 0, 0, 34), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = color or PEARL, TextTransparency = 1, Text = text })
	local scale = make("UIScale", { Parent = lbl, Scale = 1.3 })
	TweenService:Create(lbl, TweenInfo.new(0.2), { TextTransparency = 0 }):Play()
	TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
end

function RetentionUI.onHype(msg)
	if type(msg) ~= "table" then
		return
	end
	if msg.kind == "toast" then
		Brainrot.callout(msg.text, { size = 30, seconds = 2.5, color = msg.ok and MINT or CORAL })
	elseif msg.kind == "revenge" then
		revengeName = msg.name
	elseif msg.kind == "results" then
		clear(el.cardList)
		el.card.Visible = true
		task.spawn(function()
			task.wait(1.2) -- let the placements land first
			for i, l in msg.lines or {} do
				if not el.card.Visible then
					return
				end
				cardLine(i, l.text, KIND_COLOR[l.kind])
				if l.kind == "sticker" or l.kind == "welcome" or l.kind == "revenge" then
					Brainrot.callout(l.text, { size = 40, color = KIND_COLOR[l.kind], confetti = 40, shake = 0.2, sound = "quest" })
				end
				task.wait(0.45)
			end
			local q = closestQuest()
			if q and el.card.Visible then
				cardLine(99, string.format("NEXT: %s (%d/%d)", q.text, math.floor(q.progress), q.target), YELLOW)
			end
		end)
	end
end

--------------------------------------------------------------------------
-- match phases
--------------------------------------------------------------------------
function RetentionUI.onMatchState(ms)
	phase = ms.phase
	local inLobby = phase == "Waiting" or phase == "Intermission"
	el.badge.Visible = inLobby
	el.questBtn.Visible = inLobby
	if not inLobby then
		el.panel.Visible = false
	end
	if phase ~= "Results" then
		el.card.Visible = false
	end
	if phase == "Countdown" then
		-- revenge target from last race (in-server friends only)
		local target = nil
		for _, r in ms.roster or {} do
			if revengeName and r.name == revengeName then
				target = r.name
			end
		end
		if target then
			task.delay(0.5, function()
				Brainrot.callout("REVENGE ARC: beat " .. target, { color = CORAL, size = 44, seconds = 2.5 })
			end)
		end
	end
	if phase == "Results" and not nudged and os.clock() - sessionStart > RC.BreakNudgeMinutes * 60 then
		nudged = true
		task.delay(4, function()
			el.nudge.Visible = true
		end)
	end
end

-- results rows arrive here too: remember who to get revenge on next time
function RetentionUI.onResults(res)
	revengeName = nil
	local myPlace
	for _, row in res.rows or {} do
		if row.userId == player.UserId then
			myPlace = row.place
		end
	end
	if not myPlace then
		return
	end
	for _, row in res.rows do
		if row.place < myPlace and row.userId ~= player.UserId then
			local ok, friends = pcall(function()
				return player:IsFriendsWith(row.userId)
			end)
			if ok and friends then
				if not revengeName then
					revengeName = row.name
				end
			end
		end
	end
end

return RetentionUI
