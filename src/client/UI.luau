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
local HopperView = require(script.Parent.HopperView)

local UI = {}

local player = Players.LocalPlayer
local NAVY = Color3.fromHex("#161735")
local MIDNIGHT = Color3.fromHex("#302B61")
local YELLOW = Color3.fromHex("#FFDA61")
local PEARL = Color3.fromHex("#EDEFF7")
local RED = Color3.fromHex("#BD325A")
local MINT = Color3.fromHex("#74F8DA")

local LILAC = Color3.fromHex("#BAABFF")
local bestAtStart, milestone = 0, 0
local regionTint = {meadow=MINT, clouds=Color3.fromHex("FFBCD7"), thunder=LILAC, eye=YELLOW}
local muted = false
local profile = nil
local ms = nil
local gui
local el = {}
local currentTab = "Hopper"
local previewable = { Hopper=true, Headwear=true, Wings=true, Cape=true, BounceTrail=true }
local previewId, previewModel, previewStarted
local previewRows = {}
local slotTabs = {}
local emptyStyle = { Headwear = "hat_none", Wings = "wings_none", Cape = "cape_none" }

local function equippedId(p, slot)
	return (p and p.Equipped[slot]) or emptyStyle[slot]
end
local onSettings = nil
local onDaily = nil
local dailyVote = false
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

local function trim(color, thickness)
	return make("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = color, Thickness = thickness or 2 })
end

local function card(parent, name, anchor, pos, size, accent)
	return make("Frame", {
		Parent = parent, Name = name, AnchorPoint = anchor, Position = pos, Size = size,
		BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
	}, {
		corner(16), trim(accent or LILAC),
		make("UIGradient", { Color = ColorSequence.new(MIDNIGHT, NAVY), Rotation = 78 }),
	})
end

local function reduced()
	return profile and profile.Settings and profile.Settings.ReduceEffects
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
	local b = make("TextButton", props, { corner(11), trim(NAVY, 1), make("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 3), PaddingBottom = UDim.new(0, 3) }) })
	make("UITextSizeConstraint", { Parent = b, MaxTextSize = 23 })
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
	el.header = card(gui, "RaceClock", Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 8), UDim2.fromOffset(288, 62), LILAC)
	el.weather = label({
		Name = "Weather", Parent = el.header, Position = UDim2.new(0, 12, 1, 6),
		Size = UDim2.new(1, -24, 0, 24), BackgroundTransparency = 0,
		Text = "", TextColor3 = NAVY, TextStrokeTransparency = 1, Visible = false,
	})
	corner(12).Parent = el.weather
	el.top = label({ Name = "Top", Parent = el.header, Position = UDim2.fromOffset(8, 4), Size = UDim2.new(1, -16, 0, 31), Text = "HOPSTORM" })
	el.sub = label({ Name = "Sub", Parent = el.header, Position = UDim2.fromOffset(10, 37), Size = UDim2.new(1, -20, 0, 17), Font = Enum.Font.GothamBold, TextColor3 = MINT, Text = "" })
	el.countdown = label({ Name = "Countdown", Parent = gui, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.46), Size = UDim2.fromOffset(210, 122), TextColor3 = YELLOW, TextStrokeTransparency = 0, Text = "", Visible = false })
	make("UIStroke", { Parent = el.countdown, Color = NAVY, Thickness = 5 })
	el.center = label({ Name = "Center", Parent = gui, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromScale(0.77, 0.09), TextStrokeTransparency = 0, Text = "", Visible = false })
	make("UIStroke", { Parent = el.center, Color = NAVY, Thickness = 3 })
	make("UISizeConstraint", { Parent = el.center, MaxSize = Vector2.new(520, 50) })

	el.altimeter = card(gui, "Altitude", Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -12), UDim2.fromOffset(166, 70), MINT)
	el.altimeter.Visible = false
	el.height = label({ Name = "Height", Parent = el.altimeter, Position = UDim2.fromOffset(6, 1), Size = UDim2.new(1, -12, 0, 36), Text = "" })
	el.goal = label({ Parent = el.altimeter, Position = UDim2.fromOffset(8, 37), Size = UDim2.new(1, -16, 0, 15), Font = Enum.Font.GothamBold, TextColor3 = MINT, Text = "" })
	local track = make("Frame", { Parent = el.altimeter, Position = UDim2.fromOffset(16, 57), Size = UDim2.new(1, -32, 0, 5), BackgroundColor3 = MIDNIGHT, BorderSizePixel = 0 }, { corner(4) })
	el.fill = make("Frame", { Parent = track, Size = UDim2.fromScale(0, 1), BackgroundColor3 = MINT, BorderSizePixel = 0 }, { corner(4) })
	el.warn = label({ Name = "SquallWarn", Parent = el.altimeter, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -8), Size = UDim2.fromOffset(176, 23), BackgroundTransparency = 0, BackgroundColor3 = RED, TextColor3 = PEARL, Text = "", Visible = false })
	corner(10).Parent = el.warn

	-- progress bar (left)
	el.bar = make("Frame", { Name = "Progress", Parent = gui, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 18, 0.5, 0), Size = UDim2.new(0, 14, 0.55, 0), BackgroundColor3 = NAVY, BackgroundTransparency = 0.3, Visible = false }, { corner(7), trim(NAVY) })
	el.dots = {}

	-- held power-up + action button
	el.held = button({ Name = "Action", Parent = gui, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -24, 1, -24), Size = UDim2.fromOffset(94, 94), Text = "", Visible = false, BackgroundColor3 = MIDNIGHT, TextColor3 = YELLOW }, function()
		if actionCallback then
			actionCallback()
		end
	end)
	el.held:FindFirstChildOfClass("UIStroke").Color = YELLOW
	el.held.Modal = false
	el.held:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)

	-- feed
	el.feed = make("Frame", { Name = "Feed", Parent = gui, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 82), Size = UDim2.new(0.24, 0, 0, 120), BackgroundTransparency = 1 }, {
		make("UIListLayout", { VerticalAlignment = Enum.VerticalAlignment.Top, HorizontalAlignment = Enum.HorizontalAlignment.Right, Padding = UDim.new(0, 4) }),
	})

	-- toast
	el.toast = label({ Name = "Toast", Parent = gui, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -126), Size = UDim2.new(0.84, 0, 0, 34), ZIndex = 15, BackgroundTransparency = 0.2, BackgroundColor3 = MIDNIGHT, Text = "", Visible = false })
	corner(10).Parent = el.toast
	make("UISizeConstraint", { Parent = el.toast, MaxSize = Vector2.new(520, 34) })
	make("UITextSizeConstraint", { Parent = el.toast, MaxTextSize = 21 })
