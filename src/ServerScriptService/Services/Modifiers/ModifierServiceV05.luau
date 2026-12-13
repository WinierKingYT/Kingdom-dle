-- ServerScriptService/Services/Modifiers/ModifierServiceV05.luau
-- R9 (A23): Centralized V0.5 Contextual Stat & Bonus Pipeline.
-- Single authority over all permanent & temporary bonus sources (R8 variants/stages/race, SkillTree, King+aura,
-- Equipment, Claimed Sets, Monument hook, Territory hook, TempBuffs [max per category], Verified GamePasses).
-- Enforces strict context allowlists (Arena isolation, Offline filters, Citadel/Duel/Arena 0 paid damage,
-- WorldBoss paid damage cap), permanent/temp caps, NaN/Inf rejection, and no-free-heal MaxHP recalculation.
-- Pure standalone module: zero require(), zero DataStore calls, never modifies active Schema v7 ModifierService.

local ModifierServiceV05 = {}

local function isFinitePositive(v: any): boolean
	return type(v) == "number" and v == v and math.abs(v) ~= math.huge and v > 0
end

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and math.abs(v) ~= math.huge
end

-- Never grants free full heal when MaxHP increases (A23)!
function ModifierServiceV05.RecalculateMaxHpPreservingCurrent(currentHp: number, oldMaxHp: number, newMaxHp: number): number
	if not isFiniteNumber(currentHp) or not isFinitePositive(newMaxHp) then
		return 1
	end
	local safeCur = math.max(0, currentHp)
	return math.min(safeCur, newMaxHp)
end

