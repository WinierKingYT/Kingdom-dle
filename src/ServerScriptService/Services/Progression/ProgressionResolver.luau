-- ServerScriptService/Services/Progression/ProgressionResolver.luau
-- R4 (Tasks A, B, C): Shared V0.5 Progression, Access, Keep Upgrade & Capacity Resolver.
-- Pure standalone module: zero require(), zero DataStore calls, zero mutable state.
-- CRITICAL (Task A / A05): Legacy civilization `age`, `v03Age`, `minAge`, and client-forged unlock fields
-- are STRICTLY IGNORED. Access is determined solely from authoritative Merge, Keep level, Skill Tree,
-- and approved legacyEntitlements.

local ProgressionResolver = {}

local NORMAL_RESOURCES = { "Wood", "Stone", "Food", "Gold", "Iron" }

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and math.abs(v) ~= math.huge
end

local function sanitizeNonNegInt(v: any, defaultVal: number): number
	if not isFiniteNumber(v) or v < 0 then
		return defaultVal
	end
	return math.floor(v)
end

local function sanitizePosInt(v: any, defaultVal: number): number
	if not isFiniteNumber(v) or v < 1 then
		return defaultVal
	end
	return math.floor(v)
end

local function deepCopy(val: any): any
	if type(val) ~= "table" then
		return val
	end
	local out = {}
	for k, v in pairs(val) do
		out[deepCopy(k)] = deepCopy(v)
	end
	return out
end

-- Extracts authoritative server-side progression snapshot from a Schema v8 record (or compatible state table).
-- Deliberately ignores any `age`, `v03Age`, `forgedUnlock`, `clientAllowed` fields!
local function readAuthoritativeState(state: any): {
	mergeCount: number,
	keepLevel: number,
	skillTree: { [string]: number },
	resources: { [string]: number },
	constructionJobs: { any },
	buildings: { any },
	ironAccessFromAge3: boolean,
}
	local profile = if type(state) == "table" and type(state.profile) == "table" then state.profile else {}
	local kingdom = if type(state) == "table" and type(state.kingdom) == "table" then state.kingdom else {}
	local legEnt = if type(profile.legacyEntitlements) == "table" then profile.legacyEntitlements else {}

	local mergeCount = sanitizeNonNegInt(profile.mergeCount, 0)
	local keepLevel = sanitizePosInt(kingdom.keepLevel, 1)
	local skillTree = if type(kingdom.skillTree) == "table" then kingdom.skillTree else {}
	local rawRes = if type(kingdom.resources) == "table" then kingdom.resources else {}
	local res: { [string]: number } = {}
	for _, r in ipairs(NORMAL_RESOURCES) do
		res[r] = if isFiniteNumber(rawRes[r]) and rawRes[r] >= 0 then rawRes[r] else 0
	end

	return {
		mergeCount = mergeCount,
		keepLevel = keepLevel,
		skillTree = skillTree,
		resources = res,
		constructionJobs = if type(kingdom.constructionJobs) == "table" then kingdom.constructionJobs else {},
		buildings = if type(kingdom.buildings) == "table" then kingdom.buildings else {},
		ironAccessFromAge3 = legEnt.ironAccessFromAge3 == true,
	}
end

function ProgressionResolver.GetKeepLevelCap(mergeCount: number, cfg: any): number
	local maxM = tonumber(cfg.MAX_MERGE) or 3
	local clamped = math.clamp(sanitizeNonNegInt(mergeCount, 0), 0, maxM)
	local tier = cfg.MERGE_TIERS and cfg.MERGE_TIERS[clamped]
	return if tier and isFiniteNumber(tier.keepLevelCap) then tier.keepLevelCap else 5
end

function ProgressionResolver.HasIronAccess(state: any, cfg: any): (boolean, boolean)
	local s = readAuthoritativeState(state)
	local maxM = tonumber(cfg.MAX_MERGE) or 3
	local tier = cfg.MERGE_TIERS and cfg.MERGE_TIERS[math.clamp(s.mergeCount, 0, maxM)]
	if tier and tier.ironAccess == true then
		return true, false
	end
	if s.ironAccessFromAge3 == true then
		return true, true -- Approved U02 #2 legacy entitlement
	end
	return false, false
end

function ProgressionResolver.ValidateBuildingLevelAgainstKeep(targetLevel: number, keepLevel: number): (boolean, string?)
	if not isFiniteNumber(targetLevel) or targetLevel < 1 or math.floor(targetLevel) ~= targetLevel then
		return false, "InvalidTargetLevel: hedef seviye pozitif tam sayı olmalı"
	end
	local kLv = sanitizePosInt(keepLevel, 1)
	if targetLevel > kLv then
		return false, string.format("ExceedsKeepLevel: bina/sur seviyesi (%d) Kale seviyesini (%d) aşamaz", targetLevel, kLv)
	end
	return true, nil