end

local status = { names = {}, ids = {}, heats = 0, racing = 0, online = 1, dailyCount = 0 }
local inviting = false
local function invite()
	if inviting then return end
	inviting = true
	local social = game:GetService("SocialService")
	local ok, allowed = pcall(function() return social:CanSendGameInviteAsync(player) end)
	if ok and allowed and ms and ms.phase == "Waiting" then
		ok = pcall(function() social:PromptGameInvite(player) end)
	else
		ok = false
	end
	if not ok then UI.toast("Invites unavailable here. Try a published server.", 3) end
	inviting = false
end

local function buildQueue()
	local dock = card(gui, "RaceLobby", Vector2.new(1,1), UDim2.new(1,-16,1,-16), UDim2.fromOffset(416,168), MINT)
	el.dock = dock
	dock.Visible = false
	local function line(y,h,color)
		return label({Parent=dock, Position=UDim2.fromOffset(14,y), Size=UDim2.new(1,-28,0,h),
			Text="", TextColor3=color, TextXAlignment=Enum.TextXAlignment.Left})
	end
	el.queueTitle = line(8,24,YELLOW)
	el.queueNote = line(34,18,PEARL)
	el.queueNote.Font = Enum.Font.GothamBold
	el.seats = {}
	local capacity = Config.Match.HeatSize
	for i=1,capacity do
		local seat = make("Frame", {Parent=dock, Position=UDim2.new((i-1)/capacity,12-(i-1)*24/capacity,0,59),
			Size=UDim2.new(1/capacity,-7,0,41), BackgroundColor3=MIDNIGHT, BorderSizePixel=0}, {corner(9)})
		local portrait = make("ImageLabel", {Parent=seat, BackgroundTransparency=1, Size=UDim2.fromScale(1,1),
			ScaleType=Enum.ScaleType.Crop, Image=""}, {corner(9)})
		local number = label({Parent=seat, Size=UDim2.fromScale(1,1), Text=tostring(i), TextColor3=LILAC})
		make("UITextSizeConstraint",{Parent=number,MaxTextSize=15})
		el.seats[i] = {frame=seat, image=portrait, number=number}
	end
	local function choice(x,w,caption,color,callback)
		return button({Parent=dock,Position=UDim2.new(x,12-20*x,1,-56),Size=UDim2.new(w,-20*w-5,0,44),
			Text=caption,BackgroundColor3=color},callback)
	end
	el.join = choice(0,0.48,"JOIN RACE",MINT,function()
		if not profile then return end
		Remotes.QueueAction:FireServer(status.queued and "leave" or "join")
	end)
	el.solo = choice(0.48,0.23,"SOLO",YELLOW,function()
		if profile then Remotes.QueueAction:FireServer("solo") end
	end)
	choice(0.71,0.29,"INVITE",LILAC,invite)
	Remotes.LobbyStatus.OnClientEvent:Connect(function(snapshot)
		status = snapshot
		for i, seat in el.seats do
			local uid = status.ids[i]
			seat.number.Visible = not uid or uid <= 0
			seat.number.Text = uid and "P"..i or tostring(i)
			seat.frame.BackgroundColor3 = uid and (uid == player.UserId and MINT or LILAC) or MIDNIGHT
			seat.number.TextColor3 = uid and NAVY or LILAC
			if seat.uid ~= uid then
				seat.uid = uid
				seat.image.Image = uid and uid > 0 and ("rbxthumb://type=AvatarHeadShot&id="..uid.."&w=150&h=150") or ""
			end
		end
	end)
end