-- Collects all permitted, deduplicated bonus entries for a given context & stat
function ModifierServiceV05.CollectSources(
	record: any,
	statName: string,
	context: string,
	runtimeInputs: {
		unitVariantId: string?,
		kingDistanceStuds: number?,
		territoryBonuses: { [string]: number }?,
		monumentBonuses: { [string]: number }?,
		citadelBonuses: { [string]: number }?,
		activeTempBuffs: { { category: string, stat: string, value: number, isPaid: boolean? } }?,
		verifiedGamePasses: { [string]: boolean }?,
	}?,
	deps: {
		ModifierConfigV05: any,
		CollectionService: any?,
		CollectionCatalogV05: any?,
	}
): {
	entries: { { sourceId: string, sourceType: string, value: number, isTemporary: boolean } },
	rejectedSources: { string },
}
	local mCfg = deps.ModifierConfigV05
	local allow = (mCfg.CONTEXT_ALLOWLIST and mCfg.CONTEXT_ALLOWLIST[context]) or {}
	local rt = runtimeInputs or {}
	local entries = {}
	local rejected = {}
	local seenSourceIds: { [string]: boolean } = {}

	local function addEntry(sourceId: string, sourceType: string, value: any, isTemp: boolean)
		if seenSourceIds[sourceId] then
			return -- Prevent double application of same source!
		end
		if not allow[sourceType] then
			table.insert(rejected, sourceId .. ":" .. sourceType)
			return
		end
		if not isFinitePositive(value) then
			table.insert(rejected, sourceId .. ":InvalidNumber")
			return
		end
		seenSourceIds[sourceId] = true
		table.insert(entries, {
			sourceId = sourceId,
			sourceType = sourceType,
			value = value,
			isTemporary = isTemp,
		})
	end

	local ColSvc = deps.CollectionService
	local ColCat = deps.CollectionCatalogV05

	-- 1. Unit Variant + Collection Stage (allowed in ALL contexts including CollectionArena!)
	if type(rt.unitVariantId) == "string" and rt.unitVariantId ~= "" and ColSvc and ColCat then
		local vBonuses = ColSvc.ComputeVariantBonuses(record, rt.unitVariantId, deps)
		if vBonuses[statName] ~= nil then
			addEntry("Variant:" .. rt.unitVariantId, "Variant", vBonuses[statName], false)
		end
	end

	-- 2. Active Race (Keep unified into Race -> NEVER double-counted with legacy Keep!)
	if ColSvc and ColCat then
		local raceId = ColSvc.GetActiveRaceId(record, deps)
		local rBonuses = ColSvc.ComputeVariantBonuses(record, raceId, deps)
		if rBonuses[statName] ~= nil then
			addEntry("Race:" .. raceId, "Race", rBonuses[statName], false)
		end
	end

	-- 3. Active King & Positional Aura (within range)
	if ColSvc and ColCat and type(record) == "table" and type(record.profile) == "table" then
		local kingId = record.profile.activeKingId
		if type(kingId) == "string" and kingId ~= "" then
			local kBonuses = ColSvc.ComputeVariantBonuses(record, kingId, deps)
			if kBonuses[statName] ~= nil then
				addEntry("King:" .. kingId, "King", kBonuses[statName], false)
			end
			if statName == "soldierDamage" and kBonuses.auraDamage ~= nil then
				local maxDist = tonumber(mCfg.KING_AURA_RANGE_STUDS) or 24
				if isFiniteNumber(rt.kingDistanceStuds) and rt.kingDistanceStuds <= maxDist then
					addEntry("KingAura:" .. kingId, "KingAura", kBonuses.auraDamage, false)
				end
			end
		end
	end

	-- 4. Equipped Equipment (4-stage progression)
	if ColSvc and ColCat and type(record) == "table" and type(record.profile) == "table" and type(record.profile.equipment) == "table" then
		for slot, eqId in pairs(record.profile.equipment) do
			if type(eqId) == "string" and eqId ~= "" then
				local eBonuses = ColSvc.ComputeVariantBonuses(record, eqId, deps)
				if eBonuses[statName] ~= nil then
					addEntry("Equip:" .. tostring(slot) .. ":" .. eqId, "Equipment", eBonuses[statName], false)
				end
			end
		end
	end

	-- 5. Claimed Collection Sets
	if type(record) == "table" and type(record.profile) == "table" and type(record.profile.claimedCollectionSets) == "table" then
		for setKey, claimed in pairs(record.profile.claimedCollectionSets) do
			if type(claimed) == "table" and type(claimed.permanentBonus) == "table" and claimed.permanentBonus[statName] ~= nil then
				addEntry("Set:" .. tostring(setKey), "SetBonus", claimed.permanentBonus[statName], false)
			end
		end
	end

	-- 6. Skill Tree (deterministic 5% per level hook for matching stat key)
	if type(record) == "table" and type(record.kingdom) == "table" and type(record.kingdom.skillTree) == "table" then
		local skLv = tonumber(record.kingdom.skillTree[statName]) or 0
		if skLv > 0 then
			addEntry("Skill:" .. statName, "SkillTree", skLv * 0.05, false)
		end
	end

	-- 7. Monument, Territory & Ancient Citadel hooks
	if type(rt.monumentBonuses) == "table" and rt.monumentBonuses[statName] ~= nil then
		addEntry("Monument:" .. statName, "Monument", rt.monumentBonuses[statName], false)
	end
	if type(rt.territoryBonuses) == "table" and rt.territoryBonuses[statName] ~= nil then
		addEntry("Territory:" .. statName, "Territory", rt.territoryBonuses[statName], false)
	end
	if type(rt.citadelBonuses) == "table" and rt.citadelBonuses[statName] ~= nil then
		addEntry("Citadel:" .. statName, "AncientCitadel", rt.citadelBonuses[statName], false)
	end

	-- 8. Temporary Buffs: MAX within same category, different allowed categories stack (R09-06)!
	if type(rt.activeTempBuffs) == "table" then
		local bestByCat: { [string]: { value: number, isPaid: boolean } } = {}
		for _, buff in ipairs(rt.activeTempBuffs) do
			if type(buff) == "table" and buff.stat == statName and isFinitePositive(buff.value) then
				-- Block paid combat buffs in Citadel/Duel/Arena!
				local isCombatStat = mCfg.COMBAT_STATS and mCfg.COMBAT_STATS[statName] == true
				if buff.isPaid == true and isCombatStat and (context == "AncientCitadel" or context == "ArmyDuel" or context == "CollectionArena") then
					table.insert(rejected, "PaidBuffBlocked:" .. tostring(buff.category))
				else
					local catKey = tostring(buff.category or "General")
					if not bestByCat[catKey] or buff.value > bestByCat[catKey].value then
						bestByCat[catKey] = { value = buff.value, isPaid = buff.isPaid == true }
					end
				end
			end
		end
		for catKey, info in pairs(bestByCat) do
			addEntry("TempBuff:" .. catKey, "TempBuff", info.value, true)
		end
	end

	-- 9. Verified Game Passes (server-verified only; DamageGamePass capped in WorldBoss & blocked in Citadel/Duel/Arena!)
	if type(rt.verifiedGamePasses) == "table" then
		if rt.verifiedGamePasses.EconomicProductionPass == true and (statName == "productionRate" or statName == "gatherSpeed" or statName == "carryCapacity") then
			addEntry("GamePass:Economic", "EconomicGamePass", 0.50, false)
		end
		if rt.verifiedGamePasses.DamagePass == true and (statName == "soldierDamage" or statName == "kingDamage") then
			local val = if context == "WorldBoss" then (tonumber(mCfg.WORLD_BOSS_PAID_DAMAGE_CAP) or 0.20) else 0.25
			addEntry("GamePass:Damage", "DamageGamePass", val, false)
		end
	end

	return { entries = entries, rejectedSources = rejected }
