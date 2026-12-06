-- ServerScriptService/Services/SkillService.luau
-- Server-authoritative Civilization Skill Tree (P1: WoodGatherSpeed, WorkerCarryCapacity, HouseCapacity)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local EconomyService = require(script.Parent.EconomyService)

local SkillService = {}

local playerSkills: { [number]: { [string]: number } } = {}

function SkillService.InitPlayer(player: Player, savedSkills: { [string]: any }?)
	local levels: { [string]: number } = {}
	for skillId, def in pairs(Config.SKILLS) do
		local raw = if type(savedSkills) == "table" then tonumber(savedSkills[skillId]) else nil
		levels[skillId] = math.clamp(math.floor(raw or 0), 0, def.maxLevel)
	end
	playerSkills[player.UserId] = levels
end

function SkillService.CleanupPlayer(player: Player)
	playerSkills[player.UserId] = nil
end

function SkillService.GetLevel(player: Player, skillId: string): number
	local levels = playerSkills[player.UserId]
	return if levels and levels[skillId] then levels[skillId] else 0
end

function SkillService.GetCost(skillId: string, nextLevel: number): { Wood: number, Stone: number, Food: number }?
	local def = Config.SKILLS[skillId]
	if not def or nextLevel < 1 or nextLevel > def.maxLevel then
		return nil
	end
	local base = def.costPerLevel
	return {
		Wood = (base.Wood or 0) * nextLevel,
		Stone = (base.Stone or 0) * nextLevel,
		Food = (base.Food or 0) * nextLevel,
	}
end

function SkillService.TryUpgrade(player: Player, skillId: any): (boolean, string?, number?)
	if type(skillId) ~= "string" then
		return false, "Geçersiz yetenek kimliği", nil
	end
	local def = Config.SKILLS[skillId]
	if not def then
		return false, "Bilinmeyen yetenek", nil
	end
	local levels = playerSkills[player.UserId]
	if not levels then
		return false, "Oyuncu yetenek verisi bulunamadı", nil
	end

	local curLevel = levels[skillId] or 0
	if curLevel >= def.maxLevel then
		return false, "Yetenek zaten maksimum seviyede", curLevel
	end

	-- Check prerequisites
	for _, preId in ipairs(def.prerequisites or {}) do
		if (levels[preId] or 0) < 1 then
			return false, "Ön koşul yetenek açılmamış", curLevel
		end
	end

	local nextLevel = curLevel + 1
	local cost = SkillService.GetCost(skillId, nextLevel)
	if not cost then
		return false, "Maliyet hesaplanamadı", curLevel
	end

	-- Atomic spend & level increment (no yield between check and commit — P1-T07)
	if not EconomyService.TrySpend(player, cost) then
		return false, string.format("Yetersiz kaynak (%d Odun, %d Taş)", cost.Wood, cost.Stone), curLevel
	end

	levels[skillId] = nextLevel
	return true, nil, nextLevel
end

function SkillService.Serialize(player: Player): { [string]: number }
	local out: { [string]: number } = {}
	for k, v in pairs(playerSkills[player.UserId] or {}) do
		out[k] = v
	end
	return out
end

function SkillService.GetSummary(player: Player)
	local out = {}
	local order = { "WoodGatherSpeed", "WorkerCarryCapacity", "HouseCapacity" }
	for _, skillId in ipairs(order) do
		local def = Config.SKILLS[skillId]
		if def then
			local lv = SkillService.GetLevel(player, skillId)
			local nextCost = if lv < def.maxLevel then SkillService.GetCost(skillId, lv + 1) else nil
			local curText, nextText = "", ""
			if skillId == "WoodGatherSpeed" then
				curText = string.format("+%%%d Odun Hızı", math.round(lv * def.bonusPerLevel * 100))
				nextText = if lv < def.maxLevel then string.format("+%%%d Odun Hızı", math.round((lv + 1) * def.bonusPerLevel * 100)) else "MAKS"
			elseif skillId == "WorkerCarryCapacity" then
				curText = string.format("+%d Taşıma", lv * def.bonusPerLevel)
				nextText = if lv < def.maxLevel then string.format("+%d Taşıma", (lv + 1) * def.bonusPerLevel) else "MAKS"
			elseif skillId == "HouseCapacity" then
				curText = string.format("Maks %d Ev", def.capacityTable[lv] or 3)
				nextText = if lv < def.maxLevel then string.format("Maks %d Ev", def.capacityTable[lv + 1] or 12) else "MAKS"
			end
			table.insert(out, {
				id = skillId,
				category = def.category,
				displayName = def.displayName,
				description = def.description,
				level = lv,
				maxLevel = def.maxLevel,
				currentBonus = curText,
				nextBonus = nextText,
				nextCost = nextCost,
			})
		end
	end
	return out
end

return SkillService