local function updateQueue(now, lobby)
	el.dock.Visible = lobby and not el.shop.Visible and not el.settings.Visible
	if not el.dock.Visible then return end
	local n = #status.names
	local cap = Config.Match.HeatSize
	local seconds = status.endsAt and math.max(0,math.ceil(status.endsAt-now))
	local heading = status.queued and "YOU'RE IN" or "PUBLIC RACE"
	el.queueTitle.Text = string.format("%s   %d/%d%s", heading,n,cap,seconds and ("   •   "..seconds.."s") or "")
	if n == 0 then
		el.queueNote.Text = "Join with 2–8 players or start solo"
	elseif not seconds then
		el.queueNote.Text = status.queued and "Waiting for one more player • Invite a friend" or status.names[1].." is waiting for a rival"
	else
		local mode = status.dailyCount * 2 > n and "Daily Summit" or "Squall Race"
		el.queueNote.Text = mode.."   •   "..table.concat(status.names,", ",1,math.min(n,2))..(n>2 and ("  +"..(n-2)) or "")
	end
	el.join.Text = not profile and "LOADING" or (status.queued and "LEAVE QUEUE" or "JOIN RACE")
	el.join.BackgroundColor3 = status.queued and Color3.fromHex("#FFADB8") or MINT
end


local function buildLobbyBar()
	el.daily = button({
		Name = "DailySummit", Parent = gui, AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -72), Size = UDim2.fromOffset(248, 42),
		Text = "Daily Summit vote   OFF", BackgroundColor3 = LILAC, Visible = false,
	}, function()
		if not onDaily then return end
		dailyVote = not dailyVote
		onDaily(dailyVote)
		UI.toast(dailyVote and "Majority wins. Replay today’s tower to race your ghost." or "Voting for a regular race.", 3)
	end)
	el.lobby = card(gui, "LobbyBar", Vector2.new(), UDim2.fromOffset(14, 8), UDim2.fromOffset(236, 74), MINT)
	el.xp = make("Frame", { Parent = el.lobby, Position = UDim2.fromOffset(12, 63), Size = UDim2.new(), BackgroundColor3 = MINT, BorderSizePixel = 0 }, { corner(4) })
	el.sparks = label({ Parent = el.lobby, Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 30), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = MINT, Text = "Sparks: -" })
	el.rank = label({ Parent = el.lobby, Position = UDim2.fromOffset(12, 37), Size = UDim2.new(1, -24, 0, 19), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold, TextColor3 = YELLOW, Text = "" })
	el.shopBtn = button({ Name = "ShopBtn", Parent = gui, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 16, 1, -16), Size = UDim2.fromOffset(120, 48), Text = "SHOP" }, function()
		UI.toggleShop()
	end)
	el.setBtn = button({ Name = "SettingsBtn", Parent = gui, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 144, 1, -16), Size = UDim2.fromOffset(120, 48), Text = "SETTINGS", BackgroundColor3 = PEARL }, function()
		el.shop.Visible = false
		el.settings.Visible = not el.settings.Visible
	end)
end

local function releasePreview()
	if previewModel then
		previewModel:Destroy()
		previewModel = nil
	end
end