end

function ModifierServiceV05.EvaluateStat(
	baseValue: number,
	statName: string,
	record: any,
	context: string,
	runtimeInputs: { [string]: any }?,
	deps: { ModifierConfigV05: any, CollectionService: any?, CollectionCatalogV05: any? }
): {
	baseValue: number,
	finalValue: number,
	permanentBonus: number,
	tempBonus: number,
	clamped: boolean,
	breakdown: { { sourceId: string, sourceType: string, value: number, isTemporary: boolean } },
	rejectedSources: { string },
}
	if not isFiniteNumber(baseValue) or baseValue < 0 then
		return {
			baseValue = 0,
			finalValue = 0,
			permanentBonus = 0,
			tempBonus = 0,
			clamped = false,
			breakdown = {},
			rejectedSources = { "InvalidBaseValue" },
		}
	end

	local mCfg = deps.ModifierConfigV05
	local collected = ModifierServiceV05.CollectSources(record, statName, context, runtimeInputs, deps)
	local rawPerm = 0
	local rawTemp = 0
	for _, e in ipairs(collected.entries) do
		if e.isTemporary then
			rawTemp += e.value
		else
			rawPerm += e.value
		end
	end

	local isCombat = mCfg.COMBAT_STATS and mCfg.COMBAT_STATS[statName] == true
	local permCap = if isCombat then (tonumber(mCfg.PERMANENT_COMBAT_CAP) or 1.50) else (tonumber(mCfg.PERMANENT_ECONOMY_CAP) or 2.00)
	local tempCap = tonumber(mCfg.TEMP_BUFF_CAP) or 1.00

	local effPerm = math.min(rawPerm, permCap)
	local effTemp = math.min(rawTemp, tempCap)
	local clamped = (rawPerm > permCap) or (rawTemp > tempCap)

	-- Provisional U11 order: AdditivePermanent_Then_MultiplicativeTemp
	local finalVal = baseValue * (1 + effPerm) * (1 + effTemp)

	return {
		baseValue = baseValue,
		finalValue = finalVal,
		permanentBonus = effPerm,
		tempBonus = effTemp,
		clamped = clamped,
		breakdown = collected.entries,
		rejectedSources = collected.rejectedSources,
	}
end

-- Direct R4–R7 modifierHook factory: plugs seamlessly into R5 EconomyLedgerService, R6 ConstructionService, R7 VillageNpcService!
function ModifierServiceV05.CreateR4ToR7ModifierHook(
	context: string,
	runtimeInputs: { [string]: any }?,
	deps: { ModifierConfigV05: any, CollectionService: any?, CollectionCatalogV05: any? }
): (any, string, number) -> number
	return function(record: any, statKey: string, baseVal: number): number
		local mappedStat = statKey
		if statKey == "ConstructionSpeed" then
			mappedStat = "constructionSpeed"
		elseif statKey == "WorkerCapacity" then
			mappedStat = "workerCapacity"
		elseif string.sub(statKey, 1, 11) == "GatherRate_" then
			mappedStat = "gatherSpeed"
		elseif statKey == "Wood" or statKey == "Stone" or statKey == "Food" or statKey == "Gold" or statKey == "Iron" or statKey == "Shard" then
			mappedStat = "storageCapacity"
		end
		local res = ModifierServiceV05.EvaluateStat(baseVal, mappedStat, record, context, runtimeInputs, deps)
		return res.finalValue
	end
end

function ModifierServiceV05.BuildModifierHudSnapshot(
	record: any,
	context: string,
	runtimeInputs: { [string]: any }?,
	deps: { ModifierConfigV05: any, CollectionService: any?, CollectionCatalogV05: any? }
): { [string]: any }
	local stats = {}
	for _, sName in ipairs({ "productionRate", "storageCapacity", "constructionSpeed", "soldierDamage", "soldierHp" }) do
		local ev = ModifierServiceV05.EvaluateStat(100, sName, record, context, runtimeInputs, deps)
		stats[sName] = {
			permanentPct = math.floor(ev.permanentBonus * 100 + 0.5),
			tempPct = math.floor(ev.tempBonus * 100 + 0.5),
			clamped = ev.clamped,
			sourceCount = #ev.breakdown,
		}
	end
	return {
		configVersion = deps.ModifierConfigV05.CONFIG_VERSION,
		context = context,
		stats = stats,
	}
end

return ModifierServiceV05
