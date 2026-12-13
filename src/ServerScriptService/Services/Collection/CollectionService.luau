-- ServerScriptService/Services/Collection/CollectionService.luau
-- R8 (A20–A22): V0.5 Races, 6-Rarity 4-Stage Collection Progression, Atomic Shard Unlock/Upgrade,
-- Duplicate -> Stage/Shard Conversion (with R5 Shard Cap & Pending Overflow), Free Safe-Village Race Swap,
-- Independent Active King Selection, and Versioned One-Time Collection Set Claims.
-- Pure standalone module: zero require(), zero direct DataStoreService/MarketplaceService bindings,
-- NEVER imported by active Schema v7 runtime services until v8 activation gate.

local CollectionService = {}

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and math.abs(v) ~= math.huge
end

local function isNonNegInt(v: any): boolean
	return isFiniteNumber(v) and v >= 0 and math.floor(v) == v
end

local function isPosInt(v: any): boolean
	return isFiniteNumber(v) and v >= 1 and math.floor(v) == v
end

local function isNonNegNum(v: any): boolean
	return isFiniteNumber(v) and v >= 0
end

local function deepCopy(val: any, seen: { [any]: any }?): any
	if type(val) ~= "table" then
		return val
	end
	local visited = seen or {}
	if visited[val] ~= nil then
		return visited[val]
	end
	local out = {}
	visited[val] = out
	for k, v in pairs(val) do
		out[deepCopy(k, visited)] = deepCopy(v, visited)
	end
	return out
end

local function getPlayerKey(userId: number): string
	return "player_" .. tostring(userId)
end

local function validateFenceRequest(req: any): (boolean, string?)
	if type(req) ~= "table" then
		return false, "InvalidRequest"
	end
	if type(req.operationId) ~= "string" or req.operationId == "" or #req.operationId > 128 then
		return false, "InvalidOperationId"
	end
	if not isPosInt(req.userId) then
		return false, "InvalidUserId"
	end
	if type(req.expectedSessionId) ~= "string" or req.expectedSessionId == "" then
		return false, "MissingFenceSessionId"
	end
	if not isNonNegInt(req.expectedRevision) then
		return false, "MissingFenceRevision"
	end
	if not isPosInt(req.expectedGeneration) then
		return false, "MissingFenceGeneration"
	end
	if not isNonNegNum(req.now) then
		return false, "MissingFenceTimestamp"
	end
	return true, nil
end

local function validateSessionOwnership(oldData: any, req: { [string]: any }): (boolean, string?)
	if type(oldData) ~= "table" or oldData.schemaVersion ~= 8 then
		return false, "SchemaVersionMismatch"
	end
	if type(oldData.profile) ~= "table" or type(oldData.kingdom) ~= "table" or type(oldData.operations) ~= "table" then
		return false, "CorruptV8Record"
	end
	local fence = oldData.operations.sessionFence
	if type(fence) ~= "table" or type(fence.sessionId) ~= "string" or fence.sessionId ~= req.expectedSessionId then
		return false, "SessionFenceMismatch"
	end
	if not isFiniteNumber(fence.sessionLockExpiresAt) or fence.sessionLockExpiresAt <= 0 or req.now > fence.sessionLockExpiresAt then
		return false, "SessionLockExpired"
	end
	return true, nil
end

local function validateRevisionAndGeneration(oldData: any, req: { [string]: any }): (boolean, string?)
	if (tonumber(oldData.kingdom.generation) or 0) ~= req.expectedGeneration then
		return false, "GenerationMismatch"
	end
	if (tonumber(oldData.operations.saveRevision) or 0) ~= req.expectedRevision then
		return false, "RevisionMismatch"
	end
	return true, nil
end

local function findReceiptAcrossLedgers(op: any, opId: string): (string?, any?)
	for _, mapName in ipairs({ "rewardReceipts", "duelReceipts", "purchaseReceipts" }) do
		if type(op[mapName]) == "table" and op[mapName][opId] ~= nil then
			return mapName, op[mapName][opId]
		end
	end
	return nil, nil
end

-- ============================================================================
-- Read-Only Queries: Ownership, Stage Bonuses (Cap-Enforced) & Legacy Keep Mapping
-- ============================================================================

