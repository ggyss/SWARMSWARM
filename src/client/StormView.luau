--!nonstrict
-- HUD owns the weather announcement. Only draw peripheral particles here.
local Players = game:GetService("Players")
local StormView = {}
local gui
local colors = {Color3.fromHex("84FFE3"), Color3.fromHex("B7DDFF"), Color3.fromHex("E9CAFF")}
local motes = {}

local function build()
	local parent = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not parent then return end
	gui = Instance.new("ScreenGui")
	gui.Name = "HopstormWeather"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 1
	for i = 1, 12 do
		local streak = Instance.new("Frame")
		streak.AnchorPoint = Vector2.new(0.5,0.5)
		streak.Size = UDim2.fromOffset(3,8 + i%4 * 4)
		streak.BorderSizePixel = 0
		Instance.new("UICorner",streak).CornerRadius = UDim.new(1,0)
		streak.Parent = gui
		motes[i] = streak
	end
	gui.Parent = parent
end

function StormView.update(event, _view, _camY, t, settings)
	if not event or event.warning or (settings and settings.ReduceEffects) then
		if gui then gui.Enabled = false end
		return
	end
	if not gui then build() end
	if not gui then return end
	gui.Enabled = true
	local tint = colors[event.index]
	for i, streak in motes do
		local v = (i*0.38197 + t*(0.23 + (i%4)*0.035)) % 1
		local u = 0.035 + (i%5)*0.017
		streak.Position = UDim2.fromScale(i%2 == 0 and u or 1-u, 0.85 - v*0.62)
		streak.BackgroundColor3 = tint
		streak.BackgroundTransparency = 1 - 0.55 * math.sin(v*math.pi)
	end
end

function StormView.clear()
	if gui then gui:Destroy() end
	gui = nil
	table.clear(motes)
end

return StormView
