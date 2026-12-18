--!nonstrict
-- Friend records belong to this race roster only. The camera faces +Z, so
-- the +X edge is screen left, opposite the personal record marker.
local Players = game:GetService("Players")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config)
local FriendFlags = {}

local flags = {}
local generation = 0
local WIDTH, HEIGHT = 112, 36
local MAX_VISIBLE = 3
local HALF = Config.Physics.PlayWidth / 2

local function makeFlag(view, racer)
	local y = (racer.bestM + 1) * Config.STUDS_PER_METRE
	local pin = Instance.new("Part")
	pin.Name = "FriendTarget"
	pin.Size = Vector3.one * 0.2
	pin.Transparency = 1
	pin.Anchored = true
	pin.CanCollide = false
	pin.CanQuery = false
	pin.CanTouch = false
	pin.Position = view:toWorld(HALF, y, 1)
	pin.Parent = view.folder

	local gui = Instance.new("BillboardGui")
	gui.Enabled = false
	gui.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	gui.LightInfluence = 0
	gui.Parent = pin

	local box = Instance.new("Frame")
	box.Size = UDim2.fromScale(1, 1)
	box.BackgroundColor3 = Color3.fromHex("26234C")
	box.BorderSizePixel = 0
	box.Parent = gui
	Instance.new("UICorner", box)

	local function line(offset, content, tint)
		local label = Instance.new("TextLabel")
		label.Position = UDim2.fromOffset(5, offset)
		label.Size = UDim2.new(1, -10, 0, 16)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextSize = 13
		label.TextColor3 = Color3.fromHex(tint)
		label.TextTruncate = Enum.TextTruncate.AtEnd
		label.Text = content
		label.Parent = box
	end
	line(2, racer.name, "FFFAED")
	line(18, "BEAT  " .. racer.bestM .. " m", "66F6D1")
	table.insert(flags, { pin = pin, gui = gui, y = y, id = racer.userId })
	table.sort(flags, function(a, b)
		if a.y == b.y then return a.id < b.id end
		return a.y < b.y
	end)
end

function FriendFlags.clear()
	generation += 1
	for _, flag in flags do
		flag.pin:Destroy()
	end
	table.clear(flags)
end

function FriendFlags.begin(ms, view)
	FriendFlags.clear()
	local token = generation
	local me = Players.LocalPlayer
	for _, racer in ms.roster do
		local id = racer.userId
		if id ~= me.UserId and id > 0 and (racer.bestM or 0) > 0 and Players:GetPlayerByUserId(id) then
			task.spawn(function(entry)
				local ok, friend = pcall(function()
					return me:IsFriendsWithAsync(entry.userId)
				end)
				if ok and friend and generation == token and view.folder.Parent
					and Players:GetPlayerByUserId(entry.userId) then
					makeFlag(view, entry)
				end
			end, racer)
		end
	end
end

function FriendFlags.update(camY)
	local camera = workspace.CurrentCamera
	if #flags == 0 or not camera then return end
	local size = camera.ViewportSize
	local count, previousY = 0, math.huge
	for _, flag in flags do
		local show = false
		if count < MAX_VISIBLE and math.abs(flag.y - camY) < 60 and size.X >= 300 then
			local point = camera:WorldToViewportPoint(flag.pin.Position)
			-- Prefer the gutter. On portrait devices tuck the tag inside the
			-- rail. Leave the header, touch buttons and altitude HUD clear.
			if point.Z > 0 and point.Y > 124 and point.Y < size.Y - 132
				and previousY - point.Y >= HEIGHT + 8 and Players:GetPlayerByUserId(flag.id) then
				local center = math.max(WIDTH/2 + 10, point.X - WIDTH/2 - 6)
				flag.gui.SizeOffset = Vector2.new((center - point.X) / WIDTH, 0)
				previousY = point.Y
				count += 1
				show = true
			end
		end
		flag.gui.Enabled = show
	end
end

return FriendFlags
