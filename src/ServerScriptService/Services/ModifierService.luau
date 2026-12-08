-- ServerScriptService/Services/ModifierService.luau
-- Unified additive/bounded stat modifier layer (P1 + P2 Passive Gold Economy)
-- Scopes: Global, Worker, Soldier, King, Building, ResourceType, ProductionCamp, Economy

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local RNGService = require(script.Parent.RNGService)
local SkillService = require(script.Parent.SkillService)

local ModifierService = {}
local playerLevelProvider: ((Player) -> number)? = nil
local territoryBonusProvider: ((Player) -> {
	woodGatherSpeed: number?,
	miningGatherSpeed: number?,
	passiveGoldBonus: number?,
	soldierDamageBonus: number?,
})? = nil

function ModifierService.SetPlayerLevelProvider(fn: ((Player) -> number)?)
	playerLevelProvider = fn
end

function ModifierService.SetTerritoryBonusProvider(fn: ((Player) -> {
	woodGatherSpeed: number?,
	miningGatherSpeed: number?,
	passiveGoldBonus: number?,
	soldierDamageBonus: number?,
})?)
	territoryBonusProvider = fn
end

function ModifierService.GetTerritoryBonuses(player: Player): {
	woodGatherSpeed: number,
	miningGatherSpeed: number,
	passiveGoldBonus: number,
	soldierDamageBonus: number,
}
	if not territoryBonusProvider then
		return { woodGatherSpeed = 0, miningGatherSpeed = 0, passiveGoldBonus = 0, soldierDamageBonus = 0 }
	end
	local raw = territoryBonusProvider(player)
	if type(raw) ~= "table" then
		return { woodGatherSpeed = 0, miningGatherSpeed = 0, passiveGoldBonus = 0, soldierDamageBonus = 0 }
	end
	return {
		woodGatherSpeed = math.clamp(tonumber(raw.woodGatherSpeed) or 0, 0, 0.5),
		miningGatherSpeed = math.clamp(tonumber(raw.miningGatherSpeed) or 0, 0, 0.5),
		passiveGoldBonus = math.clamp(tonumber(raw.passiveGoldBonus) or 0, 0, 0.5),
		soldierDamageBonus = math.clamp(tonumber(raw.soldierDamageBonus) or 0, 0, 0.5),
	}
end

function ModifierService.GetWoodGatherSpeedBonus(player: Player): number
	local def = Config.SKILLS.WoodGatherSpeed
	local lv = SkillService.GetLevel(player, "WoodGatherSpeed")
	return math.clamp(lv * (def and def.bonusPerLevel or 0.10), 0, 2.0)
end

function ModifierService.GetMiningSpeedBonus(player: Player): number
	local def = Config.SKILLS.MiningSpeed
	local lv = SkillService.GetLevel(player, "MiningSpeed")
	return math.clamp(lv * (def and def.bonusPerLevel or 0.10), 0, 2.0)
end

function ModifierService.GetIronExtractionBonus(player: Player): number
	local def = Config.SKILLS.IronExtraction
	local lv = SkillService.GetLevel(player, "IronExtraction")
	return math.clamp(lv * (def and def.bonusPerLevel or 0.10), 0, 2.0)
end

function ModifierService.GetSmeltingSpeedBonus(player: Player): number
	local def = Config.SKILLS.SmeltingEfficiency
	local lv = SkillService.GetLevel(player, "SmeltingEfficiency")
	return math.clamp(lv * (def and def.bonusPerLevel or 0.10), 0, 2.0)
end

local function getActiveKingModifiers(player: Player): { [string]: number }
	local kingId = RNGService.GetActiveKing(player)
	local def = Config.RNG.KINGS[kingId]
	return (def and def.modifiers) or {}
end

function ModifierService.GetKingWoodGatherBonus(player: Player): number
	local m = getActiveKingModifiers(player)
	return math.clamp((m.woodGatherSpeed or 0) + (m.allGatherSpeed or 0), 0, 1.0)
end

function ModifierService.GetKingMiningGatherBonus(player: Player): number
	local m = getActiveKingModifiers(player)
	return math.clamp((m.miningSpeed or 0) + (m.allGatherSpeed or 0), 0, 1.0)
end

