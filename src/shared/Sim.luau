--!nonstrict
--[[
	Hopstorm - deterministic movement simulation (ReplicatedStorage/Shared/Sim)

	Fixed 60 Hz timestep. The SAME code runs on:
	  * the client, to predict its own Hopper for instant response
	  * the server, which re-simulates every racer from their input stream

	Clients only ever send inputs (steer -1..1 and an Action press per tick),
	so the server's state is the truth: a client cannot claim a height, a
	speed, a pickup or a survival it did not earn. The client reconciles to
	server snapshots when they disagree.

	Coordinates follow TowerGenerator: X wraps in [-PlayWidth/2, PlayWidth/2),
	Y is studs above the launch pad, platform y = its top surface. The Hopper
	is a sphere of radius HitRadius; state.y is its centre.
]]

local Config = require(script.Parent.Config)
local BiomeConfig = require(script.Parent.Maps.BiomeConfig)
local TowerGenerator = require(script.Parent.Maps.TowerGenerator)

local Storm = require(script.Parent.Storm)
local Sim = {}

local PH = Config.Physics
local CAM = Config.Camera
local SQ = Config.Squall
local KINDS = BiomeConfig.PlatformKinds
local HAZ = BiomeConfig.HazardKinds
local R = PH.HitRadius
local WIDTH = PH.PlayWidth
local HALF = WIDTH / 2
local DT = 1 / Config.TickRate

Sim.DT = DT
Sim.TickRate = Config.TickRate

local function circ(dx: number): number
	return (dx + HALF) % WIDTH - HALF
end
local function wrap(x: number): number
	return (x + HALF) % WIDTH - HALF
end
Sim.circ = circ
Sim.wrap = wrap

--------------------------------------------------------------------------
-- World (static, from seed)
--------------------------------------------------------------------------
function Sim.newWorld(seed: number)
	local gen = TowerGenerator.new(seed, BiomeConfig)
	gen:GenerateTo(Config.Match.PrebuildM * BiomeConfig.STUDS_PER_METRE)
	-- Mark existing stable pads without consuming generator randomness.
	local threshold, portal = 30, 1
	for _, pad in gen.route do
		if pad.kind == "Leaf" and pad.y >= threshold * Config.STUDS_PER_METRE then
			pad.portal = portal % 2 == 1 and "Crystal" or "Lagoon"
			threshold += 75
			portal += 1
		end
	end
	local byId = {}
	for _, p in gen.platforms do
		byId[p.id] = p
	end
	for i, h in gen.hazards do
		h.id = i
	end
	table.sort(gen.sparks, function(a, b)
		if a.y == b.y then
			return a.x < b.x
		end
		return a.y < b.y
	end)
	for i, s in gen.sparks do
		s.id = i
	end
	for i, pu in gen.powerUps do
		pu.id = pu.id or i
	end
	return { seed = seed, gen = gen, platformById = byId }
end

-- position of a pickup that may ride on a moving platform
function Sim.itemPos(world, item, t: number): (number, number)
	if item.attachTo then
		local p = world.platformById[item.attachTo]
		if p then
			local px, py = TowerGenerator.SamplePlatform(p, t)
			return wrap(item.x + (px - p.x)), item.y + (py - p.y)
		end
	end
	return item.x, item.y
end

--------------------------------------------------------------------------
-- The Squall (pure function of race time)
--------------------------------------------------------------------------
function Sim.squallY(t: number): number
	if t <= SQ.Delay then
		return SQ.StartY
	end
	local y = SQ.StartY
	local a = SQ.Delay
	while a < t do
		local seg = math.floor(a / SQ.RampEvery)
		local segEnd = math.min(t, (seg + 1) * SQ.RampEvery)
		y += (SQ.BaseSpeed + SQ.RampAdd * seg) * (segEnd - a)
		a = segEnd
	end
	if t > SQ.SuddenDeathAt then
		local d = t - SQ.SuddenDeathAt
		y += 0.5 * SQ.SuddenDeathAccel * d * d
	end
	return y
end

--------------------------------------------------------------------------
-- Input encoding: one small integer per tick
--   bits 0-4: steer + 8   (steer quantised to eighths, -8..8)
--   +32     : Action pressed this tick
--------------------------------------------------------------------------
function Sim.encode(steer: number, action: boolean): number
	local s = math.clamp(math.round(steer * 8), -8, 8)
	return (s + 8) + (action and 32 or 0)
end

function Sim.decode(code: number): (number, boolean)
	code = math.floor(tonumber(code) or 8)
	local action = code >= 32
	local s = math.clamp((code % 32) - 8, -8, 8)
	return s / 8, action
