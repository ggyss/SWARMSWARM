-- Run through tests/bundle.py like sim_bot.luau.
local Tower = require(SHARED.Maps.TowerGenerator)
local cfg = require(SHARED.Maps.BiomeConfig)
local Sim = require(SHARED.Sim)
local Config = require(SHARED.Config)
for seed = 1, 20 do
	local world = Sim.newWorld(seed * 7919)
	local gen = world.gen
	local first = {}
	for i, p in gen.route do
		local m = p.y / cfg.STUDS_PER_METRE
		first[p.kind] = first[p.kind] or m
		assert(m >= cfg.PlatformKinds[p.kind].unlockM)
		if i > 1 then
			local prev = gen.route[i-1]
			local rise = p.y - prev.y + prev.ampY + p.ampY
			assert(rise <= cfg.Physics.MaxRouteGap + 1e-6)
			assert(rise <= gen.apex * cfg.PlatformKinds[prev.kind].bounce)
			if p.kind == "Blinker" then
				assert(prev.kind == "Leaf")
				local t = (1 - p.phase) * p.period
				local _, _, on = Tower.SamplePlatform(p, t + 0.05)
				local _, _, off = Tower.SamplePlatform(p, t + p.period - 0.05)
				assert(on and not off)
			end
		end
	end
	for _, k in cfg.IntroOrder do
		assert(first[k] and first[k] < cfg.PlatformKinds[k].unlockM + 10, k)
	end
end

-- A single-use platform breaks only for the player who landed.
for _, kind in {"Pop", "Crumble"} do
	local world = Sim.newWorld(7)
	local pad = world.gen.route[1]
	pad.kind = kind
	local a, b = Sim.newState(), Sim.newState()
	a.y, a.vy = Config.Physics.HitRadius + 0.01, -10
	Sim.step(world, a, Sim.encode(0, false))
	assert(a.broken[pad.id] and not b.broken[pad.id])
	assert(math.abs(a.vy - Config.Physics.BounceVelocity * math.sqrt(cfg.PlatformKinds[kind].bounce)) < 0.01)
	local restored = Sim.deserialize(Sim.serialize(a))
	assert(restored.broken[pad.id])
	restored.y, restored.vy = Config.Physics.HitRadius + 0.01, -10
	Sim.step(world, restored, Sim.encode(0, false))
	assert(restored.vy < 0)
end
print("Platform progression passed")