function ModifierService.GetKingFoodGatherBonus(player: Player): number
	local m = getActiveKingModifiers(player)
	return math.clamp(m.allGatherSpeed or 0, 0, 1.0)
end

function ModifierService.GetKingPassiveGoldBonus(player: Player): number
	local m = getActiveKingModifiers(player)
	return math.clamp(m.passiveGoldBonus or 0, 0, 1.0)
end

function ModifierService.GetKingSoldierDamageBonus(player: Player): number
	local m = getActiveKingModifiers(player)
	return math.clamp(m.soldierDamageBonus or 0, 0, 1.0)
end

local function getWorkerVariantModifiers(workerVariantId: string?): { [string]: number }
	if type(workerVariantId) ~= "string" then
		return {}
	end
	local def = Config.RNG.WORKER_VARIANTS[workerVariantId]
	return (def and def.modifiers) or {}
end

function ModifierService.GetWorkerVariantGatherBonus(workerVariantId: string?, resType: string?): number
	local m = getWorkerVariantModifiers(workerVariantId)
	local allB = m.allGatherSpeed or 0
	if resType == "Wood" then
		return math.clamp((m.woodGatherSpeed or 0) + allB, 0, 1.5)
	elseif resType == "Stone" or resType == "IronOre" then
		-- G7.2 Section 12: Mining specializations (ExpertMiner) apply to both Stone and IronOre; Woodcutting bonuses NEVER apply to IronOre
		return math.clamp((m.miningSpeed or 0) + allB, 0, 1.5)
	end
	return math.clamp(allB, 0, 1.5)
end

function ModifierService.GetWorkerVariantCarryBonus(workerVariantId: string?): number
	local m = getWorkerVariantModifiers(workerVariantId)
	return math.max(0, math.floor(tonumber(m.carryCapacityBonus) or 0))
end

-- G5.4 Building & Production Camp variant modifier helpers (strictly scoped to matching definitionId & resourceType)
function ModifierService.GetBuildingVariantModifiers(definitionId: string?, buildingVariantId: string?): { [string]: number }
	if type(definitionId) ~= "string" or type(buildingVariantId) ~= "string" then
		return {}
	end
	local def = Config.RNG.BUILDING_VARIANTS and Config.RNG.BUILDING_VARIANTS[buildingVariantId]
	if not def or def.baseType ~= definitionId or def.enabled == false then
		return {}
	end
	return def.modifiers or {}
end

function ModifierService.GetBuildingBuildCost(definitionId: string, buildingVariantId: string?): { [string]: number }
	local base = Config.BUILDINGS[definitionId]
	if not base or type(base.cost) ~= "table" then
		return {}
	end
	local mult = 1.0
	if type(buildingVariantId) == "string" then
		local vDef = Config.RNG.BUILDING_VARIANTS and Config.RNG.BUILDING_VARIANTS[buildingVariantId]
		if vDef and vDef.baseType == definitionId and vDef.enabled ~= false and type(vDef.costMultiplier) == "number" and vDef.costMultiplier > 0 then
			mult = vDef.costMultiplier
		end
	end
	local out: { [string]: number } = {}
	for k, v in pairs(base.cost) do
		if type(v) == "number" and v > 0 then
			out[k] = math.max(1, math.round(v * mult))
		end
	end
	return out
end

-- Population bonus: baseDef.populationBonus * level + variantPopBonus (added ONCE, never multiplied by level — G5.4 Section 14)
function ModifierService.GetBuildingPopulationBonus(definitionId: string, level: number, buildingVariantId: string?): number
	local base = Config.BUILDINGS[definitionId]
	if not base then
		return 0
	end
	local lv = math.max(1, math.floor(tonumber(level) or 1))
	local m = ModifierService.GetBuildingVariantModifiers(definitionId, buildingVariantId)
	local varPop = math.max(0, math.floor(tonumber(m.populationBonus) or 0))
	return (base.populationBonus or 0) * lv + varPop
end

-- Camp worker capacity: affects ONLY that physical camp (never global player population cap — G5.4 Section 19)
function ModifierService.GetCampWorkerCapacity(definitionId: string, buildingVariantId: string?): number
	local base = Config.BUILDINGS[definitionId]
	local baseCap = (base and base.workerCapacity) or 3
	local m = ModifierService.GetBuildingVariantModifiers(definitionId, buildingVariantId)
	local extra = math.max(0, math.floor(tonumber(m.workerCapacityBonus) or 0))
	return baseCap + extra
