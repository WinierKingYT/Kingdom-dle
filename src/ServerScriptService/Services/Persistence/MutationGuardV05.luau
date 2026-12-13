--!strict
-- MutationGuardV05.luau
-- R20-A (B1, B2, B5, B6): Shared pure UpdateAsync precondition validator and
-- R5 capacity + pending-reward overflow delivery helper for all V0.5 services.
-- Pure standalone module (0 require(), 0 direct DataStoreService bindings).

local MutationGuardV05 = {}

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and math.abs(v) ~= math.huge
end

local function isNonNegInt(v: any): boolean
	return isFiniteNumber(v) and v >= 0 and math.floor(v) == v
end

-- Checks schema v8, sessionId, sessionLockExpiresAt, kingdom.generation, saveRevision,
-- cross-ledger collisions across ALL 3 ledgers + pendingIntents, content fingerprint,
-- and TD01 archived epoch floor!
function MutationGuardV05.ValidatePreconditions(
	oldData: any,
	req: {
		operationId: string,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number?,
		now: number,
		epoch: number?,
	},
	targetLedger: string, -- "rewardReceipts" | "duelReceipts" | "purchaseReceipts"
	expectedKind: string,
	fingerprint: string
): {
	ok: boolean,
	isDuplicate: boolean,
	existingReceipt: any?,
	reason: string?,
}
	if type(oldData) ~= "table" or oldData.schemaVersion ~= 8 then
		return { ok = false, isDuplicate = false, reason = "InvalidSchemaVersion" }
	end
	if type(oldData.profile) ~= "table" or type(oldData.kingdom) ~= "table" or type(oldData.operations) ~= "table" then
		return { ok = false, isDuplicate = false, reason = "CorruptV8Record" }
	end

	local op = oldData.operations
	local fence = op.sessionFence
	if type(fence) ~= "table" or type(fence.sessionId) ~= "string" or fence.sessionId ~= req.expectedSessionId then
		return { ok = false, isDuplicate = false, reason = "SessionFenceMismatch" }
	end
	if isFiniteNumber(req.now) and isFiniteNumber(fence.sessionLockExpiresAt) and fence.sessionLockExpiresAt > 0 and req.now > fence.sessionLockExpiresAt then
		return { ok = false, isDuplicate = false, reason = "SessionLockExpired" }
	end

	-- Cross-ledger collision & idempotent replay check across ALL 3 receipt ledgers
	for _, mapName in ipairs({ "rewardReceipts", "duelReceipts", "purchaseReceipts" }) do
		if type(op[mapName]) == "table" and op[mapName][req.operationId] ~= nil then
			local existing = op[mapName][req.operationId]
			if mapName == targetLedger and type(existing) == "table" and existing.kind == expectedKind and existing.fingerprint == fingerprint then
				return { ok = true, isDuplicate = true, existingReceipt = existing }
			end
			local code = if mapName ~= targetLedger then "OperationIdLedgerCollision" else "OperationContentMismatch"
			return { ok = false, isDuplicate = false, reason = code }
		end
	end

	-- Pending intent collision check
	if type(op.pendingIntents) == "table" and op.pendingIntents[req.operationId] ~= nil then
		return { ok = false, isDuplicate = false, reason = "PendingIntentOperationIdCollision" }
	end

	-- TD01 archived epoch floor check: reject stale archived epochs before replay can occur
	if type(req.epoch) == "number" and type(op.receiptRetention) == "table" then
		local archivedEpoch = if targetLedger == "duelReceipts"
			then (tonumber(op.receiptRetention.archivedDuelEpoch) or 0)
			else (tonumber(op.receiptRetention.archivedRewardEpoch) or 0)
		if req.epoch <= archivedEpoch then
			return { ok = false, isDuplicate = false, reason = "StaleArchivedEpoch" }
		end
	end

	-- Kingdom generation check
	if req.expectedGeneration ~= nil and (tonumber(oldData.kingdom.generation) or 0) ~= req.expectedGeneration then
		return { ok = false, isDuplicate = false, reason = "GenerationMismatch" }
	end

	-- Save revision check
	if not isNonNegInt(req.expectedRevision) or (tonumber(op.saveRevision) or 0) ~= req.expectedRevision then
		return { ok = false, isDuplicate = false, reason = "RevisionMismatch" }
	end

	return { ok = true, isDuplicate = false }
end

