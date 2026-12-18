--!nonstrict
-- "Updraft" - Hopstorm client score. Each chart row is one bar of
-- eighth notes, measured in semitones from the bell sample. Use r for rests.
-- Run update once per frame. Events come from live prediction, never replays.
local SoundService = game:GetService("SoundService")
local Music = {}

local group = Instance.new("SoundGroup")
group.Name = "Hopstorm"
group.Parent = SoundService

-- Roblox's own short electronic ping and button attack. Pool the voices
-- up front, so a crowded pickup doesn't allocate instances or wait for assets.
local function bank(name, id, count, fallback)
	local voices = {}
	for i = 1, count do
		local sound = Instance.new("Sound")
		sound.Name = name .. i
		sound.SoundId = id
		sound.SoundGroup = group
		sound.Volume = 0
		sound.Parent = group
		voices[i] = sound
	end
	-- The Studio client ships these local samples even if asset delivery fails.
	task.delay(6, function()
		for _, voice in voices do
			if not voice.IsLoaded then voice.SoundId = fallback end
		end
	end)
	local index = 0
	return function(speed, gain)
		if group.Volume == 0 then return end
		index = index % count + 1
		local sound = voices[index]
		if not sound.IsLoaded then return end
		sound:Stop()
		sound.PlaybackSpeed = speed
		sound.Volume = gain
		sound:Play()
	end
end

local bell = bank("Glass", "rbxassetid://12221990", 8, "rbxasset://sounds/volume_slider.ogg")
local tap = bank("Tick", "rbxassetid://12221967", 4, "rbxasset://sounds/action_footsteps_plastic.mp3")
local function note(pitch, gain)
	bell(0.60 * 2 ^ (pitch / 12), gain)
end

local r = false
-- bass root, upper chord tone, then a call or answer
local chart = {
	{ 0,  7,    4, r,  7,  9, r,  7, r,  2 },
	{ 5,  9,    0, r,  r,  4, r,  2, r,  r },
	{-3,  4,    4, r,  7,  9, r, 12, r,  9 },
	{-5,  2,    7, r,  r,  r, 2,  r, 4,  r },
	{ 0,  7,    r, 4,  7,  9, r,  7, r,  2 },
	{ 5,  9,    0, r,  2,  r, 4,  r, r,  7 },
	{-3,  4,    9, r,  r,  7, r,  4, 2,  r },
	{-5,  2,    2, r,  r,  r, r,  r, r,  r },

	{ 5,  9,   12, r,  9,  r, r,  7, r,  9 },
	{ 0,  7,    7, r,  r,  4, r,  r, 2,  r },
	{-3,  4,    0, r,  4,  r, 7,  r, 9,  r },
	{-5,  2,    r, 7,  r,  2, r,  r, r,  r },
	{ 5,  9,   12, r,  9,  r, r, 12, r, 14 },
	{ 0,  7,   16, r,  r, 12, r,  9, r,  7 },
	{-5,  2,    2, r,  r,  4, r,  7, 2,  r },
	{ 0,  7,    0, r,  r,  r, r,  r, r,  r },
}

local phase, goTime, count
local epoch, lastStep = 0, -1
local out, duckUntil = false, 0
local lastSpark, lastBounce = -1, -1
local root = 0
local rush = 0
local serial = 0
local function flourish(pitches, gain)
	serial += 1
	local tag = serial
	duckUntil = os.clock() + 0.55
	for i, pitch in ipairs(pitches) do
		task.delay((i-1) * 0.088, function()
			if serial == tag then note(pitch, gain) end
		end)
	end
end

function Music.setMuted(muted)
	serial += 1
	group.Volume = muted and 0 or 1
end

function Music.isMuted()
	return group.Volume == 0
end

function Music.setRush(chain)
	local tier = math.clamp(math.floor((chain or 0) / 5), 0, 3)
	if phase ~= "Racing" or out then tier = 0 end
	if tier > rush and not Music.isMuted() then
		local high = root + 12
		if tier == 1 then
			flourish({root, root + 7, high}, 0.12)
		elseif tier == 2 then
			flourish({root, root + 7, high, high + 7}, 0.12)
		else
			flourish({root, root + 7, high, high + 7, high + 12}, 0.13)
		end
	end
	rush = tier
end