-- Returns stage 1..4 if owned, or 0 if not owned. Unknown legacy IDs are preserved in storage but NOT activated!
function CollectionService.GetOwnedStage(record: any, itemId: string, catalog: any?): number
	if type(record) ~= "table" or type(record.profile) ~= "table" or type(itemId) ~= "string" then
		return 0
	end
	if type(catalog) == "table" and type(catalog.ITEMS) == "table" and catalog.ITEMS[itemId] == nil then
		return 0 -- Unknown legacy item: preserved in record, NEVER activated!
	end
	local col = record.profile.collection
	if type(col) ~= "table" then
		return 0
	end
	local entry = col[itemId]
	if type(entry) == "table" and isPosInt(entry.stage) then
		return math.clamp(entry.stage, 1, 4)
	elseif isPosInt(entry) then
		return math.clamp(entry, 1, 4)
	elseif entry == true then
		return 1
	end
	return 0
end

-- Applies stage curve (25%/50%/75%/100%) ONLY to variant's maxBonuses; enforces Race eco/combat caps!
function CollectionService.ComputeVariantBonuses(
	record: any,
	itemId: string,
	deps: { CollectionCatalogV05: any }
): { [string]: number }
	local cat = deps.CollectionCatalogV05
	local def = cat.ITEMS and cat.ITEMS[itemId]
	if type(def) ~= "table" or type(def.maxBonuses) ~= "table" then
		return {}
	end
	local stage = CollectionService.GetOwnedStage(record, itemId, cat)
	if stage <= 0 then
		return {}
	end
	local mult = (cat.STAGE_BONUS_CURVE and cat.STAGE_BONUS_CURVE[stage]) or 0.25
	local out: { [string]: number } = {}
	local ecoCap = tonumber(cat.MAX_RACE_ECONOMY_BONUS) or 0.30
	local comCap = tonumber(cat.MAX_RACE_COMBAT_BONUS) or 0.20

	for stat, maxVal in pairs(def.maxBonuses) do
		if isFiniteNumber(maxVal) and maxVal > 0 then
			local v = maxVal * mult
			if def.category == "Race" then
				if stat == "productionRate" or stat == "storageCapacity" or stat == "constructionSpeed" or stat == "gatherSpeed" then
					v = math.min(v, ecoCap)
				elseif stat == "soldierDamage" or stat == "soldierHp" or stat == "soldierDefense" or stat == "attackSpeed" then
					v = math.min(v, comCap)
				end
			end
			out[stat] = v
		end
	end
	return out
end