-- R5 special reward delivery with pending-reward overflow:
-- NEVER truncates or wipes an existing high balance; any amount above cap is safely
-- queued in kingdom.pendingRewards.normal (50-entry quota respected).
function MutationGuardV05.DeliverSpecialRewardWithOverflow(
	rec: any,
	rewardId: string,
	source: string,
	grant: {
		resources: { [string]: number }?,
		shards: number?,
	},
	now: number,
	deps: { EconomyLedgerService: any, EconomyConfigV05: any, ProgressionResolver: any?, ProgressionConfigV05: any? }
): (boolean, {
	directResources: { [string]: number },
	overflowResources: { [string]: number },
	directShards: number,
	overflowShards: number,
	queuedPending: boolean,
	reason: string?,
})
	local directRes: { [string]: number } = {}
	local overflowRes: { [string]: number } = {}
	local directShards = 0
	local overflowShards = 0

	rec.kingdom.resources = rec.kingdom.resources or {}
	if type(grant.resources) == "table" then
		for resName, rawAmt in pairs(grant.resources) do
			local amt = math.max(0, math.floor(tonumber(rawAmt) or 0))
			if amt > 0 then
				local cur = tonumber(rec.kingdom.resources[resName]) or 0
				local cap = deps.EconomyLedgerService.GetCapacity(rec, resName, deps)
				local freeSpace = math.max(0, cap - cur)
				local direct = math.min(amt, freeSpace)
				local overflow = amt - direct
				if direct > 0 then
					rec.kingdom.resources[resName] = cur + direct
					directRes[resName] = direct
				end
				if overflow > 0 then
					overflowRes[resName] = overflow
				end
			end
		end
	end

	local shardAmt = math.max(0, math.floor(tonumber(grant.shards) or 0))
	if shardAmt > 0 then
		local curS = tonumber(rec.profile.shards) or 0
		local capS = deps.EconomyLedgerService.GetCapacity(rec, "Shard", deps)
		local freeS = math.max(0, capS - curS)
		directShards = math.min(shardAmt, freeS)
		overflowShards = shardAmt - directShards
		if directShards > 0 then
			rec.profile.shards = curS + directShards
		end
	end

	local hasResOverflow = next(overflowRes) ~= nil
	local hasShardOverflow = overflowShards > 0
	local queuedPending = false

	if hasResOverflow or hasShardOverflow then
		rec.kingdom.pendingRewards = rec.kingdom.pendingRewards or { normal = {}, paid = {} }
		rec.kingdom.pendingRewards.normal = rec.kingdom.pendingRewards.normal or {}

		local normalUsed = 0
		for _, e in ipairs(rec.kingdom.pendingRewards.normal) do
			if type(e) == "table" and e.category ~= "ProtectedMigrationCompensation" then
				normalUsed += 1
			end
		end
		if normalUsed >= 50 then
			return false, {
				directResources = directRes,
				overflowResources = overflowRes,
				directShards = directShards,
				overflowShards = overflowShards,
				queuedPending = false,
				reason = "PendingRewardQuotaFull",
			}
		end

		local items: { [string]: any } = {}
		local rem: { [string]: any } = {}
		if hasResOverflow then
			items.resources = overflowRes
			rem.resources = {}
			for k, v in pairs(overflowRes) do
				rem.resources[k] = v
			end
		end
		if hasShardOverflow then
			items.shards = overflowShards
			rem.shards = overflowShards
		end

		local category = if hasResOverflow and not hasShardOverflow then "NormalResource" else "ShardOrCollection"
		local mergePolicy = if hasResOverflow and hasShardOverflow
			then "SplitOnMerge"
			elseif hasResOverflow then "ResetOnMerge"
			else "PreserveOnMerge"

		table.insert(rec.kingdom.pendingRewards.normal, {
			rewardId = rewardId,
			operationId = rewardId,
			source = source,
			rewardType = "SpecialOverflow",
			category = category,
			protected = hasShardOverflow,
			mergePolicy = mergePolicy,
			createdAt = now,
			deliveryState = "Unclaimed",
			items = items,
			remaining = rem,
		})
		queuedPending = true
	end

	return true, {
		directResources = directRes,
		overflowResources = overflowRes,
		directShards = directShards,
		overflowShards = overflowShards,
		queuedPending = queuedPending,
		reason = nil,
	}
end

return MutationGuardV05
