--!nonstrict
--[[
	Hopstorm - cosmetics catalog access (ReplicatedStorage/Shared/Cosmetics)

	Catalog.json is the cosmetics thread's file, loaded as a JSON module by
	Rojo. Copy the latest version over it; nothing else needs to change.

	Rules enforced in code (from Catalog.rules):
	  * cosmetics never touch Config.Physics or the shared hitbox
	  * Robux never buys random items (crates are Sparks only)
	  * the server validates every equip against saved ownership
]]

local Catalog = require(script.Catalog)

local Cosmetics = {}
Cosmetics.Catalog = Catalog
Cosmetics.Rules = Catalog.rules
Cosmetics.Crate = Catalog.crate

Cosmetics.Slots = {
	"Hopper",
	"Headwear",
	"Wings",
	"Cape",
	"BounceTrail",
	"LandingPuff",
	"PoofEffect",
	"NamePlate",
	"Title",
	"Emote",
	"LobbyPet",
	"ResultsPose",
}
-- slots that must always have something equipped
Cosmetics.RequiredSlots = { Hopper = true, NamePlate = true }

local byId = {}
local bySlot = {}
Cosmetics.Mastery = {}
for _, item in Catalog.items do
	byId[item.id] = item
	bySlot[item.slot] = bySlot[item.slot] or {}
	table.insert(bySlot[item.slot], item)
	if item.slot == "Hopper" and item.earnSource then
		local chain = string.match(item.earnSource, "^chain:(%d+)$")
		if chain then
			table.insert(Cosmetics.Mastery, { id = item.id, chain = tonumber(chain), name = item.name })
		end
	end
end
table.sort(Cosmetics.Mastery, function(a, b) return a.chain < b.chain end)

-- Derive the tier from one saved personal best, even if one run skips tiers.
function Cosmetics.masteryLevel(bestChain)
	for index, reward in Cosmetics.Mastery do
		if (bestChain or 0) < reward.chain then
			return index - 1
		end
	end
	return #Cosmetics.Mastery
end

local productById = {}
for _, p in Catalog.products or {} do
	productById[p.id] = p
end

Cosmetics.RarityOrder = { Common = 1, Rare = 2, Epic = 3, Legendary = 4, Mythic = 5 }
Cosmetics.RarityColor = {
	Common = Color3.fromHex("#EDEFF7"),
	Rare = Color3.fromHex("#4DA3FF"),
	Epic = Color3.fromHex("#B8A1FF"),
	Legendary = Color3.fromHex("#FF9F45"),
	Mythic = Color3.fromHex("#FF6F61"),
}

function Cosmetics.get(id)
	return byId[id]
end

function Cosmetics.getProduct(id)
	return productById[id]
end

function Cosmetics.inSlot(slot)
	return bySlot[slot] or {}
end

function Cosmetics.defaultOwned()
	local owned = {}
	for _, item in Catalog.items do
		if item.defaultOwned then
			owned[item.id] = true
		end
	end
	return owned
end

function Cosmetics.defaultEquipped()
	local eq = {}
	for _, slot in Cosmetics.Slots do
		for _, item in Cosmetics.inSlot(slot) do
			if item.defaultOwned then
				eq[slot] = item.id
				break
			end
		end
	end
	return eq
end

-- Earn rules. `stats` is a flat view of the profile (see DataService.earnStats).
local function earned(source: string, stats): boolean
	local kind, a, b = string.match(source, "^(%w+):([^:]+):?(.*)$")
	if not kind then
		return false
	end
	local n = tonumber(a)
	if kind == "level" then
		return n ~= nil and stats.level >= n
	elseif kind == "chain" then
		return n ~= nil and (stats.bestChain or 0) >= n
	elseif kind == "racePerfect" then
		return n ~= nil and (stats.racePerfect or 0) >= n
	elseif kind == "wins" then
		return n ~= nil and stats.wins >= n
	elseif kind == "stomps" then
		return n ~= nil and stats.stomps >= n
	elseif kind == "height" or kind == "heightBadge" then
		return n ~= nil and stats.bestHeightM >= n
	elseif kind == "endlessHeight" then
		return n ~= nil and stats.bestEndlessM >= n
	elseif kind == "surviveRace" then
		return stats.survivedFull > 0
	elseif kind == "rank" then
		return stats.peakTierIndex >= (stats.tierIndex[a] or math.huge)
	elseif kind == "pass" then
		return stats.flags["pass_" .. string.lower(a) .. "_" .. b] == true
			or (b == "premium:1" and stats.flags["pass_" .. string.lower(a) .. "_premium"] == true)
	end
	-- dailies:N, seasonTop:N: not tracked yet in v1
	return false
end

-- returns ids that the stats unlock but the profile does not own yet
function Cosmetics.newlyEarned(owned, stats)
	local out = {}
	for _, item in Catalog.items do
		if item.earnSource and not owned[item.id] and earned(item.earnSource, stats) then
			table.insert(out, item.id)
		end
	end
	return out
end

-- Sky Crate pool for a rarity: shop items (not Hoppers, not earn-only)
function Cosmetics.cratePool(rarity)
	local pool = {}
	for _, item in Catalog.items do
		if
			item.rarity == rarity
			and not item.defaultOwned
			and not item.earnSource
			and item.slot ~= "Hopper"
			and (item.priceSparks or item.priceRobux)
		then
			table.insert(pool, item)
		end
	end
	return pool
end

return Cosmetics
