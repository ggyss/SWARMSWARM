--!nonstrict
--[[
	Hopstorm - all screen UI, built in code (Client/UI)

	HUD: phase + timer, countdown, height, Squall warning, live progress bar
	with every racer's dot, held power-up + Action button, elimination feed.
	Lobby: Sparks / rank / level, Shop (slots, Sparks buy, Robux buy, equip,
	Sky Crate, bundles), Settings (Reduce Effects, Opponent Cosmetics).
	Results screen with placements, rewards, RP and a Report button.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Cosmetics = require(Shared.Cosmetics)
local Remotes = require(Shared.Remotes)

local UI = {}

local player = Players.LocalPlayer
local NAVY = Color3.fromHex("#1B1F3B")
local MIDNIGHT = Color3.fromHex("#241E4E")
local YELLOW = Color3.fromHex("#FFD93D")
local PEARL = Color3.fromHex("#EDEFF7")
local RED = Color3.fromHex("#FF4B4B")
local MINT = Color3.fromHex("#9EE6CF")

local profile = nil
local ms = nil
local gui
local el = {}
local currentTab = "Hopper"
local onSettings = nil
local actionCallback = nil

--------------------------------------------------------------------------
-- tiny widget helpers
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

local function button(props, onClick)
	props.Font = props.Font or Enum.Font.FredokaOne
	props.TextColor3 = props.TextColor3 or NAVY
	props.BackgroundColor3 = props.BackgroundColor3 or YELLOW
	props.TextScaled = true
	props.AutoButtonColor = true
	local b = make("TextButton", props, { corner(8), make("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 3), PaddingBottom = UDim.new(0, 3) }) })
	b.Activated:Connect(onClick)
	return b
end

local function fmtTime(sec)
	sec = math.max(0, math.ceil(sec))
	return string.format("%d:%02d", sec // 60, sec % 60)
end

--------------------------------------------------------------------------
-- Build
--------------------------------------------------------------------------
local function buildHUD()
	el.top = label({ Name = "Top", Parent = gui, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 44), Size = UDim2.new(0, 420, 0, 40), Text = "" })
	el.sub = label({ Name = "Sub", Parent = gui, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 84), Size = UDim2.new(0, 420, 0, 24), Font = Enum.Font.GothamBold, TextColor3 = YELLOW, Text = "" })
	el.countdown = label({ Name = "Countdown", Parent = gui, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromOffset(300, 160), TextColor3 = YELLOW, TextStrokeTransparency = 0, Text = "", Visible = false })
	el.center = label({ Name = "Center", Parent = gui, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.3), Size = UDim2.fromOffset(520, 60), TextStrokeTransparency = 0.2, Text = "", Visible = false })

	el.height = label({ Name = "Height", Parent = gui, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -24), Size = UDim2.fromOffset(240, 56), TextStrokeTransparency = 0.2, Text = "", Visible = false })
	el.warn = label({ Name = "SquallWarn", Parent = gui, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -84), Size = UDim2.fromOffset(300, 28), TextColor3 = Color3.fromHex("#C9B8FF"), Text = "", Visible = false })

	-- progress bar (left)
	el.bar = make("Frame", { Name = "Progress", Parent = gui, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 18, 0.5, 0), Size = UDim2.new(0, 14, 0.55, 0), BackgroundColor3 = NAVY, BackgroundTransparency = 0.3, Visible = false }, { corner(7) })
	el.dots = {}

	-- held power-up + action button
	el.held = button({ Name = "Action", Parent = gui, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -24, 1, -24), Size = UDim2.fromOffset(130, 130), Text = "", Visible = false, BackgroundColor3 = MIDNIGHT, TextColor3 = YELLOW }, function()
		if actionCallback then
			actionCallback()
		end
	end)
	el.held.Modal = false
	el.held:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)

	-- feed
	el.feed = make("Frame", { Name = "Feed", Parent = gui, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 120), Size = UDim2.fromOffset(320, 200), BackgroundTransparency = 1 }, {
		make("UIListLayout", { VerticalAlignment = Enum.VerticalAlignment.Top, HorizontalAlignment = Enum.HorizontalAlignment.Right, Padding = UDim.new(0, 4) }),
	})

	-- toast
	el.toast = label({ Name = "Toast", Parent = gui, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -150), Size = UDim2.fromOffset(560, 34), BackgroundTransparency = 0.2, BackgroundColor3 = MIDNIGHT, Text = "", Visible = false })
	corner(10).Parent = el.toast