end

function ProgressionResolver.ValidateKeepImmutability(action: string, buildingDefId: string): (boolean, string?)
	if buildingDefId == "Keep" and (action == "Demolish" or action == "Move" or action == "Lose") then
		return false, "KeepImmutableProtected: Kale yıkılamaz, taşınamaz veya kaybedilemez"
	end
	return true, nil
end

function ProgressionResolver.ResolveCapacities(state: any, cfg: any): {
	mergeCount: number,
	keepLevel: number,
	keepLevelCap: number,
	maxBuildingLevel: number,
	maxWallLevel: number,
	buildingCountCap: number,
	territoryCap: number,
	specialBuildingCap: number,
	plotMaxSize: number,
	constructionSlotCap: number,
	ironUnlocked: boolean,
	usedLegacyIronEntitlement: boolean,
	unlockedClasses: { string },
	provisional: boolean,
}
	local s = readAuthoritativeState(state)
	local maxM = tonumber(cfg.MAX_MERGE) or 3
	local clampedM = math.clamp(s.mergeCount, 0, maxM)
	local tier = cfg.MERGE_TIERS[clampedM] or cfg.MERGE_TIERS[0]
	local keepCap = ProgressionResolver.GetKeepLevelCap(s.mergeCount, cfg)
	local clampedKeep = math.clamp(s.keepLevel, 1, #cfg.KEEP_LEVELS)
	local keepDef = cfg.KEEP_LEVELS[clampedKeep] or cfg.KEEP_LEVELS[1]

	-- Skill Tree capacity hooks (R5-R9 integration points)
	local extraBuildingCap = sanitizeNonNegInt(s.skillTree.BuildingCapacity, 0) * 2
	local extraTerritoryCap = sanitizeNonNegInt(s.skillTree.TerritoryCapacity, 0)
	local extraSpecialCap = sanitizeNonNegInt(s.skillTree.SpecialBuildingCapacity, 0)
	local extraSlots = sanitizeNonNegInt(s.skillTree.ExtraConstructionSlot, 0)

	local ironOk, usedLegacy = ProgressionResolver.HasIronAccess(state, cfg)

	return {
		mergeCount = s.mergeCount,
		keepLevel = s.keepLevel,
		keepLevelCap = keepCap,
		maxBuildingLevel = s.keepLevel,
		maxWallLevel = s.keepLevel,
		buildingCountCap = (keepDef.buildingCountCapBase or 8) + extraBuildingCap,
		territoryCap = (keepDef.territoryCapBase or 1) + extraTerritoryCap,
		specialBuildingCap = (keepDef.specialBuildingCapBase or 0) + extraSpecialCap,
		plotMaxSize = math.min(tier.plotMaxSize or 14, keepDef.plotMaxSize or 12),
		constructionSlotCap = (tier.constructionSlots or 1) + extraSlots,
		ironUnlocked = ironOk,
		usedLegacyIronEntitlement = usedLegacy,
		unlockedClasses = deepCopy(tier.unlockedClasses or { "Infantry" }),
		provisional = cfg.PROVISIONAL_UNAPPROVED == true,
	}
end

function ProgressionResolver.GetNextProgressionGoal(state: any, cfg: any): {
	kind: string,
	targetLevel: number?,
	targetMerge: number?,
	description: string,
}
	local s = readAuthoritativeState(state)
	local maxM = tonumber(cfg.MAX_MERGE) or 3
	local keepCap = ProgressionResolver.GetKeepLevelCap(s.mergeCount, cfg)

	if s.keepLevel < keepCap then
		return {
			kind = "UpgradeKeep",
			targetLevel = s.keepLevel + 1,
			targetMerge = nil,
			description = string.format("Kaleyi Lv.%d seviyesine yükselt (Tavan: Lv.%d)", s.keepLevel + 1, keepCap),
		}
	end
	if s.mergeCount < maxM then
		return {
			kind = "Merge",
			targetLevel = nil,
			targetMerge = s.mergeCount + 1,
			description = string.format("Merge %d gerçekleştirerek yeni Kale tavanını ve içeriği aç", s.mergeCount + 1),
		}
	end
	return {
		kind = "MaxTierReached",
		targetLevel = nil,
		targetMerge = nil,
		description = string.format("Maksimum Merge (%d) ve Kale tavanına (Lv.%d) ulaşıldı", maxM, keepCap),
	}
end

-- Unified content access resolver (A05): NEVER reads legacy Age or client-forged fields.
function ProgressionResolver.EvaluateAccess(state: any, contentId: string, cfg: any): {
	allowed: boolean,
	lockReason: string?,
	requirements: { { id: string, current: any, target: any, met: boolean } },
	cost: { [string]: number }?,
	levelCap: number,
	capacityCap: number?,
	nextGoal: any,
	usedLegacyEntitlement: boolean,
}
	local s = readAuthoritativeState(state)
	local caps = ProgressionResolver.ResolveCapacities(state, cfg)
	local nextGoal = ProgressionResolver.GetNextProgressionGoal(state, cfg)

	if type(contentId) ~= "string" or contentId == "" then
		return {
			allowed = false,
			lockReason = "InvalidContentId: geçersiz içerik kimliği",
			requirements = {},
			cost = nil,
			levelCap = caps.keepLevel,
			capacityCap = nil,
			nextGoal = nextGoal,
			usedLegacyEntitlement = false,
		}
	end

	local def = cfg.CONTENT_ACCESS and cfg.CONTENT_ACCESS[contentId]
	if type(def) ~= "table" then
		return {
			allowed = false,
			lockReason = "UnknownContentId: katalogda bulunmayan içerik '" .. contentId .. "'",
			requirements = {},
			cost = nil,
			levelCap = caps.keepLevel,
			capacityCap = nil,
			nextGoal = nextGoal,
			usedLegacyEntitlement = false,
		}
	end

	local reqs = {}
	local allowed = true
	local lockReason: string? = nil
	local usedLegacy = false

	local minMerge = sanitizeNonNegInt(def.minMerge, 0)
	local mergeMet = s.mergeCount >= minMerge
	if not mergeMet and def.allowLegacyIronEntitlement == true and s.ironAccessFromAge3 == true then
		mergeMet = true
		usedLegacy = true
	end
	table.insert(reqs, { id = "Merge", current = s.mergeCount, target = minMerge, met = mergeMet })
	if not mergeMet then
		allowed = false
		lockReason = string.format("Merge %d gerekli (Mevcut: Merge %d)", minMerge, s.mergeCount)
	end

	local minKeep = sanitizePosInt(def.minKeepLevel, 1)
	local keepMet = s.keepLevel >= minKeep
	table.insert(reqs, { id = "KeepLevel", current = s.keepLevel, target = minKeep, met = keepMet })
	if not keepMet then
		allowed = false
		if not lockReason then
			lockReason = string.format("Kale Lv.%d gerekli (Mevcut: Lv.%d)", minKeep, s.keepLevel)
		end
	end

	local levelCap = if contentId == "Keep" then caps.keepLevelCap else caps.maxBuildingLevel
	local capacityCap: number? = if def.category == "Building" then caps.buildingCountCap else nil

	return {
		allowed = allowed,
		lockReason = lockReason,
		requirements = reqs,
		cost = nil,
		levelCap = levelCap,
		capacityCap = capacityCap,
		nextGoal = nextGoal,
		usedLegacyEntitlement = usedLegacy,
	}
end

local function countActiveConstructionJobs(jobs: { any }): (number, boolean)
	local activeCount = 0
	local hasActiveKeepJob = false
	for _, j in ipairs(jobs) do
		if type(j) == "table" and (j.status == "Queued" or j.status == "Building" or j.status == "Recoverable") then
			activeCount += 1
			if j.jobType == "KeepUpgrade" then
				hasActiveKeepJob = true
			end
		end
	end
	return activeCount, hasActiveKeepJob
end

-- Evaluates Keep upgrade eligibility from authoritative state (Task C)
function ProgressionResolver.EvaluateKeepUpgrade(state: any, cfg: any): {
	canUpgrade: boolean,
	currentLevel: number,
	targetLevel: number?,
	keepLevelCap: number,
	cost: { [string]: number }?,
	baseWorkSeconds: number,
	lockReason: string?,
	requirements: { { id: string, current: any, target: any, met: boolean } },
	provisional: boolean,
}
	local s = readAuthoritativeState(state)
	local caps = ProgressionResolver.ResolveCapacities(state, cfg)
	local keepCap = caps.keepLevelCap
	local reqs = {}

	if s.keepLevel >= keepCap then
		local maxM = tonumber(cfg.MAX_MERGE) or 3
		local reason = if s.mergeCount < maxM
			then string.format("KeepLevelCapReached: Kale tavanına (Lv.%d) ulaşıldı; önce Merge %d gerekli", keepCap, s.mergeCount + 1)
			else string.format("KeepMaxLevelReached: maksimum Kale seviyesine (Lv.%d) ulaşıldı", keepCap)
		table.insert(reqs, { id = "KeepCap", current = s.keepLevel, target = keepCap, met = false })
		return {
			canUpgrade = false,
			currentLevel = s.keepLevel,
			targetLevel = nil,
			keepLevelCap = keepCap,
			cost = nil,
			baseWorkSeconds = 0,
			lockReason = reason,
			requirements = reqs,
			provisional = cfg.PROVISIONAL_UNAPPROVED == true,
		}
	end

	local targetLv = s.keepLevel + 1
	local lvDef = cfg.KEEP_LEVELS and cfg.KEEP_LEVELS[targetLv]
	if type(lvDef) ~= "table" or type(lvDef.cost) ~= "table" then
		return {
			canUpgrade = false,
			currentLevel = s.keepLevel,
			targetLevel = targetLv,
			keepLevelCap = keepCap,
			cost = nil,
			baseWorkSeconds = 0,
			lockReason = "MissingKeepLevelConfig: hedef Kale seviyesi tanımlı değil",
			requirements = reqs,
			provisional = cfg.PROVISIONAL_UNAPPROVED == true,
		}
	end

	local canUp = true
	local lockReason: string? = nil

	local activeJobs, hasKeepJob = countActiveConstructionJobs(s.constructionJobs)
	local noKeepJobMet = not hasKeepJob
	table.insert(reqs, { id = "NoActiveKeepJob", current = hasKeepJob, target = false, met = noKeepJobMet })
	if not noKeepJobMet then
		canUp = false
		lockReason = "KeepUpgradeAlreadyInProgress: devam eden bir Kale yükseltme işi zaten var"
	end

	local slotMet = activeJobs < caps.constructionSlotCap
	table.insert(reqs, { id = "ConstructionSlot", current = activeJobs, target = caps.constructionSlotCap, met = slotMet })
	if not slotMet then
		canUp = false
		if not lockReason then
			lockReason = string.format("ConstructionSlotFull: inşaat slotu dolu (%d/%d)", activeJobs, caps.constructionSlotCap)
		end
	end

	-- Verify Iron access if target Keep level costs Iron
	if isFiniteNumber(lvDef.cost.Iron) and lvDef.cost.Iron > 0 and not caps.ironUnlocked then
		canUp = false
		table.insert(reqs, { id = "IronAccess", current = false, target = true, met = false })
		if not lockReason then
			lockReason = "IronAccessRequired: Demir erişimi gerekli (Merge 1)"
		end
	end

	-- Check all resource costs
	for _, resId in ipairs(NORMAL_RESOURCES) do
		local need = lvDef.cost[resId]
		if isFiniteNumber(need) and need > 0 then
			local have = s.resources[resId] or 0
			local met = have >= need
			table.insert(reqs, { id = "Cost_" .. resId, current = have, target = need, met = met })
			if not met then
				canUp = false
				if not lockReason then
					lockReason = string.format("InsufficientResource: yetersiz %s (%d/%d)", resId, math.floor(have), need)
				end
			end
		end
	end

	return {
		canUpgrade = canUp,
		currentLevel = s.keepLevel,
		targetLevel = targetLv,
		keepLevelCap = keepCap,
		cost = deepCopy(lvDef.cost),
		baseWorkSeconds = lvDef.baseWorkSeconds or 0,
		lockReason = lockReason,
		requirements = reqs,
		provisional = cfg.PROVISIONAL_UNAPPROVED == true,
	}
end

-- R6-compatible construction job factory for Keep upgrades (Task C)
function ProgressionResolver.BuildKeepUpgradeJobRequest(state: any, opId: string, now: number, cfg: any): (any?, string?)
	local eval = ProgressionResolver.EvaluateKeepUpgrade(state, cfg)
	if not eval.canUpgrade or not eval.targetLevel or not eval.cost then
		return nil, eval.lockReason or "KeepUpgradeNotAllowed"
	end
	local s = readAuthoritativeState(state)
	local keepBuildingId = "Keep_1"
	for _, b in ipairs(s.buildings) do
		if type(b) == "table" and b.definitionId == "Keep" and type(b.buildingId) == "string" and b.buildingId ~= "" then
			keepBuildingId = b.buildingId
			break
		end
	end
	return {
		jobId = "KeepJob:" .. opId,
		jobType = "KeepUpgrade",
		buildingId = keepBuildingId,
		targetLevel = eval.targetLevel,
		baseWorkSeconds = eval.baseWorkSeconds,
		remainingWork = eval.baseWorkSeconds,
		paidCost = deepCopy(eval.cost),
		status = "Queued",
		createdAt = now,
		completionId = "Complete:" .. opId,
	}, nil
end

return ProgressionResolver