end

function ModifierService.GetCampVariantGatherBonus(campDefId: string?, campVariantId: string?, resType: string?): number
	local m = ModifierService.GetBuildingVariantModifiers(campDefId, campVariantId)
	if campDefId == "LumberCamp" and resType == "Wood" then
		return math.clamp(m.woodGatherSpeed or 0, 0, 1.0)
	elseif campDefId == "MiningCamp" and resType == "Stone" then
		return math.clamp(m.miningSpeed or 0, 0, 1.0)
	end
	return 0
end

-- Gather time = baseGatherTime / (1 + Skill + King + WorkerVariant + ActiveCampVariant), strictly scoped per resource, worker & active camp (G5.2 / G5.4)
function ModifierService.GetWorkerGatherTime(
	player: Player,
	resType: string?,
	workerVariantId: string?,
	activeCampDefId: string?,
	activeCampVariantId: string?
): number
	local varBonus = ModifierService.GetWorkerVariantGatherBonus(workerVariantId, resType)
	local campBonus = ModifierService.GetCampVariantGatherBonus(activeCampDefId, activeCampVariantId, resType)
	local terrBonuses = ModifierService.GetTerritoryBonuses(player)
	if resType == "Wood" then
		local base = Config.WORKER.WOOD_GATHER_TIME
		local bonus = math.clamp(
			ModifierService.GetWoodGatherSpeedBonus(player)
				+ ModifierService.GetKingWoodGatherBonus(player)
				+ varBonus
				+ campBonus
				+ terrBonuses.woodGatherSpeed,
			0,
			2.5
		)
		return math.max(0.6, base / (1 + bonus))
	elseif resType == "Stone" then
		local base = Config.WORKER.STONE_GATHER_TIME
		local bonus = math.clamp(
			ModifierService.GetMiningSpeedBonus(player)
				+ ModifierService.GetKingMiningGatherBonus(player)
				+ varBonus
				+ campBonus
				+ terrBonuses.miningGatherSpeed,
			0,
			2.5
		)
		return math.max(0.8, base / (1 + bonus))
	elseif resType == "IronOre" then
		-- G7.2 / G7.3 / G8.1: MiningSpeed + IronExtraction + MinerKing/RoyalKing + ExpertMiner/MasterWorker + MiningOutpost (NEVER woodcutting bonuses)
		local base = Config.WORKER.IRON_ORE_GATHER_TIME or 5.0
		local bonus = math.clamp(
			ModifierService.GetMiningSpeedBonus(player)
				+ ModifierService.GetIronExtractionBonus(player)
				+ ModifierService.GetKingMiningGatherBonus(player)
				+ varBonus
				+ terrBonuses.miningGatherSpeed,
			0,
			2.5
		)
		return math.max(1.0, base / (1 + bonus))
	else
		local base = Config.WORKER.FOOD_GATHER_TIME
		local bonus = math.clamp(ModifierService.GetKingFoodGatherBonus(player) + varBonus, 0, 2.5)
		return math.max(0.8, base / (1 + bonus))
	end
end

-- Carry capacity = baseAmount + SkillTree + WorkerVariant (never exceeds physical ResourceService remaining)
function ModifierService.GetWorkerCarryCapacity(player: Player, resType: string?, workerVariantId: string?): number
	local base = if resType == "Wood"
		then Config.WORKER.WOOD_CARRY_AMOUNT
		elseif resType == "Stone" then Config.WORKER.STONE_CARRY_AMOUNT
		elseif resType == "IronOre" then (Config.WORKER.IRON_ORE_CARRY_AMOUNT or 3)
		else Config.WORKER.FOOD_CARRY_AMOUNT
	local def = Config.SKILLS.WorkerCarryCapacity
	local skillBonus = SkillService.GetLevel(player, "WorkerCarryCapacity") * (def and def.bonusPerLevel or 1)
	local varBonus = ModifierService.GetWorkerVariantCarryBonus(workerVariantId)
	return base + skillBonus + varBonus
end

function ModifierService.GetWorkerMoveSpeed(_player: Player): number
	return Config.WORKER.MOVE_SPEED
end