end

local function buildLobbyBar()
	el.lobby = make("Frame", { Name = "LobbyBar", Parent = gui, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 44), Size = UDim2.fromOffset(300, 72), BackgroundColor3 = MIDNIGHT, BackgroundTransparency = 0.15 }, { corner(12) })
	el.sparks = label({ Parent = el.lobby, Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 30), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = MINT, Text = "Sparks: -" })
	el.rank = label({ Parent = el.lobby, Position = UDim2.fromOffset(12, 38), Size = UDim2.new(1, -24, 0, 26), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold, TextColor3 = YELLOW, Text = "" })
	el.shopBtn = button({ Name = "ShopBtn", Parent = gui, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 16, 1, -16), Size = UDim2.fromOffset(120, 48), Text = "SHOP" }, function()
		UI.toggleShop()
	end)
	el.setBtn = button({ Name = "SettingsBtn", Parent = gui, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 144, 1, -16), Size = UDim2.fromOffset(120, 48), Text = "SETTINGS", BackgroundColor3 = PEARL }, function()
		el.settings.Visible = not el.settings.Visible
	end)
end

local function buildShop()
	el.shop = make("Frame", { Name = "Shop", Parent = gui, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.new(0.7, 0, 0.72, 0), BackgroundColor3 = NAVY, BackgroundTransparency = 0.05, Visible = false }, { corner(16), make("UISizeConstraint", { MaxSize = Vector2.new(900, 640) }) })
	label({ Parent = el.shop, Position = UDim2.fromOffset(16, 8), Size = UDim2.new(0.5, 0, 0, 40), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = YELLOW, Text = "BOUTIQUE" })
	label({ Parent = el.shop, Position = UDim2.new(0.5, 0, 0, 14), Size = UDim2.new(0.5, -70, 0, 26), TextXAlignment = Enum.TextXAlignment.Right, Font = Enum.Font.GothamBold, TextColor3 = PEARL, Text = "Looks only. Nothing here changes how you play." })
	button({ Parent = el.shop, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 10), Size = UDim2.fromOffset(44, 36), Text = "X", BackgroundColor3 = RED, TextColor3 = PEARL }, function()
		el.shop.Visible = false
	end)
	el.tabs = make("ScrollingFrame", { Parent = el.shop, Position = UDim2.fromOffset(12, 56), Size = UDim2.new(0, 150, 1, -68), BackgroundTransparency = 1, ScrollBarThickness = 4, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, {
		make("UIListLayout", { Padding = UDim.new(0, 6) }),
	})
	local tabs = table.clone(Cosmetics.Slots)
	table.insert(tabs, "Crates & Packs")
	for _, slot in tabs do
		button({ Parent = el.tabs, Size = UDim2.new(1, -8, 0, 40), Text = slot, BackgroundColor3 = MIDNIGHT, TextColor3 = PEARL }, function()
			currentTab = slot
			UI.refreshShop()
		end)
	end
	el.list = make("ScrollingFrame", { Parent = el.shop, Position = UDim2.fromOffset(172, 56), Size = UDim2.new(1, -184, 1, -68), BackgroundTransparency = 1, ScrollBarThickness = 6, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, {
		make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
end

local function buildSettings()
	el.settings = make("Frame", { Name = "Settings", Parent = gui, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 16, 1, -76), Size = UDim2.fromOffset(330, 150), BackgroundColor3 = NAVY, Visible = false }, { corner(12) })
	label({ Parent = el.settings, Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 30), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = YELLOW, Text = "SETTINGS" })
	el.reduceBtn = button({ Parent = el.settings, Position = UDim2.fromOffset(12, 44), Size = UDim2.new(1, -24, 0, 40), Text = "Reduce Effects: Off", BackgroundColor3 = PEARL }, function()
		local s = profile and profile.Settings or {}
		s.ReduceEffects = not s.ReduceEffects
		Remotes.SettingsUpdate:FireServer({ ReduceEffects = s.ReduceEffects })
		UI.refreshSettings()
	end)
	el.oppBtn = button({ Parent = el.settings, Position = UDim2.fromOffset(12, 94), Size = UDim2.new(1, -24, 0, 40), Text = "Opponent Cosmetics: Full", BackgroundColor3 = PEARL }, function()
		local s = profile and profile.Settings or {}
		local nextMode = ({ Full = "Lite", Lite = "Off", Off = "Full" })[s.OpponentCosmetics or "Full"]
		s.OpponentCosmetics = nextMode
		Remotes.SettingsUpdate:FireServer({ OpponentCosmetics = nextMode })
		UI.refreshSettings()
	end)
end

local RESULTS_HEIGHT = 600
local function buildResults()
	el.results = make("Frame", { Name = "Results", Parent = gui, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(620, RESULTS_HEIGHT), BackgroundColor3 = NAVY, BackgroundTransparency = 0.05, Visible = false }, { corner(16) })
	el.resultsTitle = label({ Parent = el.results, Position = UDim2.fromOffset(16, 8), Size = UDim2.new(1, -32, 0, 40), TextColor3 = YELLOW, Text = "RESULTS" })
	-- play of the match (Competitive/Highlights)
	el.pom = label({ Parent = el.results, Position = UDim2.fromOffset(16, 48), Size = UDim2.new(1, -32, 0, 20), Font = Enum.Font.GothamBold, TextColor3 = MINT, Text = "" })
	-- "Your match" progress card, filled by Client/Celebrations
	el.resultsCard = make("Frame", { Name = "YourMatch", Parent = el.results, Position = UDim2.fromOffset(16, 72), Size = UDim2.new(1, -32, 0, 164), BackgroundColor3 = MIDNIGHT, Visible = false }, { corner(12) })
	el.resultsList = make("ScrollingFrame", { Parent = el.results, Position = UDim2.fromOffset(16, 244), Size = UDim2.new(1, -32, 1, -260), BackgroundTransparency = 1, ScrollBarThickness = 6, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, {
		make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	-- shrink to fit short screens (phones in landscape)
	local scale = make("UIScale", { Parent = el.results })
	local function fit()
		local cam = workspace.CurrentCamera
		local h = cam and cam.ViewportSize.Y or 800
		scale.Scale = math.clamp((h - 40) / RESULTS_HEIGHT, 0.5, 1)
	end
	fit()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	end
end

-- the card Client/Celebrations draws the local player's progress into
function UI.resultsCard()
	return el.resultsCard
end

function UI.init(opts)
	onSettings = opts and opts.onSettings
	actionCallback = opts and opts.onAction
	gui = make("ScreenGui", { Name = "HopstormUI", ResetOnSpawn = false, IgnoreGuiInset = true, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
	buildHUD()
	buildLobbyBar()
	buildShop()
	buildSettings()
	buildResults()
	gui.Parent = player:WaitForChild("PlayerGui")
end

--------------------------------------------------------------------------
-- Profile / shop
--------------------------------------------------------------------------
function UI.setProfile(p)
	profile = p
	if not p then
		return
	end
	el.sparks.Text = string.format("Sparks: %d   Lv %d", p.Sparks, p.Level)
	local r = p.Rank or {}
	if (r.placementsLeft or 0) > 0 then
		el.rank.Text = string.format("Ranked: placing (%d left)", r.placementsLeft)
	else
		el.rank.Text = string.format("%s %s  -  %d RP", r.tier or "", r.division or "", r.rp or 0)
	end
	if p.MemoryMode and not UI._warnedMemory then
		UI._warnedMemory = true
		UI.toast("Studio: DataStores off, progress won't save. Enable API access in Game Settings.", 6)
	end
	UI.refreshSettings()
	if el.shop.Visible then
		UI.refreshShop()
	end
	if onSettings then
		onSettings(p.Settings)
	end
end

function UI.refreshSettings()
	local s = profile and profile.Settings or {}
	el.reduceBtn.Text = "Reduce Effects: " .. (s.ReduceEffects and "On" or "Off")
	el.oppBtn.Text = "Opponent Cosmetics: " .. (s.OpponentCosmetics or "Full")
end

function UI.toggleShop()
	el.shop.Visible = not el.shop.Visible
	if el.shop.Visible then
		UI.refreshShop()
	end
end

local function earnText(source)
	local kind, a = string.match(source or "", "^(%w+):([^:]+)")
	local map = {
		level = "Reach level %s",
		wins = "Win %s races",
		stomps = "Stomp %s Gremlins",
		height = "Reach %s m",
		heightBadge = "Reach %s m",
		endlessHeight = "Reach %s m in Endless",
		rank = "Reach %s rank",
		dailies = "Finish %s daily challenges",
		seasonTop = "Finish a season in the top %s",
		pass = "Storm Pass reward",
	}
	if kind == "surviveRace" then
		return "Survive a full 3:00 race"
	end
	return map[kind] and string.format(map[kind], a) or "Earned in game"
end

local function shopRow(order, item)
	local owned = profile and profile.Owned[item.id]
	local equipped = profile and profile.Equipped[item.slot] == item.id
	local row = make("Frame", { Parent = el.list, LayoutOrder = order, Size = UDim2.new(1, -10, 0, 54), BackgroundColor3 = MIDNIGHT }, { corner(10) })
	make("Frame", { Parent = row, Size = UDim2.new(0, 6, 1, 0), BackgroundColor3 = Cosmetics.RarityColor[item.rarity] or PEARL }, { corner(3) })
	label({ Parent = row, Position = UDim2.fromOffset(16, 4), Size = UDim2.new(0.5, -16, 0, 26), TextXAlignment = Enum.TextXAlignment.Left, Text = item.name })
	label({ Parent = row, Position = UDim2.fromOffset(16, 30), Size = UDim2.new(0.5, -16, 0, 18), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold, TextColor3 = Cosmetics.RarityColor[item.rarity] or PEARL, Text = item.rarity .. (item.earnSource and ("  -  " .. earnText(item.earnSource)) or "") })
	local x = -8
	local function addBtn(text, color, fn)
		local b = button({ Parent = row, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, x, 0.5, 0), Size = UDim2.fromOffset(120, 38), Text = text, BackgroundColor3 = color }, fn)
		x -= 128
		return b
	end
	if owned then
		if equipped then
			if Cosmetics.RequiredSlots[item.slot] then
				addBtn("EQUIPPED", PEARL, function() end)
			else
				addBtn("UNEQUIP", PEARL, function()
					Remotes.ShopAction:FireServer({ op = "unequip", slot = item.slot })
				end)
			end
		else
			addBtn("EQUIP", MINT, function()
				Remotes.ShopAction:FireServer({ op = "equip", id = item.id })
			end)
		end
	else
		if type(item.priceRobux) == "number" then
			addBtn("R$ " .. item.priceRobux, Color3.fromHex("#2EC4B6"), function()
				Remotes.ShopAction:FireServer({ op = "robux", id = item.id })
			end)
		end
		if type(item.priceSparks) == "number" then
			addBtn(item.priceSparks .. " Sparks", YELLOW, function()
				Remotes.ShopAction:FireServer({ op = "buy", id = item.id })
			end)
		end
	end
end

function UI.refreshShop()
	for _, c in el.list:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	if currentTab == "Crates & Packs" then
		local C = Cosmetics.Crate
		local free = profile and profile.FreeCrates or 0
		local row = make("Frame", { Parent = el.list, LayoutOrder = 1, Size = UDim2.new(1, -10, 0, 90), BackgroundColor3 = MIDNIGHT }, { corner(10) })
		label({ Parent = row, Position = UDim2.fromOffset(16, 6), Size = UDim2.new(0.6, 0, 0, 30), TextXAlignment = Enum.TextXAlignment.Left, Text = "Sky Crate" })
		local odds = {}
		for _, r in { "Common", "Rare", "Epic", "Legendary" } do
			table.insert(odds, string.format("%s %d%%", r, math.round((C.odds[r] or 0) * 100)))
		end
		label({ Parent = row, Position = UDim2.fromOffset(16, 38), Size = UDim2.new(0.62, 0, 0, 44), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Font = Enum.Font.GothamBold, TextWrapped = true, Text = table.concat(odds, " - ") .. string.format(". Epic+ at least every %d, Legendary every %d. Sparks only.", C.pity.EpicOrBetterEvery, C.pity.LegendaryEvery) })
		button({ Parent = row, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(160, 44), Text = free > 0 and ("OPEN FREE (" .. free .. ")") or (C.priceSparks .. " Sparks") }, function()
			Remotes.ShopAction:FireServer({ op = "crate" })
		end)
		for i, p in Cosmetics.Catalog.products or {} do
			if p.type == "DeveloperProduct" then
				local owned = profile and profile.Flags and (profile.Flags["bought_" .. p.id] or profile.Flags[p.id])
				local r2 = make("Frame", { Parent = el.list, LayoutOrder = 1 + i, Size = UDim2.new(1, -10, 0, 54), BackgroundColor3 = MIDNIGHT }, { corner(10) })
				label({ Parent = r2, Position = UDim2.fromOffset(16, 10), Size = UDim2.new(0.6, 0, 0, 32), TextXAlignment = Enum.TextXAlignment.Left, Text = p.name })
				button({ Parent = r2, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(140, 38), Text = owned and "OWNED" or ("R$ " .. p.priceRobux), BackgroundColor3 = owned and PEARL or Color3.fromHex("#2EC4B6") }, function()
					if not owned then
						Remotes.ShopAction:FireServer({ op = "robux", id = p.id })
					end
				end)
			end
		end
		return
	end
	local items = table.clone(Cosmetics.inSlot(currentTab))
	table.sort(items, function(a, b)
		local ao, bo = profile and profile.Owned[a.id] and 0 or 1, profile and profile.Owned[b.id] and 0 or 1
		if ao ~= bo then
			return ao < bo
		end
		local ar, br = Cosmetics.RarityOrder[a.rarity] or 0, Cosmetics.RarityOrder[b.rarity] or 0
		if ar ~= br then
			return ar < br
		end
		return a.name < b.name
	end)
	for i, item in items do
		shopRow(i, item)
	end
	if currentTab == "Emote" or currentTab == "LobbyPet" or currentTab == "ResultsPose" then
		label({ Parent = el.list, LayoutOrder = 999, Size = UDim2.new(1, -10, 0, 26), Font = Enum.Font.GothamBold, TextColor3 = PEARL, Text = "Shown in the lobby and results only (coming in the next update)." })
	end
end

function UI.onShopResult(res)
	if type(res) ~= "table" then
		return
	end
	UI.toast(res.message or (res.ok and "Done" or "Failed"), 3, not res.ok)
end

--------------------------------------------------------------------------
-- Match flow
--------------------------------------------------------------------------
function UI.onMatchState(newState)
	ms = newState
	local inLobby = ms.phase == "Waiting" or ms.phase == "Intermission"
	el.lobby.Visible = inLobby
	el.shopBtn.Visible = inLobby
	el.setBtn.Visible = inLobby
	if not inLobby then
		el.shop.Visible = false
		el.settings.Visible = false
	end
	el.results.Visible = ms.phase == "Results" and el.results.Visible
	el.bar.Visible = ms.phase == "Racing" or ms.phase == "Countdown"
	el.center.Visible = false
	if ms.phase ~= "Results" then
		el.results.Visible = false
	end
	if ms.phase == "Countdown" then
		el.resultsCard.Visible = false
		el.pom.Text = ""
	end
	for _, d in el.dots do
		d:Destroy()
	end
	el.dots = {}
	if el.squallDot then
		el.squallDot:Destroy()
		el.squallDot = nil
	end
	if ms.roster and el.bar.Visible then
		for _, r in ms.roster do
			local me = r.userId == player.UserId
			el.dots[r.userId] = make("Frame", { Parent = el.bar, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromOffset(me and 18 or 12, me and 18 or 12), BackgroundColor3 = me and YELLOW or PEARL, ZIndex = me and 3 or 2 }, { corner(9) })
		end
		el.squallDot = make("Frame", { Parent = el.bar, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 1), Size = UDim2.new(1, 6, 0, 4), BackgroundColor3 = Color3.fromHex("#8E86C9"), ZIndex = 1 })
	end
end

function UI.flashCenter(text, color, seconds)
	el.center.Text = text
	el.center.TextColor3 = color or PEARL
	el.center.Visible = true
	task.delay(seconds or 2.5, function()
		if el.center.Text == text then
			el.center.Visible = false
		end
	end)
end

function UI.onFeed(item)
	if type(item) ~= "table" then
		return
	end
	local l = label({ Parent = el.feed, Size = UDim2.new(1, 0, 0, 24), TextXAlignment = Enum.TextXAlignment.Right, Font = Enum.Font.GothamBold, TextColor3 = item.kind == "elim" and Color3.fromHex("#FFB3B3") or PEARL, Text = item.text })
	task.delay(6, function()
		l:Destroy()
	end)
	local kids = el.feed:GetChildren()
	if #kids > 7 then
		for _, c in kids do
			if c:IsA("TextLabel") then
				c:Destroy()
				break
			end
		end
	end
end

local toastId = 0
function UI.toast(text, seconds, isError)
	toastId += 1
	local id = toastId
	el.toast.Text = text
	el.toast.TextColor3 = isError and Color3.fromHex("#FFB3B3") or PEARL
	el.toast.Visible = true
	task.delay(seconds or 3, function()
		if toastId == id then
			el.toast.Visible = false
		end
	end)
end

local REASON_TEXT = {
	Survived = "Survived",
	Squall = "Squall",
	Fell = "Fell",
	Left = "Left",
	AFK = "AFK",
}

function UI.onResults(res)
	for _, c in el.resultsList:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	el.resultsTitle.Text = res.ranked and "RANKED RESULTS" or "RESULTS"
	el.pom.Text = res.playOfMatch and ("Play of the match: " .. res.playOfMatch) or ""
	for _, row in res.rows do
		local me = row.userId == player.UserId
		local f = make("Frame", { Parent = el.resultsList, LayoutOrder = row.place, Size = UDim2.new(1, -8, 0, 40), BackgroundColor3 = me and Color3.fromHex("#3A3570") or MIDNIGHT }, { corner(8) })
		local reason = REASON_TEXT[row.reason] or string.gsub(tostring(row.reason), "^Hazard:", "")
		local text = string.format("%d.  %s   %d m   %s", row.place, row.name, row.heightM, reason)
		label({ Parent = f, Position = UDim2.fromOffset(10, 4), Size = UDim2.new(0.62, 0, 1, -8), TextXAlignment = Enum.TextXAlignment.Left, Text = text, TextColor3 = row.place == 1 and YELLOW or PEARL })
		local rewards = {}
		if res.rewards then
			table.insert(rewards, "+" .. row.sparks .. " Sparks")
		end
		if row.rpDelta then
			table.insert(rewards, (row.rpDelta >= 0 and "+" or "") .. row.rpDelta .. " RP")
		end
		label({ Parent = f, Position = UDim2.new(0.62, 0, 0, 6), Size = UDim2.new(0.26, 0, 1, -12), TextXAlignment = Enum.TextXAlignment.Right, Font = Enum.Font.GothamBold, TextColor3 = MINT, Text = table.concat(rewards, "  ") })
		if not me then
			button({ Parent = f, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -4, 0.5, 0), Size = UDim2.new(0.1, 0, 0, 28), Text = "Report", BackgroundColor3 = PEARL }, function()
				Remotes.Report:FireServer({ userId = row.userId, reason = "cheating" })
				UI.toast("Thanks, the report was sent with the match data.", 3)
			end)
		end
		if me and row.newlyUnlocked and #row.newlyUnlocked > 0 then
			local names = {}
			for _, id in row.newlyUnlocked do
				local item = Cosmetics.get(id)
				table.insert(names, item and item.name or id)
			end
			UI.toast("Unlocked: " .. table.concat(names, ", "), 5)
		end
	end
	el.results.Visible = true
end

--------------------------------------------------------------------------
-- Per-frame HUD (called by Main with RaceClient read-outs)
--------------------------------------------------------------------------
local lastCount = nil
function UI.update(info)
	if not ms then
		return
	end
	local now = workspace:GetServerTimeNow()
	local phase = ms.phase
	if phase == "Waiting" then
		el.top.Text = "Waiting for players..."
		el.sub.Text = string.format("Need %d to start", Config.Match.MinPlayers)
	elseif phase == "Intermission" then
		el.top.Text = "Next race in " .. fmtTime(ms.endsAt - now)
		el.sub.Text = "Squall Race - climb, survive, outlast"
	elseif phase == "Countdown" then
		el.top.Text = "Get ready!"
		el.sub.Text = ms.ranked and "RANKED" or ""
	elseif phase == "Racing" then
		el.top.Text = fmtTime(ms.endsAt - now)
		local alive = 0
		for _, h in info.heights or {} do
			if h.alive then
				alive += 1
			end
		end
		el.sub.Text = string.format("%d left%s", alive, info.spectating and "   (spectating: Q / E to switch)" or "")
	elseif phase == "Results" then
		el.top.Text = "Results"
		el.sub.Text = ""
	end

	-- countdown
	if phase == "Countdown" and ms.goTime then
		local left = math.ceil(ms.goTime - now)
		el.countdown.Visible = true
		el.countdown.Text = left > 0 and tostring(left) or "GO!"
		if left ~= lastCount then
			lastCount = left
			el.countdown.Size = UDim2.fromOffset(360, 190)
			TweenService:Create(el.countdown, TweenInfo.new(0.3), { Size = UDim2.fromOffset(300, 160) }):Play()
		end
	elseif phase == "Racing" and ms.goTime and now - ms.goTime < 0.8 then
		el.countdown.Visible = true
		el.countdown.Text = "GO!"
	else
		el.countdown.Visible = false
	end

	-- in-race HUD
	local s = info.state
	local racing = phase == "Racing" or phase == "Countdown"
	el.height.Visible = racing and s ~= nil
	el.warn.Visible = false
	el.held.Visible = false
	if racing and s then
		el.height.Text = string.format("%d m", math.floor(s.maxY / Config.STUDS_PER_METRE))
		local d = info.squallDistance
		if s.alive and d and d < 25 then
			el.warn.Visible = true
			el.warn.Text = string.format("SQUALL %d m BELOW", math.max(0, math.floor(d / Config.STUDS_PER_METRE)))
		end
		local touch = UserInputService.TouchEnabled
		if s.alive and (s.held or touch) then
			el.held.Visible = true
			el.held.Text = s.held == "BubbleShield" and "SHIELD\n(Action)" or (s.held == "Featherfall" and "FEATHER\n(auto)" or "ACTION")
		end
	end

	-- progress bar: everyone's height relative to the leader
	if el.bar.Visible and info.heights then
		local top = 10
		for _, h in info.heights do
			top = math.max(top, h.heightM)
		end
		if s then
			top = math.max(top, math.floor(s.maxY / Config.STUDS_PER_METRE))
		end
		for uid, dot in el.dots do
			do
				local h = info.heights[uid]
				local m = h and h.heightM or 0
				if uid == player.UserId and s then
					m = math.floor(s.maxY / Config.STUDS_PER_METRE)
				end
				dot.Position = UDim2.fromScale(0.5, 1 - math.clamp(m / top, 0, 1))
				dot.BackgroundTransparency = (h and not h.alive) and 0.6 or 0
			end
		end
		if el.squallDot and info.squallY then
			local m = info.squallY / Config.STUDS_PER_METRE
			el.squallDot.Position = UDim2.fromScale(0.5, 1 - math.clamp(m / top, 0, 1))
		end
	end
end

return UI
