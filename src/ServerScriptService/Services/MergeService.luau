-- ServerScriptService/Services/MergeService.luau
-- M1 / M2 Data-driven multi-tier Merge coordinator built directly on WorldSessionService & PlayerStateService

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ContentCatalog = require(Shared:WaitForChild("ContentCatalog"))

local EconomyService = require(script.Parent.EconomyService)
local BuildingService = require(script.Parent.BuildingService)
local SkillService = require(script.Parent.SkillService)
local CombatService = require(script.Parent.CombatService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local WorldSessionService = require(script.Parent.WorldSessionService)

local MergeService = {}

export type RequirementItem = {
	id: string,
	label: string,
	current: any,
	target: any,
	met: boolean,
}

local FALLBACK_UNLOCK_LABELS: { [string]: string } = {
	ArcheryRange = "Okçu Eğitim Merkezi",
	ArcherBanner = "Okçu Çekilişi",
	ArcherTowerBanner = "Okçu Kulesi Çekilişi",
	ArcheryDamage = "Okçuluk",
	TowerEngineering = "Kule Mühendisliği",
	Mage = "Büyücü",
	MageAcademy = "Büyücü Akademisi",
	MageTower = "Büyü Kulesi",
	MageBanner = "Büyücü Çekilişi",
	MageTowerBanner = "Büyü Kulesi Çekilişi",
	MagicMastery = "Büyü Ustalığı",
	ArcaneEngineering = "Büyü Mühendisliği",
}

local function collectTierUnlockLabels(tier: any): { string }
	local unlockLabels = {}
	local unlocks = tier and tier.unlocks or {}
	for _, bid in ipairs(unlocks.buildings or {}) do
		local d = Config.BUILDINGS[bid]
		table.insert(unlockLabels, ((d and d.name) or FALLBACK_UNLOCK_LABELS[bid] or bid) .. " (Bina)")
	end
	for _, sid in ipairs(unlocks.soldiers or {}) do
		local d = Config.SOLDIER_TYPES[sid]
		table.insert(unlockLabels, ((d and d.name) or FALLBACK_UNLOCK_LABELS[sid] or sid) .. " (Asker)")
	end
	for _, kid in ipairs(unlocks.skills or {}) do
		local d = Config.SKILLS[kid]
		table.insert(unlockLabels, ((d and d.displayName) or FALLBACK_UNLOCK_LABELS[kid] or kid) .. " (Yetenek)")
	end
	for _, tid in ipairs(unlocks.banners or {}) do
		local d = ContentCatalog.TABLES and ContentCatalog.TABLES[tid]
		table.insert(unlockLabels, ((d and d.displayName) or FALLBACK_UNLOCK_LABELS[tid] or tid) .. " (RNG)")
	end
	return unlockLabels
end

local function evaluateTier(player: Player, tier: any): (boolean, { RequirementItem }, string?)
	local req = tier.requirements or {}
	local items: { RequirementItem } = {}
	local allMet = true
	local firstMissing: string? = nil

	local function addItem(id: string, label: string, cur: any, target: any, met: boolean)
		table.insert(items, { id = id, label = label, current = cur, target = target, met = met })
		if not met then
			allMet = false
			if not firstMissing then
				firstMissing = label
			end
		end
	end

	local curMerge = PlayerStateService.GetMergeCount(player)
	addItem(
		"CurrentMerge",
		string.format("Mevcut Merge = %d", tier.requiredCurrentMerge or 0),
		curMerge,
		tier.requiredCurrentMerge or 0,
		curMerge == (tier.requiredCurrentMerge or 0)
	)

	if type(req.minAge) == "number" then
		local age = PlayerStateService.GetAge(player)
		addItem("Age", string.format("Çağ %d (%d/%d)", req.minAge, age, req.minAge), age, req.minAge, age >= req.minAge)
	end

	if type(req.minHouses) == "number" then
		-- All House variants count toward base House requirement (M2.0 Section 4)
		local houses = BuildingService.GetHouseCount(player)
		addItem("Houses", string.format("En az %d Ev (%d/%d)", req.minHouses, houses, req.minHouses), houses, req.minHouses, houses >= req.minHouses)
	end

	for _, bReq in ipairs(req.requiredBuildings or {}) do
		local cnt = BuildingService.GetBuildingCount(player, bReq.id)
		local bDef = Config.BUILDINGS[bReq.id]
		local bName = if bDef then bDef.name else bReq.id
		local minC = tonumber(bReq.minCount) or 1
		addItem(
			"Building_" .. bReq.id,
			string.format("En az %d %s (%d/%d)", minC, bName, cnt, minC),
			cnt,
			minC,
			cnt >= minC
		)
	end

	for _, sReq in ipairs(req.requiredLivingSoldiers or {}) do
		-- All variants of the base soldier unitType count (M2.0 Section 4)
		local cnt = CombatService.GetLivingSoldierCountByType(player, sReq.unitType)
		local sDef = Config.SOLDIER_TYPES[sReq.unitType]
		local sName = if sDef then sDef.name else sReq.unitType
		local minC = tonumber(sReq.minCount) or 1
		addItem(
			"Soldier_" .. sReq.unitType,
			string.format("En az %d yaşayan %s (%d/%d)", minC, sName, cnt, minC),
			cnt,
			minC,
			cnt >= minC
		)
	end

	for _, skReq in ipairs(req.requiredSkills or {}) do
		local lv = SkillService.GetLevel(player, skReq.id)
		local skDef = Config.SKILLS[skReq.id]
		local skName = if skDef then skDef.displayName else skReq.id
		addItem(
			"Skill_" .. skReq.id,
			string.format("%s Lv.%d (%d/%d)", skName, skReq.minLevel, lv, skReq.minLevel),
			lv,
			skReq.minLevel,
			lv >= skReq.minLevel
		)
	end

	if type(req.minPlacedCamps) == "number" then
		-- Physically placed camps ONLY (pendingPlacement excluded — M1 Section 7)
		local camps = BuildingService.GetPlacedCampCount(player)
		addItem("PlacedCamps", string.format("En az %d Üretim Kampı (%d/%d)", req.minPlacedCamps, camps, req.minPlacedCamps), camps, req.minPlacedCamps, camps >= req.minPlacedCamps)
	end

	for _, cReq in ipairs(req.minPlacedCampsByType or {}) do
		-- Physically placed camps of specific base type ONLY (pendingPlacement excluded — M2.0 Section 4)
		local cnt = BuildingService.GetPlacedCampCountByType(player, cReq.id)
		local cDef = Config.BUILDINGS[cReq.id]
		local cName = if cDef then cDef.name else cReq.id
		local minC = tonumber(cReq.minCount) or 1
		addItem(
			"PlacedCamp_" .. cReq.id,
			string.format("En az %d %s (%d/%d)", minC, cName, cnt, minC),
			cnt,
			minC,
			cnt >= minC
		)
	end

	for _, dReq in ipairs(req.minPlacedDefensesByType or {}) do
		-- Physically placed defense structures ONLY (all variants of base type count; pendingPlacement excluded — M3.0 Section 3)
		local cnt = BuildingService.GetPlacedDefenseCountByType(player, dReq.id)
		local dDef = Config.BUILDINGS[dReq.id]
		local dName = if dDef then dDef.name else dReq.id
		local minC = tonumber(dReq.minCount) or 1
		addItem(
			"PlacedDefense_" .. dReq.id,
			string.format("En az %d %s (%d/%d)", minC, dName, cnt, minC),
			cnt,
			minC,
			cnt >= minC
		)
	end

	if req.enemyCampConquered then
		local conquered = CombatService.GetSummary(player).campConquered == true
		addItem("EnemyCamp", "Haydut Kampı Fethedildi", conquered, true, conquered)
	end

	if type(req.minGold) == "number" then
		-- Qualification threshold only (not separately deducted — M1/M2 Section 4)
		local gold = EconomyService.GetResources(player).Gold or 0
		addItem("Gold", string.format("En az %d Altın (%d/%d)", req.minGold, gold, req.minGold), gold, req.minGold, gold >= req.minGold)
	end

	return allMet, items, firstMissing
end

function MergeService.GetSummary(player: Player)
	local curMerge = PlayerStateService.GetMergeCount(player)
	local nextTier = Config.MERGE_TIERS and Config.MERGE_TIERS[curMerge + 1] or nil
	local meta = PlayerStateService.GetActiveCivilizationMeta(player)
	local isUnknown = PlayerStateService.IsTransitionUnknown(player)
	local isBusy = WorldSessionService.IsTransitionInProgress(player)
	local allowMerge = WorldSessionService.IsMergeAllowed()

	local completedUnlockLabels = {}
	for tIdx = 1, curMerge do
		local tDef = Config.MERGE_TIERS and Config.MERGE_TIERS[tIdx]
		if tDef then
			for _, lbl in ipairs(collectTierUnlockLabels(tDef)) do
				table.insert(completedUnlockLabels, lbl)
			end
		end
	end

	if not nextTier then
		return {
			currentMerge = curMerge,
			nextMerge = nil,
			maxTierReached = true,
			displayName = string.format("Mevcut maksimum Merge seviyesine ulaşıldı (Merge %d · Merge %d henüz aktif değil)", curMerge, curMerge + 1),
			requirements = {},
			allMet = false,
			unlocks = { buildings = {}, soldiers = {}, skills = {}, banners = {} },
			unlockLabels = {},
			completedUnlockLabels = completedUnlockLabels,
			allowMerge = allowMerge,
			canMerge = false,
			isTransitioning = isBusy,
			isUnknown = isUnknown,
			civilizationRunId = meta and meta.civilizationRunId or nil,
		}
	end

	local allMet, reqItems, firstMissing = evaluateTier(player, nextTier)
	local unlockLabels = collectTierUnlockLabels(nextTier)

	return {
		currentMerge = curMerge,
		nextMerge = nextTier.targetMerge,
		maxTierReached = false,
		displayName = nextTier.displayName,
		requirements = reqItems,
		allMet = allMet,
		firstMissing = firstMissing,
		unlocks = nextTier.unlocks,
		unlockLabels = unlockLabels,
		completedUnlockLabels = completedUnlockLabels,
		allowMerge = allowMerge,
		canMerge = (allMet and allowMerge and not isBusy and not isUnknown),
		isTransitioning = isBusy,
		isUnknown = isUnknown,
		civilizationRunId = meta and meta.civilizationRunId or nil,
	}
end

function MergeService.RequestMerge(
	player: Player,
	transitionId: any,
	confirmed: any,
	expectedSourceCivId: any?
): (boolean, string?, any?)
	if not PlayerStateService.IsSessionActive(player) or not PlayerStateService.IsInitialized(player) then
		return false, "Aktif ve başlatılmış oturum gerekli", nil
	end
	if PlayerStateService.IsTransitionUnknown(player) then
		return false, "Önceki geçiş sonucu doğrulanıyor; lütfen yeniden bağlan", { unknown = true }
	end
	if confirmed ~= true then
		return false, "Merge işlemi için açık onay gerekli", nil
	end
	if type(transitionId) ~= "string" or transitionId == "" or #transitionId > 64 then
		return false, "Geçersiz geçiş kimliği (transitionId)", nil
	end
	if not WorldSessionService.IsMergeAllowed() then
		return false, "Merge işlemi üretim ortamında henüz etkinleştirilmedi", nil
	end

	local curMerge = PlayerStateService.GetMergeCount(player)
	local tier = Config.MERGE_TIERS and Config.MERGE_TIERS[curMerge + 1] or nil
	if not tier then
		return false, "Sonraki Merge seviyesi henüz aktif değil (Mevcut: Merge " .. tostring(curMerge) .. ")", nil
	end

	local meta = PlayerStateService.GetActiveCivilizationMeta(player)
	if not meta then
		return false, "Aktif medeniyet kaydı bulunamadı", nil
	end
	-- G5.0 Section 3: expectedSourceCivId is strictly mandatory to prevent stale/cross-civilization Merge confirmations
	if type(expectedSourceCivId) ~= "string" or expectedSourceCivId == "" then
		return false, "Kaynak medeniyet kimliği (expectedSourceCivId) zorunludur", nil
	end
	if expectedSourceCivId ~= meta.civilizationRunId then
		return false, "Eski medeniyete ait Merge onayı geçersiz", nil
	end

	local okPre, _, missingPre = evaluateTier(player, tier)
	if not okPre then
		return false, "Eksik Merge gereksinimi: " .. tostring(missingPre or "Hedefler tamamlanmadı"), nil
	end

	local ok, reason, info = WorldSessionService.ExecuteMergeTransition(
		player,
		transitionId,
		true,
		expectedSourceCivId,
		curMerge,
		tier.permanentUnlockIds or {},
		function()
			-- Re-verify all Merge requirements atomically under player freeze lock (M1 Section 9 Step 7)
			local reOk, _, reMissing = evaluateTier(player, tier)
			if not reOk then
				return false, "Eksik Merge gereksinimi: " .. tostring(reMissing or "Hedefler tamamlanmadı")
			end
			return true, nil
		end
	)
	if ok and type(info) == "table" then
		info.unlocked = tier.permanentUnlockIds
	end
	return ok, reason, info
end

return MergeService
