-- ServerScriptService/Services/RNGService.luau
-- Server-authoritative RNG rolls, collection ownership, Keep variants, and modifier calculation (V0.2 F3)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local EconomyService = require(script.Parent.EconomyService)
local PlotService = require(script.Parent.PlotService)

local RNGService = {}

type PlayerRNGState = {
	collection: { [string]: boolean },
	activeVariant: string,
	shards: number,
}

local playerStates: { [number]: PlayerRNGState } = {}
local rollLocks: { [number]: boolean } = {}
local recentRequestIds: { [number]: { [string]: boolean } } = {}

local VARIANT_ORDER = { "Standard", "Economy", "Military" }

function RNGService.InitPlayer(player: Player, savedRNG: any?)
	local col: { [string]: boolean } = { Standard = true }
	local active = "Standard"
	local shards = 0

	if type(savedRNG) == "table" then
		if type(savedRNG.collection) == "table" then
			for id, owned in pairs(savedRNG.collection) do
				if owned and Config.RNG.KEEP_VARIANTS[id] then
					col[id] = true
				end
			end
		end
		if type(savedRNG.activeVariant) == "string" and col[savedRNG.activeVariant] then
			active = savedRNG.activeVariant
		end
		shards = math.max(0, math.floor(tonumber(savedRNG.shards) or 0))
	end

	playerStates[player.UserId] = {
		collection = col,
		activeVariant = active,
		shards = shards,
	}

	local plot = PlotService.GetPlotForPlayer(player)
	if plot then
		local def = Config.RNG.KEEP_VARIANTS[active]
		if def then
			PlotService.ApplyKeepVariantVisual(plot.plotId, def.bannerColor)
		end
	end
end

function RNGService.CleanupPlayer(player: Player)
	playerStates[player.UserId] = nil
	rollLocks[player.UserId] = nil
	recentRequestIds[player.UserId] = nil
end

function RNGService.Serialize(player: Player)
	local st = playerStates[player.UserId]
	if not st then
		return nil
	end
	return {
		collection = st.collection,
		activeVariant = st.activeVariant,
		shards = st.shards,
	}
end

function RNGService.GetSummary(player: Player)
	local st = playerStates[player.UserId]
	if not st then
		return { collection = { Standard = true }, activeVariant = "Standard", shards = 0 }
	end
	return {
		collection = st.collection,
		activeVariant = st.activeVariant,
		shards = st.shards,
	}
end

function RNGService.GetModifiers(player: Player): { productionMult: number, soldierCostMult: number }
	local st = playerStates[player.UserId]
	local activeId = st and st.activeVariant or "Standard"
	local def = Config.RNG.KEEP_VARIANTS[activeId] or Config.RNG.KEEP_VARIANTS.Standard
	return def.modifiers
end

function RNGService.AddShards(player: Player, amount: number)
	local st = playerStates[player.UserId]
	if st and amount > 0 then
		st.shards += math.floor(amount)
	end
end

function RNGService.RollKeepVariant(player: Player, requestId: any?)
	local userId = player.UserId
	if rollLocks[userId] then
		return false, "Roll işlemi devam ediyor", nil
	end
	if type(requestId) == "string" and requestId ~= "" then
		local seen = recentRequestIds[userId]
		if seen and seen[requestId] then
			return false, "Mükerrer Roll isteği reddedildi", nil
		end
	end
	local st = playerStates[userId]
	if not st then
		return false, "Oyuncu durumu bulunamadı", nil
	end

	rollLocks[userId] = true
	if not EconomyService.TrySpend(player, Config.RNG.ROLL_COST) then
		rollLocks[userId] = nil
		return false, "Yetersiz kaynak (30 Odun, 15 Taş)", nil
	end

	if type(requestId) == "string" and requestId ~= "" then
		local seen = recentRequestIds[userId] or {}
		seen[requestId] = true
		recentRequestIds[userId] = seen
	end

	local totalWeight = 0
	for _, id in ipairs(VARIANT_ORDER) do
		totalWeight += Config.RNG.KEEP_VARIANTS[id].weight
	end

	local roll = math.random(1, totalWeight)
	local acc = 0
	local chosen = Config.RNG.KEEP_VARIANTS.Standard
	for _, id in ipairs(VARIANT_ORDER) do
		local def = Config.RNG.KEEP_VARIANTS[id]
		acc += def.weight
		if roll <= acc then
			chosen = def
			break
		end
	end

	local isDuplicate = st.collection[chosen.id] == true
	if isDuplicate then
		st.shards += Config.RNG.DUPLICATE_SHARDS
	else
		st.collection[chosen.id] = true
	end

	rollLocks[userId] = nil
	return true, nil, {
		variantId = chosen.id,
		variantName = chosen.name,
		rarity = chosen.rarity,
		isDuplicate = isDuplicate,
		shardsGained = if isDuplicate then Config.RNG.DUPLICATE_SHARDS else 0,
	}
end

function RNGService.EquipKeepVariant(player: Player, variantId: any): (boolean, string?)
	if type(variantId) ~= "string" then
		return false, "Geçersiz varyant"
	end
	local st = playerStates[player.UserId]
	if not st or not st.collection[variantId] then
		return false, "Bu varyanta sahip değilsin"
	end
	local def = Config.RNG.KEEP_VARIANTS[variantId]
	if not def then
		return false, "Geçersiz varyant"
	end

	st.activeVariant = variantId
	local plot = PlotService.GetPlotForPlayer(player)
	if plot then
		PlotService.ApplyKeepVariantVisual(plot.plotId, def.bannerColor)
	end
	return true, nil
end

return RNGService