-- Data-driven building limit (House uses HouseCapacity table; others use Config.BUILDINGS[defId].maxCount)
function ModifierService.GetBuildingLimit(player: Player, definitionId: string): number?
	local def = Config.BUILDINGS[definitionId]
	if not def then
		return nil
	end
	if definitionId == "House" then
		local skillDef = Config.SKILLS.HouseCapacity
		local lv = SkillService.GetLevel(player, "HouseCapacity")
		if skillDef and skillDef.capacityTable then
			return skillDef.capacityTable[lv] or def.maxCount
		end
	elseif definitionId == "IronSmelter" then
		local skillDef = Config.SKILLS.SmelterCapacity
		local lv = SkillService.GetLevel(player, "SmelterCapacity")
		if skillDef and skillDef.capacityTable then
			return skillDef.capacityTable[lv] or def.maxCount
		end
	end
	return def.maxCount
end

-- Natural resource production multiplier (RNG KeepVariant) — kept strictly separate from Passive Gold (P2)
function ModifierService.GetProductionMult(player: Player): number
	return RNGService.GetModifiers(player).productionMult
end

function ModifierService.GetSoldierCostMult(player: Player): number
	return RNGService.GetModifiers(player).soldierCostMult
end

-- P2 Passive Gold Economy modifiers (data-driven, additive, bounded; never applies RNG productionMult automatically)
function ModifierService.IsTaxationUnlocked(player: Player): boolean
	return SkillService.GetLevel(player, "Taxation") >= 1
end

-- BuildingGoldRate = BaseLevelGoldRate * (1 + BuildingVariantGoldBonus) — affects ONLY that building (G5.4 Section 18)
function ModifierService.GetBuildingPassiveGoldRate(definitionId: string, level: number, buildingVariantId: string?): number
	local def = Config.BUILDINGS[definitionId]
	if not def or def.worldPlacement then
		return 0
	end
	local pi = def.passiveIncome
	if type(pi) ~= "table" or pi.currency ~= "Gold" or type(pi.ratesPerMinByLevel) ~= "table" then
		return 0
	end
	local lv = math.floor(tonumber(level) or 1)
	local rate = pi.ratesPerMinByLevel[lv]
	if type(rate) == "number" and rate > 0 then
		local m = ModifierService.GetBuildingVariantModifiers(definitionId, buildingVariantId)
		local varBonus = math.clamp(m.passiveGoldBonus or 0, 0, 2.0)
		return rate * (1 + varBonus)
	end
	return 0
end

function ModifierService.GetGoldIncomeBonus(player: Player): number
	local def = Config.SKILLS.TaxEfficiency
	local lv = SkillService.GetLevel(player, "TaxEfficiency")
	local perLv = (def and def.bonusPerLevel) or 0.10
	local kingBonus = ModifierService.GetKingPassiveGoldBonus(player)
	local terrBonus = ModifierService.GetTerritoryBonuses(player).passiveGoldBonus
	return math.clamp(lv * perLv + kingBonus + terrBonus, 0, 5.0)
end

function ModifierService.GetGoldIncomeMultiplier(player: Player): number
	return 1 + ModifierService.GetGoldIncomeBonus(player)
end

function ModifierService.GetEffectiveGoldPerMinute(player: Player, baseGoldPerMinute: number): number
	if not ModifierService.IsTaxationUnlocked(player) then
		return 0
	end
	if type(baseGoldPerMinute) ~= "number" or baseGoldPerMinute <= 0 or baseGoldPerMinute ~= baseGoldPerMinute then
		return 0
	end
	return baseGoldPerMinute * ModifierService.GetGoldIncomeMultiplier(player)
end

-- W4 / G5.1 / G5.3 / M2.2 Military, SoldierVariant & Defense Tower modifier hooks
-- Single source of truth (bounded additive King + Skill + Variant; zero double-stacking)
function ModifierService.GetArcheryDamageSkillBonus(player: Player): number
	local def = Config.SKILLS.ArcheryDamage
	local lv = SkillService.GetLevel(player, "ArcheryDamage")
	return math.clamp(lv * (def and def.bonusPerLevel or 0.10), 0, 1.0)
end

function ModifierService.GetTowerEngineeringSkillBonus(player: Player): number
	local def = Config.SKILLS.TowerEngineering
	local lv = SkillService.GetLevel(player, "TowerEngineering")
	return math.clamp(lv * (def and def.bonusPerLevel or 0.10), 0, 1.0)
