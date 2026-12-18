--!nonstrict
--[[
	Hopstorm - input (StarterPlayerScripts/Client/Input)

	Steering: A/D, Left/Right, gamepad left stick or D-pad, or hold the
	left/right half of the screen on touch. Same max speed and accel for every
	device (the simulation clamps steer to -1..1).
	Look up/down: W/S, Up/Down, right stick or D-pad. Bounce stays automatic.
	Action: Space, gamepad A, or the on-screen Action button.
]]

local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")

local Input = {}

local actionQueued = false
local touches = {} -- [InputObject] = -1 | 1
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

-- Poll held controls together so plugging in a pad or releasing a stick
-- while the race is paused can't leave an old direction latched.
function Input.sample(screenRightX: number): (number, boolean, number)
	if not enabled or UserInputService:GetFocusedTextBox() then
		actionQueued = false
		return 0, false, 0
	end
	local steer, look = 0, 0
	local UIS = UserInputService
	if UIS:IsKeyDown(Enum.KeyCode.A) or UIS:IsKeyDown(Enum.KeyCode.Left) then
		steer -= 1
	end
	if UIS:IsKeyDown(Enum.KeyCode.D) or UIS:IsKeyDown(Enum.KeyCode.Right) then
		steer += 1
	end
	if UIS:IsKeyDown(Enum.KeyCode.W) or UIS:IsKeyDown(Enum.KeyCode.Up) then
		look += 1
	end
	if UIS:IsKeyDown(Enum.KeyCode.S) or UIS:IsKeyDown(Enum.KeyCode.Down) then
		look -= 1
	end
	local gp = Enum.UserInputType.Gamepad1
	if UIS:GetGamepadConnected(gp) then
		for _, state in UIS:GetGamepadState(gp) do
			local key = state.KeyCode
			if key == Enum.KeyCode.Thumbstick1 then
				local x = state.Position.X
				steer += math.abs(x) > 0.2 and x or 0
			elseif key == Enum.KeyCode.Thumbstick2 then
				local y = state.Position.Y
				look += math.abs(y) > 0.2 and y or 0
			elseif state.UserInputState == Enum.UserInputState.Begin then
				if key == Enum.KeyCode.DPadLeft then
					steer -= 1
				elseif key == Enum.KeyCode.DPadRight then
					steer += 1
				elseif key == Enum.KeyCode.DPadUp then
					look += 1
				elseif key == Enum.KeyCode.DPadDown then
					look -= 1
				end
			end
		end
	end
	for _, dir in touches do
		steer += dir
	end
	local a = actionQueued
	actionQueued = false
	-- Looking along +Z puts the screen's right edge on the world's -X side.
	-- Convert once, after combining all devices, before encoding for the server.
	return math.clamp(steer, -1, 1) * math.sign(screenRightX), a, math.clamp(look, -1, 1)
end

return Input