-- Resolves active Race ID (honors approved U02 #7 Keep->Race mapping; NEVER double-applies legacy Keep bonus!)
function CollectionService.GetActiveRaceId(record: any, deps: { CollectionCatalogV05: any }): string
	local cat = deps.CollectionCatalogV05
	local raw = type(record) == "table" and type(record.profile) == "table" and record.profile.activeRaceId
	if type(raw) == "string" then
		if cat.ITEMS[raw] ~= nil and cat.ITEMS[raw].category == "Race" then
			return raw
		end
		if cat.KEEP_TO_RACE_MIGRATION and cat.KEEP_TO_RACE_MIGRATION[raw] ~= nil then
			return cat.KEEP_TO_RACE_MIGRATION[raw]
		end
	end
	return "Race_Human"
end

-- ============================================================================
-- Atomic Collection Grant (R17 Wheel/Reward Delivery API — Race vs Other Dupe Rules!)
-- ============================================================================

function CollectionService.GrantCollectionItem(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		source: string?,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		itemId: string,
	},
	deps: {
		CollectionCatalogV05: any,
		EconomyLedgerService: any,
		EconomyConfigV05: any,
		ProgressionResolver: any?,
		ProgressionConfigV05: any?,
	},
	coordinator: any?
): any
	local okReq, reqErr = validateFenceRequest(req)
	if not okReq then
		return { status = "DefinitiveFailure", reason = reqErr }
	end
	local cat = deps.CollectionCatalogV05
	local def = cat.ITEMS and cat.ITEMS[req.itemId]
	if type(def) ~= "table" then
		return { status = "DefinitiveFailure", reason = "UnknownCollectionItemId: " .. tostring(req.itemId) }
	end
	local fp = "CollectionGrant|" .. req.itemId

	local function execute(): any
		local key = getPlayerKey(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local dupRec: any = nil
		local grantSummary: any = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				dupRec = nil
				grantSummary = nil
				local okSess, sessErr = validateSessionOwnership(oldData, req)
				if not okSess then
					abortReason = sessErr
					return nil
				end
				local rec = deepCopy(oldData)
				local op = rec.operations

				local foundLedger, existing = findReceiptAcrossLedgers(op, req.operationId)
				if existing ~= nil then
					if foundLedger == "rewardReceipts" and existing.kind == "CollectionGrant" and existing.fingerprint == fp then
						isDup = true
						dupRec = rec
						return nil
					end
					abortReason = if foundLedger ~= "rewardReceipts" then "OperationIdLedgerCollision" else "OperationContentMismatch"
					return nil
				end
				if type(op.pendingIntents) == "table" and op.pendingIntents[req.operationId] ~= nil then
					abortReason = "IntentOperationIdCollision"
					return nil
				end
				local okRevGen, rgErr = validateRevisionAndGeneration(oldData, req)
				if not okRevGen then
					abortReason = rgErr
					return nil
				end

				rec.profile.collection = rec.profile.collection or {}
				local curStage = CollectionService.GetOwnedStage(rec, req.itemId, cat)
				local outcomeKind: string
				local shardsDirect = 0
				local shardsOverflow = 0

				if curStage == 0 then
					-- First acquisition -> Stage 1
					rec.profile.collection[req.itemId] = { stage = 1 }
					outcomeKind = "NewStage1"
				elseif def.category == "Race" and curStage < (cat.MAX_STAGE or 4) then
					-- Race duplicate < Stage 4 -> Stage + 1!
					rec.profile.collection[req.itemId] = { stage = curStage + 1 }
					outcomeKind = "RaceStageUp"
				else
					-- Stage 4 Race duplicate OR any non-Race duplicate -> Shards (bounded by R5 Shard cap + pending overflow!)
					outcomeKind = "DuplicateToShards"
					local dupeShards = tonumber(def.duplicateShardValue) or 20
					local shardCap = deps.EconomyLedgerService.GetCapacity(rec, "Shard", deps)
					local curShards = deps.EconomyLedgerService.GetBalance(rec, "Shard")
					local freeShard = math.max(0, shardCap - curShards)
					shardsDirect = math.min(dupeShards, freeShard)
					shardsOverflow = dupeShards - shardsDirect
					if shardsDirect > 0 then
						rec.profile.shards = curShards + shardsDirect
					end
					if shardsOverflow > 0 then
						rec.kingdom.pendingRewards = rec.kingdom.pendingRewards or { normal = {}, paid = {} }
						rec.kingdom.pendingRewards.normal = rec.kingdom.pendingRewards.normal or {}
						local normalUsed = 0
						for _, e in ipairs(rec.kingdom.pendingRewards.normal) do
							if type(e) == "table" and e.category ~= "ProtectedMigrationCompensation" then
								normalUsed += 1
							end
						end
						if normalUsed >= 50 then
							abortReason = "PendingRewardQuotaFull: Shard taşması için normal kota dolu (50/50)"
							return nil
						end
						table.insert(rec.kingdom.pendingRewards.normal, {
							rewardId = "DupeShard:" .. req.operationId,
							source = req.source or "CollectionDuplicate",
							rewardType = "DuplicateShardOverflow",
							category = "ShardOrCollection",
							protected = true,
							mergePolicy = "PreserveOnMerge",
							operationId = req.operationId,
							createdAt = req.now,
							items = { shards = shardsOverflow },
							remaining = { shards = shardsOverflow },
							deliveryState = "Unclaimed",
							partialDelivery = { claimCount = 0 },
						})
					end
				end

				op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
				op.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "CollectionGrant",
					status = "Committed",
					source = req.source or "CollectionService",
					fingerprint = fp,
					committedAt = req.now,
					revision = op.saveRevision,
				}
				grantSummary = {
					itemId = req.itemId,
					outcomeKind = outcomeKind,
					newStage = CollectionService.GetOwnedStage(rec, req.itemId, cat),
					shardsDirect = shardsDirect,
					shardsOverflow = shardsOverflow,
				}
				return rec
			end)
		end)

		if isDup then
			return { status = "Committed", isDuplicate = true, newRevision = dupRec and dupRec.operations.saveRevision or req.expectedRevision, authoritativeRecord = dupRec }
		end
		if abortReason ~= nil then
			return { status = "DefinitiveFailure", reason = abortReason }
		end
		if not ok or type(updated) ~= "table" then
			if coordinator then
				coordinator:SetUnknownState(req.userId, req.operationId, "DurableReward", tostring(updated))
			end
			return { status = "Unknown", reason = tostring(updated) }
		end
		return {
			status = "Committed",
			isDuplicate = false,
			summary = grantSummary,
			newRevision = updated.operations.saveRevision,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "DurableReward", req.operationId, execute)
	end
	return execute()
