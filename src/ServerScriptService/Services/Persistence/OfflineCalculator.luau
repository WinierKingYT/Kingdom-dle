-- ServerScriptService/Services/Persistence/OfflineCalculator.luau
-- R2.3-B: Pure offline production gain calculation & duplicate-period guard (exact V0.3/W6 rules preserved).
-- Zero V0.5 offline economy changes, zero DataStore calls, zero mutable state, never requires PlayerStateService.

local OfflineCalculator = {}

function OfflineCalculator.ComputeOfflineGain(
	savedData: any,
	Config: any,
	nowFn: (() -> number)?
): { seconds: number, Wood: number, Stone: number, Food: number }
	local zero = { seconds = 0, Wood = 0, Stone = 0, Food = 0 }
	if type(savedData) ~= "table" then
		return zero
	end

	local civ = if type(savedData.activeCivilization) == "table" then savedData.activeCivilization else savedData
	local savedAt = tonumber(civ.lastSavedAt) or tonumber(savedData.lastSavedAt)
	if not savedAt or type(civ.workers) ~= "table" then
		return zero
	end

	-- W6 Section 16: Never reward the same offline period twice or leak previous civilization offline gains
	local lastRewardedAt = tonumber(civ.lastOfflineRewardedAt) or 0
	if lastRewardedAt >= savedAt and (civ.civilizationRunId == nil or civ.lastOfflineCivRunId == civ.civilizationRunId) then
		return zero
	end

	local now = (nowFn or os.time)()
	local elapsed = math.max(0, now - savedAt)
	if elapsed < 15 then
		return zero
	end

	local capped = math.min(elapsed, Config.OFFLINE.MAX_SECONDS)
	local minutes = capped / 60
	local eff = Config.OFFLINE.EFFICIENCY

	local rngData = (type(savedData.persistentProfile) == "table" and savedData.persistentProfile.rng) or savedData.rng
	local activeVarId = rngData and rngData.activeVariant or "Standard"
	local varDef = Config.RNG.KEEP_VARIANTS[activeVarId] or Config.RNG.KEEP_VARIANTS.Standard
	local prodMult = varDef.modifiers.productionMult or 1.0

	local wood, stone, food = 0, 0, 0
	for _, w in ipairs(civ.workers) do
		local resType = w.assignedResourceType
		if not resType and w.targetResourceId and Config.RESOURCE_NODES[w.targetResourceId] then
			resType = Config.RESOURCE_NODES[w.targetResourceId].resourceType
		end
		if resType then
			local isDepletable = (resType == "Wood" or resType == "Stone")
			if isDepletable and not Config.OFFLINE.ALLOW_DEPLETABLE then
				continue
			end
			local rate = Config.OFFLINE.RATES_PER_MIN[resType] or 0
			local gained = math.floor(minutes * rate * eff * prodMult)
			if resType == "Wood" then
				wood += gained
			elseif resType == "Stone" then
				stone += gained
			elseif resType == "Food" then
				food += gained
			end
		end
	end

	-- Offline Gold is explicitly disabled in W6 (never returned)
	return { seconds = capped, Wood = wood, Stone = stone, Food = food }
end

return OfflineCalculator
