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
	equipped: { Weapon: string, Armor: string },
	shards: number,
}

local playerStates: { [number]: PlayerRNGState } = {}
local rollLocks: { [number]: boolean } = {}
local recentRequestIds: { [number]: { map: { [string]: boolean }, queue: { string } } } = {}
local MAX_DEDUP_IDS = 32

local function isDuplicateRequest(userId: number, requestId: any): boolean
	if type(requestId) ~= "string" or requestId == "" then
		return false
	end
	local rec = recentRequestIds[userId]
	return rec ~= nil and rec.map[requestId] == true
end

local function recordRequestId(userId: number, requestId: any)
	if type(requestId) ~= "string" or requestId == "" then
		return
	end
	local rec = recentRequestIds[userId]
	if not rec then
		rec = { map = {}, queue = {} }
		recentRequestIds[userId] = rec
	end
	rec.map[requestId] = true
	table.insert(rec.queue, requestId)
	if #rec.queue > MAX_DEDUP_IDS then
		local oldest = table.remove(rec.queue, 1)
		if oldest then
			rec.map[oldest] = nil
		end
	end
end

local VARIANT_ORDER = { "Standard", "Economy", "Military" }

function RNGService.InitPlayer(player: Player, savedRNG: any?)
	local col: { [string]: boolean } = { Standard = true, WoodenSword = true, LeatherArmor = true }
	local active = "Standard"
	local equipped = { Weapon = "WoodenSword", Armor = "LeatherArmor" }
	local shards = 0

	if type(savedRNG) == "table" then
		if type(savedRNG.collection) == "table" then
			for id, owned in pairs(savedRNG.collection) do
				if owned and Config.GetContentDef(id) then
					col[id] = true
				end
			end
		end
		if type(savedRNG.activeVariant) == "string" and col[savedRNG.activeVariant] then
			active = savedRNG.activeVariant
		end
		if type(savedRNG.equipped) == "table" then
			if type(savedRNG.equipped.Weapon) == "string" and col[savedRNG.equipped.Weapon] then
				equipped.Weapon = savedRNG.equipped.Weapon
			end
			if type(savedRNG.equipped.Armor) == "string" and col[savedRNG.equipped.Armor] then
				equipped.Armor = savedRNG.equipped.Armor
			end
		end
		shards = math.max(0, math.floor(tonumber(savedRNG.shards) or 0))
	end

	playerStates[player.UserId] = {
		collection = col,
		activeVariant = active,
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

function RNGService.Serialize(player: Player)
	local st = playerStates[player.UserId]
	if not st then
		return nil
	end
	local colCopy: { [string]: boolean } = {}
	for k, v in pairs(st.collection) do
		colCopy[k] = v
	end
	return {
		collection = colCopy,
		activeVariant = st.activeVariant,
		equipped = { Weapon = st.equipped.Weapon, Armor = st.equipped.Armor },
		shards = st.shards,
	}
end

function RNGService.GetSummary(player: Player)
	local st = playerStates[player.UserId]
	if not st then
		return {
			collection = { Standard = true, WoodenSword = true, LeatherArmor = true },
			activeVariant = "Standard",
			equipped = { Weapon = "WoodenSword", Armor = "LeatherArmor" },
			shards = 0,
		}
	end
	return {
		collection = st.collection,
		activeVariant = st.activeVariant,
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
		kingAttackInterval = Config.KING_COMBAT.ATTACK_COOLDOWN,
	}
end

function RNGService.AddShards(player: Player, amount: number)
	local st = playerStates[player.UserId]
	if st and amount > 0 then
		st.shards += math.floor(amount)
	end
end

function RNGService.RollTable(player: Player, tableId: any, requestId: any?)
	local userId = player.UserId
	if rollLocks[userId] then
		return false, "Roll işlemi devam ediyor", nil
	end
	if requestId ~= nil and (type(requestId) ~= "string" or #requestId > 64) then
		return false, "Geçersiz işlem kimliği", nil
	end
	local tbl = type(tableId) == "string" and Config.RNG.TABLES[tableId] or nil
	if not tbl or not tbl.entries or #tbl.entries == 0 then
		return false, "Geçersiz Roll tablosu", nil
	end
	if isDuplicateRequest(userId, requestId) then
		return false, "Mükerrer Roll isteği reddedildi", nil
	end
	local st = playerStates[userId]
	if not st then
		return false, "Oyuncu durumu bulunamadı", nil
	end

	-- Pre-validate table weights & general content catalog before spending resources (G3.1 / G4)
	local totalWeight = 0
	for _, entry in ipairs(tbl.entries) do
		if not Config.GetContentDef(entry.contentId) then
			return false, "Roll tablosunda geçersiz içerik tanımı", nil
		end
		totalWeight += entry.weight
	end
	if totalWeight <= 0 then
		return false, "Geçersiz tablo ağırlığı", nil
	end

	rollLocks[userId] = true
	if not EconomyService.TrySpend(player, tbl.cost) then
		rollLocks[userId] = nil
		return false, "Yetersiz kaynak", nil
	end

	recordRequestId(userId, requestId)

	local roll = math.random(1, totalWeight)
	local acc = 0
	local chosenId = tbl.entries[1].contentId
	for _, entry in ipairs(tbl.entries) do
		acc += entry.weight
		if roll <= acc then
			chosenId = entry.contentId
			break
		end
	end

	local chosen = Config.GetContentDef(chosenId)
	local isDuplicate = st.collection[chosen.id] == true
	local dupShards = tbl.duplicateShards or Config.RNG.DUPLICATE_SHARDS
	if isDuplicate then
		st.shards += dupShards
	else
		st.collection[chosen.id] = true
	end

	rollLocks[userId] = nil
	return true, nil, {
		variantId = chosen.id,
		variantName = chosen.name,
		category = chosen.category,
		rarity = chosen.rarity,
		isDuplicate = isDuplicate,
		shardsGained = if isDuplicate then dupShards else 0,
	}
end

function RNGService.GrantMobLoot(player: Player, tableId: string)
	local tbl = Config.RNG.TABLES[tableId]
	local st = playerStates[player.UserId]
	if not tbl or not st then
		return nil
	end
	local totalWeight = 0
	for _, e in ipairs(tbl.entries) do totalWeight += e.weight end
	if totalWeight <= 0 then return nil end
	local roll, acc, chosenId = math.random(1, totalWeight), 0, tbl.entries[1].contentId
	for _, e in ipairs(tbl.entries) do
		acc += e.weight
		if roll <= acc then chosenId = e.contentId; break end
	end
	local chosen = Config.GetContentDef(chosenId)
	if not chosen then return nil end
	local isDup = st.collection[chosen.id] == true
	if isDup then st.shards += (tbl.duplicateShards or 10) else st.collection[chosen.id] = true end
	return { id = chosen.id, name = chosen.name, isDuplicate = isDup }
end

function RNGService.EquipItem(player: Player, slot: any, contentId: any): (boolean, string?)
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
	if not def or def.category ~= slot then
		return false, "Ekipman bu yuvaya uygun değil"
	end
	st.equipped[slot] = contentId
	return true, nil
end

function RNGService.RollKeepVariant(player: Player, requestId: any?)
	return RNGService.RollTable(player, "KeepVariantBanner", requestId)
end

function RNGService.UnlockWithShards(player: Player, variantId: any): (boolean, string?)
	local userId = player.UserId
	if rollLocks[userId] then
		return false, "Başka bir RNG işlemi devam ediyor"
	end
	if type(variantId) ~= "string" then
		return false, "Geçersiz varyant"
	end
	local def = Config.RNG.KEEP_VARIANTS[variantId]
	if not def or not def.shardUnlockCost or def.shardUnlockCost <= 0 then
		return false, "Bu varyant Parça ile açılamaz"
	end
	local st = playerStates[userId]
	if not st then
		return false, "Oyuncu durumu bulunamadı"
	end
	if st.collection[variantId] then
		return false, "Bu varyanta zaten sahipsin"
	end
	if st.shards < def.shardUnlockCost then
		return false, string.format("Yetersiz Parça (%d gerekli)", def.shardUnlockCost)
	end

	rollLocks[userId] = true
	st.shards -= def.shardUnlockCost
	st.collection[variantId] = true
	rollLocks[userId] = nil
	return true, nil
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