end

-- ============================================================================
-- Atomic Shard Unlock & Stage 1->4 Upgrade (Cap 4, Merge Access, Dedup)
-- ============================================================================

function CollectionService.UnlockOrUpgradeWithShards(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		itemId: string,
		targetStage: number, -- 1 = unlock, 2..4 = upgrade
	},
	deps: {
		CollectionCatalogV05: any,
		EconomyLedgerService: any,
		EconomyConfigV05: any,
	},
	coordinator: any?
): any
	local okReq, reqErr = validateFenceRequest(req)
	if not okReq then
		return { status = "DefinitiveFailure", reason = reqErr }
	end
	local cat = deps.CollectionCatalogV05
	local def = cat.ITEMS and cat.ITEMS[req.itemId]
	if type(def) ~= "table" then
		return { status = "DefinitiveFailure", reason = "UnknownCollectionItemId" }
	end
	if not isPosInt(req.targetStage) or req.targetStage > (cat.MAX_STAGE or 4) then
		return { status = "DefinitiveFailure", reason = "InvalidOrExceedsMaxStage: maksimum çağ 4" }
	end
	local fp = string.format("CollectionShard|%s|%d", req.itemId, req.targetStage)

	local function execute(): any
		local key = getPlayerKey(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local dupRec: any = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				dupRec = nil
				local okSess, sessErr = validateSessionOwnership(oldData, req)
				if not okSess then
					abortReason = sessErr
					return nil
				end
				local rec = deepCopy(oldData)
				local op = rec.operations

				local foundLedger, existing = findReceiptAcrossLedgers(op, req.operationId)
				if existing ~= nil then
					if foundLedger == "rewardReceipts" and existing.kind == "CollectionShardUpgrade" and existing.fingerprint == fp then
						isDup = true
						dupRec = rec
						return nil
					end
					abortReason = if foundLedger ~= "rewardReceipts" then "OperationIdLedgerCollision" else "OperationContentMismatch"
					return nil
				end
				if type(op.pendingIntents) == "table" and op.pendingIntents[req.operationId] ~= nil then
					abortReason = "IntentOperationIdCollision"
					return nil
				end
				local okRevGen, rgErr = validateRevisionAndGeneration(oldData, req)
				if not okRevGen then
					abortReason = rgErr
					return nil
				end

				-- Merge access check (NEVER reads legacy Age!)
				local mergeCount = math.max(0, math.floor(tonumber(rec.profile.mergeCount) or 0))
				local minMerge = tonumber(def.minMerge) or 0
				if mergeCount < minMerge then
					abortReason = string.format("MergeAccessRequired: %s için Merge %d gerekli", req.itemId, minMerge)
					return nil
				end

				local curStage = CollectionService.GetOwnedStage(rec, req.itemId, cat)
				if req.targetStage ~= curStage + 1 then
					abortReason = string.format("InvalidStageStep: mevcut çağ %d iken hedef çağ %d olmalı", curStage, curStage + 1)
					return nil
				end

				local cost = if req.targetStage == 1
					then (tonumber(def.shardUnlockCost) or 0)
					else (def.shardUpgradeCosts and tonumber(def.shardUpgradeCosts[req.targetStage]) or 0)
				if cost <= 0 and req.targetStage > 1 then
					abortReason = "MissingStageUpgradeCost"
					return nil
				end

				if cost > 0 then
					local okSpend, spendErr = deps.EconomyLedgerService.TrySpend(rec, { Shard = cost }, deps.EconomyConfigV05)
					if not okSpend then
						abortReason = spendErr
						return nil
					end
				end

				rec.profile.collection = rec.profile.collection or {}
				rec.profile.collection[req.itemId] = { stage = req.targetStage }

				op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
				op.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "CollectionShardUpgrade",
					status = "Committed",
					source = "CollectionService",
					fingerprint = fp,
					committedAt = req.now,
					revision = op.saveRevision,
				}
				return rec
			end)
		end)

		if isDup then
			return { status = "Committed", isDuplicate = true, newRevision = dupRec and dupRec.operations.saveRevision or req.expectedRevision, authoritativeRecord = dupRec }
		end
		if abortReason ~= nil then
			return { status = "DefinitiveFailure", reason = abortReason }
		end
		if not ok or type(updated) ~= "table" then
			if coordinator then
				coordinator:SetUnknownState(req.userId, req.operationId, "DurableReward", tostring(updated))
			end
			return { status = "Unknown", reason = tostring(updated) }
		end
		return {
			status = "Committed",
			isDuplicate = false,
			newStage = req.targetStage,
			newRevision = updated.operations.saveRevision,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "DurableReward", req.operationId, execute)
	end
	return execute()
