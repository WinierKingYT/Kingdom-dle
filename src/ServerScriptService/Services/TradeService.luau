-- ServerScriptService/Services/TradeService.luau
-- G7.1 Server-Authoritative NPC Trade Center (Market): fixed bundle Buy/Sell, Age gates, requestId dedup & civ binding

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local EconomyService = require(script.Parent.EconomyService)
local BuildingService = require(script.Parent.BuildingService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local WorldSessionService = require(script.Parent.WorldSessionService)

local TradeService = {}

local recentTradeIds: { [number]: { map: { [string]: boolean }, queue: { string } } } = {}
local MAX_DEDUP_IDS = 64

local function isValidPositiveInt(val: any): boolean
	return type(val) == "number" and val == val and math.abs(val) ~= math.huge and val >= 1 and val == math.floor(val)
end

local function isDuplicateTrade(userId: number, key: string): boolean
	local rec = recentTradeIds[userId]
	return rec ~= nil and rec.map[key] == true
end

local function recordTradeKey(userId: number, key: string)
	local rec = recentTradeIds[userId]
	if not rec then
		rec = { map = {}, queue = {} }
		recentTradeIds[userId] = rec
	end
	rec.map[key] = true
	table.insert(rec.queue, key)
	if #rec.queue > MAX_DEDUP_IDS then
		local oldest = table.remove(rec.queue, 1)
		if oldest then
			rec.map[oldest] = nil
		end
	end
end

function TradeService.CleanupPlayer(player: Player)
	recentTradeIds[player.UserId] = nil
end

function TradeService.GetSummary(player: Player)
	local hasMarket = BuildingService.HasBuilding(player, "Market")
	local curAge = PlayerStateService.GetAge(player)
	local cfg = Config.TRADE or { BUNDLE_SIZE = 10, MAX_BUNDLES_PER_TX = 20, RATES = {} }
	local rates = {}
	for _, r in pairs(cfg.RATES or {}) do
		table.insert(rates, {
			resourceId = r.resourceId,
			displayName = r.displayName,
			sellGold = r.sellGold,
			buyGold = r.buyGold,
			minAge = r.minAge or 2,
			unlocked = hasMarket and curAge >= (r.minAge or 2),
			order = r.order or 99,
		})
	end
	table.sort(rates, function(a, b) return a.order < b.order end)
	return {
		hasMarket = hasMarket,
		bundleSize = cfg.BUNDLE_SIZE or 10,
		maxBundles = cfg.MAX_BUNDLES_PER_TX or 20,
		rates = rates,
	}
end

-- Execute fixed-bundle NPC Buy or Sell transaction atomically (zero resource loss/duplication; strict requestId & civ binding)
function TradeService.ExecuteTrade(
	player: Player,
	action: any,
	resourceId: any,
	bundleCount: any,
	requestId: any,
	expectedSourceCivId: any?,
	requireExplicitCivId: boolean?
): (boolean, string?, any?)
	if not PlayerStateService.IsSessionActive(player) or not PlayerStateService.IsInitialized(player) then
		return false, "Aktif oturum gerekli", nil
	end
	if PlayerStateService.IsTransitionUnknown(player) or WorldSessionService.IsTransitionInProgress(player) then
		return false, "Dünya geçişi sırasında ticaret yapılamaz", nil
	end
	if EconomyService.IsLocked(player) then
		return false, "Oturum kilitli; ticaret yapılamaz", nil
	end
	if action ~= "Buy" and action ~= "Sell" then
		return false, "Geçersiz ticaret işlemi (Buy/Sell gerekli)", nil
	end
	if type(requestId) ~= "string" or requestId == "" or #requestId > 64 then
		return false, "Geçerli işlem kimliği (requestId) zorunludur", nil
	end

	local meta = PlayerStateService.GetActiveCivilizationMeta(player)
	local activeCivId = meta and meta.civilizationRunId or nil
	if not activeCivId then
		return false, "Aktif medeniyet kimliği bulunamadı", nil
	end
	if requireExplicitCivId then
		if type(expectedSourceCivId) ~= "string" or expectedSourceCivId ~= activeCivId then
			return false, "Eski medeniyete ait ticaret isteği reddedildi", nil
		end
	elseif expectedSourceCivId ~= nil and expectedSourceCivId ~= activeCivId then
		return false, "Eski medeniyete ait ticaret isteği reddedildi", nil
	end

	if not BuildingService.HasBuilding(player, "Market") then
		return false, "Ticaret için önce Ticaret Merkezi (Market) inşa etmelisin", nil
	end
	if type(resourceId) ~= "string" then
		return false, "Geçersiz kaynak türü", nil
	end
	local resDef = Config.RESOURCES and Config.RESOURCES[resourceId]
	local rate = Config.TRADE and Config.TRADE.RATES and Config.TRADE.RATES[resourceId]
	if not resDef or resDef.Tradeable ~= true or not rate then
		return false, "Bu kaynak ticarete kapalı: " .. tostring(resourceId), nil
	end

	local curAge = PlayerStateService.GetAge(player)
	local minAge = rate.minAge or 2
	if curAge < minAge then
		return false, string.format("%s ticareti için Çağ %d gerekli (Mevcut: Çağ %d)", rate.displayName, minAge, curAge), nil
	end

	local maxBundles = (Config.TRADE and Config.TRADE.MAX_BUNDLES_PER_TX) or 20
	if not isValidPositiveInt(bundleCount) or bundleCount > maxBundles then
		return false, string.format("Paket sayısı 1 ile %d arasında tam sayı olmalıdır", maxBundles), nil
	end

	local dedupKey = activeCivId .. ":" .. requestId
	if isDuplicateTrade(player.UserId, dedupKey) then
		return false, "Mükerrer ticaret isteği reddedildi", nil
	end

	local bundleSize = (Config.TRADE and Config.TRADE.BUNDLE_SIZE) or 10
	local qty = bundleCount * bundleSize

	if action == "Sell" then
		local goldGain = bundleCount * rate.sellGold
		if not EconomyService.TrySpend(player, { [resourceId] = qty }) then
			return false, string.format("Yetersiz %s (%d gerekli)", rate.displayName, qty), nil
		end
		if not EconomyService.AddResources(player, { Gold = goldGain }) then
			EconomyService.AddResources(player, { [resourceId] = qty })
			return false, "Altın eklenemedi; kaynak iade edildi", nil
		end
		recordTradeKey(player.UserId, dedupKey)
		return true, nil, {
			action = "Sell",
			resourceId = resourceId,
			quantity = qty,
			goldDelta = goldGain,
			bundles = bundleCount,
		}
	else
		local goldCost = bundleCount * rate.buyGold
		if not EconomyService.TrySpend(player, { Gold = goldCost }) then
			return false, string.format("Yetersiz Altın (%d Altın gerekli)", goldCost), nil
		end
		if not EconomyService.AddResources(player, { [resourceId] = qty }) then
			EconomyService.AddResources(player, { Gold = goldCost })
			return false, "Kaynak eklenemedi; Altın iade edildi", nil
		end
		recordTradeKey(player.UserId, dedupKey)
		return true, nil, {
			action = "Buy",
			resourceId = resourceId,
			quantity = qty,
			goldDelta = -goldCost,
			bundles = bundleCount,
		}
	end
end

return TradeService
