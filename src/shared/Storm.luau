--!nonstrict
-- Pure race-clock schedule. No local timers or random draws during replay.
local GRAVITY = require(script.Parent.Config).Physics.Gravity
local Storm = {}
local FIRST, CADENCE, WARNING, ACTIVE = 25, 30, 4, 10
local phases = {
	{ name = "Updraft", hint = "Higher jumps", rise = 0.13, fall = 0 },
	{ name = "Feather mist", hint = "Slower falls", rise = 0, fall = 0.19 },
	{ name = "Moon tide", hint = "Lighter gravity", rise = 0.095, fall = 0.12 },
}

local function sample(t)
	if t < FIRST then return nil end
	local since = t - FIRST
	local age = since % CADENCE
	if age >= WARNING + ACTIVE then return nil end
	local index = math.floor(since / CADENCE) % #phases + 1
	return phases[index], age - WARNING, index
end

function Storm.at(t)
	local p, elapsed, index = sample(t)
	if not p then return nil end
	return {
		name = p.name,
		hint = p.hint,
		index = index,
		warning = elapsed < 0,
		seconds = math.ceil(elapsed < 0 and -elapsed or ACTIVE - elapsed),
	}
end

-- Called before normal gravity. Only offset a fraction of the downward
-- acceleration, never replace velocity, push sideways or interrupt flight.
function Storm.modify(s, t, dt)
	local p, elapsed = sample(t)
	if not p or elapsed < 0 or s.flyT > 0 then return end
	local blend = math.min(1, elapsed / 0.75, (ACTIVE - elapsed) / 0.75)
	local offset = s.vy > 0 and p.rise or p.fall
	s.vy += GRAVITY * offset * blend * dt
end

return Storm
