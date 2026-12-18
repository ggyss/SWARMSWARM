-- Run from the Studio client Command Bar in an idle lobby.
-- Exercise actual art constructors without starting a game or changing saved data.
local shared = game.ReplicatedStorage.Shared
local client = game.Players.LocalPlayer.PlayerScripts.Client
local config = require(shared.Config)
local maps = require(shared.Maps.BiomeConfig)
local Sim = require(shared.Sim)
local TowerView = require(client.TowerView)
local HopperView = require(client.HopperView)
local PickupArt = require(client.PickupArt)
local world = Sim.newWorld(8675309)
local tower = TowerView.new(world)
local ok, err = pcall(function()
	local state = Sim.newState()
	local last = 0
	for m = 0, 420 do
		local y = m * config.STUDS_PER_METRE
		local d = world.gen:DifficultyAt(y)
		assert(d >= last and d <= 1, "Difficulty discontinuity at "..m)
		last = d
		if m % 5 == 0 then tower:update(m / 4, y, state, m % 10 == 0) end
	end
	assert(#world.gen.powerUps > 0 and world.gen.powerUps[1].y / config.STUDS_PER_METRE < 30)
	for _, power in maps.PowerUps.Table do
		local anchor = Instance.new("Part")
		PickupArt.attach(anchor,power.kind)
		assert(#anchor.Badge:GetChildren() >= 5, power.kind)
		anchor:Destroy()
	end
	for _, kind in {"Crumble","Pop","Fake"} do
		local model = tower:_makePlatform({kind=kind,id=137,w=4.6})
		assert(model:FindFirstChild(kind == "Fake" and "Warning" or "Fault"),kind)
		model:Destroy()
	end
	for _, kind in {"Crystal", "Lagoon"} do
		tower.sky.dimension:update(kind, 1, 0.4, false)
		tower.sky.dimension:update(kind, 0, 0.5, true)
	end
	for _, item in require(shared.Cosmetics).Catalog.items do
		if table.find({"Hopper","Headwear","Cape","Wings","BounceTrail"}, item.slot) then
			local actor = HopperView.new({name=item.name, equipped={[item.slot]=item.id}, previewTrail=true, isLocal=true,parent=tower.folder})
			actor:puff()
			for _, n in {0,5,10,15,0} do
				actor:set(tower:toWorld(0,3,-2), 15, 0)
				actor:setRush(n)
			end
			actor:destroy()
		end
	end
end)
tower:destroy()
assert(ok,err)
print("Hopstorm art checks passed")
