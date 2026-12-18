--!nonstrict
-- Ordered, opt-in queue. The countdown belongs to the group, not each join.
local Queue = {}
Queue.__index = Queue

function Queue.new(minimum, capacity, duration)
	return setmetatable({
		minimum = minimum, capacity = capacity, duration = duration,
		players = {}, deadline = nil,
	}, Queue)
end

function Queue:refresh(now)
	if #self.players < self.minimum then
		self.deadline = nil
	elseif not self.deadline then
		self.deadline = now + self.duration
	end
end

function Queue:join(player, now)
	if table.find(self.players, player) then return false end
	table.insert(self.players, player)
	self:refresh(now)
	return true
end

function Queue:leave(player, now)
	local i = table.find(self.players, player)
	if not i then return false end
	table.remove(self.players, i)
	self:refresh(now)
	return true
end

function Queue:take(now)
	local count = #self.players
	if count < self.minimum or (count < self.capacity and now < self.deadline) then return nil end
	local group = {}
	for _ = 1, math.min(count, self.capacity) do
		table.insert(group, table.remove(self.players, 1))
	end
	self.deadline = nil
	self:refresh(now)
	return group
end

return Queue