end

function ModifierService.GetMagicMasterySkillBonus(player: Player): number
	local def = Config.SKILLS.MagicMastery
	local lv = SkillService.GetLevel(player, "MagicMastery")
	return math.clamp(lv * (def and def.bonusPerLevel or 0.10), 0, 1.0)
end

function ModifierService.GetArcaneEngineeringSkillBonus(player: Player): number
	local def = Config.SKILLS.ArcaneEngineering
	local lv = SkillService.GetLevel(player, "ArcaneEngineering")
	return math.clamp(lv * (def and def.bonusPerLevel or 0.10), 0, 1.0)
end

local function getSoldierVariantModifiers(unitType: string, soldierVariantId: string?): { [string]: number }
	if type(soldierVariantId) ~= "string" then
		return {}
	end
	local def = Config.RNG.SOLDIER_VARIANTS and Config.RNG.SOLDIER_VARIANTS[soldierVariantId]
	if not def or def.baseType ~= unitType or def.enabled == false then
		return {}
	end
	return def.modifiers or {}
end

-- Soldier stat composition (M2.2 / M3.1 / G8.1 / G8.2 / G9.4-B):
-- Damage = round(BaseDamage * clamp(1 + KingSoldierDamageBonus + ClassSkillDamageBonus + VariantDamageBonus + TerritoryDamageBonus, 0.5, 4.0))
-- options.excludeTerritoryBonuses = true excludes open-world MilitaryOutpost from ArmyDuel snapshots (G8.1 / G8.2)
-- options.normalizedArena = true computes CollectionArena normalized stats using ONLY BaseClass + SoldierVariant (excludes King, Skill, Territory, PlayerLevel, Keep, World bonuses — G9.4-B Section 9)
function ModifierService.GetSoldierEffectiveStats(
	player: Player,
	unitType: string,
	soldierVariantId: string?,
	options: { excludeTerritoryBonuses: boolean?, normalizedArena: boolean? }?
)
	local base = Config.SOLDIER_TYPES[unitType] or Config.SOLDIER_TYPES.Infantry
	local m = getSoldierVariantModifiers(base.id, soldierVariantId)
	local isNormalizedArena = options ~= nil and options.normalizedArena == true
	local kingDmgBonus = if isNormalizedArena then 0 else ModifierService.GetKingSoldierDamageBonus(player)
	local skillDmgBonus = 0
	if not isNormalizedArena then
		if base.id == "Archer" then
			skillDmgBonus = ModifierService.GetArcheryDamageSkillBonus(player)
		elseif base.id == "Mage" and Config.SKILLS.MagicMastery then
			local lv = SkillService.GetLevel(player, "MagicMastery")
			skillDmgBonus = math.clamp(lv * (Config.SKILLS.MagicMastery.bonusPerLevel or 0.10), 0, 1.0)
		end
	end
	local terrDmgBonus = if isNormalizedArena or (options and options.excludeTerritoryBonuses)
		then 0
		else ModifierService.GetTerritoryBonuses(player).soldierDamageBonus
	local dmgMult = math.clamp(1 + kingDmgBonus + skillDmgBonus + (m.damageBonus or 0) + terrDmgBonus, 0.5, 4.0)
	local hpMult = math.clamp(1 + (m.healthBonus or 0), 0.5, 3.0)
	local spdMult = math.clamp(1 + (m.moveSpeedBonus or 0), 0.5, 2.5)
	local rangeMult = math.clamp(1 + (m.rangeBonus or 0), 0.5, 2.5)
	local atkSpdMult = math.clamp(1 + (m.attackSpeedBonus or 0), 0.5, 3.0)
	local splashMult = math.clamp(1 + (m.splashRadiusBonus or 0), 0.5, 2.5)
	local baseSplash = tonumber(base.splashRadius) or 0
	return {
		damage = math.max(1, math.round(base.damage * dmgMult)),
		maxHp = math.max(10, math.round(base.maxHp * hpMult)),
		moveSpeed = math.max(6, math.round(base.moveSpeed * spdMult * 10) / 10),
		range = math.max(4, math.round(base.range * rangeMult * 10) / 10),
		attackInterval = math.max(0.25, math.round((base.attackInterval / atkSpdMult) * 1000) / 1000),
		splashRadius = if baseSplash > 0 then math.max(1, math.round(baseSplash * splashMult * 10) / 10) else 0,
		maxTargets = math.max(1, math.floor(tonumber(base.maxTargets) or 1)),
		secondaryDamageMultiplier = tonumber(base.secondaryDamageMultiplier) or 0,
	}
