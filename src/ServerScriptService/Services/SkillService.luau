-- ServerScriptService/Services/SkillService.luau
-- Server-authoritative Civilization Skill Tree (data-driven categories, order, prerequisites, costs)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local EconomyService = require(script.Parent.EconomyService)

local SkillService = {}

local playerSkills: { [number]: { [string]: number } } = {}
local mergeCountProvider: ((Player) -> number)? = nil
local ageProvider: ((Player) -> number)? = nil
local onSkillUpgradedCallback: ((Player, string, number) -> ())? = nil

function SkillService.SetMergeCountProvider(fn: ((Player) -> number)?)
	mergeCountProvider = fn
end

function SkillService.SetAgeProvider(fn: ((Player) -> number)?)
	ageProvider = fn
end

function SkillService.SetOnSkillUpgraded(fn: ((Player, string, number) -> ())?)
	onSkillUpgradedCallback = fn
end

local function checkUnlockRequirements(player: Player, def: any): (boolean, string?)
	local req = def and def.unlockRequirements
	if type(req) ~= "table" then
		return true, nil
	end
	if type(req.minAge) == "number" and req.minAge > 1 then
		local curAge = if ageProvider then ageProvider(player) else 1
		if curAge < req.minAge then
			return false, string.format("Çağ %d gerekli (Mevcut: Çağ %d)", req.minAge, curAge)
		end
	end
	if type(req.minMerge) == "number" and req.minMerge > 0 then
		local mergeCount = if mergeCountProvider then mergeCountProvider(player) else 0
		if mergeCount < req.minMerge then
			return false, string.format("Merge %d gerekli (Mevcut: %d)", req.minMerge, mergeCount)
		end
	end
	return true, nil
end

local RESOURCE_LABELS = {
	Wood = "Odun",
	Stone = "Taş",
	Food = "Gıda",
	Gold = "Altın",
	IronOre = "Demir Cevheri",
	Iron = "Demir",
}
local RESOURCE_ORDER = Config.CURRENCIES or { "Wood", "Stone", "Food", "Gold", "IronOre", "Iron" }

local function formatCostText(cost: { [string]: number }): string
	local parts = {}
	for _, key in ipairs(RESOURCE_ORDER) do
		local amt = cost[key]
		if type(amt) == "number" and amt > 0 then
			table.insert(parts, string.format("%d %s", amt, RESOURCE_LABELS[key] or key))
		end
	end
	return table.concat(parts, ", ")
end

local function checkPrerequisites(levels: { [string]: number }, def: any): (boolean, string?)
	local missing = {}
	for _, pre in ipairs(def.prerequisites or {}) do
		local preId: string
		local reqLevel: number
		if type(pre) == "table" then
			preId = pre.id
			reqLevel = tonumber(pre.minLevel) or 1
		else
			preId = tostring(pre)
			reqLevel = 1
		end
		if (levels[preId] or 0) < reqLevel then
			local preDef = Config.SKILLS[preId]
			local name = if preDef then preDef.displayName else preId
			table.insert(missing, string.format("%s Lv.%d", name, reqLevel))
		end
	end
	if #missing > 0 then
		return false, table.concat(missing, ", ")
	end
	return true, nil
end

local function formatBonusValue(def: any, lv: number): string
	local bd = def.bonusDisplay
	if type(bd) ~= "table" then
		return string.format("Lv.%d", lv)
	end
	if bd.kind == "percent" then
		local pct = math.round(lv * (def.bonusPerLevel or 0) * 100)
		local lbl = bd.label or ""
		if lbl ~= "" then
			return string.format("+%%%d %s", pct, lbl)
		end
		return string.format("+%%%d", pct)
	elseif bd.kind == "flat" then
		local val = lv * (def.bonusPerLevel or 0)
		local lbl = bd.label or ""
		if lbl ~= "" then
			return string.format("+%d %s", val, lbl)
		end
		return string.format("+%d", val)
	elseif bd.kind == "table" and type(def.capacityTable) == "table" then
		local val = def.capacityTable[lv]
		return string.format("%s%s%s", bd.prefix or "", tostring(val or 0), bd.suffix or "")
	elseif bd.kind == "unlock" then
		return if lv >= 1 then (bd.unlockedText or "Açık") else (bd.lockedText or "Kapalı")
	end
	return string.format("Lv.%d", lv)
