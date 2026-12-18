--!nonstrict
--[[
	Hopstorm - race client (Client/RaceClient)

	* Runs the local Hopper with Shared/Sim at 60 Hz (prediction) and sends
	  per-tick inputs to the server in 20 Hz batches.
	* Keeps an input + state history so that when an authoritative server
	  snapshot disagrees, it rewinds to the snapshot and replays its inputs.
	* Draws other racers from 10 Hz world packets, interpolated ~120 ms back.
	* Rising side-view camera with a small look offset; spectates after elimination.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Sim = require(Shared.Sim)
local Remotes = require(Shared.Remotes)

local Input = require(script.Parent.Input)
local TowerView = require(script.Parent.TowerView)
local HopperView = require(script.Parent.HopperView)

local Ghost = require(script.Parent.Ghost)
local FriendFlags = require(script.Parent.FriendFlags)
local StormView = require(script.Parent.StormView)
local Storm = require(Shared.Storm)
local RaceClient = {}

local player = Players.LocalPlayer
local TICK = Config.TickRate
local CAM = Config.Camera
local R = Config.Physics.HitRadius
local HALF = Config.Physics.PlayWidth / 2
local HISTORY = 240
local INTERP_DELAY = 0.12
local LOOK_RANGE = 3
local HOPPER_Z = -2
local CAMERA_OFFSET = Vector3.new(0, 0, -CAM.Distance)
local SCREEN_RIGHT_X = CFrame.lookAt(CAMERA_OFFSET, Vector3.zero).RightVector.X

local ms = nil -- latest MatchState
local world, view = nil, nil
local seed = nil
local isRacer = false
local state, prevState = nil, nil
local inputs, history = {}, {}
local pending, pendingFirst = {}, nil
local lastSend = 0
local others = {} -- [userId] = {buf = {...}, view = HopperView, lastBounces}
local lastWorldTick = -1
local myView = nil
local camY = 0
local lookTarget, lookOffset = 0, 0
local fallLine = nil
local spectateIndex = 1
local listeners = { events = {}, eliminated = {} }
local settings = { ReduceEffects = false, OpponentCosmetics = "Full" }

local function serverNow()
	return workspace:GetServerTimeNow()
end

local function raceTime()
	if not ms or not ms.goTime then
		return 0
	end
	return math.max(0, serverNow() - ms.goTime)
end

local function equippedOf(p)
	local raw = p and p:GetAttribute("Equipped")
	if type(raw) == "string" then
		local ok, t = pcall(HttpService.JSONDecode, HttpService, raw)
		if ok then
			return t
		end
	end
	return {}
end

local function fire(kind, ...)
	for _, fn in listeners.events do
		task.spawn(fn, kind, ...)
	end
end

function RaceClient.onEvent(fn)
	table.insert(listeners.events, fn)
end

function RaceClient.setSettings(s)
	settings = s or settings
	Ghost.setSettings(settings)
end

--------------------------------------------------------------------------
-- Setup / teardown
--------------------------------------------------------------------------
local function clearOthers()
	for _, o in others do
		if o.view then
			o.view:destroy()
		end
	end
	others = {}
end

local function teardown()
	lastWorldTick = -1
	Ghost.clear()
	FriendFlags.clear()
	StormView.clear()
	RaceClient.storm = nil
	RaceClient.ghostBestM = nil
	clearOthers()
	lookTarget, lookOffset = 0, 0
	if fallLine then
		fallLine:Destroy()
		fallLine = nil
	end
	if myView then
		myView:destroy()
		myView = nil
	end
	if view then
		view:destroy()
		view = nil
	end
	world, seed, state, prevState = nil, nil, nil, nil
	inputs, history, pending, pendingFirst = {}, {}, {}, nil
	Input.setEnabled(false)
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Custom
	cam.FieldOfView = 70
end

local function setupMatch()
	teardown()
	seed = ms.seed
	RaceClient.heights = {}
	world = Sim.newWorld(seed)
	view = TowerView.new(world)
	isRacer = false
	for _, r in ms.roster do
		if r.userId == player.UserId then
			isRacer = true
			view:setRecord(r.bestM or 0)
		end
	end
	state = isRacer and Sim.newState() or nil
	prevState = state and Sim.copy(state) or nil
	camY = R + CAM.LookAhead
	if isRacer then
		FriendFlags.begin(ms, view)
		if ms.daily then
			Ghost.begin(seed, view, settings)
			RaceClient.ghostBestM = Ghost.bestHeight()
		end
		fallLine = Instance.new("Part")
		fallLine.Name = "FallLimit"
		fallLine.Anchored = true
		fallLine.CanCollide = false
		fallLine.CanQuery = false
		fallLine.CanTouch = false
		fallLine.CastShadow = false
		fallLine.Color = Color3.fromRGB(255, 106, 119)
		fallLine.Material = Enum.Material.Neon
		fallLine.Size = Vector3.new(2 * HALF, 0.12, 0.08)
		fallLine.Transparency = 1
		fallLine.Parent = workspace
		myView = HopperView.new({
			name = player.DisplayName,
			tier = player:GetAttribute("Tier"),
			equipped = equippedOf(player),
			isLocal = true,
			reduce = settings.ReduceEffects,
		})
	end
	for _, r in ms.roster do
		if r.userId ~= player.UserId then
			local p = Players:GetPlayerByUserId(r.userId)
			others[r.userId] = {
				name = r.name,
				buf = {},
				view = HopperView.new({
					name = r.name,
					tier = p and p:GetAttribute("Tier"),
					equipped = equippedOf(p),
					isLocal = false,
					mode = settings.OpponentCosmetics,
					reduce = settings.ReduceEffects,
				}),
			}
		end
	end
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Scriptable
end

function RaceClient.onResults(results)
	if not (ms and ms.daily and results.matchId == ms.matchId and seed and isRacer) then return end
	for _, row in results.rows do
		if row.userId == player.UserId then
			Ghost.finish(seed, row.heightM)
			break
		end
	end
end

function RaceClient.onMatchState(newState)
	local newRound = not ms or ms.matchId ~= newState.matchId
	ms = newState
	local inRace = ms.phase == "Countdown" or ms.phase == "Racing" or ms.phase == "Results"
	if inRace and ms.seed and (newRound or ms.seed ~= seed) then
		setupMatch()
	elseif not inRace and seed then
		teardown()
	end
	Input.setEnabled(isRacer and ms.phase == "Racing" and state ~= nil and state.alive)
end

--------------------------------------------------------------------------
-- Prediction + reconciliation
--------------------------------------------------------------------------
local function handleEvents(events, replaying)
	if not events or replaying then
		return
	end
	for _, e in events do
		if e[1] == "bounce" and myView then
			myView:puff()
		elseif e[1] == "perfect" and view then
			view:perfect(state, e[2], settings.ReduceEffects)
		elseif e[1] == "dead" then
			if myView then
				myView:poof()
			end
			Input.setEnabled(false)
		end
		fire(e[1], e[2])
	end
end

local function stepLocal(code, replaying)
	inputs[state.tick] = code
	local events = Sim.step(world, state, code)
	history[state.tick] = Sim.copy(state)
	history[state.tick - HISTORY] = nil
	inputs[state.tick - HISTORY] = nil
	handleEvents(events, replaying)
end

local function onSnapshot(snap, matchId)
	if not ms or matchId ~= ms.matchId then return end
	if not world or not state or type(snap) ~= "table" then
		return
	end
	local server = Sim.deserialize(snap)
	local mine = history[server.tick]
	if server.tick > state.tick then
		-- server is ahead (we stalled): adopt it
		local wasAlive = state.alive
		state = server
		prevState = Sim.copy(server)
		if wasAlive and not server.alive then
			handleEvents({ { "dead", server.reason } }, false)
		elseif not wasAlive and server.alive and ms.phase == "Racing" then
			Input.setEnabled(true)
		end
		return
	end
	if mine and not Sim.differs(mine, server) then
		return -- prediction was right
	end
	-- rewind and replay our recorded inputs
	local target = state.tick
	local wasAlive = state.alive
	state = server
	while state.tick < target do
		local code = inputs[state.tick] or Sim.NEUTRAL
		local events = Sim.step(world, state, code)
		history[state.tick] = Sim.copy(state)
		handleEvents(events, true)
	end
	prevState = Sim.copy(state)
	if wasAlive and not state.alive then
		handleEvents({ { "dead", state.reason } }, false)
	elseif not wasAlive and state.alive and ms.phase == "Racing" then
		-- A correction can undo a predicted fall. Restore controls immediately.
		Input.setEnabled(true)
	end
end

local function flushInputs(force)
	if #pending == 0 then
		return
	end
	if not force and #pending < Config.Match.InputBatchTicks and os.clock() - lastSend < 0.08 then
		return
	end
	Remotes.Input:FireServer({ matchId = ms.matchId, t = pendingFirst, c = pending })
	pending, pendingFirst = {}, nil
	lastSend = os.clock()
end

--------------------------------------------------------------------------
-- Other racers
--------------------------------------------------------------------------
local function onWorld(packet)
	if not world or not ms or type(packet) ~= "table" or packet.matchId ~= ms.matchId or type(packet.p) ~= "table" then
		return
	end
	if packet.tk <= lastWorldTick then return end
	lastWorldTick = packet.tk
	for _, row in packet.p do
		local uid, tk, x, y, alive, flags, bounces, heightM = row[1], row[2], row[3], row[4], row[5], row[6], row[7], row[8]
		local o = others[uid]
		if o then
			table.insert(o.buf, { t = tk / TICK, x = x, y = y, alive = alive == 1, flags = flags, bounces = bounces })
			while #o.buf > 30 do
				table.remove(o.buf, 1)
			end
		end
		RaceClient.heights = RaceClient.heights or {}
		RaceClient.heights[uid] = { heightM = heightM, alive = alive == 1, y = y }
	end
end

local function sampleOther(o, t)
	local buf = o.buf
	if #buf == 0 then
		return nil
	end
	if t <= buf[1].t then
		return buf[1]
	end
	for i = #buf, 1, -1 do
		local a = buf[i]
		if a.t <= t then
			local b = buf[i + 1]
			if not b then
				return a
			end
			local k = (t - a.t) / math.max(1e-6, b.t - a.t)
			local dx = b.x - a.x
			local x = (math.abs(dx) > HALF) and b.x or (a.x + dx * k) -- don't smear across the wrap
			return { x = x, y = a.y + (b.y - a.y) * k, alive = b.alive, flags = b.flags, bounces = b.bounces }
		end
	end
	return buf[#buf]
end

--------------------------------------------------------------------------
-- Frame
--------------------------------------------------------------------------
local function spectateTargetY()
	local list = {}
	for uid, o in others do
		local last = o.buf[#o.buf]
		if last and last.alive then
			table.insert(list, { uid = uid, y = last.y })
		end
	end
	table.sort(list, function(a, b)
		return a.y > b.y
	end)
	if #list == 0 then
		return nil
	end
	spectateIndex = ((spectateIndex - 1) % #list) + 1
	return list[spectateIndex].y, list[spectateIndex].uid
end

function RaceClient.cycleSpectate(dir)
	spectateIndex += dir
end

local function onRender(dt)
	if not world or not ms then
		return
	end
	local t = raceTime()
	local racing = ms.phase == "Racing"

	-- local simulation
	if state and racing and state.alive then
		local target = math.min(Config.Match.Duration * TICK, math.floor(t * TICK))
		local steps = 0
		local steer, action = 0, false
		-- A high-refresh display may render several frames between ticks.
		-- Consume a queued shield press only when it can enter a packet.
		if state.tick < target then
			steer, action, lookTarget = Input.sample(SCREEN_RIGHT_X)
		end
		while state.tick < target and steps < 30 do
			prevState = Sim.copy(state)
			local code = Sim.encode(steer, action)
			action = false
			if not pendingFirst then
				pendingFirst = state.tick
			end
			table.insert(pending, code)
			stepLocal(code, false)
			steps += 1
		end
		flushInputs(false)
	elseif #pending > 0 then
		flushInputs(true)
	end

	-- local hopper (interpolated between the last two ticks)
	local focusY = nil
	if state and myView then
		local alpha = math.clamp(t * TICK - state.tick, 0, 1)
		local a, b = prevState or state, state
		local dx = b.x - a.x
		local x = (math.abs(dx) > HALF) and b.x or (a.x + dx * alpha)
		local y = a.y + (b.y - a.y) * alpha
		local flags = (b.flyT > 0 and 1 or 0) + (b.shieldT > 0 and 2 or 0) + (b.coil > 0 and 4 or 0)
		if b.alive or ms.phase == "Countdown" then
			myView:set(view:toWorld(x, y, HOPPER_Z), b.vx, flags)
			myView:setRush(racing and b.chain or 0)
			myView:setVisible(true)
		else
			myView:setRush(0)
			myView:setVisible(false)
		end
		if b.alive then
			focusY = a.camY + (b.camY - a.camY) * alpha
		end
	end

	-- others
	local rt = t - INTERP_DELAY
	for uid, o in others do
		local s = sampleOther(o, rt)
		if s and o.view then
			if s.alive then
				o.view:setVisible(true)
				o.view:set(view:toWorld(s.x, s.y, -1), 0, s.flags)
				if o.lastBounces and s.bounces and s.bounces > o.lastBounces then
					o.view:puff()
				end
				o.lastBounces = s.bounces
			elseif not o.dead then
				o.dead = true
				o.view:poof()
				o.view:setVisible(false)
			end
		elseif o.view and ms.phase == "Countdown" then
			o.view:set(view:toWorld(0, R, -1), 0, 0)
		end
	end

	-- camera: up only while racing; spectate the leader (or chosen racer) when out
	local specUid = nil
	if not focusY then
		local y, uid = spectateTargetY()
		focusY = y
		specUid = uid
	end
	RaceClient.spectating = specUid
	local desired = (focusY or (camY - CAM.LookAhead)) + CAM.LookAhead
	if state and state.alive then
		-- Sim already tracks the peak. A second maximum here would preserve
		-- an invalid predicted bounce even after the server corrected it.
		camY = desired
	else
		camY = camY + (desired - camY) * math.min(1, dt * 4)
	end
	local cam = workspace.CurrentCamera
	-- Looking around never changes the simulated camera or elimination height.
	local active = state and state.alive and racing
	local goal = active and lookTarget * LOOK_RANGE or 0
	lookOffset += (goal - lookOffset) * (1 - math.exp(-14 * dt))
	local renderY = camY + lookOffset
	local center = view:toWorld(0, renderY, 0)
	local viewport = cam.ViewportSize
	local aspect = viewport.X / math.max(1, viewport.Y)
	-- Keep the full wrap width on portrait screens and the fall limit in
	-- frame even looking up. Measure at the player plane, closer than the tower.
	local halfHeight = math.max(CAM.HalfHeight, CAM.DeathBelow + CAM.LookAhead + LOOK_RANGE + R,
		(HALF + R) / math.max(0.25, aspect))
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = math.deg(2 * math.atan(halfHeight / (CAM.Distance + HOPPER_Z)))
	cam.CFrame = CFrame.lookAt(center + CAMERA_OFFSET, center)
	if fallLine then
		if active and state.camY - CAM.DeathBelow > Sim.squallY(t) then
			fallLine.Position = view:toWorld(0, state.camY - CAM.DeathBelow, HOPPER_Z)
			local clearance = state.y - (state.camY - CAM.DeathBelow)
			fallLine.Color = clearance < 6 and Color3.fromRGB(255,70,91) or Color3.fromRGB(255,153,124)
			fallLine.Transparency = 0.12 + 0.55 * math.clamp(clearance / 12, 0, 1)
		else
			fallLine.Transparency = 1
		end
	end

	view:update(t, renderY, state, settings.ReduceEffects)
	if isRacer then
		FriendFlags.update(renderY)
		if ms.daily and racing then Ghost.update(t, state, view) end
	end
	RaceClient.storm = racing and Storm.at(t) or nil
	StormView.update(RaceClient.storm, view, renderY, t, settings)
end

--------------------------------------------------------------------------
-- Public read-outs for the HUD
--------------------------------------------------------------------------
function RaceClient.localState()
	return state
end

function RaceClient.isRacer()
	return isRacer
end

function RaceClient.raceTime()
	return raceTime()
end

function RaceClient.squallDistance()
	if not state then
		return nil
	end
	return state.y - R - Sim.squallY(raceTime())
end

function RaceClient.start()
	Remotes.Snapshot.OnClientEvent:Connect(onSnapshot)
	Remotes.World.OnClientEvent:Connect(onWorld)
	RunService:BindToRenderStep("HopstormRace", Enum.RenderPriority.Camera.Value + 1, onRender)
end

return RaceClient
