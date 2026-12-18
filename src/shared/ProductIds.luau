--!nonstrict
--[[
	Hopstorm - Robux Developer Product IDs (ReplicatedStorage/Shared/ProductIds)

	Create each Developer Product in the Creator Dashboard
	(Monetization > Developer Products), then paste its numeric ID here.
	0 = not created yet: the shop shows "Coming soon" in live servers, and in
	Studio the item is granted for free so you can test the whole flow
	(Config.Shop.StudioGrantsUnsetProducts).

	Every product here is cosmetic. Nothing sold changes physics, score,
	power-ups, revives or matchmaking.
]]

return {
	-- catalog item id -> product id (any catalog item with priceRobux)
	Items = {
		-- hop_dynamo = 0,
	},
	-- bundles and passes from Catalog.json "products"
	Products = {
		pass_s1_premium = 0,
		bundle_hopper = 0,
		starter_pack = 0,
	},
}
