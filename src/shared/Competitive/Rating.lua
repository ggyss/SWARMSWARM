--!strict
-- Hopstorm rating math. Pure functions: no Roblox services, so it can be unit-tested anywhere.
-- Glicko-1 with free-for-all results decomposed into weighted pairwise games.
--
-- Usage (match server, after results are final):
--   local Rating = require(path.Rating)
--   local updates = Rating.updateMatch(entries, Config.Rating)
--   -- entries: array of { id = userId, mu, sigma, rp, placement (1 = best), shieldMatches, placementsLeft, top500 }
--   -- updates[id] = { mu, sigma, rp, rpDelta, shieldMatches, placementsLeft }

local Rating = {}

local Q = math.log(10) / 400
local PI2 = math.pi * math.pi

local function g(sigma)
	return 1 / math.sqrt(1 + 3 * Q * Q * sigma * sigma / PI2)
end

local function expected(mu, muJ, sigmaJ)
	return 1 / (1 + 10 ^ (-g(sigmaJ) * (mu - muJ) / 400))
end

local function clamp(x, lo, hi)
	if x < lo then return lo end
	if x > hi then return hi end
	return x
end

-- Hidden rating -> where visible RP "should" be.
function Rating.targetRp(mu, sigma, cfg)
	return math.max(0, (mu - 2 * sigma - cfg.targetOffset) * cfg.targetScale)
end

-- Uncertainty grows back while idle.
function Rating.inflateSigma(sigma, idleDays, cfg)
	return math.min(cfg.maxSigma, math.sqrt(sigma * sigma + (cfg.sigmaGrowthPerDay * idleDays) ^ 2))
end

-- Glicko update of one player vs. every other player in the lobby.
local function glicko(me, others, cfg)
	local n = #others
	if n == 0 then return me.mu, me.sigma end
	local w = cfg.matchWeight / n
	local v, sum = 0, 0
	for _, o in ipairs(others) do
		local gj = g(o.sigma)
		local e = expected(me.mu, o.mu, o.sigma)
		local s
		if me.placement < o.placement then s = 1 elseif me.placement > o.placement then s = 0 else s = 0.5 end
		v = v + w * gj * gj * e * (1 - e)
		sum = sum + w * gj * (s - e)
	end
	local invD2 = Q * Q * v
	local denom = 1 / (me.sigma * me.sigma) + invD2
	local mu = me.mu + (Q / denom) * sum
	local sigma = clamp(math.sqrt(1 / denom), cfg.minSigma, cfg.maxSigma)
	return mu, sigma
end

local function divisionFloor(rp, perDivision)
	return math.floor(rp / perDivision) * perDivision
end

-- Visible RP change: follows mu movement, pulled toward targetRp.
function Rating.rpChange(rp, muDelta, mu, sigma, cfg)
	local base = muDelta * cfg.rpPerMu + cfg.rpParticipationBonus
	local gap = Rating.targetRp(mu, sigma, cfg) - rp -- >0: RP lags true skill
	local k = clamp(math.abs(gap) / cfg.rpConvergeRange, 0, 1) * cfg.rpConvergeMaxBoost
	local helps = (gap > 0 and base > 0) or (gap < 0 and base < 0)
	local mult = helps and (1 + k) or (1 - k)
	return base * mult
end

function Rating.updateMatch(entries, cfg, perDivision, shieldCfg)
	perDivision = perDivision or 100
	local out = {}
	for i, me in ipairs(entries) do
		local others = {}
		for j, o in ipairs(entries) do
			if j ~= i then table.insert(others, o) end
		end
		local mu, sigma = glicko(me, others, cfg)
		local rp = me.rp or 0
		local placementsLeft = me.placementsLeft or 0
		local shield = me.shieldMatches or 0
		local newRp
		if placementsLeft > 0 then
			placementsLeft = placementsLeft - 1
			newRp = rp
			if placementsLeft == 0 then
				newRp = clamp(Rating.targetRp(mu, sigma, cfg), 0, cfg.placementMaxRp)
			end
		else
			newRp = math.max(0, rp + Rating.rpChange(rp, mu - me.mu, mu, sigma, cfg))
			local oldFloor = divisionFloor(rp, perDivision)
			if newRp < oldFloor and shield > 0 and (not shieldCfg or rp < shieldCfg.noShieldAboveRp) then
				newRp = oldFloor
			end
			if shield > 0 then shield = shield - 1 end
			if divisionFloor(newRp, perDivision) > oldFloor then
				shield = shieldCfg and shieldCfg.matchesAfterPromotion or 3
			end
		end
		newRp = math.floor(newRp + 0.5)
		out[me.id] = {
			mu = mu,
			sigma = sigma,
			rp = newRp,
			rpDelta = newRp - rp,
			shieldMatches = shield,
			placementsLeft = placementsLeft,
		}
	end
	return out
end

-- Tier label for display.
function Rating.tierFor(rp, tiers, perDivision, stormCfg, isTop500)
	if stormCfg and isTop500 and rp >= stormCfg.minRp then
		return "Stormbringer", nil
	end
	local current = tiers[1]
	for _, t in ipairs(tiers) do
		if rp >= t.minRp then current = t end
	end
	local nextMin = math.huge
	for _, t in ipairs(tiers) do
		if t.minRp > current.minRp and t.minRp < nextMin then nextMin = t.minRp end
	end
	if nextMin == math.huge then nextMin = current.minRp + 3 * perDivision end
	local idx = math.floor((rp - current.minRp) / perDivision) -- 0,1,2
	local divisions = { "III", "II", "I" }
	return current.name, divisions[math.min(idx, 2) + 1]
end

function Rating.seasonReset(state, cfg, seasonCfg)
	local mu = seasonCfg.muCarry * state.mu + (1 - seasonCfg.muCarry) * cfg.initialMu
	return {
		mu = mu,
		sigma = math.max(state.sigma, seasonCfg.sigmaFloorAtReset),
		rp = 0,
		placementsLeft = cfg.placementMatchesLaterSeasons,
		shieldMatches = 0,
	}
end

function Rating.applyDecay(rp, idleDays, decayCfg)
	if rp < decayCfg.fromRp or idleDays <= decayCfg.idleDays then return rp end
	local days = idleDays - decayCfg.idleDays
	return math.max(decayCfg.floorRp, rp - days * decayCfg.rpPerDay)
end

function Rating.newPlayer(cfg)
	return {
		mu = cfg.initialMu,
		sigma = cfg.initialSigma,
		rp = 0,
		placementsLeft = cfg.placementMatchesFirstSeason,
		shieldMatches = 0,
	}
end

return Rating