function Music.onMatchState(ms)
	goTime = ms.goTime
	if phase == ms.phase then return end
	phase = ms.phase
	rush = 0
	epoch, lastStep, count, root = os.clock(), -1, nil, 0
	serial += 1
	out = false
	if phase == "Results" then
		flourish({0, 4, 7, 12, 16, 12}, 0.16)
	elseif phase == "Racing" then
		flourish({0, 7, 12}, 0.16)
	end
end

function Music.onEvent(kind, _arg)
	local now = os.clock()
	if kind == "perfect" then
		note(root + 12 + math.min(4, _arg - 1) * 2, 0.1)
	elseif kind == "realm" then
		flourish({root+4, root+7, root+12, root+16}, 0.13)
	elseif kind == "chain" and _arg and _arg > 15 then
		flourish({root, root+4, root+7, root+12}, 0.11)
	elseif kind == "bounce" and now - lastBounce > 0.14 then
		lastBounce = now
		tap(1.26, 0.09)
		note(root - 5, 0.052)
	elseif kind == "spark" and now - lastSpark > 0.085 then
		lastSpark = now
		note(root + 12, 0.11)
	elseif kind == "power" then
		flourish({root, root+7, root+12, root+19}, 0.15)
	elseif kind == "shield" or kind == "feather" then
		flourish({4, 9, 16}, 0.14)
	elseif kind == "shieldPop" or kind == "fake" then
		tap(0.56, 0.17)
		flourish({7, 2}, 0.11)
	elseif kind == "stomp" then
		tap(0.39, 0.19)
	elseif kind == "dead" then
		rush = 0
		out = true
		flourish({7, 4, 0, -5, -12}, 0.16)
	end
end

function Music.update(distance, region)
	if not phase or Music.isMuted() then return end
	if phase == "Countdown" then
		if goTime then
			local left = math.ceil(goTime - workspace:GetServerTimeNow())
			if left > 0 and left <= 3 and left ~= count then
				count = left
				note(7, 0.16)
			end
		end
		return
	end

	local racing = phase == "Racing" and not out
	local now = os.clock()
	local elapsed = now - epoch
	-- Absolute clock: after a frame stall skip missed notes instead of
	-- playing an entire backlog. Spectating keeps the same musical phase.
	local bpm = phase == "Racing" and 126 or 94
	local step = math.floor(elapsed * bpm / 30)
	if step == lastStep then return end
	lastStep = step
	local bar, slot = math.floor(step / 8), step % 8
	local row = chart[bar % #chart + 1]
	root = row[1]
	local danger = racing and distance and distance < 25
	local mix = (now < duckUntil and 0.32 or 1) * (racing and 1 or 0.62)

	-- Open a new layer on the same grid at each threshold. Leave the
	-- offbeat free for storm warnings whenever the Squall gets close.
	-- Regional phrases stay on the race beat. Leave room for the rush layers.
	if racing and not danger and rush == 0 then
		if region == "clouds" and slot == 5 then
			note(row[2] + 12, 0.048 * mix)
		elseif region == "thunder" and (slot == 1 or slot == 5) then
			tap(0.55, 0.065 * mix)
		elseif region == "eye" and (slot == 1 or slot == 5) then
			note(root + (slot == 1 and 12 or 19), 0.052 * mix)
		end
	end
	if racing and rush > 0 and not danger then
		if slot == 1 or slot == 5 then
			note(row[2] + 12, 0.042 * mix)
		elseif rush >= 2 and (slot == 3 or slot == 7) then
			note(root + 12, 0.044 * mix)
		end
		if rush == 3 and slot % 2 == 1 then tap(2.1, 0.035 * mix) end
	end

	if slot == 0 or (racing and slot == 4) then
		note(root - 12, 0.095 * mix)
		if racing then tap(0.42, 0.078 * mix) end
	elseif slot == 3 or slot == 7 then
		note(row[2] - 12, 0.044 * mix)
	end

	-- Every other cycle opens with a sparse four-bar instrumental break.
	local melody = row[slot + 3]
	if melody and bar % 32 < 28 and (racing or bar % 8 < 4) then
		note(melody, 0.083 * mix)
	end
	if racing and (slot == 2 or slot == 6) then
		tap(1.75, 0.048 * mix)
	end
	if danger and slot % 2 == 1 then
		tap(0.86, 0.075 * mix)
	elseif racing and bar >= 8 and slot == 5 then
		note(row[2], 0.037 * mix)
	end
end

return Music
