-- Run with tests/bundle.py and Luau.
local Queue = require(SHARED.RaceQueue)
local q = Queue.new(2, 8, 12)
assert(not q:take(999))
assert(q:join(1,0) and not q:join(1,1))
assert(q.deadline == nil and not q:take(500))
assert(q:join(2,501) and q.deadline == 513)
assert(q:join(3,505) and q.deadline == 513)
assert(q:leave(2,506) and q.deadline == 513)
assert(q:leave(3,507) and not q:take(515))
assert(q:join(4,516) and not q:take(527))
local pair = q:take(528)
assert(#pair == 2 and pair[1] == 1 and pair[2] == 4)
for i = 1, 99 do assert(q:join(i,600)) end
for i = 1, 12 do
	local racers = q:take(600)
	assert(#racers == 8)
	for j, p in racers do assert(p == (i-1)*8 + j) end
end
assert(not q:take(611))
local tail = q:take(612)
assert(#tail == 3 and tail[1] == 97 and tail[3] == 99)
assert(not q:take(700))
print("Public race queue passed")