end

-- ============================================================================
-- Free Safe-Village Race Swap & Independent King Selection (Zero Free Heal!)
-- ============================================================================

local function selectActiveProfileChoice(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		itemId: string,
		inSafeVillage: boolean?,
		activeConflictChecker: ((number) -> (boolean, string?))?,
	},
	expectedCategory: string,
	profileField: string,
	deps: { CollectionCatalogV05: any },
	coordinator: any?
): any
	local okReq, reqErr = validateFenceRequest(req)
	if not okReq then
		return { status = "DefinitiveFailure", reason = reqErr }
	end
	local cat = deps.CollectionCatalogV05
	local def = cat.ITEMS and cat.ITEMS[req.itemId]
	if type(def) ~= "table" or def.category ~= expectedCategory then
		return { status = "DefinitiveFailure", reason = "InvalidCategorySelection: " .. tostring(req.itemId) }
	end
	if expectedCategory == "Race" and req.inSafeVillage == false then
		return { status = "DefinitiveFailure", reason = "SafeVillageRequiredForRaceSwap" }
	end

	local function execute(): any
		if type(req.activeConflictChecker) == "function" then
			local hasConf, confReason = req.activeConflictChecker(req.userId)
			if hasConf then
				return { status = "DefinitiveFailure", reason = "ActiveEncounterBlocksSelection: " .. tostring(confReason) }
			end
		end

		local key = getPlayerKey(req.userId)
		local abortReason: string? = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				local okSess, sessErr = validateSessionOwnership(oldData, req)
				if not okSess then
					abortReason = sessErr
					return nil
				end
				local okRevGen, rgErr = validateRevisionAndGeneration(oldData, req)
				if not okRevGen then
					abortReason = rgErr
					return nil
				end
				local rec = deepCopy(oldData)
				if CollectionService.GetOwnedStage(rec, req.itemId, cat) <= 0 then
					abortReason = "ItemNotOwned: sahip olunmayan öğe seçilemez (" .. req.itemId .. ")"
					return nil
				end
				rec.profile[profileField] = req.itemId
				rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
				return rec
			end)
		end)

		if abortReason ~= nil then
			return { status = "DefinitiveFailure", reason = abortReason }
		end
		if not ok or type(updated) ~= "table" then
			return { status = "Unknown", reason = tostring(updated) }
		end
		return {
			status = "Committed",
			selectedId = req.itemId,
			preservesHpWithoutFreeHeal = true,
			newRevision = updated.operations.saveRevision,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "SavePlayer", req.operationId, execute)
	end
	return execute()
end

function CollectionService.SelectActiveRace(adapter: any, req: any, deps: { CollectionCatalogV05: any }, coordinator: any?): any
	return selectActiveProfileChoice(adapter, req, "Race", "activeRaceId", deps, coordinator)
end

function CollectionService.SelectActiveKing(adapter: any, req: any, deps: { CollectionCatalogV05: any }, coordinator: any?): any
	return selectActiveProfileChoice(adapter, req, "King", "activeKingId", deps, coordinator)
end