end

function ModifierService.GetSoldierDamage(player: Player, unitType: string, soldierVariantId: string?): number
	return ModifierService.GetSoldierEffectiveStats(player, unitType, soldierVariantId).damage
end

function ModifierService.GetSoldierMaxHealth(player: Player, unitType: string, soldierVariantId: string?): number
	return ModifierService.GetSoldierEffectiveStats(player, unitType, soldierVariantId).maxHp
end

function ModifierService.GetSoldierMoveSpeed(player: Player, unitType: string, soldierVariantId: string?): number
	return ModifierService.GetSoldierEffectiveStats(player, unitType, soldierVariantId).moveSpeed
end

-- G5.3 Cost composition order: EffectiveCost = max(1, round(BaseCost * KeepSoldierCostMult * VariantTrainingCostMultiplier))
function ModifierService.GetSoldierTrainingCost(player: Player, unitType: string, soldierVariantId: string?): { [string]: number }
	local base = Config.SOLDIER_TYPES[unitType]
	if not base then
		return {}
	end
	local keepMult = ModifierService.GetSoldierCostMult(player)
	local varMult = 1.0
	if type(soldierVariantId) == "string" then
		local vDef = Config.RNG.SOLDIER_VARIANTS and Config.RNG.SOLDIER_VARIANTS[soldierVariantId]
		if vDef and vDef.baseType == base.id and type(vDef.trainingCostMultiplier) == "number" and vDef.trainingCostMultiplier > 0 then
			varMult = vDef.trainingCostMultiplier
		end
	end
	local combinedMult = keepMult * varMult
	local out: { [string]: number } = {}
	for currKey, rawAmt in pairs(base.cost or {}) do
		if type(rawAmt) == "number" and rawAmt > 0 then
			out[currKey] = math.max(1, math.round(rawAmt * combinedMult))
		end
	end
	return out
end

function ModifierService.GetCampGuardCapacity(_player: Player, definitionId: string): number
	local def = Config.BUILDINGS[definitionId]
	if def and type(def.guardCapacity) == "number" then
		return def.guardCapacity
	end
	return (Config.CAMP_GUARD and Config.CAMP_GUARD.MAX_GUARDS) or 5
end

function ModifierService.GetCampGuardRadius(_player: Player, _definitionId: string): number
	return (Config.CAMP_GUARD and Config.CAMP_GUARD.GUARD_RADIUS) or 24
end

