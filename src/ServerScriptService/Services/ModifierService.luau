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

-- Gather time = baseGatherTime / (1 + speedBonus), clamped to safe minimum
function ModifierService.GetWorkerGatherTime(player: Player, resType: string?): number
	if resType == "Wood" then
		local base = Config.WORKER.WOOD_GATHER_TIME
		local bonus = ModifierService.GetWoodGatherSpeedBonus(player)
		local minT = (Config.SKILLS.WoodGatherSpeed and Config.SKILLS.WoodGatherSpeed.minGatherTime) or 0.8
		return math.max(minT, base / (1 + bonus))
	elseif resType == "Stone" then
		local base = Config.WORKER.STONE_GATHER_TIME
		local bonus = ModifierService.GetMiningSpeedBonus(player)
		local minT = (Config.SKILLS.MiningSpeed and Config.SKILLS.MiningSpeed.minGatherTime) or 1.0
		return math.max(minT, base / (1 + bonus))
	end
	return Config.WORKER.FOOD_GATHER_TIME
end

-- Carry capacity = baseAmount + flat additive bonus (never exceeds physical ResourceService remaining)
function ModifierService.GetWorkerCarryCapacity(player: Player, resType: string?): number
	local base = if resType == "Wood"
		then Config.WORKER.WOOD_CARRY_AMOUNT
		elseif resType == "Stone" then Config.WORKER.STONE_CARRY_AMOUNT
		else Config.WORKER.FOOD_CARRY_AMOUNT
	local def = Config.SKILLS.WorkerCarryCapacity
	local bonus = SkillService.GetLevel(player, "WorkerCarryCapacity") * (def and def.bonusPerLevel or 1)
	return base + bonus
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

function ModifierService.GetBuildingPassiveGoldRate(definitionId: string, level: number): number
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
		return rate
	end
	return 0
end

function ModifierService.GetGoldIncomeBonus(player: Player): number
	local def = Config.SKILLS.TaxEfficiency
	local lv = SkillService.GetLevel(player, "TaxEfficiency")
	local perLv = (def and def.bonusPerLevel) or 0.10
	return math.clamp(lv * perLv, 0, 5.0)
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

-- W4 Military & Tower modifier hooks (forward-compatible for Military Skill Tree / Merge / W5)
function ModifierService.GetSoldierDamage(_player: Player, unitType: string): number
	local def = Config.SOLDIER_TYPES[unitType] or Config.SOLDIER_TYPES.Infantry
	return def.damage
end

function ModifierService.GetSoldierMaxHealth(_player: Player, unitType: string): number
	local def = Config.SOLDIER_TYPES[unitType] or Config.SOLDIER_TYPES.Infantry
	return def.maxHp
end

function ModifierService.GetSoldierMoveSpeed(_player: Player, unitType: string): number
	local def = Config.SOLDIER_TYPES[unitType] or Config.SOLDIER_TYPES.Infantry
	return def.moveSpeed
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
