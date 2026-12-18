-- Bundle with tests/bundle.py, as for sim_bot.luau.
local Daily = require(SHARED.Daily)
local Storm = require(SHARED.Storm)
local Sim = require(SHARED.Sim)
local day, seed = Daily.course(86400)
local _, same = Daily.course(172799)
local tomorrow, nextSeed = Daily.course(172800)
assert(seed == same and seed ~= nextSeed and tomorrow == day + 1)
local stats = {}
assert(Daily.record(stats, day, 40) == 40)
assert(Daily.record(stats, day, 30) == 40)
assert(Daily.best(stats, tomorrow) == 0)
assert(Daily.record(stats, tomorrow, 10) == 10)
Daily.record(stats, day, 99)
assert(Daily.best(stats, tomorrow) == 10)
local votes = {a=true, b=false, c=true}
assert(Daily.selected({"a"}, votes))
assert(not Daily.selected({"a","b"}, votes))
assert(Daily.selected({"a","b","c"}, votes))
assert(not Storm.at(24.99) and Storm.at(25).warning)
assert(not Storm.at(29).warning and not Storm.at(39))
for i, name in {"Updraft","Feather mist","Moon tide"} do
	local t = 30 + 30*(i-1)
	assert(Storm.at(t).name == name)
	for _, v in {-30,30} do
		local s = {vy=v, flyT=1}
		Storm.modify(s,t,Sim.DT)
		assert(s.vy == v)
		s.flyT = 0
		Storm.modify(s,t,Sim.DT)
		assert(s.vy >= v and s.vy <= v+0.39)
	end
end
print("Daily course, voting, records and weather passed")
