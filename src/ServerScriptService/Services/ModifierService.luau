-- ServerScriptService/Services/ModifierService.luau
-- Unified additive/bounded stat modifier layer (P1 + P2 Passive Gold Economy)
-- Scopes: Global, Worker, Soldier, King, Building, ResourceType, ProductionCamp, Economy

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local RNGService = require(script.Parent.RNGService)
local SkillService = require(script.Parent.SkillService)

local ModifierService = {}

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
	elseif resType == "Stone" then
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
	if resType == "Wood" then
		local base = Config.WORKER.WOOD_GATHER_TIME
		local bonus = math.clamp(
			ModifierService.GetWoodGatherSpeedBonus(player) + ModifierService.GetKingWoodGatherBonus(player) + varBonus + campBonus,
			0,
			2.5
		)
		return math.max(0.6, base / (1 + bonus))
	elseif resType == "Stone" then
		local base = Config.WORKER.STONE_GATHER_TIME
		local bonus = math.clamp(
			ModifierService.GetMiningSpeedBonus(player) + ModifierService.GetKingMiningGatherBonus(player) + varBonus + campBonus,
			0,
			2.5
		)
		return math.max(0.8, base / (1 + bonus))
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
	return math.clamp(lv * perLv + kingBonus, 0, 5.0)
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

-- W4 / G5.1 / G5.3 Military & SoldierVariant modifier hooks (bounded additive King + Variant; no double-stacking)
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

function ModifierService.GetSoldierEffectiveStats(player: Player, unitType: string, soldierVariantId: string?)
	local base = Config.SOLDIER_TYPES[unitType] or Config.SOLDIER_TYPES.Infantry
	local m = getSoldierVariantModifiers(base.id, soldierVariantId)
	local kingDmgBonus = ModifierService.GetKingSoldierDamageBonus(player)
	local dmgMult = math.clamp(1 + kingDmgBonus + (m.damageBonus or 0), 0.5, 3.0)
	local hpMult = math.clamp(1 + (m.healthBonus or 0), 0.5, 3.0)
	local spdMult = math.clamp(1 + (m.moveSpeedBonus or 0), 0.5, 2.5)
	return {
		damage = math.max(1, math.round(base.damage * dmgMult)),
		maxHp = math.max(10, math.round(base.maxHp * hpMult)),
		moveSpeed = math.max(6, math.round(base.moveSpeed * spdMult * 10) / 10),
		range = base.range,
		attackInterval = base.attackInterval,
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

function ModifierService.GetTowerDamage(_player: Player, definitionId: string): number
	local def = Config.BUILDINGS[definitionId]
	return if def and type(def.towerDamage) == "number" then def.towerDamage else 0
end

function ModifierService.GetTowerRange(_player: Player, definitionId: string): number
	local def = Config.BUILDINGS[definitionId]
	return if def and type(def.towerRange) == "number" then def.towerRange else 0
end

function ModifierService.GetTowerAttackInterval(_player: Player, definitionId: string): number
	local def = Config.BUILDINGS[definitionId]
	return if def and type(def.towerAttackInterval) == "number" and def.towerAttackInterval > 0 then def.towerAttackInterval else 1.5
end

function ModifierService.GetTowerCapacity(_player: Player, definitionId: string): number
	local def = Config.BUILDINGS[definitionId]
	return if def and type(def.maxCount) == "number" then def.maxCount else 2
end

return ModifierService
