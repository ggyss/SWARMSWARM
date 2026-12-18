--!nonstrict
--[[
	Hopstorm - small leaderboards panel (Client/Boards)

	"Everyone can top something": This server, Friends, Country, My tier,
	Today and World. Each tab shows the top 10, highlights you, and tells you
	your spot or exactly how far you are from the next one.
	Data comes from the GetBoards remote (server/LeaderboardService).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Remotes)

local Boards = {}

local player = Players.LocalPlayer
local NAVY = Color3.fromHex("#1B1F3B")
local MIDNIGHT = Color3.fromHex("#241E4E")
local YELLOW = Color3.fromHex("#FFD93D")
local PEARL = Color3.fromHex("#EDEFF7")
local MINT = Color3.fromHex("#9EE6CF")
local RED = Color3.fromHex("#FF4B4B")

local gui
local el = {}
local data = nil
local current = "server"
local loading = false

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
	local b = make("TextButton", props, { corner(8), make("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 3), PaddingBottom = UDim.new(0, 3) }) })
	b.Activated:Connect(onClick)
	return b
end

local function find(key)
	for _, b in (data and data.boards) or {} do
		if b.key == key then
			return b
		end
	end
	return nil
end

local function standingText(b)
	if b.pos == 1 then
		return "You're #1 here. Defend it!"
	elseif b.pos then
		return string.format("You're #%d. %d %s to pass #%d", b.pos, b.gap, b.unit, b.pos - 1)
	elseif (b.mine or 0) <= 0 then
		return "Play a match to get on this board"
	elseif b.gap and b.gap > 0 then
		return string.format("%d %s more to make the top %d", b.gap, b.unit, #b.rows)
	end
	return "There's room at the top. Climb to claim it"
end

local function render()
	for _, c in el.list:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	for key, tab in el.tabs do
		local b = find(key)
		tab.Visible = b ~= nil
		tab.BackgroundColor3 = key == current and YELLOW or PEARL
		if b then
			tab.Text = b.title
		end
	end
	local b = find(current)
	if not b then
		el.standing.Text = loading and "Loading..." or "No board yet"
		return
	end
	el.standing.Text = standingText(b)
	el.standing.TextColor3 = b.pos == 1 and YELLOW or MINT
	if #b.rows == 0 then
		label({ Parent = el.list, Size = UDim2.new(1, -8, 0, 30), Text = "Nobody yet. First climb takes #1!", Font = Enum.Font.GothamBold })
	end
	for i, r in b.rows do
		local row = make("Frame", { Parent = el.list, LayoutOrder = i, Size = UDim2.new(1, -8, 0, 30), BackgroundColor3 = r.me and Color3.fromHex("#3A3570") or MIDNIGHT }, { corner(6) })
		label({ Parent = row, Position = UDim2.fromOffset(8, 3), Size = UDim2.new(0.75, -8, 1, -6), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = i == 1 and YELLOW or PEARL, Text = string.format("%d. %s", i, r.name or "?") })
		label({ Parent = row, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 3), Size = UDim2.new(0.25, 0, 1, -6), TextXAlignment = Enum.TextXAlignment.Right, Font = Enum.Font.GothamBold, TextColor3 = MINT, Text = string.format("%d %s", r.value or 0, b.unit) })
	end
end

local function refresh()
	if loading then
		return
	end
	loading = true
	render()
	task.spawn(function()
		local ok, res = pcall(function()
			return Remotes.GetBoards:InvokeServer()
		end)
		loading = false
		if ok and res then
			data = res
		end
		if not find(current) and data and data.boards[1] then
			current = data.boards[1].key
		end
		render()
	end)
end

local TAB_ORDER = { "server", "friends", "country", "tier", "today", "global" }

function Boards.init()
	gui = make("ScreenGui", { Name = "HopstormBoards", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 2 })
	el.open = button({ Name = "BoardsBtn", Parent = gui, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 272, 1, -16), Size = UDim2.fromOffset(120, 48), Text = "BOARDS", BackgroundColor3 = MINT }, function()
		el.panel.Visible = not el.panel.Visible
		if el.panel.Visible then
			refresh()
		end
	end)
	el.panel = make("Frame", { Name = "Boards", Parent = gui, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(560, 440), BackgroundColor3 = NAVY, BackgroundTransparency = 0.05, Visible = false }, { corner(16) })
	label({ Parent = el.panel, Position = UDim2.fromOffset(16, 8), Size = UDim2.new(1, -80, 0, 36), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = YELLOW, Text = "LEADERBOARDS" })
	button({ Parent = el.panel, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 10), Size = UDim2.fromOffset(44, 36), Text = "X", BackgroundColor3 = RED, TextColor3 = PEARL }, function()
		el.panel.Visible = false
	end)
	local tabBar = make("Frame", { Parent = el.panel, Position = UDim2.fromOffset(12, 50), Size = UDim2.new(1, -24, 0, 32), BackgroundTransparency = 1 }, {
		make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	el.tabs = {}
	for i, key in TAB_ORDER do
		el.tabs[key] = button({ Parent = tabBar, LayoutOrder = i, Size = UDim2.new(1 / #TAB_ORDER, -4, 1, 0), Text = string.upper(key), BackgroundColor3 = PEARL, Visible = false }, function()
			current = key
			render()
		end)
	end
	el.standing = label({ Parent = el.panel, Position = UDim2.fromOffset(16, 88), Size = UDim2.new(1, -32, 0, 24), Font = Enum.Font.GothamBold, TextColor3 = MINT, Text = "" })
	el.list = make("ScrollingFrame", { Parent = el.panel, Position = UDim2.fromOffset(16, 118), Size = UDim2.new(1, -32, 1, -130), BackgroundTransparency = 1, ScrollBarThickness = 6, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, {
		make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	gui.Parent = player:WaitForChild("PlayerGui")
end

function Boards.onMatchState(ms)
	local inLobby = ms.phase == "Waiting" or ms.phase == "Intermission"
	el.open.Visible = inLobby
	if not inLobby then
		el.panel.Visible = false
	end
end

return Boards
