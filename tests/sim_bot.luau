-- Headless simulation test: determinism, serialize round-trip, and a simple bot climbing 20 seeds.
-- Run: python3 tests/bundle.py . tests/sim_bot.luau /tmp/out.luau && luau /tmp/out.luau
local Sim = require(SHARED.Sim)
local Config = require(SHARED.Config)
local BiomeConfig = require(SHARED.Maps.BiomeConfig)

-- encode/decode
for s = -8, 8 do for _, a in {false, true} do
  local st, ac = Sim.decode(Sim.encode(s/8, a)); assert(st == s/8 and ac == a)
end end
assert(Sim.squallY(0) == Config.Squall.StartY)
print("squall at 30/90/150/180s:", Sim.squallY(30), Sim.squallY(90), Sim.squallY(150), Sim.squallY(180))


local routeIndex = {}
local function bot(world, s, mem)
  local gen = world.gen
  if not routeIndex[world] then local m = {}; for i, p in gen.route do m[p.id] = i end; routeIndex[world] = m end
  local ri = routeIndex[world]
  local target = mem.target or gen.route[2]
  local dx = Sim.circ(target.x - s.x)
  local foot = s.y - Config.Physics.HitRadius
  local steer = 0
  -- only move sideways once high enough to clear the target from above
  if foot > target.y + 0.5 or s.vy > 0 and (foot + s.vy*s.vy/(2*120)) > target.y + 1 then
    if math.abs(dx) > 0.4 then steer = math.clamp(dx / 3, -1, 1) end
  end
  return Sim.encode(steer, s.held == "BubbleShield")
end
local function onEvents(world, s, ev, mem)
  if not ev then return end
  for _, e in ev do if e[1] == "bounce" then
    local i = routeIndex[world][e[2]]
    local gen = world.gen
    if i then mem.target = gen.route[i+1] else
      local p = world.platformById[e[2]]
      for _, r in gen.route do if r.y > p.y + 0.5 then mem.target = r break end end
    end
  end end
end
local totalM, survived, reasons = 0, 0, {}
local t0 = os.clock()
for seed = 1, 20 do
  local world = Sim.newWorld(seed * 7919)
  local s = Sim.newState()
  local codes = {}
  local mem = {}
  while s.alive and s.tick < Config.Match.Duration * 60 do
    local c = bot(world, s, mem)
    codes[s.tick] = c
    onEvents(world, s, Sim.step(world, s, c), mem)
  end
  -- determinism: replay
  local world2 = Sim.newWorld(seed * 7919)
  local s2 = Sim.newState()
  while s2.tick < s.tick do
    Sim.step(world2, s2, codes[s2.tick])
    if s2.tick % 97 == 0 then
      -- serialize roundtrip mid-run
      s2 = Sim.deserialize(Sim.serialize(s2))
    end
  end
  assert(not Sim.differs(s, s2), "nondeterministic seed "..seed)
  totalM += Sim.heightMetres(s)
  if s.alive then survived += 1 end
  reasons[tostring(s.reason)] = (reasons[tostring(s.reason)] or 0) + 1
  print(string.format("seed %d: %s at %.1fs, %d m, bounces %d sparks %d stomps %d", seed, tostring(s.reason or "alive"), s.tick/60, Sim.heightMetres(s), s.bounces, s.sparks, s.stomps))
end
print("avg height m", totalM/20, "survived", survived)
for k, v in reasons do print(k, v) end
print("time", os.clock() - t0)
