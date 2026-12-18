-- Daily Summit runs on UTC days. Only the server chooses a course.
local Daily = {}

function Daily.course(unixSeconds)
	local day = math.floor(unixSeconds / 86400)
	-- Keep the seed positive and in the same range as a normal race.
	return day, 1 + (day * 48271 + 1103515245) % 2147483646
end

function Daily.selected(players, votes)
	local yes = 0
	for _, player in players do
		if votes[player] then yes += 1 end
	end
	return yes * 2 > #players
end

function Daily.best(stats, day)
	return stats and stats.SummitDay == day and stats.SummitBestM or 0
end

function Daily.record(stats, day, height)
	-- A race started before midnight belongs to its original day.
	local best = math.max(Daily.best(stats, day), height)
	if not stats.SummitDay or day >= stats.SummitDay then
		stats.SummitDay, stats.SummitBestM = day, best
	end
	return best
end

return Daily
