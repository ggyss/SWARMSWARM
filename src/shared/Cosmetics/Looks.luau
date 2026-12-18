--!nonstrict
--[[
	Hopstorm - shared palettes for HopperView and shop previews.
	Unknown ids get a stable palette colour.
	Visual size never exceeds the shared hitbox + 0.4 studs padding.
]]

local Looks = {}

local PALETTE = {
	Color3.fromHex("#FF8FB1"), -- Bubblegum
	Color3.fromHex("#9EE6CF"), -- Mint
	Color3.fromHex("#B8A1FF"), -- Lilac
	Color3.fromHex("#FF9F45"), -- Tangerine
	Color3.fromHex("#2EC4B6"), -- Teal
	Color3.fromHex("#FFF4E0"), -- Cream
	Color3.fromHex("#241E4E"), -- Midnight
	Color3.fromHex("#EDEFF7"), -- Pearl
}
Looks.Outline = Color3.fromHex("#1B1F3B")

local EXPLICIT = {
	hop_jelly = { body = Color3.fromHex("#44D9E9"), accent = Color3.fromHex("#F74372") },
	hop_crystal = { body = Color3.fromHex("#9862F3"), accent = Color3.fromHex("#AAFBFF") },
	hop_sun = { body = Color3.fromHex("#FFA52F"), accent = Color3.fromHex("#FFF7C9") },
	hat_reed = { colors = { Color3.fromHex("#37C8B9"), Color3.fromHex("#FFC948") } },
	cape_blossom = { colors = { Color3.fromHex("#F675A4"), Color3.fromHex("#FFE3ED") } },
	wings_eclipse = { colors = { Color3.fromHex("#282450"), Color3.fromHex("#FFE17D") } },
	hat_halo = { colors = { Color3.fromHex("#FFF7A4"), Color3.fromHex("#FFAE76") } },
	hat_crown = { colors = { Color3.fromHex("#FFCB48"), Color3.fromHex("#EC375F") } },
	wings_fairy = { colors = { Color3.fromHex("#79FFDC"), Color3.fromHex("#C09CFF") } },
	wings_ember = { colors = { Color3.fromHex("#FF6056"), Color3.fromHex("#FFE574") } },
	cape_night = { colors = { Color3.fromHex("#474299"), Color3.fromHex("#8FEAFF") } },
	cape_sun = { colors = { Color3.fromHex("#FF7937"), Color3.fromHex("#FFD863") } },
	trail_opal = { colors = { Color3.fromHex("#78F3F9"), Color3.fromHex("#E2C0FF"), Color3.fromHex("#FFAED2") } },
	trail_sunray = { colors = { Color3.fromHex("#FFF7AF"), Color3.fromHex("#FFC342"), Color3.fromHex("#FF6746") } },
	hop_boing = { body = PALETTE[1], accent = PALETTE[6] },
	hop_budlight = { body = Color3.fromHex("#50DFBA"), accent = Color3.fromHex("#FFF489") },
	hop_dawnwing = { body = Color3.fromHex("#FFB68E"), accent = Color3.fromHex("#EB426E") },
	hop_starcrest = { body = Color3.fromHex("#51338C"), accent = Color3.fromHex("#FFD769") },
	hop_pip = { body = PALETTE[2], accent = PALETTE[7] },
	hop_tock = { body = PALETTE[3], accent = PALETTE[6] },
	hop_moss = { body = PALETTE[5], accent = PALETTE[6] },
	hop_vesper = { body = PALETTE[7], accent = PALETTE[3] },
	hop_rumble = { body = PALETTE[4], accent = PALETTE[7] },
	trail_breeze_line = { colors = { PALETTE[8], PALETTE[2] } },
	trail_rainbow_arc = {
		colors = { Color3.fromHex("#FF8FB1"), Color3.fromHex("#FF9F45"), Color3.fromHex("#9EE6CF"), Color3.fromHex("#B8A1FF") },
	},
	trail_comet_tail = { colors = { PALETTE[6], PALETTE[4] } },
	trail_ink_drip = { colors = { PALETTE[7], PALETTE[3] } },
}

local function hash(s: string): number
	local h = 5381
	for i = 1, #s do
		h = (h * 33 + string.byte(s, i)) % 2147483647
	end
	return h
end

local function pick(id: string, offset: number?)
	return PALETTE[(hash(id) + (offset or 0)) % #PALETTE + 1]
end

local MAX_VISUAL_RADIUS = 1.2 + 0.4 -- shared hitbox + padding

function Looks.hopper(id: string?)
	id = id or "hop_boing"
	local e = EXPLICIT[id]
	return {
		body = (e and e.body) or pick(id),
		accent = (e and e.accent) or pick(id, 3),
		radius = 1.3, -- <= MAX_VISUAL_RADIUS
	}
end

function Looks.effectColors(id: string?)
	if not id then
		return { PALETTE[8] }
	end
	local base = string.gsub(id, "_reduced$", "")
	local e = EXPLICIT[base]
	if e and e.colors then
		return e.colors
	end
	return { pick(base), pick(base, 2) }
end

function Looks.colorSequence(colors)
	if #colors == 1 then
		return ColorSequence.new(colors[1])
	end
	local kps = {}
	for i, c in colors do
		table.insert(kps, ColorSequenceKeypoint.new((i - 1) / (#colors - 1), c))
	end
	return ColorSequence.new(kps)
end

Looks.MaxVisualRadius = MAX_VISUAL_RADIUS

return Looks
