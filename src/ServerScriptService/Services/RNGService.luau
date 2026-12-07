-- ServerScriptService/Services/RNGService.luau
-- Server-authoritative RNG rolls, unified ContentCatalog ownership, universal Shard unlock & transition/session safety (G5.0)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ContentCatalog = require(Shared:WaitForChild("ContentCatalog"))

local EconomyService = require(script.Parent.EconomyService)
local PlotService = require(script.Parent.PlotService)

local RNGService = {}

type PlayerRNGState = {
	collection: { [string]: boolean },
	activeVariant: string,
	activeKing: string,
	equipped: { Weapon: string, Armor: string },
	shards: number,
}

local playerStates: { [number]: PlayerRNGState } = {}
local rollLocks: { [number]: boolean } = {}
local recentRequestIds: { [number]: { map: { [string]: boolean }, queue: { string } } } = {}
local MAX_DEDUP_IDS = 64

local VALID_CURRENCIES: { [string]: boolean } = {}
for _, cur in ipairs(Config.CURRENCIES) do
	VALID_CURRENCIES[cur] = true
end

local mergeCountProvider: ((Player) -> number)? = nil
local ageProvider: ((Player) -> number)? = nil
local sessionGuardProvider: ((Player) -> (boolean, string?))? = nil
local civGenProvider: ((Player) -> number)? = nil
local civRunIdProvider: ((Player) -> string?)? = nil
local studioFaultInjector: ((string, Player) -> ())? = nil

function RNGService.SetMergeCountProvider(fn: ((Player) -> number)?)
	mergeCountProvider = fn
end

function RNGService.SetAgeProvider(fn: ((Player) -> number)?)
	ageProvider = fn
end

function RNGService.SetSessionGuardProvider(fn: ((Player) -> (boolean, string?))?)
	sessionGuardProvider = fn
end

function RNGService.SetCivGenProvider(fn: ((Player) -> number)?)
	civGenProvider = fn
end

function RNGService.SetCivRunIdProvider(fn: ((Player) -> string?)?)
	civRunIdProvider = fn
end

function RNGService.SetStudioFaultInjector(fn: ((string, Player) -> ())?)
	if RunService:IsStudio() then
		studioFaultInjector = fn
	end
end

local function getActiveCivRunId(player: Player): string
	if civRunIdProvider then
		local cid = civRunIdProvider(player)
		if type(cid) == "string" and cid ~= "" then
			return cid
		end
	end
	local gen = if civGenProvider then civGenProvider(player) else 0
	return "gen_" .. tostring(gen)
end

local function validateSourceCivId(player: Player, expectedSourceCivId: any?, requireExplicit: boolean?): (boolean, string?, string)
	local activeCid = getActiveCivRunId(player)
	if requireExplicit then
		if type(expectedSourceCivId) ~= "string" or expectedSourceCivId == "" then
			return false, "Geçerli medeniyet kimliği (civilizationRunId) zorunludur", activeCid
		end
		if expectedSourceCivId ~= activeCid then
			return false, "Eski medeniyete ait gecikmiş RNG isteği reddedildi", activeCid
		end
	elseif expectedSourceCivId ~= nil then
		if type(expectedSourceCivId) ~= "string" or expectedSourceCivId == "" or expectedSourceCivId ~= activeCid then
			return false, "Eski medeniyete ait gecikmiş RNG isteği reddedildi", activeCid
		end
	end
	return true, nil, activeCid
end

local function getPlayerContext(player: Player): { mergeCount: number }
	return { mergeCount = if mergeCountProvider then mergeCountProvider(player) else 0 }
end

local function checkSessionAllowed(player: Player): (boolean, string?)
	if sessionGuardProvider then
		return sessionGuardProvider(player)
	end
	return true, nil
end

local function checkContentUnlock(player: Player, def: any): (boolean, string?)
	local req = def and def.unlockRequirements
	if type(req) ~= "table" then
		return true, nil
	end
	if type(req.minAge) == "number" and req.minAge > 1 then
		local curAge = if ageProvider then ageProvider(player) else 1
		if curAge < req.minAge then
			return false, string.format("Bu içerik için Çağ %d gerekli (Mevcut: Çağ %d)", req.minAge, curAge)
		end
	end
	if type(req.minMerge) == "number" and req.minMerge > 0 then
		local mergeCount = if mergeCountProvider then mergeCountProvider(player) else 0
		if mergeCount < req.minMerge then
			return false, string.format("Bu içerik için Merge %d gerekli (Mevcut: %d)", req.minMerge, mergeCount)
		end
	end
	return true, nil
