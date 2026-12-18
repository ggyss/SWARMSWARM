--!nonstrict
-- Pose the local sprite in mesh space. No simulation state or extra render loop.
local Motion = {}
local V = Vector3.new

function Motion.new(self)
	if self.canAnimate and self.isLocal then
		self.motion = { time = os.clock(), speed = 0, look = 0 }
	end
end

function Motion.update(self, pos, vx, flags)
	local state = self.motion
	if not state then return end
	local now = os.clock()
	local dt = now - state.time
	local dy = pos.Y - (state.y or pos.Y)
	state.time, state.y = now, pos.Y

	-- Filter interpolated world positions. Discard resets and long pauses.
	local blend = 1 - math.exp(-20 * dt)
	if dt <= 0 or dt > 0.2 or math.abs(dy) > 140 * dt + 1 then
		state.speed = 0
		state.look = 0
	else
		state.speed += (math.clamp(dy / dt, -65, 65) - state.speed) * blend
		state.look += (math.clamp((vx or 0) / 30, -1, 1) - state.look) * blend
	end

	local face = self.face
	local age = now - self.bounceAt
	local flying = bit32.band(flags or 0, 1) ~= 0
	local rise = flying and 1 or math.clamp(state.speed / 38, 0, 1)
	local fall = flying and 0 or math.clamp(-state.speed / 42, 0, 1)
	local spring = math.sin(math.pi * math.clamp(age / 0.24, 0, 1))
	local flutter = math.sin(now * (flying and 27 or 17))
	local spread = fall + (flying and 0.8 or 0)
	local gaze = V(0.063 * state.look, 0.065 * (rise - fall), 0)
	local blinking = 1 - 0.87 * math.max(0, 1 - math.abs(now % 3.9 - 1.6) / 0.074)
	local blink = age < 0.24 and math.min(1, 0.17 + age * 15.42) or blinking

	for i, eye in face.eyes do
		local side = i == 1 and -1 or 1
		eye.Offset = gaze
		eye.Scale = V(1, blink * (1 + fall * 0.08), 1)
		local glint = face.glints[i]
		if glint then
			glint.Offset = gaze + V(0, -0.096 * (1 - blink), 0)
			glint.Scale = V(blink, blink, blink)
		end

		-- Tuck the leading foot on takeoff, then reach for the next landing.
		local tuck = rise * (0.13 + 0.07 * side * state.look)
		local foot = V(side * (0.075 * fall - 0.06 * rise), tuck - 0.09 * fall, 0)
		face.boots[i].Offset = foot
		if face.toes[i] then face.toes[i].Offset = foot end
		-- Flippers are tilted 43 degrees. Rotate the offset back to local space.
		local out = 0.1 * spread - 0.05 * rise
		local up = (0.3 + 0.085 * flutter) * spread - 0.09 * rise
		face.wings[i].Offset = V(side * (0.73 * out + 0.68 * up + 0.19 * spring),
			0.73 * up - 0.68 * out + 0.17 * spring, 0)
	end
	face.smile.Scale = V(1 - 0.35 * fall, 1 + 0.35 * spring + 0.17 * fall, 1)
	if face.tongue then
		face.tongue.Scale = V(1 - 0.35 * fall, 1, 1)
		face.tongue.Offset = V(0, -0.035 * spring, 0)
	end
end

return Motion