-- M2.2 / M3.1 Defense Tower stat composition (isolated per tower BuildingVariantId + TowerEngineering + MageTower-only ArcaneEngineering):
-- Damage = round(BaseTowerDamage * clamp(1 + TowerEngineeringSkill + (MageTower ? ArcaneEngineeringSkill : 0) + VariantDamageBonus, 0.5, 4.0))
-- Range = round1(BaseTowerRange * clamp(1 + VariantRangeBonus, 0.5, 2.5))
-- AttackInterval = round3(BaseTowerAttackInterval / clamp(1 + VariantAttackSpeedBonus, 0.5, 3.0))
-- SplashRadius = round1(BaseSplashRadius * clamp(1 + VariantSplashRadiusBonus, 0.5, 2.5))
function ModifierService.GetTowerEffectiveStats(player: Player, definitionId: string, buildingVariantId: string?)
	local def = Config.BUILDINGS[definitionId]
	if not def or def.structureCategory ~= "DefenseStructure" then
		return { damage = 0, range = 0, attackInterval = 1.5, splashRadius = 0, maxTargets = 1, secondaryDamageMultiplier = 0 }
	end
	local m = ModifierService.GetBuildingVariantModifiers(definitionId, buildingVariantId)
	local skillDmgBonus = ModifierService.GetTowerEngineeringSkillBonus(player)
	if definitionId == "MageTower" and Config.SKILLS.ArcaneEngineering then
		local arcaneLv = SkillService.GetLevel(player, "ArcaneEngineering")
		skillDmgBonus += math.clamp(arcaneLv * (Config.SKILLS.ArcaneEngineering.bonusPerLevel or 0.10), 0, 1.0)
	end
	local dmgMult = math.clamp(1 + skillDmgBonus + (m.damageBonus or 0), 0.5, 4.0)
	local rangeMult = math.clamp(1 + (m.rangeBonus or 0), 0.5, 2.5)
	local atkSpdMult = math.clamp(1 + (m.attackSpeedBonus or 0), 0.5, 3.0)
	local splashMult = math.clamp(1 + (m.splashRadiusBonus or 0), 0.5, 2.5)
	local baseDmg = if type(def.towerDamage) == "number" then def.towerDamage else 0
	local baseRange = if type(def.towerRange) == "number" then def.towerRange else 0
	local baseInt = if type(def.towerAttackInterval) == "number" and def.towerAttackInterval > 0 then def.towerAttackInterval else 1.5
	local baseSplash = tonumber(def.splashRadius) or 0
	return {
		damage = if baseDmg > 0 then math.max(1, math.round(baseDmg * dmgMult)) else 0,
		range = if baseRange > 0 then math.max(4, math.round(baseRange * rangeMult * 10) / 10) else 0,
		attackInterval = math.max(0.25, math.round((baseInt / atkSpdMult) * 1000) / 1000),
		splashRadius = if baseSplash > 0 then math.max(1, math.round(baseSplash * splashMult * 10) / 10) else 0,
		maxTargets = math.max(1, math.floor(tonumber(def.maxTargets) or 1)),
		secondaryDamageMultiplier = tonumber(def.secondaryDamageMultiplier) or 0,
	}
end

function ModifierService.GetTowerDamage(player: Player, definitionId: string, buildingVariantId: string?): number
	return ModifierService.GetTowerEffectiveStats(player, definitionId, buildingVariantId).damage
end

function ModifierService.GetTowerRange(player: Player, definitionId: string, buildingVariantId: string?): number
	return ModifierService.GetTowerEffectiveStats(player, definitionId, buildingVariantId).range
end

function ModifierService.GetTowerAttackInterval(player: Player, definitionId: string, buildingVariantId: string?): number
	return ModifierService.GetTowerEffectiveStats(player, definitionId, buildingVariantId).attackInterval
end

function ModifierService.GetTowerCapacity(_player: Player, definitionId: string): number
	local def = Config.BUILDINGS[definitionId]
	return if def and type(def.maxCount) == "number" then def.maxCount else 2
end

-- G6.0 Persistent Player Level bonus (+0.5% base King damage & maxHp per gained level, capped at +25%)
function ModifierService.GetPlayerLevelBonus(player: Player): number
	local cfg = Config.PLAYER_LEVEL
	local maxLv = (cfg and cfg.MAX_LEVEL) or 50
	local perLv = (cfg and cfg.DAMAGE_BONUS_PER_LEVEL) or 0.005
	local cap = (cfg and cfg.MAX_STAT_BONUS) or 0.25
	local lv = if playerLevelProvider then playerLevelProvider(player) else 1
	lv = math.clamp(math.floor(tonumber(lv) or 1), 1, maxLv)
	return math.clamp((lv - 1) * perLv, 0, cap)
end

function ModifierService.GetKingEffectiveStats(player: Player)
	local rngMods = RNGService.GetModifiers(player)
	local lvBonus = ModifierService.GetPlayerLevelBonus(player)
	local baseDmg = Config.KING_COMBAT.DAMAGE
	local baseHp = Config.KING_COMBAT.MAX_HP
	local weaponBonus = math.max(0, (rngMods.kingDamage or baseDmg) - baseDmg)
	local armorHpBonus = math.max(0, (rngMods.kingMaxHp or baseHp) - baseHp)
	local scaledBaseDmg = math.max(1, math.round(baseDmg * (1 + lvBonus)))
	local scaledBaseHp = math.max(10, math.round(baseHp * (1 + lvBonus)))
	return {
		damage = scaledBaseDmg + weaponBonus,
		maxHp = scaledBaseHp + armorHpBonus,
		defense = rngMods.kingDefense or 0,
		attackInterval = math.max(0.25, rngMods.kingAttackInterval or Config.KING_COMBAT.ATTACK_COOLDOWN),
		levelBonus = lvBonus,
	}
end

return ModifierService