-- ============================================================================
-- Versioned One-Time Collection Set Claims (Survives Merge & Catalog Expansion)
-- ============================================================================

function CollectionService.ClaimCollectionSet(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		setId: string,
	},
	deps: { CollectionCatalogV05: any },
	coordinator: any?
): any
	local okReq, reqErr = validateFenceRequest(req)
	if not okReq then
		return { status = "DefinitiveFailure", reason = reqErr }
	end
	local cat = deps.CollectionCatalogV05
	local setDef = cat.COLLECTION_SETS and cat.COLLECTION_SETS[req.setId]
	if type(setDef) ~= "table" then
		return { status = "DefinitiveFailure", reason = "UnknownCollectionSet: " .. tostring(req.setId) }
	end
	local setVersionKey = string.format("%s@v%d", setDef.setId, tonumber(setDef.version) or 1)

	local function execute(): any
		local key = getPlayerKey(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local dupRec: any = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				dupRec = nil
				local okSess, sessErr = validateSessionOwnership(oldData, req)
				if not okSess then
					abortReason = sessErr
					return nil
				end
				local rec = deepCopy(oldData)
				rec.profile.claimedCollectionSets = rec.profile.claimedCollectionSets or {}
				if rec.profile.claimedCollectionSets[setVersionKey] ~= nil then
					isDup = true
					dupRec = rec
					return nil
				end
				local okRevGen, rgErr = validateRevisionAndGeneration(oldData, req)
				if not okRevGen then
					abortReason = rgErr
					return nil
				end
				for _, reqItemId in ipairs(setDef.requiredItemIds or {}) do
					if CollectionService.GetOwnedStage(rec, reqItemId, cat) <= 0 then
						abortReason = "SetIncomplete: eksik koleksiyon öğesi '" .. tostring(reqItemId) .. "'"
						return nil
					end
				end
				rec.profile.claimedCollectionSets[setVersionKey] = {
					setId = setDef.setId,
					version = setDef.version,
					cosmeticRewardId = setDef.cosmeticRewardId,
					permanentBonus = deepCopy(setDef.permanentBonus),
					claimedAt = req.now,
				}
				rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
				return rec
			end)
		end)

		if isDup then
			return { status = "Committed", isDuplicate = true, setVersionKey = setVersionKey, authoritativeRecord = dupRec }
		end
		if abortReason ~= nil then
			return { status = "DefinitiveFailure", reason = abortReason }
		end
		if not ok or type(updated) ~= "table" then
			return { status = "Unknown", reason = tostring(updated) }
		end
		return {
			status = "Committed",
			isDuplicate = false,
			setVersionKey = setVersionKey,
			cosmeticRewardId = setDef.cosmeticRewardId,
			newRevision = updated.operations.saveRevision,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "DurableReward", req.operationId, execute)
	end
	return execute()
end

function CollectionService.BuildCollectionHudSnapshot(record: any, deps: { CollectionCatalogV05: any }): { [string]: any }
	local cat = deps.CollectionCatalogV05
	local ownedCount, totalCount = 0, 0
	local items = {}
	for itemId, def in pairs(cat.ITEMS or {}) do
		totalCount += 1
		local st = CollectionService.GetOwnedStage(record, itemId, cat)
		if st > 0 then
			ownedCount += 1
		end
		table.insert(items, {
			itemId = itemId,
			category = def.category,
			rarity = def.rarity,
			stage = st,
			maxStage = cat.MAX_STAGE or 4,
			nextShardCost = if st == 0 then def.shardUnlockCost elseif st < 4 then (def.shardUpgradeCosts and def.shardUpgradeCosts[st + 1]) else nil,
		})
	end
	return {
		configVersion = cat.CONFIG_VERSION,
		provisionalBalance = cat.PROVISIONAL_UNAPPROVED == true,
		activeRaceId = CollectionService.GetActiveRaceId(record, deps),
		activeKingId = if type(record) == "table" and type(record.profile) == "table" then (record.profile.activeKingId or "King_Starter") else "King_Starter",
		ownedCount = ownedCount,
		totalCount = totalCount,
		shards = if type(record) == "table" and type(record.profile) == "table" then (tonumber(record.profile.shards) or 0) else 0,
		items = items,
	}
end

return CollectionService