end

local function isValidNumber(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function makeDedupKey(civRunId: string, scope: string, requestId: string): string
	return scope .. ":" .. civRunId .. ":" .. requestId
end

local function isDuplicateKey(userId: number, dedupKey: string): boolean
	local rec = recentRequestIds[userId]
	return rec ~= nil and rec.map[dedupKey] == true
end

local function recordDedupKey(userId: number, dedupKey: string)
	local rec = recentRequestIds[userId]
	if not rec then
		rec = { map = {}, queue = {} }
		recentRequestIds[userId] = rec
	end
	rec.map[dedupKey] = true
	table.insert(rec.queue, dedupKey)
	if #rec.queue > MAX_DEDUP_IDS then
		local oldest = table.remove(rec.queue, 1)
		if oldest then
			rec.map[oldest] = nil
		end
	end
end

-- Strict pre-spend table validation (G5.0 Section 5: empty, invalid ID, wrong category, <=0/NaN/Inf weight, bad cost, lootOnly, disabled)
function RNGService.ValidateTableDef(tbl: any, isPlayerRoll: boolean?): (boolean, string?, number)
	if type(tbl) ~= "table" then
		return false, "Geçersiz Roll tablosu", 0
	end
	if tbl.enabled == false then
		return false, "Bu Roll tablosu şu an devre dışı", 0
	end
	if isPlayerRoll and tbl.source == "LootOnly" then
		return false, "Bu tablo yalnızca düşman ganimeti içindir", 0
	end
	if type(tbl.entries) ~= "table" or #tbl.entries == 0 then
		return false, "Boş Roll tablosu", 0
	end
	if isPlayerRoll then
		if type(tbl.cost) ~= "table" then
			return false, "Geçersiz tablo maliyeti", 0
		end
		local hasAnyCost = false
		for k, amt in pairs(tbl.cost) do
			if not VALID_CURRENCIES[k] or not isValidNumber(amt) or amt < 0 then
				return false, "Geçersiz maliyet para birimi veya tutar", 0
			end
			if amt > 0 then
				hasAnyCost = true
			end
		end
		if not hasAnyCost then
			return false, "Geçersiz sıfır maliyetli tablo", 0
		end
	end

	local allowed = tbl.allowedCategories
	local totalWeight = 0
	for _, entry in ipairs(tbl.entries) do
		if type(entry) ~= "table" or type(entry.contentId) ~= "string" then
			return false, "Geçersiz tablo girdisi", 0
		end
		local def = Config.GetContentDef(entry.contentId)
		if not def or def.enabled == false then
			return false, "Roll tablosunda geçersiz veya devre dışı içerik: " .. tostring(entry.contentId), 0
		end
		if type(allowed) == "table" and not allowed[def.category] then
			return false, "Roll tablosunda yanlış kategori: " .. tostring(def.category), 0
		end
		if not isValidNumber(entry.weight) or entry.weight <= 0 then
			return false, "Geçersiz ağırlık değeri", 0
		end
		totalWeight += entry.weight
	end
	if not isValidNumber(totalWeight) or totalWeight <= 0 then
		return false, "Geçersiz toplam ağırlık", 0
	end
	return true, nil, totalWeight
end

function RNGService.InitPlayer(player: Player, savedRNG: any?)
	-- Always seed free starter ownership; preserve ANY saved/unknown/disabled IDs without silently deleting (G5 Section 22)
	local col: { [string]: boolean } = {
		Standard = true,
		WoodenSword = true,
		LeatherArmor = true,
		VillageKing = true,
		StandardWorker = true,
		StandardInfantry = true,
		StandardCavalry = true,
		StandardArcher = true,
		StandardMage = true,
		StandardHouse = true,
		StandardLumberCamp = true,
		StandardMiningCamp = true,
		StandardArcherTower = true,
		StandardMageTower = true,
	}
	local active = "Standard"
	local activeKing = "VillageKing"
	local equipped = { Weapon = "WoodenSword", Armor = "LeatherArmor" }
	local shards = 0

	if type(savedRNG) == "table" then
		if type(savedRNG.collection) == "table" then
			for id, owned in pairs(savedRNG.collection) do
				if type(id) == "string" and owned == true then
					col[id] = true
				end
			end
		end
		if type(savedRNG.activeVariant) == "string" and col[savedRNG.activeVariant] and Config.RNG.KEEP_VARIANTS[savedRNG.activeVariant] then
			active = savedRNG.activeVariant
		end
		if type(savedRNG.activeKing) == "string" and col[savedRNG.activeKing] and Config.RNG.KINGS[savedRNG.activeKing] then
			activeKing = savedRNG.activeKing
		end
		if type(savedRNG.equipped) == "table" then
			if type(savedRNG.equipped.Weapon) == "string" and col[savedRNG.equipped.Weapon] and Config.RNG.EQUIPMENT[savedRNG.equipped.Weapon] then
				equipped.Weapon = savedRNG.equipped.Weapon
			end
			if type(savedRNG.equipped.Armor) == "string" and col[savedRNG.equipped.Armor] and Config.RNG.EQUIPMENT[savedRNG.equipped.Armor] then
				equipped.Armor = savedRNG.equipped.Armor
			end
		end
		shards = math.max(0, math.floor(tonumber(savedRNG.shards) or 0))
	end

	playerStates[player.UserId] = {
		collection = col,
		activeVariant = active,
		activeKing = activeKing,
		equipped = equipped,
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

function RNGService.HasContent(player: Player, contentId: string): boolean
	local st = playerStates[player.UserId]
	return st ~= nil and type(contentId) == "string" and st.collection[contentId] == true
end

function RNGService.Serialize(player: Player)
	local st = playerStates[player.UserId]
	if not st then
		return nil
	end
	local colCopy: { [string]: boolean } = {}
	for k, v in pairs(st.collection) do
		if v == true then
			colCopy[k] = true
		end
	end
	return {
		collection = colCopy,
		activeVariant = st.activeVariant,
		activeKing = st.activeKing,
		equipped = { Weapon = st.equipped.Weapon, Armor = st.equipped.Armor },
		shards = st.shards,
	}
end

function RNGService.GetActiveKing(player: Player): string
	local st = playerStates[player.UserId]
	return if st and st.activeKing then st.activeKing else "VillageKing"
end

function RNGService.GetSummary(player: Player)
	local st = playerStates[player.UserId]
	if not st then
		return {
			collection = {
				Standard = true,
				WoodenSword = true,
				LeatherArmor = true,
				VillageKing = true,
				StandardWorker = true,
				StandardInfantry = true,
				StandardCavalry = true,
				StandardHouse = true,
				StandardLumberCamp = true,
				StandardMiningCamp = true,
			},
			activeVariant = "Standard",
			activeKing = "VillageKing",
			equipped = { Weapon = "WoodenSword", Armor = "LeatherArmor" },
			shards = 0,
		}
	end
	return {
		collection = st.collection,
		activeVariant = st.activeVariant,
		activeKing = st.activeKing,
		equipped = st.equipped,
		shards = st.shards,
	}
end

function RNGService.GetModifiers(player: Player)
	local st = playerStates[player.UserId]
	local activeId = st and st.activeVariant or "Standard"
	local varDef = Config.RNG.KEEP_VARIANTS[activeId] or Config.RNG.KEEP_VARIANTS.Standard
	local wDef = Config.RNG.EQUIPMENT[st and st.equipped.Weapon or "WoodenSword"] or Config.RNG.EQUIPMENT.WoodenSword
	local aDef = Config.RNG.EQUIPMENT[st and st.equipped.Armor or "LeatherArmor"] or Config.RNG.EQUIPMENT.LeatherArmor
	return {
		productionMult = varDef.modifiers.productionMult,
		soldierCostMult = varDef.modifiers.soldierCostMult,
		kingDamage = Config.KING_COMBAT.DAMAGE + (wDef.kingDamageBonus or 0),
		kingMaxHp = Config.KING_COMBAT.MAX_HP + (aDef.kingMaxHpBonus or 0),
		kingDefense = aDef.kingDefense or 0,
		kingAttackInterval = if type(wDef.attackInterval) == "number" and wDef.attackInterval > 0 then wDef.attackInterval else Config.KING_COMBAT.ATTACK_COOLDOWN,
	}
end

function RNGService.AddShards(player: Player, amount: number)
	if not checkSessionAllowed(player) then
		return
	end
	local st = playerStates[player.UserId]
	if st and isValidNumber(amount) and amount > 0 then
		st.shards += math.floor(amount)
	end
end

-- G5.2.1 Hardened transactional RollTable (strict requestId, source CivilizationRunId binding, eligible-entry filtering, full post-spend rollback safety)
-- Note: rngFn is strictly Studio-only and NEVER accepted over client Remotes.
function RNGService.RollTable(player: Player, tableId: any, requestId: any?, expectedSourceCivIdOrRngFn: any?, maybeRngFn: any?, requireExplicitCivId: boolean?)
	local userId = player.UserId
	local sessOk, sessErr = checkSessionAllowed(player)
	if not sessOk then
		return false, sessErr or "Oturum RNG işlemi için uygun değil", nil
	end
	if rollLocks[userId] then
		return false, "Roll işlemi devam ediyor", nil
	end
	if type(requestId) ~= "string" or requestId == "" or #requestId > 64 then
		return false, "Geçerli işlem kimliği (requestId) zorunludur", nil
	end
	if type(tableId) ~= "string" then
		return false, "Geçersiz Roll tablosu", nil
	end

	-- Backward-compatible parameter parsing for Studio unit tests (client remotes always pass requireExplicitCivId=true and nil rngFn)
	local expectedSourceCivId: any = expectedSourceCivIdOrRngFn
	local rngFn: (() -> number)? = nil
	if type(expectedSourceCivIdOrRngFn) == "function" then
		if RunService:IsStudio() and not requireExplicitCivId then
			rngFn = expectedSourceCivIdOrRngFn
		end
		expectedSourceCivId = nil
	elseif type(maybeRngFn) == "function" and RunService:IsStudio() and not requireExplicitCivId then
		rngFn = maybeRngFn
	end

	local civOk, civErr, activeCivId = validateSourceCivId(player, expectedSourceCivId, requireExplicitCivId)
	if not civOk then
		return false, civErr, nil
	end

	local tbl = Config.RNG.TABLES[tableId]
	local validTbl, tblErr = RNGService.ValidateTableDef(tbl, true)
	if not validTbl then
		return false, tblErr or "Geçersiz Roll tablosu", nil
	end
	local unlockOk, unlockErr = checkContentUnlock(player, tbl)
	if not unlockOk then
		return false, unlockErr, nil
	end

	-- G5.2.1: Enforce individual content eligibility inside unlocked tables so displayed odds match selectable pool 1:1
	local pCtx = getPlayerContext(player)
	local eligible = ContentCatalog.GetEligibleTableEntries(tbl, pCtx)
	if #eligible == 0 then
		return false, "Bu tabloda mevcut seviyeniz için açık içerik yok", nil
	end

	local dedupKey = makeDedupKey(activeCivId, "roll:" .. tableId, requestId)
	if isDuplicateKey(userId, dedupKey) then
		return false, "Mükerrer Roll isteği reddedildi", nil
	end
	local st = playerStates[userId]
	if not st then
		return false, "Oyuncu durumu bulunamadı", nil
	end

	rollLocks[userId] = true
	local spent = false
	local committed = false
	local prevShards = st.shards
	local mutatedContentId: string? = nil
	local prevOwned: boolean? = nil

	local okExec, resOk, resErr, resPayload = pcall(function()
		if not EconomyService.TrySpend(player, tbl.cost) then
			return false, "Yetersiz kaynak", nil
		end
		spent = true

		if RunService:IsStudio() and studioFaultInjector then
			studioFaultInjector("RollTablePostSpend", player)
		end

		local chosenId = ContentCatalog.PickWeightedEntry(tbl, rngFn, pCtx)
		local chosen = chosenId and Config.GetContentDef(chosenId) or nil
		if not chosen or not ContentCatalog.IsContentEligible(chosen, pCtx) then
			return false, "İçerik seçimi başarısız", nil
		end

		local isDuplicate = st.collection[chosen.id] == true
		local dupShards = tbl.duplicateShards or Config.RNG.DUPLICATE_SHARDS
		mutatedContentId = chosen.id
		prevOwned = st.collection[chosen.id]
		if isDuplicate then
			st.shards += dupShards
		else
			st.collection[chosen.id] = true
		end

		if RunService:IsStudio() and studioFaultInjector then
			studioFaultInjector("RollTablePostMutate", player)
		end

		recordDedupKey(userId, dedupKey)
		committed = true

		return true, nil, {
			contentId = chosen.id,
			variantId = chosen.id,
			variantName = chosen.displayName or chosen.name,
			category = chosen.category,
			rarity = chosen.rarity,
			isDuplicate = isDuplicate,
			shardsGained = if isDuplicate then dupShards else 0,
		}
	end)

	-- Full transactional rollback whenever spend occurred without commit (handles both runtime errors and early nil-selection failure)
	if spent and not committed then
		st.shards = prevShards
		if mutatedContentId ~= nil then
			st.collection[mutatedContentId] = prevOwned
		end
		EconomyService.AddResources(player, tbl.cost)
	end
	rollLocks[userId] = nil

	if not okExec then
		warn("[IdleKingdoms] RollTable execution error (rolled back):", resOk)
		return false, "Roll işlemi sırasında sunucu hatası (kaynak iade edildi)", nil
	end
	return resOk, resErr, resPayload
end

-- G6.4 Deterministic pre-roll helper: selects loot contentId without mutating state so retries never re-randomize loot
function RNGService.PreviewMobLoot(player: Player, tableId: string): { id: string, name: string, duplicateShards: number }?
	if not checkSessionAllowed(player) then
		return nil
	end
	local tbl = Config.RNG.TABLES[tableId]
	local validTbl = RNGService.ValidateTableDef(tbl, false)
	local st = playerStates[player.UserId]
	if not validTbl or not st then
		return nil
	end
	local unlockOk = checkContentUnlock(player, tbl)
	if not unlockOk then
		return nil
	end
	local pCtx = getPlayerContext(player)
	local chosenId = ContentCatalog.PickWeightedEntry(tbl, nil, pCtx)
	local chosen = chosenId and Config.GetContentDef(chosenId) or nil
	if not chosen or not ContentCatalog.IsContentEligible(chosen, pCtx) then
		return nil
	end
	return {
		id = chosen.id,
		name = chosen.displayName or chosen.name,
		duplicateShards = tbl.duplicateShards or 10,
	}
end

-- G6.4 Apply a previously rolled loot choice atomically (supports rollback snapshot if caller fails)
function RNGService.ApplyPreRolledLoot(player: Player, rolled: { id: string, name: string, duplicateShards: number }?): ({ id: string, name: string, isDuplicate: boolean, shardsAdded: number }?)
	if not rolled or not checkSessionAllowed(player) then
		return nil
	end
	local st = playerStates[player.UserId]
	if not st then
		return nil
	end
	local isDup = st.collection[rolled.id] == true
	local shardsAdded = 0
	if isDup then
		shardsAdded = math.max(0, math.floor(tonumber(rolled.duplicateShards) or 10))
		st.shards += shardsAdded
	else
		st.collection[rolled.id] = true
	end
	return { id = rolled.id, name = rolled.name, isDuplicate = isDup, shardsAdded = shardsAdded }
end

function RNGService.RollbackLootAndShards(player: Player, prevShards: number, removedContentId: string?)
	local st = playerStates[player.UserId]
	if not st then
		return
	end
	st.shards = math.max(0, math.floor(tonumber(prevShards) or 0))
	if type(removedContentId) == "string" and removedContentId ~= "" then
		st.collection[removedContentId] = nil
	end
end

function RNGService.GrantMobLoot(player: Player, tableId: string)
	local rolled = RNGService.PreviewMobLoot(player, tableId)
	if not rolled then
		return nil
	end
	local applied = RNGService.ApplyPreRolledLoot(player, rolled)
	if not applied then
		return nil
	end
	return { id = applied.id, name = applied.name, isDuplicate = applied.isDuplicate }
end

function RNGService.EquipItem(player: Player, slot: any, contentId: any): (boolean, string?)
	local sessOk, sessErr = checkSessionAllowed(player)
	if not sessOk then
		return false, sessErr
	end
	if slot ~= "Weapon" and slot ~= "Armor" then
		return false, "Geçersiz ekipman yuvası"
	end
	if type(contentId) ~= "string" then
		return false, "Geçersiz ekipman"
	end
	local st = playerStates[player.UserId]
	if not st or not st.collection[contentId] then
		return false, "Bu ekipmana sahip değilsin"
	end
	local def = Config.RNG.EQUIPMENT[contentId]
	if not def or def.enabled == false or def.category ~= slot then
		return false, "Ekipman bu yuvaya uygun değil"
	end
	local unlockOk, unlockErr = checkContentUnlock(player, def)
	if not unlockOk then
		return false, unlockErr
	end
	st.equipped[slot] = contentId
	return true, nil
end

function RNGService.RollKeepVariant(player: Player, requestId: any?, expectedSourceCivId: any?, requireExplicitCivId: boolean?)
	return RNGService.RollTable(player, "KeepVariantBanner", requestId, expectedSourceCivId, nil, requireExplicitCivId)
end

-- G5.2.1 Universal Shard unlock (strict mandatory requestId, source CivilizationRunId check, dedup & rollback safety)
function RNGService.UnlockWithShards(player: Player, contentId: any, requestId: any?, expectedSourceCivId: any?, requireExplicitCivId: boolean?): (boolean, string?)
	local userId = player.UserId
	local sessOk, sessErr = checkSessionAllowed(player)
	if not sessOk then
		return false, sessErr
	end
	if rollLocks[userId] then
		return false, "Başka bir RNG işlemi devam ediyor"
	end
	if type(contentId) ~= "string" or contentId == "" then
		return false, "Geçersiz içerik kimliği"
	end
	if type(requestId) ~= "string" or requestId == "" or #requestId > 64 then
		return false, "Geçerli işlem kimliği (requestId) zorunludur"
	end
	local civOk, civErr, activeCivId = validateSourceCivId(player, expectedSourceCivId, requireExplicitCivId)
	if not civOk then
		return false, civErr
	end

	local dedupKey = makeDedupKey(activeCivId, "shard:" .. contentId, requestId)
	if isDuplicateKey(userId, dedupKey) then
		return false, "Mükerrer Parça açma isteği reddedildi"
	end

	local def = Config.GetContentDef(contentId)
	if not def or def.enabled == false then
		return false, "Geçersiz veya devre dışı içerik"
	end
	if not isValidNumber(def.shardUnlockCost) or def.shardUnlockCost <= 0 then
		return false, "Bu içerik Parça ile açılamaz"
	end
	local unlockOk, unlockErr = checkContentUnlock(player, def)
	if not unlockOk then
		return false, unlockErr
	end
	local st = playerStates[userId]
	if not st then
		return false, "Oyuncu durumu bulunamadı"
	end
	if st.collection[contentId] then
		return false, "Bu içeriğe zaten sahipsin"
	end
	if st.shards < def.shardUnlockCost then
		return false, string.format("Yetersiz Parça (%d gerekli)", def.shardUnlockCost)
	end

	rollLocks[userId] = true
	local prevShards = st.shards
	local prevOwned = st.collection[contentId]
	local committed = false
	local okExec, errExec = pcall(function()
		st.shards -= def.shardUnlockCost
		st.collection[contentId] = true
		if RunService:IsStudio() and studioFaultInjector then
			studioFaultInjector("UnlockWithShardsPostMutate", player)
		end
		recordDedupKey(userId, dedupKey)
		committed = true
	end)
	if not committed then
		st.shards = prevShards
		st.collection[contentId] = prevOwned
	end
	rollLocks[userId] = nil
	if not okExec then
		warn("[IdleKingdoms] UnlockWithShards error (rolled back):", errExec)
		return false, "Parça açma sırasında sunucu hatası"
	end
	return true, nil
end

function RNGService.EquipKeepVariant(player: Player, variantId: any): (boolean, string?)
	local sessOk, sessErr = checkSessionAllowed(player)
	if not sessOk then
		return false, sessErr
	end
	if type(variantId) ~= "string" then
		return false, "Geçersiz varyant"
	end
	local st = playerStates[player.UserId]
	if not st or not st.collection[variantId] then
		return false, "Bu varyanta sahip değilsin"
	end
	local def = Config.RNG.KEEP_VARIANTS[variantId]
	if not def or def.enabled == false then
		return false, "Geçersiz varyant"
	end
	local unlockOk, unlockErr = checkContentUnlock(player, def)
	if not unlockOk then
		return false, unlockErr
	end

	st.activeVariant = variantId
	local plot = PlotService.GetPlotForPlayer(player)
	if plot then
		PlotService.ApplyKeepVariantVisual(plot.plotId, def.bannerColor)
	end
	return true, nil
end

-- G5.1 Server-authoritative King selection (preserves Equipment, never heals King — caller checks safe village & flushes PassiveGold)
function RNGService.EquipKing(player: Player, kingId: any): (boolean, string?)
	local sessOk, sessErr = checkSessionAllowed(player)
	if not sessOk then
		return false, sessErr
	end
	if type(kingId) ~= "string" or kingId == "" then
		return false, "Geçersiz kral kimliği"
	end
	local def = Config.RNG.KINGS[kingId]
	if not def or def.category ~= "King" or def.enabled == false then
		return false, "Geçersiz veya devre dışı kral"
	end
	local st = playerStates[player.UserId]
	if not st or not st.collection[kingId] then
		return false, "Bu krala sahip değilsin"
	end
	local unlockOk, unlockErr = checkContentUnlock(player, def)
	if not unlockOk then
		return false, unlockErr
	end
	st.activeKing = kingId
	return true, nil
end

return RNGService
