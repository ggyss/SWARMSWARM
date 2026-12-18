local Sim = require(SHARED.Sim)
local Config = require(SHARED.Config)
local function empty() return {} end
local pad = {id=1, kind="Leaf", period=0, x=0, y=3, w=7, portal="Crystal"}
local pickup = {id=1, x=0, y=3 + Config.Physics.HitRadius}
local world = {gen={
	PlatformsBetween=function() return {pad} end,
	HazardsBetween=empty, PowerUpsBetween=empty, SparksBetween=function() return {pickup} end,
}}
local s = Sim.newState()
local function land(x)
	s.x, s.y, s.vy = x, pad.y + Config.Physics.HitRadius + 0.01, -10
	Sim.step(world, s, Sim.NEUTRAL)
	assert(s.alive and s.vy > 0)
end
land(0)
assert(s.realm == "Crystal" and s.realmBonus == 1 and s.perfect == 1)
local deadline = s.realmUntil
land(0)
assert(s.realmUntil == deadline and s.perfect == 1 and s.perfectChain == 0)
pad.portal = nil
pad.y += 3
land(1.5)
assert(s.perfect == 1 and s.perfectChain == 0)
for i=1,20 do
	pad.y += 3
	land(0)
end
assert(s.perfect == 21 and s.perfectBonus == 30 and s.realmBonus == 1)
assert(not Sim.differs(s, Sim.deserialize(Sim.serialize(s))))
s.realmUntil = s.tick
land(0)
assert(s.realm == nil)
print("Perfect landing, bonus cap and portal checks passed")
