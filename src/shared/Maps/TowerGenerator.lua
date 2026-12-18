--[[
	Hopstorm - TowerGenerator (ModuleScript)
	Suggested location: ReplicatedStorage/Shared/Maps/TowerGenerator

	Pure, deterministic level data from a 32-bit seed. No Instances are
	created here (TowerBuilder does that), so the SAME module runs on:
	  * the server  - to validate landings, pickups and claimed heights
	  * each client - to build the tower locally (only the seed is sent)

	Same seed + same GENERATOR_VERSION  =>  identical tower on every machine.
	Uses its own integer PRNG (mulberry32 on bit32), never math.random or
	Random.new, so results also match the offline test harness.

	Usage:
		local gen = TowerGenerator.new(seed)          -- uses BiomeConfig
		gen:GenerateTo(900 * 5)                        -- studs
		for _, p in gen:PlatformsBetween(y0, y1) do ... end
		local x, y, solid = TowerGenerator.SamplePlatform(p, raceTime)

	Coordinates: X in [-PlayWidth/2, PlayWidth/2) and wraps. Y = studs above
	the launch pad. Platform y is its TOP surface. raceTime = seconds since GO
	from the shared server clock (workspace:GetServerTimeNow() - goTime).

	Guarantees (checked by tests/validate.luau):
	  1. There is always a route: every route step is reachable using the
	     worst-case positions of moving platforms and the launching
	     platform's bounce, with ReachSafety margin.
	  2. Route gaps never exceed Physics.MaxRouteGap.
	  3. Lethal static hazards never sit on or across a route step.
	  4. Timed hazards (Gremlin, Thunder) and Blinkers only challenge a step
	     whose launch platform is "waitable", so you can bounce in place and
	     wait for the opening. Never two timing tests back to back.
	  5. Kinds never appear below their unlock height.
]]

local DefaultConfig = nil
if typeof(script) == "Instance" then
	DefaultConfig = require(script.Parent.BiomeConfig)
end

local TowerGenerator = {}
TowerGenerator.__index = TowerGenerator

--------------------------------------------------------------------------
-- Deterministic 32-bit PRNG
--------------------------------------------------------------------------
local TWO32 = 4294967296
local bxor, bor, rshift = bit32.bxor, bit32.bor, bit32.rshift

local function mul32(a: number, b: number): number
	local al = a % 65536
	local ah = (a - al) / 65536
	local bl = b % 65536
	local bh = (b - bl) / 65536
	return (al * bl + ((ah * bl + al * bh) % 65536) * 65536) % TWO32
end

local function mix(a: number, b: number): number
	-- murmur3 fmix32 over (a, b)
	local h = bxor(a % TWO32, mul32(b % TWO32, 0x9E3779B1))
	h = mul32(bxor(h, rshift(h, 16)), 0x85EBCA6B)
	h = mul32(bxor(h, rshift(h, 13)), 0xC2B2AE35)
	return bxor(h, rshift(h, 16))
end

local Rng = {}
Rng.__index = Rng

local function newRng(seed: number, salt: number, index: number?)
	return setmetatable({ s = mix(mix(seed, salt), index or 0) }, Rng)
end

function Rng:next(): number -- [0, 1)
	self.s = (self.s + 0x6D2B79F5) % TWO32
	local a = self.s
	local t = mul32(bxor(a, rshift(a, 15)), bor(a, 1))
	t = bxor((t + mul32(bxor(t, rshift(t, 7)), bor(t, 61))) % TWO32, t)
	return bxor(t, rshift(t, 14)) / TWO32
end

function Rng:range(a: number, b: number): number
	return a + (b - a) * self:next()
end

