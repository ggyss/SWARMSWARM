-- Isolate the camera from hazards and generated geometry.
local Sim = require(SHARED.Sim)
local Config = require(SHARED.Config)
local function empty() return {} end
local pad = {id=1,kind="Leaf",period=0,x=0,y=0,w=12}
local world = {gen={
	PlatformsBetween=function() return {pad} end,
	HazardsBetween=empty, PowerUpsBetween=empty, SparksBetween=empty,
}}
local state = Sim.newState()
for tick=1,1200 do
	local old = state.camY
	Sim.step(world, state, Sim.NEUTRAL)
	assert(state.camY >= old and state.chain == 0)
	if tick == 240 then assert(math.abs(state.camY - state.maxY - Config.Physics.HitRadius)<1e-5) end
	if not state.alive then break end
end
assert(state.reason == "Outpaced" and state.maxY < 16)
local racer = Sim.newState()
for i=1,6 do
	pad.y = 3 * math.min(i, 5)
	racer.y, racer.vy = pad.y + Config.Physics.HitRadius + 0.01, -10
	Sim.step(world, racer, Sim.NEUTRAL)
	assert(racer.chain == (i < 6 and i or 0))
	assert(racer.peakChain == math.min(i,5))
end
assert(not Sim.differs(racer, Sim.deserialize(Sim.serialize(racer))))
print("Rising floor and chain tests passed")
