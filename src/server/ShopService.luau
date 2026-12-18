--!nonstrict
--[[
	Hopstorm - cosmetics shop (ServerScriptService/Server/ShopService)

	Ops from the client (all validated here, never trusted):
	  buy    {id}  spend Sparks on an item with priceSparks
	  equip  {id}  equip an owned item into its slot
	  unequip{slot} clear an optional slot
	  crate  {}    open a Sky Crate (Sparks or a free crate) - never Robux
	  robux  {id}  prompt a Developer Product for an item or product id

	Robux purchases are handled by ProcessReceipt with idempotent receipts
	saved in the profile before PurchaseGranted is returned.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Cosmetics = require(Shared.Cosmetics)
local ProductIds = require(Shared.ProductIds)
local Remotes = require(Shared.Remotes)

local DataService = require(script.Parent.DataService)

local ShopService = {}

-- What each bundle/product grants. Items must exist in Catalog.json.
-- (Contents for the Hopper bundle rotate; set them here per release.)
local PRODUCT_GRANTS = {
	pass_s1_premium = { flags = { "pass_s1_premium" }, items = {} },
	bundle_hopper = { items = { "hop_dynamo" } },
	starter_pack = { items = { "trail_dandelion_fluff", "puff_petal_pop" }, oneTime = true },
}

local productToGrant = {} -- [productId] = {kind = "item"|"product", id}
for itemId, pid in ProductIds.Items do
	if pid and pid > 0 then
		productToGrant[pid] = { kind = "item", id = itemId }
	end
end
for prodId, pid in ProductIds.Products do
	if pid and pid > 0 then
		productToGrant[pid] = { kind = "product", id = prodId }
	end
end

local function reply(player, ok, message, granted)
	Remotes.ShopResult:FireClient(player, { ok = ok, message = message, granted = granted })
end

local function grant(data, kind, id)
	local granted = {}
	if kind == "item" then
		if Cosmetics.get(id) then
			data.Owned[id] = true
			table.insert(granted, id)
		end
	else
		local g = PRODUCT_GRANTS[id]
		if not g then
			return granted
		end
		if g.oneTime then
			data.Flags["bought_" .. id] = true
		end
		for _, itemId in g.items or {} do
			if Cosmetics.get(itemId) then
				data.Owned[itemId] = true
				table.insert(granted, itemId)
			end
		end
		for _, f in g.flags or {} do
			data.Flags[f] = true
		end
		data.Sparks += g.sparks or 0
		data.Crate.free += g.crates or 0
		for _, itemId in DataService.grantEarned(data) do
			table.insert(granted, itemId)
		end
	end
	return granted
end

--------------------------------------------------------------------------
-- Sky Crate (Sparks only, published odds, pity, duplicate refunds)
--------------------------------------------------------------------------
local rng = Random.new()

local function rollRarity(crateState)
	local C = Cosmetics.Crate
	if crateState.sinceLegendary + 1 >= C.pity.LegendaryEvery then
		return "Legendary"
	end
	local forceEpic = crateState.sinceEpic + 1 >= C.pity.EpicOrBetterEvery
	local r = rng:NextNumber()
	local acc = 0
	local order = { "Legendary", "Epic", "Rare", "Common" }
	for _, rarity in order do
		acc += C.odds[rarity] or 0
		if r < acc then
			if forceEpic and (rarity == "Rare" or rarity == "Common") then
				return "Epic"
			end
			return rarity
		end
	end
	return forceEpic and "Epic" or "Common"
end

local function openCrate(player, data)
	local C = Cosmetics.Crate
	if data.Crate.free > 0 then
		data.Crate.free -= 1
	elseif data.Sparks >= C.priceSparks then
		data.Sparks -= C.priceSparks
	else
		return reply(player, false, "Not enough Sparks for a Sky Crate.")
	end
	local rarity = rollRarity(data.Crate)
	local pool = Cosmetics.cratePool(rarity)
	local fallbacks = { Legendary = "Epic", Epic = "Rare", Rare = "Common" }
	while #pool == 0 and fallbacks[rarity] do
		rarity = fallbacks[rarity]
		pool = Cosmetics.cratePool(rarity)
	end
	local rank = Cosmetics.RarityOrder[rarity] or 1
	data.Crate.sinceEpic = rank >= 3 and 0 or data.Crate.sinceEpic + 1
	data.Crate.sinceLegendary = rank >= 4 and 0 or data.Crate.sinceLegendary + 1
	if #pool == 0 then
		DataService.changed(player)
		return reply(player, false, "The crate was empty. Your Sparks were kept.")
	end
	local item = pool[rng:NextInteger(1, #pool)]
	if data.Owned[item.id] then
		local refund = C.duplicateRefundSparks[rarity] or 0
		data.Sparks += refund
		DataService.changed(player)
		return reply(player, true, string.format("Duplicate %s! Refunded %d Sparks.", item.name, refund), { item.id })
	end
	data.Owned[item.id] = true
	DataService.changed(player)
	reply(player, true, string.format("You got %s (%s)!", item.name, rarity), { item.id })
end

--------------------------------------------------------------------------
-- Client ops
--------------------------------------------------------------------------
local budget = {}

local function onShopAction(player, req)
	local t = os.clock()
	if budget[player] and t - budget[player] < 0.25 then
		return
	end
	budget[player] = t
	if type(req) ~= "table" or type(req.op) ~= "string" then
		return
	end
	local data = DataService.get(player)
	if not data then
		return reply(player, false, "Profile still loading.")
	end
	local op = req.op
	local id = type(req.id) == "string" and req.id or nil

	if op == "buy" then
		local item = id and Cosmetics.get(id)
		if not item then
			return reply(player, false, "Unknown item.")
		end
		if data.Owned[id] then
			return reply(player, false, "You already own this.")
		end
		if type(item.priceSparks) ~= "number" then
			return reply(player, false, "This item can't be bought with Sparks.")
		end
		if data.Sparks < item.priceSparks then
			return reply(player, false, "Not enough Sparks.")
		end
		data.Sparks -= item.priceSparks
		data.Owned[id] = true
		DataService.changed(player)
		return reply(player, true, "Unlocked " .. item.name .. "!", { id })
	elseif op == "equip" then
		local item = id and Cosmetics.get(id)
		if not item or not data.Owned[id] then
			return reply(player, false, "You don't own that.")
		end
		data.Equipped[item.slot] = id
		DataService.changed(player)
		return reply(player, true, "Equipped " .. item.name .. ".")
	elseif op == "unequip" then
		local slot = type(req.slot) == "string" and req.slot or nil
		if not slot or Cosmetics.RequiredSlots[slot] then
			return reply(player, false, "That slot can't be empty.")
		end
		data.Equipped[slot] = nil
		DataService.changed(player)
		return reply(player, true, "Unequipped.")
	elseif op == "crate" then
		return openCrate(player, data)
	elseif op == "robux" then
		if not id then
			return
		end
		local item = Cosmetics.get(id)
		local product = not item and Cosmetics.getProduct(id) or nil
		if not item and not product then
			return reply(player, false, "Unknown item.")
		end
		if item and (type(item.priceRobux) ~= "number" or data.Owned[id]) then
			return reply(player, false, data.Owned[id] and "You already own this." or "Not sold for Robux.")
		end
		if product then
			local g = PRODUCT_GRANTS[id]
			if id ~= "starter_pack" or not g or product.type ~= "DeveloperProduct" then
				return reply(player, false, "Not available.")
			end
			for _, itemId in g.items do
				if data.Owned[itemId] then
					return reply(player, false, "You own part of this pack. Pick the other item separately.")
				end
			end
			if g.oneTime and data.Flags["bought_" .. id] then
				return reply(player, false, "You already bought this.")
			end
		end
		local pid = item and ProductIds.Items[id] or ProductIds.Products[id]
		if pid and pid > 0 then
			MarketplaceService:PromptProductPurchase(player, pid)
			return
		end
		if RunService:IsStudio() and Config.Shop.StudioGrantsUnsetProducts then
			local granted = grant(data, item and "item" or "product", id)
			DataService.changed(player)
			return reply(player, true, "[Studio test] Granted without charge: no product ID set yet.", granted)
		end
		return reply(player, false, "Coming soon!")
	end
end

--------------------------------------------------------------------------
-- Receipts (idempotent)
--------------------------------------------------------------------------
local function processReceipt(info)
	local player = Players:GetPlayerByUserId(info.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local data = DataService.await(player, 10)
	if not data then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local rid = tostring(info.PurchaseId)
	if data.Receipts[rid] then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	local g = productToGrant[info.ProductId]
	if not g then
		warn("[Hopstorm] receipt for unknown product", info.ProductId)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local granted = grant(data, g.kind, g.id)
	data.Receipts[rid] = os.time()
	table.insert(data.ReceiptOrder, rid)
	while #data.ReceiptOrder > 100 do
		local old = table.remove(data.ReceiptOrder, 1)
		data.Receipts[old] = nil
	end
	if not DataService.saveNow(player) then
		-- receipt id is recorded in memory, so a retry won't double-grant
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	DataService.changed(player)
	reply(player, true, "Thanks! Your purchase is unlocked.", granted)
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function ShopService.start()
	Remotes.ShopAction.OnServerEvent:Connect(onShopAction)
	MarketplaceService.ProcessReceipt = processReceipt
	Players.PlayerRemoving:Connect(function(p)
		budget[p] = nil
	end)
end

return ShopService