function Rng:pick(weights: { [string]: number }, allowed: ((string) -> boolean)?): string?
	-- sort keys so iteration order never affects results
	local keys = {}
	for k, w in weights do
		if w > 0 and (allowed == nil or allowed(k)) then
			table.insert(keys, k)
		end
	end
	table.sort(keys)
	local total = 0
	for _, k in keys do
		total += weights[k]
	end
	if total <= 0 then
		return nil
	end
	local r = self:next() * total
	for _, k in keys do
		r -= weights[k]
		if r < 0 then
			return k
		end
	end
	return keys[#keys]
end

-- stream salts (never reuse; changing one stream never shifts another)
local SALT_ROUTE, SALT_DECOY, SALT_POWER, SALT_HAZARD, SALT_SPARK = 11, 23, 37, 41, 53

--------------------------------------------------------------------------
-- Helpers
--------------------------------------------------------------------------
local function lerp(pair, t: number): number
	return pair[1] + (pair[2] - pair[1]) * t
end

local function clamp(v: number, lo: number, hi: number): number
	return math.max(lo, math.min(hi, v))
end

local function smoothstep(t: number): number
	t = clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

--------------------------------------------------------------------------
-- Construction
--------------------------------------------------------------------------
function TowerGenerator.new(seed: number, config: any?)
	local cfg = config or DefaultConfig
	assert(cfg, "TowerGenerator.new: pass BiomeConfig when not running in Roblox")
	local self = setmetatable({}, TowerGenerator)
	self.seed = math.floor(seed) % TWO32
	self.cfg = cfg
	self.version = cfg.GENERATOR_VERSION
	local P = cfg.Physics
	self.width = P.PlayWidth
	self.half = P.PlayWidth / 2
	self.apex = P.BounceVelocity ^ 2 / (2 * P.Gravity)
	self.spm = cfg.STUDS_PER_METRE

	self.platforms = {} -- route + decoys, sorted by y once built
	self.route = {} -- route platforms only, ascending y
	self.hazards = {}
	self.powerUps = {}
	self.sparks = {}
	self.gates = {} -- biome entry ledges
	self.hazardStats = { placed = 0, rejected = 0 }
	self.readyTo = 0 -- everything below this height (studs) is final

	self._routeRng = newRng(self.seed, SALT_ROUTE)
	self._decoyRng = newRng(self.seed, SALT_DECOY)
	self._powerRng = newRng(self.seed, SALT_POWER)
	self._nextId = 0
	self._routeTop = 0
	self._powerTop = 0
	self._nextPowerY = nil
	self._lastPowerKindY = {}
	self._hazardBands = 0
	self._sparkBands = 0
	self._introIndex = 1
	self._gateIndex = 1
	self._sorted = true

	-- launch pad: full width so all 8 racers start level
	local pad = self:_addPlatform("Leaf", 0, 0, self.width, true)
	pad.isStart = true
	return self
end

function TowerGenerator:_addPlatform(kind: string, x: number, y: number, w: number, onRoute: boolean)
	self._nextId += 1
	local p = {
		id = self._nextId,
		kind = kind,
		x = x,
		y = y,
		w = w,
		onRoute = onRoute,
		ampX = 0,
		ampY = 0,
		period = 0,
		phase = 0,
		biome = self:BiomeAt(y).id,
	}
	table.insert(self.platforms, p)
	if onRoute then
		table.insert(self.route, p)
	end
	self._sorted = false
	return p
end

--------------------------------------------------------------------------
-- Public queries
--------------------------------------------------------------------------
function TowerGenerator:Wrap(x: number): number
	return (x + self.half) % self.width - self.half
end

function TowerGenerator:CircDx(dx: number): number
	return (dx + self.half) % self.width - self.half
end

function TowerGenerator:BiomeAt(yStuds: number)
	local m = yStuds / self.spm
	local biomes = self.cfg.Biomes
	for i = #biomes, 1, -1 do
		if m >= biomes[i].from then
			return biomes[i], i
		end
	end
	return biomes[1], 1
end

-- 0..1 (geometry) difficulty at a height
function TowerGenerator:DifficultyAt(yStuds: number): number
	local m = yStuds / self.spm
	local b = self:BiomeAt(yStuds)
	local span = (b.to ~= math.huge) and (b.to - b.from) or (b.difficultySpanM or 300)
	local t = smoothstep((m - b.from) / span)
	-- Geometry never resets at a gate. The wide welcome pad and the
	-- hazard-free entrance give a breather without a difficulty cliff.
	return clamp(lerp(b.difficulty, t), 0, 1)
end

-- hazard density multiplier (adds Overdrive after geometry caps)
function TowerGenerator:HazardScaleAt(yStuds: number): number
	local C, O = self.cfg.Curve, self.cfg.Overdrive
	local s = lerp(C.HazardScale, self:DifficultyAt(yStuds))
	local m = yStuds / self.spm
	if m > O.startM then
		s *= math.min(O.maxScale, 1 + math.floor((m - O.startM) / O.stepM) * O.stepScale)
	end
	return s
end

function TowerGenerator:Unlocked(kind: string, yStuds: number, isHazard: boolean?): boolean
	local def = (isHazard and self.cfg.HazardKinds or self.cfg.PlatformKinds)[kind]
	return def ~= nil and yStuds / self.spm >= def.unlockM
end

-- theoretical sideways reach (studs) for a rise of dy off a platform whose
-- apex is h, starting from zero sideways speed, times ReachSafety
function TowerGenerator:Reach(dy: number, h: number): number
	local P = self.cfg.Physics
	if dy > h then
		return -1
	end
	local v = math.sqrt(2 * P.Gravity * h)
	local t = v / P.Gravity + math.sqrt(2 * (h - dy) / P.Gravity)
	local dist = P.AirSpeed * t - P.AirSpeed ^ 2 / (2 * P.AirAccel)
	return dist * P.ReachSafety
end

local function bsearchY(list, y: number): number
	-- first index with list[i].y >= y
	local lo, hi = 1, #list + 1
	while lo < hi do
		local mid = (lo + hi) // 2
		if list[mid].y < y then
			lo = mid + 1
		else
			hi = mid
		end
	end
	return lo
end

function TowerGenerator:_sortPlatforms()
	if not self._sorted then
		table.sort(self.platforms, function(a, b)
			if a.y == b.y then
				return a.id < b.id
			end
			return a.y < b.y
		end)
		self._sorted = true
	end
end

local function between(list, y0: number, y1: number)
	local out = {}
	for i = bsearchY(list, y0), #list do
		local item = list[i]
		if item.y > y1 then
			break
		end
		table.insert(out, item)
	end
	return out
end

function TowerGenerator:PlatformsBetween(y0: number, y1: number)
	self:_sortPlatforms()
	return between(self.platforms, y0, y1)
end
function TowerGenerator:HazardsBetween(y0: number, y1: number)
	return between(self.hazards, y0, y1)
end
function TowerGenerator:PowerUpsBetween(y0: number, y1: number)
	return between(self.powerUps, y0, y1)
end
function TowerGenerator:SparksBetween(y0: number, y1: number)
	return between(self.sparks, y0, y1)
end

--------------------------------------------------------------------------
-- Time-dependent state (shared race clock => same for every racer)
--------------------------------------------------------------------------
local TAU = 2 * math.pi

-- returns x, y, solid
function TowerGenerator.SamplePlatform(p, t: number): (number, number, boolean)
	local x, y, solid = p.x, p.y, p.kind ~= "Fake"
	if p.period > 0 then
		local s = math.sin(TAU * (t / p.period + p.phase))
		if p.kind == "Drifter" then
			x = p.x + p.ampX * s -- caller wraps if needed
		elseif p.kind == "Lift" then
			y = p.y + p.ampY * s
		elseif p.kind == "Blinker" then
			solid = ((t / p.period + p.phase) % 1) < p.solidFraction
		end
	end
	return x, y, solid
end

-- returns x, y, state ("idle" | "warning" | "active")
function TowerGenerator.SampleHazard(h, t: number): (number, number, string)
	if h.kind == "GustGremlin" then
		return h.x + h.patrol * math.sin(TAU * (t / h.period + h.phase)), h.y, "active"
	elseif h.kind == "ThunderStrike" then
		local c = ((t / h.period + h.phase) % 1) * h.period
		local strikeAt = h.period - h.strike
		if c >= strikeAt then
			return h.x, h.y, "active"
		elseif c >= strikeAt - h.telegraph then
			return h.x, h.y, "warning"
		end
		return h.x, h.y, "idle"
	end
	return h.x, h.y, "active"
end

--------------------------------------------------------------------------
-- Route (the guaranteed path)
--------------------------------------------------------------------------
function TowerGenerator:_bounceApex(kind: string): number
	return self.apex * self.cfg.PlatformKinds[kind].bounce
end

function TowerGenerator:_stepRoute()
	local cfg, C, P, K = self.cfg, self.cfg.Curve, self.cfg.Physics, self.cfg.PlatformKinds
	local rng = self._routeRng
	local prev = self.route[#self.route]
	local y0 = prev.y
	local d = self:DifficultyAt(y0)
	local biome = self:BiomeAt(y0)

	local prevWaitable = K[prev.kind].waitable
	local launchApex = math.min(self:_bounceApex(prev.kind), self.apex) -- Springpad gives no planning bonus
	local maxDy = math.min(P.MaxRouteGap, launchApex * 0.83)

	-- biome gate: first route step past a biome boundary is a wide Leaf
	local gate = nil
	local nextBiome = cfg.Biomes[self._gateIndex + 1]
	local gateY = nextBiome and nextBiome.from * self.spm or math.huge

	local gap = lerp(C.GapY, d) + rng:range(-1, 1) * lerp(C.GapJitter, d)
	local dy = clamp(gap, 2.5, maxDy)
	if y0 < gateY and y0 + dy >= gateY then
		gate = nextBiome
		dy = clamp(gateY - y0, 2.5, maxDy)
	end
	local y = y0 + dy

	-- choose kind (always draw, so the stream stays aligned)
	local kind = rng:pick(biome.route, function(k)
		if not K[k].route or not self:Unlocked(k, y) then
			return false
		end
		if K[k].timing and prev.kind ~= "Leaf" then
			return false -- a stationary pad lets players wait out a blink
		end
		if not prevWaitable and K[k].singleUse then
			return false -- rule 4
		end
		return true
	end) or "Leaf"
	local intro = cfg.IntroOrder and cfg.IntroOrder[self._introIndex]
	if gate then
		kind = "Leaf"
	elseif prev.kind == "Blinker" then
		kind = "Leaf"
	elseif intro and prev.kind == "Leaf" and self:Unlocked(intro, y) then
		kind = intro
	elseif intro and self:Unlocked(intro, y) then
		kind = "Leaf"
	end

	local ampX = (K[kind].moveX) and lerp(C.DriftAmp, d) or 0
	local ampY = (K[kind].moveY) and lerp(C.LiftAmp, d) or 0

	-- vertical worst case: new Lift at its top, old Lift at its bottom
	local worstDy = dy + ampY + prev.ampY
	if worstDy > maxDy then
		ampY = math.max(0, maxDy - dy - prev.ampY)
		if ampY < 1 then
			kind, ampY = "Leaf", 0
		end
		worstDy = dy + ampY + prev.ampY
	end
	if worstDy > maxDy then -- previous Lift still too far: shrink the gap
		dy = math.max(2.5, maxDy - prev.ampY - ampY)
		y = y0 + dy
		worstDy = dy + ampY + prev.ampY
	end

	-- horizontal: worst-case swing of both Drifters eats into reach
	local reach = self:Reach(worstDy, launchApex)
	local allowed = reach - ampX - prev.ampX
	local minDx = lerp(C.MinDx, d)
	if allowed < minDx + 1 and ampX > 0 then
		kind, ampX = "Leaf", 0
		allowed = reach - prev.ampX
	end
	allowed = math.max(0, allowed)
	minDx = math.min(minDx, allowed)
	-- Early jumps cost about half the safe lateral budget. Only grow
	-- the upper bound; never exceed worst-case reach on moving pads.
	local reachFraction = lerp(C.ReachFraction, smoothstep(y0 / (180 * self.spm)))
	local mag = rng:range(minDx, math.max(minDx, allowed * reachFraction))
	local sign = rng:next() < 0.5 and -1 or 1
	local x = self:Wrap(prev.x + sign * mag)

	local w = gate and math.max(14, lerp(C.PlatformWidth, d)) or lerp(C.PlatformWidth, d)
	local p = self:_addPlatform(kind, x, y, w, true)
	if kind == intro then self._introIndex += 1 end
	p.ampX, p.ampY = ampX, ampY
	p.dxFromPrev = sign * mag
	p.reachBudget = reach
	if kind == "Drifter" then
		p.period = lerp(C.DriftPeriod, d)
	elseif kind == "Lift" then
		p.period = lerp(C.LiftPeriod, d)
	elseif kind == "Blinker" then
		p.period = C.BlinkerCycle
		p.solidFraction = (C.BlinkerSolid - 0.45 * d) / C.BlinkerCycle
	end
	p.phase = rng:next()
	if gate then
		p.gate = gate.id
		table.insert(self.gates, { biome = gate.id, name = gate.name, y = y, x = x, platformId = p.id })
		self._gateIndex += 1
	end

	self:_decoysBetween(prev, p, d)
end

--------------------------------------------------------------------------
-- Decoys (optional platforms between route steps)
--------------------------------------------------------------------------
function TowerGenerator:_overlaps(x: number, y: number, w: number, ampX: number, list): boolean
	for _, q in list do
		if math.abs(q.y - y) < 2.5 then
			local need = (w + q.w) / 2 + ampX + q.ampX + 2
			if math.abs(self:CircDx(q.x - x)) < need then
				return true
			end
		end
	end
	return false
end

function TowerGenerator:_decoysBetween(a, b, d: number)
	local C, K = self.cfg.Curve, self.cfg.PlatformKinds
	local rng = self._decoyRng
	local biome = self:BiomeAt(a.y)
	local count = math.floor(lerp(C.DecoysPerStep, d) + rng:next())
	local nearby = { a, b }
	for _ = 1, count do
		local y = rng:range(a.y + 1, b.y + 1)
		local x = self:Wrap(rng:range(-self.half, self.half))
		local kind = rng:pick(biome.decoy, function(k)
			return self:Unlocked(k, y)
		end) or "Leaf"
		local w = lerp(C.PlatformWidth, d)
		local ampX = K[kind].moveX and lerp(C.DriftAmp, d) or 0
		local ampY = K[kind].moveY and lerp(C.LiftAmp, d) or 0
		local phase = rng:next()
		if not self:_overlaps(x, y, w, ampX, nearby) then
			local p = self:_addPlatform(kind, x, y, w, false)
			p.ampX, p.ampY, p.phase = ampX, ampY, phase
			if kind == "Drifter" then
				p.period = lerp(C.DriftPeriod, d)
			elseif kind == "Lift" then
				p.period = lerp(C.LiftPeriod, d)
			elseif kind == "Blinker" then
				p.period = C.BlinkerCycle
				p.solidFraction = (C.BlinkerSolid - 0.45 * d) / C.BlinkerCycle
			end
			table.insert(nearby, p)
		end
	end
end

--------------------------------------------------------------------------
-- Power-ups (sequential, spaced by height)
--------------------------------------------------------------------------
function TowerGenerator:_genPowerUps(toY: number)
	local PU = self.cfg.PowerUps
	local rng = self._powerRng
	if self._nextPowerY == nil then
		self._nextPowerY = PU.StartM * self.spm
	end
	while self._nextPowerY <= toY do
		local target = self._nextPowerY
		local d = self:DifficultyAt(target)
		-- pick kind, skipping kinds seen in the last MinRepeatGapM
		local weights = {}
		for _, e in PU.Table do
			weights[e.kind] = e.weight
		end
		local kind = rng:pick(weights, function(k)
			local last = self._lastPowerKindY[k]
			return last == nil or (target - last) >= PU.MinRepeatGapM * self.spm
		end) or PU.Table[1].kind
		local spacing = lerp(PU.EveryM, d) * rng:range(0.8, 1.2) * self.spm
		-- anchor to the first stable route platform at/after target
		local i = bsearchY(self.route, target)
		local anchor = nil
		while self.route[i] do
			local r = self.route[i]
			if self.cfg.PlatformKinds[r.kind].waitable then
				anchor = r
				break
			end
			i += 1
		end
		if anchor then
			table.insert(self.powerUps, {
				kind = kind,
				x = anchor.x,
				y = anchor.y + 3.5,
				attachTo = (anchor.ampX > 0 or anchor.ampY > 0) and anchor.id or nil,
				id = #self.powerUps + 1,
			})
			self._lastPowerKindY[kind] = anchor.y
		end
		self._nextPowerY = target + spacing
		self._powerTop = target
	end
end

--------------------------------------------------------------------------
-- Hazards (per 10 m band; each band has its own RNG so bands are
-- independent of generation order)
--------------------------------------------------------------------------
-- distance from point hx to the short arc a.x -> b.x (0 if on it)
function TowerGenerator:_arcDist(hx: number, ax: number, d: number): number
	local t = self:CircDx(hx - ax)
	if t >= math.min(0, d) and t <= math.max(0, d) then
		return 0
	end
	return math.min(math.abs(t), math.abs(self:CircDx(hx - (ax + d))))
end

-- route steps (a, b) whose flight band [a.y, a.y + apex] overlaps [y0, y1]
function TowerGenerator:_stepsNear(y0: number, y1: number)
	local out = {}
	local i = math.max(2, bsearchY(self.route, y0 - self.apex * 2.5))
	while self.route[i] do
		local a, b = self.route[i - 1], self.route[i]
		if a.y > y1 + self.cfg.Curve.LiftAmp[2] then
			break
		end
		local top = a.y + a.ampY + self:_bounceApex(a.kind)
		if top >= y0 and a.y - a.ampY <= y1 then
			table.insert(out, { a = a, b = b })
		end
		i += 1
	end
	return out
end

function TowerGenerator:_hazardOk(h, def): boolean
	local K, C = self.cfg.PlatformKinds, self.cfg.Curve
	local clearance = C.LethalClearance
	local r = def.radius or 0
	if h.kind == "BlackHoleBurr" then
		r = def.pullRadius * 0.6
	end
	local y0, y1 = h.y - r, h.y + r
	local hx0, hx1 = h.x, h.x -- horizontal extent (pre-wrap)
	if def.shape == "patrol" then
		hx0, hx1 = h.x - h.patrol, h.x + h.patrol
	elseif def.shape == "column" then
		y0, y1 = h.y, h.y + h.span
		hx0, hx1 = h.x - def.halfWidth, h.x + def.halfWidth
	elseif def.shape == "band" then
		y0, y1 = h.y, h.y + def.height
		hx0, hx1 = h.x - h.halfWidth, h.x + h.halfWidth
	end
	local cx, halfSpan = (hx0 + hx1) / 2, (hx1 - hx0) / 2

	-- keep apart from other hazards and power-ups
	for _, o in self:HazardsBetween(h.y - 12, h.y + 12) do
		if math.abs(self:CircDx(o.x - h.x)) < 8 then
			return false
		end
	end
	for _, pu in self:PowerUpsBetween(y0 - 6, y1 + 6) do
		if def.lethal and math.abs(self:CircDx(pu.x - cx)) < halfSpan + r + 4 then
			return false
		end
	end

	if not def.lethal then
		return true -- wind pockets only nudge; push stays inside reach margin
	end

	-- never on/beside a route platform at the same height
	local padClearance = 4 + C.LiftAmp[2]
	for _, p in between(self.route, y0 - padClearance, y1 + padClearance) do
		local need = halfSpan + r + p.w / 2 + p.ampX + (def.timed and 1 or clearance)
		if p.y + p.ampY >= y0 - 4 and p.y - p.ampY <= y1 + 4 and math.abs(self:CircDx(p.x - cx)) < need then
			return false
		end
	end
	-- never across a route flight, unless timed AND the step can be waited out
	for _, s in self:_stepsNear(y0, y1) do
		local a, b = s.a, s.b
		local dist = self:_arcDist(cx, a.x, b.dxFromPrev or 0) - halfSpan - a.ampX - b.ampX
		if dist < r + clearance then
			if not def.timed then
				return false
			end
			if not K[a.kind].waitable then
				return false
			end
			if K[b.kind].timing then
				return false -- never two timing tests at once
			end
		end
	end
	return true
end

function TowerGenerator:_genHazardBand(bandIndex: number)
	local cfg = self.cfg
	local bandH = 10 * self.spm
	local yb0 = bandIndex * bandH
	local rng = newRng(self.seed, SALT_HAZARD, bandIndex)
	local mid = yb0 + bandH / 2
	local biome = self:BiomeAt(mid)
	if (mid / self.spm) - biome.from < cfg.Curve.BreatherM then
		return -- breather at the start of each biome (and the opening)
	end
	local scale = self:HazardScaleAt(mid)
	local d = self:DifficultyAt(mid)
	local kinds = {}
	for k in biome.hazards do
		table.insert(kinds, k)
	end
	table.sort(kinds)
	for _, kind in kinds do
		local def = cfg.HazardKinds[kind]
		local expected = biome.hazards[kind] / 10 * scale -- per 10 m band
		local count = math.floor(expected + rng:next())
		for _ = 1, count do
			for _attempt = 1, 10 do
				local h = {
					kind = kind,
					x = self:Wrap(rng:range(-self.half, self.half)),
					y = rng:range(yb0, yb0 + bandH),
					phase = rng:next(),
				}
				if def.shape == "patrol" then
					h.patrol = lerp(def.patrol, d)
					h.period = lerp(def.period, d)
				elseif def.shape == "column" then
					h.span = def.span
					h.period = lerp(def.period, d)
					h.telegraph = def.telegraph
					h.strike = def.strike
				elseif def.shape == "band" then
					h.halfWidth = rng:range(6, 10)
					h.push = lerp(def.push, d) * (rng:next() < 0.5 and -1 or 1)
				end
				-- A band can straddle a region gate. Check the sampled extent,
				-- not just the midpoint, so columns cannot invade the new region.
				local margin = def.radius or 0
				local within = h.y - margin >= (biome.from + cfg.Curve.BreatherM) * self.spm
					and h.y + (h.span or def.height or margin) < biome.to * self.spm
				if within and self:Unlocked(kind, h.y, true) and self:_hazardOk(h, def) then
					table.insert(self.hazards, bsearchY(self.hazards, h.y), h)
					self.hazardStats.placed += 1
					break
				end
				self.hazardStats.rejected += 1
			end
		end
	end
end

--------------------------------------------------------------------------
-- Sparks (currency only): small arcs above route platforms
--------------------------------------------------------------------------
function TowerGenerator:_genSparkBand(bandIndex: number)
	local S = self.cfg.Sparks
	local bandH = 10 * self.spm
	local yb0 = bandIndex * bandH
	local rng = newRng(self.seed, SALT_SPARK, bandIndex)
	local d = self:DifficultyAt(yb0)
	local chance = 10 / lerp(S.ClusterEveryM, d) -- clusters per band
	if rng:next() >= chance then
		return
	end
	local candidates = between(self.route, yb0, yb0 + bandH)
	if #candidates == 0 then
		return
	end
	local anchor = candidates[1 + math.floor(rng:next() * #candidates)]
	local n = math.floor(rng:range(S.ClusterSize[1], S.ClusterSize[2] + 1))
	for i = 1, n do
		local t = (i - 0.5) / n
		local sx = self:Wrap(anchor.x + (t - 0.5) * 8)
		local sy = anchor.y + 4 + math.sin(t * math.pi) * 4
		local safe = true
		for _, h in self:HazardsBetween(sy - 70, sy + 6) do
			local def = self.cfg.HazardKinds[h.kind]
			if def.lethal then
				local top = h.y + (h.span or 0)
				if sy >= h.y - 6 and sy <= top + 6 and math.abs(self:CircDx(h.x - sx)) < 6 + (h.patrol or 0) then
					safe = false
				end
			end
		end
		if safe then
			table.insert(self.sparks, { x = sx, y = sy, attachTo = anchor.ampX > 0 and anchor.id or nil })
		end
	end
end

--------------------------------------------------------------------------
-- Driver: extend everything up to yStuds. Safe to call repeatedly; the
-- result below readyTo never changes (streaming == prebuilding).
--------------------------------------------------------------------------
function TowerGenerator:GenerateTo(yStuds: number)
	if yStuds <= self.readyTo then
		return self
	end
	local bandH = 10 * self.spm
	while self.route[#self.route].y < yStuds + 400 do
		self:_stepRoute()
	end
	self:_genPowerUps(yStuds + 300)
	self:_sortPlatforms()
	local hazardTarget = math.floor((yStuds + 100) / bandH)
	while self._hazardBands <= hazardTarget do
		self:_genHazardBand(self._hazardBands)
		self._hazardBands += 1
	end
	local sparkTarget = math.floor((yStuds + 50) / bandH)
	while self._sparkBands <= sparkTarget do
		self:_genSparkBand(self._sparkBands)
		self._sparkBands += 1
	end
	self.readyTo = yStuds
	return self
end

-- Daily Climb: same seed worldwide for a UTC date, e.g. 20261218
function TowerGenerator.DailySeed(yyyymmdd: number): number
	return mix(yyyymmdd, 0xDA11)
end

-- Exposed for tests / server validation
TowerGenerator._mix = mix
TowerGenerator._newRng = newRng

return TowerGenerator
