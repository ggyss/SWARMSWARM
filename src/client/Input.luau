--!nonstrict
--[[
	Hopstorm - input (StarterPlayerScripts/Client/Input)

	Steering: A/D, Left/Right, gamepad left stick or D-pad, or hold the
	left/right half of the screen on touch. Same max speed and accel for every
	device (the simulation clamps steer to -1..1).
	Action: Space, gamepad A, or the on-screen Action button.
]]

local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")

local Input = {}

local actionQueued = false
local touches = {} -- [InputObject] = -1 | 1
local stickX = 0
local enabled = false
local controls = nil

local function getControls()
	if controls == nil then
		local ok, mod = pcall(function()
			return require(Players.LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule"))
		end)
		controls = ok and mod:GetControls() or false
	end
	return controls or nil
end

function Input.queueAction()
	if enabled then
		actionQueued = true
	end
end

local function onAction(_, state)
	if state == Enum.UserInputState.Begin then
		Input.queueAction()
	end
	return Enum.ContextActionResult.Sink
end

-- swallow default movement keys while racing so the avatar doesn't move
local function sink()
	return Enum.ContextActionResult.Sink
end

function Input.setEnabled(on: boolean)
	if on == enabled then
		return
	end
	enabled = on
	actionQueued = false
	touches = {}
	stickX = 0
	local c = getControls()
	if on then
		if c then
			c:Disable()
		end
		ContextActionService:BindActionAtPriority("HopstormAction", onAction, false, 3000, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)
		ContextActionService:BindActionAtPriority(
			"HopstormSink",
			sink,
			false,
			3000,
			Enum.KeyCode.W,
			Enum.KeyCode.S,
			Enum.KeyCode.A,
			Enum.KeyCode.D,
			Enum.KeyCode.Up,
			Enum.KeyCode.Down,
			Enum.KeyCode.Left,
			Enum.KeyCode.Right
		)
	else
		ContextActionService:UnbindAction("HopstormAction")
		ContextActionService:UnbindAction("HopstormSink")
		if c then
			c:Enable()
		end
	end
end

UserInputService.InputChanged:Connect(function(io)
	if io.KeyCode == Enum.KeyCode.Thumbstick1 then
		local x = io.Position.X
		stickX = math.abs(x) > 0.2 and x or 0
	end
end)

UserInputService.TouchStarted:Connect(function(io, processed)
	if not enabled or processed then
		return
	end
	local cam = workspace.CurrentCamera
	touches[io] = (io.Position.X < cam.ViewportSize.X / 2) and -1 or 1
end)
UserInputService.TouchEnded:Connect(function(io)
	touches[io] = nil
end)

-- returns steer (-1..1), actionPressed (consumed)
function Input.sample(): (number, boolean)
	if not enabled then
		return 0, false
	end
	local steer = 0
	local UIS = UserInputService
	if UIS:IsKeyDown(Enum.KeyCode.A) or UIS:IsKeyDown(Enum.KeyCode.Left) then
		steer -= 1
	end
	if UIS:IsKeyDown(Enum.KeyCode.D) or UIS:IsKeyDown(Enum.KeyCode.Right) then
		steer += 1
	end
	for _, gp in { Enum.UserInputType.Gamepad1 } do
		if UIS:GetGamepadConnected(gp) then
			for _, state in UIS:GetGamepadState(gp) do
				if state.KeyCode == Enum.KeyCode.DPadLeft and state.UserInputState == Enum.UserInputState.Begin then
					steer -= 1
				elseif state.KeyCode == Enum.KeyCode.DPadRight and state.UserInputState == Enum.UserInputState.Begin then
					steer += 1
				end
			end
		end
	end
	steer += stickX
	for _, dir in touches do
		steer += dir
	end
	local a = actionQueued
	actionQueued = false
	return math.clamp(steer, -1, 1), a
end

return Input