end

Sim.NEUTRAL = Sim.encode(0, false)

function Sim.validCode(code): boolean
	return type(code) == "number" and code == code and code >= 0 and code <= 48 and code % 1 == 0
end

--------------------------------------------------------------------------
-- State
--------------------------------------------------------------------------
function Sim.newState()
	return {
		tick = 0,
		x = 0,
		y = R, -- resting on the launch pad (top at y = 0)
		vx = 0,
		vy = 0,
		camY = R,
		chain = 0,
		peakChain = 0,
		highestPad = 0,
		perfect = 0, perfectChain = 0, perfectBonus = 0,
		portalY = 0, realmUntil = 0, realmBonus = 0,
		maxY = 0, -- best foot height (studs)
		alive = true,
		reason = nil,
		deathTick = nil,
		coil = 0,
		flyT = 0,
		flyV = 0,
		held = nil, -- "BubbleShield" | "Featherfall"
		heldT = 0,
		shieldT = 0,
		invulnT = 0,
		magnetT = 0,
		sparks = 0,
		stomps = 0,
		bounces = 0,
		broken = {}, -- [platformId] = true (Crumble / Fake, per player)
		taken = {}, -- [powerUpId] = true
		got = {}, -- [sparkId] = true
		stomped = {}, -- [hazardId] = true
	}
end

function Sim.copy(s)
	local c = table.clone(s)
	c.broken = table.clone(s.broken)
	c.taken = table.clone(s.taken)
	c.got = table.clone(s.got)
	c.stomped = table.clone(s.stomped)
	return c
end

local function setToList(set)
	local list = {}
	for k in set do
		table.insert(list, k)
	end
	return list
end
local function listToSet(list)
	local set = {}
	if type(list) == "table" then
		for _, k in list do
			set[k] = true
		end
	end
	return set
end

-- network-safe form (sets become arrays)
function Sim.serialize(s)
	local t = table.clone(s)
	t.broken = setToList(s.broken)
	t.taken = setToList(s.taken)
	t.got = setToList(s.got)
	t.stomped = setToList(s.stomped)
	return t
end

function Sim.deserialize(t)
	local s = table.clone(t)
	s.broken = listToSet(t.broken)
	s.taken = listToSet(t.taken)
	s.got = listToSet(t.got)
	s.stomped = listToSet(t.stomped)
	return s
end

local EPS = 1e-3
function Sim.differs(a, b): boolean
	if a.alive ~= b.alive or a.held ~= b.held or a.coil ~= b.coil then
		return true
	end
	if a.perfect ~= b.perfect or a.perfectChain ~= b.perfectChain or a.perfectBonus ~= b.perfectBonus
		or a.realm ~= b.realm or a.realmUntil ~= b.realmUntil or a.portalY ~= b.portalY or a.realmBonus ~= b.realmBonus then
		return true
	end
	if a.sparks ~= b.sparks or a.stomps ~= b.stomps or a.bounces ~= b.bounces then
		return true
	end
	return a.chain ~= b.chain or a.peakChain ~= b.peakChain
		or math.abs(a.highestPad - b.highestPad) > EPS
		or math.abs(a.camY - b.camY) > EPS
		or math.abs(a.x - b.x) > EPS
		or math.abs(a.y - b.y) > EPS
		or math.abs(a.vx - b.vx) > EPS
		or math.abs(a.vy - b.vy) > EPS
		or math.abs(a.flyT - b.flyT) > EPS
		or math.abs(a.shieldT - b.shieldT) > EPS
end

function Sim.kill(s, reason: string)
	if s.alive then
		s.alive = false
		s.reason = reason
		s.deathTick = s.tick
	end
end

function Sim.heightMetres(s): number
	return math.floor(s.maxY / Config.STUDS_PER_METRE)
end

--------------------------------------------------------------------------
-- Power-ups
--------------------------------------------------------------------------
local function applyPower(s, kind: string)
	if kind == "CoilBoots" then
		s.coil = PH.CoilBounces
	elseif kind == "PuffCopter" then
		s.flyT, s.flyV = PH.CopterTime, PH.CopterSpeed
	elseif kind == "RocketPack" then
		s.flyT, s.flyV = PH.RocketTime, PH.RocketSpeed
	elseif kind == "BubbleShield" then
		s.held, s.heldT = "BubbleShield", 0
	elseif kind == "Featherfall" then
		s.held, s.heldT = "Featherfall", PH.FeatherfallTime
	elseif kind == "MagnetCharm" then
		s.magnetT = PH.MagnetTime
	end