local function layoutActions()
	local controls = el.previewActions:GetChildren()
	local stacked = #controls == 2 and gui.AbsoluteSize.X < 440 and gui.AbsoluteSize.Y >= 480
	local height = stacked and 88 or 44
	el.previewName.Size = UDim2.new(1, 0, 1, -height)
	el.previewActions.Position = UDim2.new(0, 0, 1, -height)
	el.previewActions.Size = UDim2.new(1, 0, 0, height)
	for i, control in controls do
		if stacked then
			control.Size = UDim2.new(1, 0, 0.5, -2)
			control.Position = UDim2.fromScale(0, (i - 1) / 2)
		else
			control.Size = UDim2.new(1 / #controls, -4, 1, 0)
			control.Position = UDim2.fromScale((i - 1) / #controls, 0)
		end
	end
end

local function layoutShop()
	local size = gui.AbsoluteSize
	local tabWidth = math.clamp(math.floor(size.X * 0.21), 74, 150)
	local height = previewable[currentTab] and math.clamp(math.floor(size.Y * 0.24), 76, 152) or 0
	for slot, tab in slotTabs do
		tab.BackgroundColor3 = slot == currentTab and MINT or MIDNIGHT
		tab.TextColor3 = slot == currentTab and NAVY or PEARL
	end
	local offset = height > 0 and height + 8 or 0
	local portrait = math.max(0, math.min(height - 8, math.max(68, math.floor((size.X - tabWidth - 56) * 0.38))))
	el.tabs.Size = UDim2.new(0, tabWidth, 1, -68)
	el.preview.Visible = height > 0
	el.preview.Position = UDim2.fromOffset(tabWidth + 20, 56)
	el.preview.Size = UDim2.new(1, -tabWidth - 42, 0, height)
	el.viewport.Size = UDim2.fromOffset(portrait, portrait)
	el.previewInfo.Position = UDim2.fromOffset(portrait + 6, 4)
	el.previewInfo.Size = UDim2.new(1, -portrait - 14, 1, -8)
	el.list.Position = UDim2.fromOffset(tabWidth + 20, 56 + offset)
	el.list.Size = UDim2.new(1, -tabWidth - 32, 1, -68 - offset)
	layoutActions()
end

local function buildShop()
	el.shop = make("Frame", { Name = "Shop", Parent = gui, Active = true, ZIndex = 10, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0.7, 0, 0.72, 0), BackgroundColor3 = NAVY, BackgroundTransparency = 0.05, Visible = false }, { corner(16), make("UISizeConstraint", { MaxSize = Vector2.new(900, 640) }) })
	label({ Parent = el.shop, Position = UDim2.fromOffset(16, 8), Size = UDim2.new(0.5, 0, 0, 40), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = YELLOW, Text = "BOUTIQUE" })
	el.balance = label({ Parent = el.shop, Position = UDim2.new(0.5, 0, 0, 14), Size = UDim2.new(0.5, -70, 0, 26), TextXAlignment = Enum.TextXAlignment.Right, Font = Enum.Font.GothamBold, TextColor3 = PEARL, Text = "Loading..." })
	button({ Parent = el.shop, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 10), Size = UDim2.fromOffset(44, 36), Text = "X", BackgroundColor3 = RED, TextColor3 = PEARL }, function()
		el.shop.Visible = false
	end)
	el.tabs = make("ScrollingFrame", { Parent = el.shop, Position = UDim2.fromOffset(12, 56), Size = UDim2.new(0, 150, 1, -68), BackgroundTransparency = 1, ScrollBarThickness = 4, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, {
		make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local tabs = table.clone(Cosmetics.Slots)
	table.insert(tabs, "Crates & Packs")
	for index, slot in tabs do
		slotTabs[slot] = button({ Parent = el.tabs, LayoutOrder = index, Size = UDim2.new(1, -8, 0, 40), Text = slot, BackgroundColor3 = MIDNIGHT, TextColor3 = PEARL }, function()
			releasePreview()
			previewId = nil
			currentTab = slot
			el.list.CanvasPosition = Vector2.zero
			UI.refreshShop()
		end)
	end
	el.list = make("ScrollingFrame", { Parent = el.shop, Position = UDim2.fromOffset(172, 56), Size = UDim2.new(1, -184, 1, -68), BackgroundTransparency = 1, ScrollBarThickness = 6, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, {
		make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	el.preview = card(el.shop, "FittingRoom", Vector2.zero, UDim2.new(), UDim2.new(), MINT)
	el.viewport = make("ViewportFrame", {
		Name = "HopperPreview", Parent = el.preview, BackgroundColor3 = Color3.fromHex("94B1DD"), BackgroundTransparency = 0.08,
		AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 4, 0.5, 0),
		Ambient = Color3.fromRGB(185, 182, 210), LightColor = Color3.fromRGB(255, 246, 218),
		LightDirection = Vector3.new(-1, -2, 2),
	})
	corner(14).Parent = el.viewport
	el.previewCamera = make("Camera", {
		Parent = el.viewport, FieldOfView = 32,
		CFrame = CFrame.lookAt(Vector3.new(0, 0.4, -7.1), Vector3.new(0, 0.1, 0)),
	})
	el.viewport.CurrentCamera = el.previewCamera
	el.previewInfo = make("Frame", { Parent = el.preview, BackgroundTransparency = 1 })
	el.previewName = label({ Parent = el.previewInfo, Size = UDim2.new(1, 0, 1, -44), Text = "" })
	make("UITextSizeConstraint", { Parent = el.previewName, MaxTextSize = 29 })
	el.previewActions = make("Frame", { Parent = el.previewInfo, BackgroundTransparency = 1,
		Position = UDim2.new(0, 0, 1, -44), Size = UDim2.new(1, 0, 0, 44) })
	el.shop:GetPropertyChangedSignal("Visible"):Connect(function()
		if not el.shop.Visible then
			releasePreview()
			previewId = nil
		end
	end)
end

local function buildSettings()
	el.settings = make("Frame", { Name = "Settings", Parent = gui, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 16, 1, -76), Size = UDim2.fromOffset(290, 194), BackgroundColor3 = NAVY, Visible = false }, { corner(12) })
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
	el.muteBtn = button({ Parent = el.settings, Position = UDim2.fromOffset(12, 144), Size = UDim2.new(1, -24, 0, 40), Text = "Music: On", BackgroundColor3 = MINT }, function()
		muted = not muted
		require(script.Parent.Music).setMuted(muted)
		el.muteBtn.Text = muted and "Music: Off" or "Music: On"
	end)
end

local function buildResults()
	el.results = card(gui, "Results", Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.new(1, -24, 1, -24), YELLOW)
	el.results.Visible = false
	make("UISizeConstraint", { Parent = el.results, MaxSize = Vector2.new(650, 480) })
	el.summary = label({ Parent = el.results, Position = UDim2.fromOffset(16, 53), Size = UDim2.new(1, -32, 0, 24), TextColor3 = MINT, Text = "" })
	el.resultsTitle = label({ Parent = el.results, Position = UDim2.fromOffset(16, 8), Size = UDim2.new(1, -32, 0, 44), TextColor3 = YELLOW, Text = "RESULTS" })
	el.again = button({Parent=el.results, AnchorPoint=Vector2.new(0.5,1), Position=UDim2.new(0.5,0,1,-10),
		Size=UDim2.new(1,-24,0,42), Text="JOIN NEXT PUBLIC RACE", BackgroundColor3=MINT},function()
		Remotes.QueueAction:FireServer("again")
	end)
	Remotes.QueueAction.OnClientEvent:Connect(function(queued)
		el.again.Text = queued and "QUEUED  •  CANCEL" or "JOIN NEXT PUBLIC RACE"
		el.again.BackgroundColor3 = queued and YELLOW or MINT
	end)
	el.resultsList = make("ScrollingFrame", { Parent = el.results, Position = UDim2.fromOffset(12, 88), Size = UDim2.new(1, -24, 1, -148), BackgroundTransparency = 1, ScrollBarThickness = 6, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, {
		make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
end

function UI.init(opts)
	onSettings = opts and opts.onSettings
	onDaily = opts and opts.onDaily
	actionCallback = opts and opts.onAction
	gui = make("ScreenGui", { Name = "HopstormUI", ResetOnSpawn = false, ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets, ZIndexBehavior = Enum.ZIndexBehavior.Sibling })
	buildHUD()
	buildLobbyBar()
	buildQueue()
	buildShop()
	buildSettings()
	buildResults()
	gui.Parent = player:WaitForChild("PlayerGui")
	local starter = game:GetService("StarterGui")
	local hidden = {}
	local function suppress(kind, hide)
		if hide == (hidden[kind] ~= nil) then return end
		pcall(function()
			if hide then
				local enabled = starter:GetCoreGuiEnabled(kind)
				starter:SetCoreGuiEnabled(kind, false)
				hidden[kind] = enabled
			else
				starter:SetCoreGuiEnabled(kind, hidden[kind])
				hidden[kind] = nil
			end
		end)
	end
	local function overlays()
		local modal = el.shop.Visible or el.settings.Visible
		suppress(Enum.CoreGuiType.PlayerList, modal or gui.AbsoluteSize.X < 1000)
		suppress(Enum.CoreGuiType.Chat, modal)
	end
	for _, panel in {el.shop, el.settings} do
		panel:GetPropertyChangedSignal("Visible"):Connect(overlays)
	end
	local function resize()
		local size = gui.AbsoluteSize
		local compact = size.X < 812
		overlays()
		local narrow = size.X < 730
		el.dock.Size = UDim2.fromOffset(math.min(416, size.X - 24), 168)
		el.dock.Position = narrow and UDim2.new(0.5, math.min(416,size.X-24)/2,1,-69) or UDim2.new(1,-16,1,-16)
		if narrow then
			for i,b in {el.shopBtn,el.setBtn,el.daily} do
				local x = i == 1 and 0 or (i == 2 and 0.23 or 0.52)
				local w = i == 1 and 0.23 or (i == 2 and 0.29 or 0.48)
				b.Position = UDim2.new(x,12-20*x,1,-12)
				b.Size = UDim2.new(w,-20*w-5,0,44)
			end
		else
			el.shopBtn.Position, el.setBtn.Position = UDim2.new(0,16,1,-16), UDim2.new(0,144,1,-16)
			el.shopBtn.Size, el.setBtn.Size = UDim2.fromOffset(120,48), UDim2.fromOffset(120,48)
			el.daily.Position, el.daily.Size = UDim2.new(0,16,1,-72), UDim2.fromOffset(248,42)
		end
		el.header.Position = UDim2.new(0.5, 0, 0, 6)
		el.lobby.Position = compact and UDim2.fromOffset(12, 78) or UDim2.fromOffset(14, 8)
		el.feed.Visible = size.X >= 720 and size.Y > 420 and not el.results.Visible
		el.held.Size = size.X < 420 and UDim2.fromOffset(68, 68) or UDim2.fromOffset(94, 94)
		el.held.Position = UDim2.new(1, -10, 1, -12)
		el.shop.Size = UDim2.new(1, -24, 1, -32)
		layoutShop()
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	resize()
end

--------------------------------------------------------------------------
-- Profile / shop
--------------------------------------------------------------------------
function UI.setProfile(p)
	if el.shop.Visible and previewable[currentTab] then
		if equippedId(profile, currentTab) ~= equippedId(p, currentTab) then
			previewId = nil
		end
		-- A profile response can also change accessories outside the selected slot.
		releasePreview()
	end
	profile = p
	if not p then
		return
	end
	el.balance.Text = string.format("%d Sparks", p.Sparks)
	el.sparks.Text = string.format("%d Sparks   •   Lv %d", p.Sparks, p.Level)
	local perLevel = math.max(p.XPPerLevel or 1, 1)
	local progress = ((p.XP or 0) % perLevel) / perLevel
	el.xp.Size = UDim2.new(progress, -24 * progress, 0, 4)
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
	el.settings.Visible = false
	el.shop.Visible = not el.shop.Visible
	if el.shop.Visible then
		UI.refreshShop()
	end
end

local function earnText(source)
	local kind, a = string.match(source or "", "^(%w+):([^:]+)")
	local map = {
		level = "Reach level %s",
		chain = "Landing chain of %s",
		racePerfect = "%s perfect landings in one race",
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

-- Only the separate action controls send a shop request. Selecting a skin is local.
local function itemActions(item, addBtn)
	local owned = profile and profile.Owned[item.id]
	local equipped = equippedId(profile, item.slot) == item.id
	if owned then
		if equipped then
			if Cosmetics.RequiredSlots[item.slot] or emptyStyle[item.slot] == item.id then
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

local function tryOn(item)
	if not el.shop.Visible or not previewable[currentTab] then return end
	if previewId ~= item.id or not previewModel then
		releasePreview()
		local outfit = table.clone(profile and profile.Equipped or {})
		outfit[item.slot] = item.id
		local view = HopperView.new({
			name = item.name, equipped = outfit, isLocal = true, previewTrail = item.slot == "BounceTrail",
			parent = el.viewport, reduce = true,
		})
		view.billboard.Enabled = false
		previewModel = view.model
		previewStarted = os.clock()
		previewId = item.id
	end
	for id, b in previewRows do
		b.Text = id == previewId and "Viewing" or "Try on"
		b.BackgroundColor3 = id == previewId and MINT or LILAC
	end
	el.previewName.Text = item.name
	el.previewName.TextColor3 = Cosmetics.RarityColor[item.rarity] or PEARL
	el.previewActions:ClearAllChildren()
	itemActions(item, function(text, color, fn)
		button({ Parent = el.previewActions, Text = text, BackgroundColor3 = color }, fn)
	end)
	if #el.previewActions:GetChildren() == 0 then
		label({ Parent = el.previewActions, Size = UDim2.fromScale(1, 1),
			TextColor3 = MINT, Text = earnText(item.earnSource) })
	end
	layoutActions()
end

local function shopRow(order, item)
	local hopper = previewable[item.slot]
	local width = hopper and 0.64 or 0.5
	local row = make("Frame", { Parent = el.list, LayoutOrder = order, Size = UDim2.new(1, -10, 0, 54), BackgroundColor3 = MIDNIGHT }, { corner(10) })
	make("Frame", { Parent = row, Size = UDim2.new(0, 6, 1, 0), BackgroundColor3 = Cosmetics.RarityColor[item.rarity] or PEARL }, { corner(3) })
	label({ Parent = row, Position = UDim2.fromOffset(16, 4), Size = UDim2.new(width, -16, 0, 26), TextXAlignment = Enum.TextXAlignment.Left, Text = item.name })
	local detail = item.earnSource and earnText(item.earnSource)
	if hopper then
		if profile and profile.Owned[item.id] then
			detail = equippedId(profile, item.slot) == item.id and "Equipped" or "Owned"
		elseif item.priceSparks then
			detail = item.priceSparks .. " Sparks"
		elseif item.priceRobux then
			detail = "R$ " .. item.priceRobux
		end
	end
	label({ Parent = row, Position = UDim2.fromOffset(16, 30), Size = UDim2.new(width, -16, 0, 18), TextXAlignment = Enum.TextXAlignment.Left, Font = Enum.Font.GothamBold, TextColor3 = Cosmetics.RarityColor[item.rarity] or PEARL, Text = item.rarity .. (detail and ("  -  " .. detail) or "") })
	if hopper then
		previewRows[item.id] = button({ Parent = row, AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -4, 0.5, 0), Size = UDim2.new(0.36, -6, 0, 44), Text = "Try on",
			BackgroundColor3 = LILAC }, function() tryOn(item) end)
		return
	end
	local x = 1
	itemActions(item, function(text, color, fn)
		button({ Parent = row, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(x, -4, 0.5, 0), Size = UDim2.new(0.25, -5, 0, 38), Text = text, BackgroundColor3 = color }, fn)
		x -= 0.25
	end)
end

function UI.refreshShop()
	layoutShop()
	table.clear(previewRows)
	if not previewable[currentTab] then releasePreview() end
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
		button({ Parent = row, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.new(0.32, -6, 0, 44), Text = free > 0 and ("OPEN FREE (" .. free .. ")") or (C.priceSparks .. " Sparks") }, function()
			Remotes.ShopAction:FireServer({ op = "crate" })
		end)
		for i, p in Cosmetics.Catalog.products or {} do
			if p.type == "DeveloperProduct" and p.id == "starter_pack" and profile
				and not profile.Owned.trail_dandelion_fluff and not profile.Owned.puff_petal_pop then
				local owned = profile and profile.Flags and (profile.Flags["bought_" .. p.id] or profile.Flags[p.id])
				local r2 = make("Frame", { Parent = el.list, LayoutOrder = 1 + i, Size = UDim2.new(1, -10, 0, 54), BackgroundColor3 = MIDNIGHT }, { corner(10) })
				label({ Parent = r2, Position = UDim2.fromOffset(16, 10), Size = UDim2.new(0.6, 0, 0, 32), TextXAlignment = Enum.TextXAlignment.Left, Text = p.name })
				button({ Parent = r2, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.new(0.32, -6, 0, 38), Text = owned and "OWNED" or ("R$ " .. p.priceRobux), BackgroundColor3 = owned and PEARL or Color3.fromHex("#2EC4B6") }, function()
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
	if previewable[currentTab] and items[1] then
		local selected = previewId or equippedId(profile, currentTab)
		tryOn((selected and Cosmetics.get(selected)) or items[1])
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
local lastCount
local function clearCountdown()
	el.countdown.Visible = false
	el.countdown.Text = ""
	lastCount = nil
end

function UI.onMatchState(newState)
	local entering = not ms or ms.phase ~= newState.phase
	ms = newState
	if entering then
		clearCountdown()
		if ms.phase == "Racing" and ms.goTime then
			-- Expire independently of render updates. Late joiners skip the banner.
			local remaining = ms.goTime + 0.45 - workspace:GetServerTimeNow()
			if remaining > 0 and remaining <= 0.55 then
				el.countdown.Text = "GO!"
				el.countdown.Visible = true
				task.delay(remaining, function()
					if el.countdown.Text == "GO!" then clearCountdown() end
				end)
			end
		end
	end
	if entering and (ms.phase == "Countdown" or (ms.phase == "Racing" and not el.bar.Visible)) then
		bestAtStart = profile and profile.Stats and profile.Stats.BestHeightM or 0
		for _, racer in ms.roster or {} do
			if racer.userId == player.UserId then
				bestAtStart = racer.bestM or bestAtStart
				break
			end
		end
		milestone = 0
	end
	el.header.Visible = ms.phase ~= "Results"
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
	local l = label({ Parent = el.feed, BackgroundColor3 = NAVY, BackgroundTransparency = 0.15, Size = UDim2.new(1, 0, 0, 24), TextXAlignment = Enum.TextXAlignment.Right, Font = Enum.Font.GothamBold, TextColor3 = item.kind == "elim" and Color3.fromHex("#FFB3B3") or PEARL, Text = item.text })
	task.delay(6, function()
		l:Destroy()
	end)
	local kids = el.feed:GetChildren()
	if #kids > 5 then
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
	if not ms or ms.matchId ~= res.matchId then return end
	el.again.Text = "JOIN NEXT PUBLIC RACE"
	el.again.BackgroundColor3 = MINT
	for _, c in el.resultsList:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	el.resultsList.CanvasPosition = Vector2.new()
	el.resultsTitle.Text = res.ranked and "RANKED RESULTS" or "RACE RESULTS"
	el.summary.Text = "Final standings"
	for _, row in res.rows do
		local me = row.userId == player.UserId
		if me then
			local record = res.rewards and row.heightM > bestAtStart
			local nextGoal = (math.floor(row.heightM / 50) + 1) * 50
			if bestAtStart > row.heightM and bestAtStart < nextGoal then
				nextGoal = bestAtStart + 1
			end
			el.resultsTitle.Text = string.format("%s#%d   •   %d m", res.ranked and "RANKED   " or "", row.place, row.heightM)
			el.summary.Text = string.format("%sNext target %d m   •   Best streak %d", record and (ms.daily and "DAILY BEST!   " or "NEW BEST!   ") or "", nextGoal, row.peakChain or 0)
			el.summary.Text ..= string.format("  |  %d perfect  |  +%d bonus", row.perfect or 0, row.skillBonus or 0)
		end
		local f = make("Frame", { Parent = el.resultsList, LayoutOrder = row.place, Size = UDim2.new(1, -8, 0, 40), BackgroundColor3 = me and Color3.fromHex("#354A74") or MIDNIGHT }, { corner(8) })
		local reason = REASON_TEXT[row.reason] or string.gsub(tostring(row.reason), "^Hazard:", "")
		local text = string.format("%d.  %s   %d m   %s", row.place, row.name, row.heightM, reason)
		label({ Parent = f, Position = UDim2.fromOffset(10, 4), Size = UDim2.new(0.56, -12, 1, -8), TextXAlignment = Enum.TextXAlignment.Left, Text = text, TextColor3 = row.place == 1 and YELLOW or PEARL })
		local rewards = {}
		if row.dailyBestM ~= nil then
			table.insert(rewards, string.format("Daily best %d m", row.dailyBestM))
		end
		if row.mastery ~= nil then
			table.insert(rewards, string.format("Mastery %d/3", row.mastery))
		end
		if res.rewards then
			table.insert(rewards, "+" .. row.sparks .. " Sparks")
		end
		if row.rpDelta then
			table.insert(rewards, (row.rpDelta >= 0 and "+" or "") .. row.rpDelta .. " RP")
		end
		if #rewards > 2 then
			f.Size = UDim2.new(1, -8, 0, 20 + 14 * #rewards)
		end
		label({ Parent = f, Position = UDim2.new(0.56, 0, 0, 5), Size = UDim2.new(me and 0.44 or 0.25, -6, 1, -10), TextXAlignment = Enum.TextXAlignment.Right, Font = Enum.Font.GothamBold, TextColor3 = MINT, Text = table.concat(rewards, "\n") })
		if not me then
			button({ Parent = f, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -4, 0.5, 0), Size = UDim2.new(0.18, -4, 0, 28), Text = "Report", BackgroundColor3 = PEARL }, function()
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
local function steerHint()
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return "Hold left or right to steer"
	elseif UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then
		return "Stick to steer   •   A for shield"
	end
	return "A / D steer   •   W / S look   •   Space shield"
end
function UI.update(info)
	if previewModel and el.shop.Visible and previewable[currentTab] then
		local t = reduced() and 0 or os.clock() - previewStarted
		local focus = Vector3.new(0, 0.1, 0)
		local orbit = CFrame.Angles(0, (currentTab == "Cape" and 2.65 or currentTab == "Wings" and 2.95 or 0) + 0.85 * math.sin(t * 1.6), 0)
		el.previewCamera.CFrame = CFrame.lookAt(focus + orbit * Vector3.new(0, 0.3, -9.6), focus)
	end
	if not ms then
		return
	end
	local now = workspace:GetServerTimeNow()
	local phase = ms.phase
	local lobby = phase == "Waiting" or phase == "Intermission"
	updateQueue(now, lobby)
	el.feed.Visible = gui.AbsoluteSize.X >= 720 and gui.AbsoluteSize.Y > 420 and phase == "Racing"
	el.header.Visible = phase ~= "Results" and not el.shop.Visible and not el.settings.Visible
	el.lobby.Visible = lobby and gui.AbsoluteSize.Y >= 465 and not el.shop.Visible and not el.settings.Visible
	if el.shop.Visible then
		-- Keep purchase feedback away from the item buttons and close control.
		el.toast.Position = UDim2.new(0.5, -23, 0, (gui.AbsoluteSize.Y - el.shop.AbsoluteSize.Y) / 2 + 44)
		el.toast.Size = UDim2.fromOffset(math.max(1, el.shop.AbsoluteSize.X - 74), 34)
	else
		el.toast.Size = UDim2.new(0.84, 0, 0, 34)
		el.toast.Position = UDim2.new(0.5, 0, 1, lobby and (gui.AbsoluteSize.X < 730 and -245 or -194) or -126)
	end
	el.daily.Visible = lobby and onDaily ~= nil and not el.shop.Visible and not el.settings.Visible
	if el.daily.Visible then
		if info.dailyVote ~= nil then dailyVote = info.dailyVote end
		el.daily.Text = dailyVote and "Daily Summit vote   ON" or "Daily Summit vote   OFF"
		el.daily.BackgroundColor3 = dailyVote and MINT or LILAC
	end
	local storm = info.storm
	el.weather.Visible = phase == "Racing" and storm ~= nil
	if el.weather.Visible then
		el.weather.BackgroundColor3 = storm.warning and YELLOW or MINT
		el.weather.Text = string.format("%s  •  %s  %ds", storm.name, storm.warning and "Starts in" or storm.hint, storm.seconds)
	end
	if phase == "Waiting" then
		el.top.Text = "HOPSTORM"
		el.sub.Text = string.format("%d online   •   %d racing   •   %d active races", status.online, status.racing, status.heats)
	elseif phase == "Intermission" then
		el.top.Text = (ms.daily and "Daily Summit   " or "Next race in ") .. fmtTime(ms.endsAt - now)
		el.sub.Text = steerHint()
	elseif phase == "Countdown" then
		el.top.Text = ms.daily and "Daily Summit" or ms.ranked and "RANKED   •   Get ready!" or "Get ready!"
		el.sub.Text = steerHint()
	elseif phase == "Racing" then
		el.top.Text = (ms.daily and "DAILY   " or "") .. fmtTime(ms.endsAt - now)
		local alive = 0
		for _, h in info.heights or {} do
			if h.alive then
				alive += 1
			end
		end
		local spectate = UserInputService.KeyboardEnabled and "   •   Q / E to switch" or "   •   Watching"
		el.sub.Text = string.format("%d left%s", alive, info.spectating and spectate or "")
		local chain = info.state and info.state.chain or 0
		if not info.spectating and chain > 0 then
			local target = chain < 5 and 5 or (chain < 10 and 10 or 15)
			local rush = chain >= 15 and (chain .. " MAX") or string.format("%d/%d", chain, target)
			el.sub.Text ..= "   |   Sky Rush " .. rush
		end
	elseif phase == "Results" then
		el.top.Text = "Results"
		el.sub.Text = ""
	end

	-- countdown
	if phase == "Countdown" and ms.goTime and now < ms.goTime then
		local left = math.ceil(ms.goTime - now)
		el.countdown.Visible = true
		el.countdown.Text = tostring(left)
		if left ~= lastCount then
			lastCount = left
			if not reduced() then
				el.countdown.Size = UDim2.fromOffset(254, 148)
				TweenService:Create(el.countdown, TweenInfo.new(0.26), { Size = UDim2.fromOffset(210, 122) }):Play()
			end
		end
	elseif phase ~= "Racing" or not ms.goTime or now >= ms.goTime + 0.45 then
		if el.countdown.Visible then clearCountdown() end
	end

	-- in-race HUD
	local s = info.state
	local racing = phase == "Racing" or phase == "Countdown"
	el.altimeter.Visible = racing and s ~= nil
	el.warn.Visible = false
	el.held.Visible = false
	if racing and s then
		local metres = math.floor(s.maxY / Config.STUDS_PER_METRE)
		local stage = math.floor(metres / 50)
		local zone = info.region
		local goal = zone.to == math.huge and (stage+1)*50 or zone.to
		el.height.Text = string.format("%d m", metres)
		el.goal.Text = string.format("%s   •   %d m", zone.name, goal)
		el.goal.TextColor3 = regionTint[zone.music] or MINT
		el.fill.BackgroundColor3 = el.goal.TextColor3
		if info.ghostBestM and info.ghostBestM > 0 and not reduced() then
			el.goal.Text = string.format("%s   •   Ghost %d m", zone.name, math.floor(info.ghostBestM))
		end
		if metres >= 24 and metres <= 35 and s.portalY == 0 and not s.realm then
			el.goal.Text = "Land on the ring pad"
		elseif s.realm then
			local name = s.realm == "Crystal" and "Prism Grotto" or "Moonpool"
			el.goal.Text = string.format("%s  |  %ds  |  +1 per Spark", name, math.ceil((s.realmUntil - s.tick) / Config.TickRate))
		end
		local startM = zone.to == math.huge and math.max(zone.from,stage*50) or zone.from
		el.fill.Size = UDim2.fromScale(math.clamp((s.maxY / Config.STUDS_PER_METRE - startM)/(goal-startM),0,1),1)
		if stage > milestone and s.alive then
			milestone = stage
			if not reduced() then
				el.height.TextColor3 = YELLOW
				TweenService:Create(el.height, TweenInfo.new(1.2), { TextColor3 = PEARL }):Play()
			end
		end
		local d = info.squallDistance
		if s.alive and d and d < 25 then
			el.warn.Visible = true
			el.warn.Text = string.format("SQUALL %d m BELOW", math.max(0, math.floor(d / Config.STUDS_PER_METRE)))
		end
		local touch = UserInputService.TouchEnabled
		if s.alive and s.held then
			el.held.Visible = true
			el.held.Text = s.held == "BubbleShield" and ("SHIELD\n" .. (touch and "TAP" or (UserInputService.KeyboardEnabled and "SPACE" or "A"))) or (s.held == "Featherfall" and "FEATHER\n(auto)" or "ACTION")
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