end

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

function SkillService.GetCost(skillId: string, nextLevel: number): { [string]: number }?
	local def = Config.SKILLS[skillId]
	if not def or type(nextLevel) ~= "number" or nextLevel ~= math.floor(nextLevel) or nextLevel < 1 or nextLevel > def.maxLevel then
		return nil
	end
	if type(def.costTable) == "table" and type(def.costTable[nextLevel]) == "table" then
		local out: { [string]: number } = {}
		for k, v in pairs(def.costTable[nextLevel]) do
			if type(v) == "number" and v > 0 then
				out[k] = v
			end
		end
		return out
	end
	local base = def.costPerLevel
	if type(base) ~= "table" then
		return nil
	end
	local out: { [string]: number } = {}
	for k, v in pairs(base) do
		if type(v) == "number" and v > 0 then
			out[k] = v * nextLevel
		end
	end
	return out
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

	local unlockOk, unlockReason = checkUnlockRequirements(player, def)
	if not unlockOk then
		return false, unlockReason, curLevel
	end

	local prereqOk, missingText = checkPrerequisites(levels, def)
	if not prereqOk then
		return false, "Ön koşul gerekli: " .. (missingText or ""), curLevel
	end

	local nextLevel = curLevel + 1
	local cost = SkillService.GetCost(skillId, nextLevel)
	if not cost then
		return false, "Maliyet hesaplanamadı", curLevel
	end

	-- Atomic spend & level increment (no yield between check and commit — P1-T07)
	if not EconomyService.TrySpend(player, cost) then
		return false, string.format("Yetersiz kaynak (%s)", formatCostText(cost)), curLevel
	end

	levels[skillId] = nextLevel
	if onSkillUpgradedCallback then
		onSkillUpgradedCallback(player, skillId, nextLevel)
	end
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
	local levels = playerSkills[player.UserId] or {}
	local catRank: { [string]: number } = {}
	for idx, cat in ipairs(Config.SKILL_CATEGORIES or {}) do
		catRank[cat] = idx
	end

	local defs = {}
	for _, def in pairs(Config.SKILLS) do
		table.insert(defs, def)
	end
	table.sort(defs, function(a, b)
		local ra = catRank[a.category] or 999
		local rb = catRank[b.category] or 999
		if ra ~= rb then
			return ra < rb
		end
		local oa = tonumber(a.order) or 999
		local ob = tonumber(b.order) or 999
		if oa ~= ob then
			return oa < ob
		end
		return a.id < b.id
	end)

	local catLabels = Config.SKILL_CATEGORY_LABELS or {}
	local out = {}
	for _, def in ipairs(defs) do
		local lv = levels[def.id] or 0
		local nextCost = if lv < def.maxLevel then SkillService.GetCost(def.id, lv + 1) else nil
		local prereqOk, missingText = checkPrerequisites(levels, def)
		local unlockOk, unlockReason = checkUnlockRequirements(player, def)
		table.insert(out, {
			id = def.id,
			category = def.category,
			categoryLabel = catLabels[def.category] or def.category,
			order = def.order or 999,
			displayName = def.displayName,
			description = def.description,
			level = lv,
			maxLevel = def.maxLevel,
			currentBonus = formatBonusValue(def, lv),
			nextBonus = if lv < def.maxLevel then formatBonusValue(def, lv + 1) else "MAKS",
			nextCost = nextCost,
			prerequisitesMet = prereqOk and unlockOk,
			prerequisiteText = if not unlockOk then unlockReason else missingText,
			unlockMet = unlockOk,
			unlockReason = unlockReason,
			unlockRequirements = def.unlockRequirements,
		})
	end
	return out
end

return SkillService