end

-- Featherfall: float back to the highest safe route platform still on screen
local function rescue(world, s, t: number): boolean
	local gen = world.gen
	local cands = gen:PlatformsBetween(s.camY - CAM.DeathBelow + 2, s.camY - 2)
	for i = #cands, 1, -1 do
		local p = cands[i]
		local k = p.kind
		if p.onRoute and not s.broken[p.id] and (k == "Leaf" or k == "Drifter" or k == "Lift" or k == "Mud") then
			local px, py = TowerGenerator.SamplePlatform(p, t)
			s.x, s.y, s.vx, s.vy = wrap(px), py + R, 0, PH.BounceVelocity
			s.held, s.heldT = nil, 0
			return true
		end
	end
	return false
end

--------------------------------------------------------------------------
-- One fixed step. Mutates s, returns an array of events or nil.
-- Events: {"bounce", platformId} {"fake", id} {"power", kind} {"spark"}
--         {"stomp"} {"shield"} {"shieldPop"} {"feather"} {"dead", reason}
--------------------------------------------------------------------------
function Sim.step(world, s, code: number)
	if not s.alive then
		s.tick += 1
		return nil
	end
	local gen = world.gen
	local events = nil
	if s.realm and s.tick >= s.realmUntil then s.realm = nil end
	local function emit(e)
		events = events or {}
		table.insert(events, e)
	end

	local steer, action = Sim.decode(code)
	local t0 = s.tick * DT
	local t1 = t0 + DT
	local death = nil

	-- Action button: activate held Bubble Shield
	if action and s.held == "BubbleShield" then
		s.held, s.heldT = nil, 0
		s.shieldT = PH.ShieldTime
		emit({ "shield" })
	end

	-- horizontal: identical accel / top speed for every input device
	local dv = steer * PH.AirSpeed - s.vx
	local maxDv = PH.AirAccel * DT
	s.vx += math.clamp(dv, -maxDv, maxDv)

	Storm.modify(s, t0, DT)

	-- vertical
	if s.flyT > 0 then
		s.vy = s.flyV
		s.flyT = math.max(0, s.flyT - DT)
	else
		s.vy -= PH.Gravity * DT
	end

	local prevFoot = s.y - R
	s.x = wrap(s.x + s.vx * DT)
	s.y += s.vy * DT

	-- landing on one-way platforms (only while falling)
	if s.vy <= 0 and s.flyT <= 0 then
		local newFoot = s.y - R
		local cands = gen:PlatformsBetween(newFoot - 6, prevFoot + 6)
		local best, bestTop = nil, -math.huge
		for i = #cands, 1, -1 do
			local p = cands[i]
			if not s.broken[p.id] then
				local px, py, solid = TowerGenerator.SamplePlatform(p, t1)
				local _, py0 = TowerGenerator.SamplePlatform(p, t0)
				if prevFoot >= py0 - 0.05 and newFoot <= py and math.abs(circ(s.x - px)) <= p.w / 2 + R * 0.5 then
					if p.kind == "Fake" then
						s.broken[p.id] = true
						emit({ "fake", p.id })
					elseif solid and py > bestTop then
						best, bestTop = p, py
					end
				end
			end
		end
		if best then
			s.y = bestTop + R
			local mult = KINDS[best.kind].bounce
			if s.coil > 0 then
				mult *= PH.CoilMultiplier
				s.coil -= 1
			end
			s.vy = PH.BounceVelocity * math.sqrt(mult)
			if KINDS[best.kind].singleUse then
				s.broken[best.id] = true
			end
			local center = TowerGenerator.SamplePlatform(best, t1)
			if best.y > s.highestPad and math.abs(circ(s.x - center)) <= math.min(0.8, best.w * 0.14) then
				s.perfect += 1
				s.perfectChain += 1
				local bonus = math.min(3, 1 + math.floor((s.perfectChain - 1) / 3))
				s.perfectBonus = math.min(30, s.perfectBonus + bonus)
				emit({ "perfect", s.perfectChain })
			else
				s.perfectChain = 0
			end
			if best.portal and best.y > s.portalY then
				s.portalY = best.y
				s.realm = best.portal
				s.realmUntil = s.tick + 12 * Config.TickRate
				emit({ "realm", s.realm })
			end
			-- A chain counts new platform heights only. Riding a lift cannot farm it.
			if best.y > s.highestPad then
				s.highestPad = best.y
				s.chain += 1
				s.peakChain = math.max(s.chain, s.peakChain)
				if s.chain % 5 == 0 then emit({ "chain", s.chain }) end
			else
				s.chain = 0
			end
			s.bounces += 1
			emit({ "bounce", best.id })
		end
	end

	-- power-ups (instanced per player)
	for _, pu in gen:PowerUpsBetween(s.y - 10, s.y + 10) do
		if not s.taken[pu.id] then
			local ix, iy = Sim.itemPos(world, pu, t1)
			local dx, dy = circ(s.x - ix), s.y - iy
			local rr = R + PH.PickupRadius
			if dx * dx + dy * dy <= rr * rr then
				s.taken[pu.id] = true
				applyPower(s, pu.kind)
				emit({ "power", pu.kind })
			end
		end
	end

	-- Sparks (currency only)
	local sr = (s.magnetT > 0) and PH.MagnetRadius or (R + PH.SparkRadius)
	for _, sp in gen:SparksBetween(s.y - sr - 10, s.y + sr + 10) do
		if not s.got[sp.id] then
			local ix, iy = Sim.itemPos(world, sp, t1)
			local dx, dy = circ(s.x - ix), s.y - iy
			if dx * dx + dy * dy <= sr * sr then
				s.got[sp.id] = true
				s.sparks += 1
				if s.realm then s.realmBonus += 1 end
				emit({ "spark" })
			end
		end
	end

	-- hazards
	for _, h in gen:HazardsBetween(s.y - 70, s.y + 16) do
		local def = HAZ[h.kind]
		local hx, hy, hstate = TowerGenerator.SampleHazard(h, t1)
		local dx, dy = circ(s.x - hx), s.y - hy
		local hit = false
		if def.shape == "band" then
			if math.abs(dx) < h.halfWidth and dy >= 0 and dy <= def.height then
				s.x = wrap(s.x + h.push * DT)
			end
		elseif def.shape == "column" then
			if hstate == "active" and math.abs(dx) < def.halfWidth + R * 0.8 and dy >= 0 and dy <= h.span then
				hit = true
			end
		elseif not s.stomped[h.id] then
			local r = def.radius or 1.5
			if def.pullRadius then
				local d = math.sqrt(dx * dx + dy * dy)
				if d < def.pullRadius and d > 0.01 then
					s.vx -= (dx / d) * def.pull * DT
				end
			end
			local rr = r + R * 0.9
			if dx * dx + dy * dy < rr * rr then
				if def.stompable and s.vy < 0 and dy > r * 0.3 then
					s.stomped[h.id] = true
					s.stomps += 1
					s.vy = PH.BounceVelocity
					emit({ "stomp" })
				else
					hit = def.lethal
				end
			end
		end
		if hit then
			if s.invulnT > 0 then
				-- just popped a shield
			elseif s.shieldT > 0 then
				s.shieldT = 0
				s.invulnT = PH.InvulnAfterShield
				emit({ "shieldPop" })
			else
				death = "Hazard:" .. h.kind
				break
			end
		end
	end

	-- timers
	s.shieldT = math.max(0, s.shieldT - DT)
	s.invulnT = math.max(0, s.invulnT - DT)
	s.magnetT = math.max(0, s.magnetT - DT)
	if s.held == "Featherfall" then
		s.heldT -= DT
		if s.heldT <= 0 then
			s.held, s.heldT = nil, 0
		end
	end

	-- height, camera, falling off the bottom of the screen
	local foot = s.y - R
	if foot > s.maxY then
		s.maxY = foot
	end
	-- Scroll in the shared 60 Hz simulation. Only the foot height scores.
	local elapsed = math.max(0, t1 - CAM.ScrollDelay)
	local drift = 0
	if elapsed > 0 then
		local ramp = math.min(1, elapsed / CAM.ScrollRamp)
		drift = (CAM.ScrollStart + (CAM.ScrollEnd - CAM.ScrollStart) * ramp) * DT
	end
	s.camY = math.max(s.y, s.camY + drift)
	if not death and s.y < s.camY - CAM.DeathBelow then
		if s.held == "Featherfall" and rescue(world, s, t1) then
			s.chain = 0
			emit({ "feather" })
		else
			death = s.y >= s.maxY + R - CAM.DeathBelow and "Outpaced" or "Fell"
		end
	end
	if not death and s.y - R < Sim.squallY(t1) then
		death = "Squall"
	end

	s.tick += 1
	if death then
		s.alive = false
		s.reason = death
		s.deathTick = s.tick
		emit({ "dead", death })
	end
	return events
end

return Sim
