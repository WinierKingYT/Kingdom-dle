-- ServerScriptService/Services/Persistence/DurableSettlement.luau
-- R3.3 / R3.3.1: Isolated DurableSettlement core, per-player MutationCoordinator, receipt ledger,
-- pending-reward atomic claim, intent recovery, strict fencing, and crash/concurrency contracts.
-- Pure standalone module: zero require() calls, zero global locks, zero MarketplaceService bindings,
-- and NEVER imported by active Schema v7 runtime services until R3.4 activation gate.
--
-- IMPORTANT HONESTY NOTE (F05):
-- Single-key UpdateAsync guarantees atomicity for ONE player's DataStore record once the write
-- reaches DataStore. A hard server crash between an in-RAM world event completing and the first
-- durable DataStore write (CommitIntent / CommitDurableReward) CANNOT be eliminated without
-- cross-key distributed transactions (unsupported by Roblox DataStore).

local DurableSettlement = {}

DurableSettlement.TARGET_SCHEMA_VERSION = 8
DurableSettlement.PENDING_REWARD_QUOTA_NORMAL = 50
DurableSettlement.DEFAULT_REWARD_RECEIPT_CAP = 200
DurableSettlement.DEFAULT_DUEL_RECEIPT_CAP = 200
DurableSettlement.DEFAULT_PURCHASE_RECEIPT_CAP = 500
DurableSettlement.MAX_OPERATION_ID_LENGTH = 128
DurableSettlement.RECEIPT_COMPACTION_ENABLED = false -- R3.3.1-B: Disabled until safe external archival exists

DurableSettlement.STATUS = {
	Committed = "Committed",
	DefinitiveFailure = "DefinitiveFailure",
	Unknown = "Unknown",
	NotCommitted = "NotCommitted",
}

DurableSettlement.OPERATION_KINDS = {
	SavePlayer = "SavePlayer",
	ExitSave = "ExitSave",
	Merge = "Merge",
	NewWorld = "NewWorld",
	DurableReward = "DurableReward",
	DuelResult = "DuelResult",
	ArenaResult = "ArenaResult",
	PurchaseReceipt = "PurchaseReceipt",
	PendingRewardClaim = "PendingRewardClaim",
	OfflineRewardAccounting = "OfflineRewardAccounting",
	SessionRelease = "SessionRelease",
	CommitIntent = "CommitIntent",
	CompactReceipts = "CompactReceipts",
}

local VALID_OP_KINDS: { [string]: boolean } = {}
for _, v in pairs(DurableSettlement.OPERATION_KINDS) do
	VALID_OP_KINDS[v] = true
end

-- R3.3.1-A: Only genuinely recoverable durable operation kinds may be registered in pendingIntents
local RECOVERABLE_INTENT_KINDS: { [string]: boolean } = {
	DurableReward = true,
	DuelResult = true,
	ArenaResult = true,
	PurchaseReceipt = true,
}

-- R3.3.1-D: Explicit allowlist of kingdom fields writable by CoordinateSaveSnapshot
local ALLOWED_SNAPSHOT_KINGDOM_KEYS: { [string]: boolean } = {
	keepLevel = true,
	plotSize = true,
	buildings = true,
	wall = true,
	skillTree = true,
	resources = true,
	workers = true,
	soldiers = true,
	assignmentTemplates = true,
	armyGroups = true,
	constructionJobs = true,
	trainingJobs = true,
	monuments = true,
	buffInventory = true,
	activeBuffs = true,
	offlineSnapshot = true,
	lastAccountedAt = true,
	marketQuota = true,
	mergeProtectionUntil = true,
}

local NORMAL_RESOURCE_SET: { [string]: boolean } = {
	Wood = true,
	Stone = true,
	Food = true,
	Gold = true,
	Iron = true,
}

-- R5 Task D: All 6 resources (including Shard) are subject to storage capacity on grant & claim
local ALL_STORAGE_CAP_RESOURCE_SET: { [string]: boolean } = {
	Wood = true,
	Stone = true,
	Food = true,
	Gold = true,
	Iron = true,
	Shard = true,
}

local function validateStorageCapsTable(caps: any): (boolean, string?)
	if type(caps) ~= "table" then
		return false, "InvalidStorageCaps: tablo olmalı"
	end
	for resId, capVal in pairs(caps) do
		local validCap = type(capVal) == "number" and capVal == capVal and math.abs(capVal) ~= math.huge and capVal >= 0
		if not ALL_STORAGE_CAP_RESOURCE_SET[resId] or not validCap then
			return false, "InvalidStorageCapEntry: geçersiz kaynak veya kapasite (" .. tostring(resId) .. ")"
		end
	end
	return true, nil
end

local function resolveEffectiveStorageCaps(req: { [string]: any }, rec: any): ({ [string]: number }?, string?)
	if type(req.storageCapResolver) == "function" then
		local okCall, resolved = pcall(req.storageCapResolver, rec)
		if not okCall then
			return nil, "StorageCapResolverFailed: " .. tostring(resolved)
		end
		local okCaps, capsErr = validateStorageCapsTable(resolved)
		if not okCaps then
			return nil, capsErr
		end
		return resolved, nil
	end
	if req.storageCaps ~= nil then
		local okCaps, capsErr = validateStorageCapsTable(req.storageCaps)
		if not okCaps then
			return nil, capsErr
		end
		return req.storageCaps, nil
	end
	return nil, nil
end

local VALID_DUEL_OUTCOMES: { [string]: boolean } = {
	Win = true,
	Loss = true,
	Draw = true,
}

local VALID_PENDING_CATEGORIES: { [string]: boolean } = {
	NormalResource = true,
	ShardOrCollection = true,
	PaidEntitlement = true,
	ProtectedMigrationCompensation = true,
}

-- ============================================================================
-- Internal pure helpers
-- ============================================================================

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

local function isArrayTable(t: any): boolean
	if type(t) ~= "table" then
		return false
	end
	local count = 0
	for k in pairs(t) do
		if type(k) ~= "number" or k < 1 or math.floor(k) ~= k then
			return false
		end
		count += 1
	end
	return count == #t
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

local function countMapEntries(t: any): number
	if type(t) ~= "table" then
		return 0
	end
	local n = 0
	for _ in pairs(t) do
		n += 1
	end
	return n
end

-- R3.4-A1: Count only new reward-grant receipts (exclude PendingRewardClaim redemptions) against rewardReceiptCap
local function countGrantReceiptsInRewardLedger(rewardReceipts: any): number
	if type(rewardReceipts) ~= "table" then
		return 0
	end
	local n = 0
	for _, entry in pairs(rewardReceipts) do
		if type(entry) == "table" and entry.kind ~= DurableSettlement.OPERATION_KINDS.PendingRewardClaim then
			n += 1
		end
	end
	return n
end

local function sortedKeys(t: { [any]: any }): { any }
	local keys = {}
	for k in pairs(t) do
		table.insert(keys, k)
	end
	table.sort(keys, function(a, b)
		local ta, tb = type(a), type(b)
		if ta ~= tb then
			return ta < tb
		end
		if ta == "number" or ta == "string" then
			return a < b
		end
		return tostring(a) < tostring(b)
	end)
	return keys
end

local function canonicalSerialize(val: any): string
	local tv = type(val)
	if val == nil then
		return "nil"
	elseif tv == "boolean" then
		return if val then "true" else "false"
	elseif tv == "number" then
		if not isFiniteNumber(val) then
			return "NaN"
		end
		return string.format("%.12g", val)
	elseif tv == "string" then
		return string.format("%q", val)
	elseif tv ~= "table" then
		return tostring(val)
	end

	local parts = {}
	for _, k in ipairs(sortedKeys(val)) do
		local v = val[k]
		if v ~= nil then
			table.insert(parts, canonicalSerialize(k) .. "=" .. canonicalSerialize(v))
		end
	end
	return "{" .. table.concat(parts, ",") .. "}"
end

-- Deterministic non-cryptographic 64-bit-ish digest (dual FNV-1a 32-bit lanes) for outcome fingerprinting.
-- NOT a cryptographic security guarantee; used solely for idempotent payload-content equality checks.
local function computeDigest(str: string): string
	local h1 = 2166136261
	local h2 = 33554467
	for i = 1, #str do
		local b = string.byte(str, i)
		h1 = bit32.bxor(h1, b)
		h1 = (h1 * 16777619) % 4294967296
		h2 = bit32.bxor(h2, b + (i % 251))
		h2 = (h2 * 2654435761) % 4294967296
	end
	return string.format("%08x%08x", h1, h2)
end

function DurableSettlement.ComputeOutcomeFingerprint(operationKind: string, immutableOutcome: any): string
	local payload = tostring(operationKind) .. "|" .. canonicalSerialize(immutableOutcome)
	return computeDigest(payload)
end

function DurableSettlement.GetPlayerKey(userId: number): string
	return "player_" .. tostring(userId)
end

-- ============================================================================
-- Per-Player Mutation Coordinator (R3.3-C / R3.3.1-C)
-- ============================================================================

export type ReconcileProof = {
	token: string,
	userId: number,
	operationId: string,
	operationKind: string,
	sessionId: string?,
	generation: number,
	revision: number,
	authoritativeStatus: string,
	consumed: boolean,
}

export type CoordinatorPlayerState = {
	active: boolean,
	activeKind: string?,
	activeOpId: string?,
	unknownOpId: string?,
	unknownKind: string?,
	unknownReason: string?,
	reconcileProof: ReconcileProof?,
	lastSyncedRevision: number?,
	lastSyncedGeneration: number?,
	testSession: boolean,
	sessionLost: boolean,
	disconnected: boolean,
	queue: { {
		kind: string,
		opId: string?,
		bypassUnknownGate: boolean?,
		fn: () -> any,
		done: boolean,
		result: any,
	} },
}

function DurableSettlement.CreateCoordinator()
	local coordinator = {}
	local players: { [number]: CoordinatorPlayerState } = {}
	local proofCounter = 0

	local function getOrCreate(userId: number): CoordinatorPlayerState
		local st = players[userId]
		if not st then
			st = {
				active = false,
				activeKind = nil,
				activeOpId = nil,
				unknownOpId = nil,
				unknownKind = nil,
				unknownReason = nil,
				reconcileProof = nil,
				lastSyncedRevision = nil,
				lastSyncedGeneration = nil,
				testSession = false,
				sessionLost = false,
				disconnected = false,
				queue = {},
			}
			players[userId] = st
		end
		return st
	end

	function coordinator:GetPlayerState(userId: number): CoordinatorPlayerState?
		return players[userId]
	end

	function coordinator:SetTestSession(userId: number, enabled: boolean)
		local st = getOrCreate(userId)
		st.testSession = enabled == true
	end

	function coordinator:IsTestSession(userId: number): boolean
		local st = players[userId]
		return st ~= nil and st.testSession == true
	end

	function coordinator:SetUnknownState(userId: number, opId: string, kind: string?, reason: string?)
		local st = getOrCreate(userId)
		st.unknownOpId = opId
		st.unknownKind = kind
		st.unknownReason = reason or "Belirsiz işlem sonucu doğrulanmadı"
		st.reconcileProof = nil -- Invalidate any previous proof whenever entering Unknown
	end

	function coordinator:ClearUnknownState(userId: number, opId: string?)
		local st = players[userId]
		if not st then
			return
		end
		if opId == nil or st.unknownOpId == opId then
			st.unknownOpId = nil
			st.unknownKind = nil
			st.unknownReason = nil
			st.reconcileProof = nil
		end
	end

	-- R3.4-A3: Records single-use authoritative verification proof bound to (userId, opId, sessionId, generation, revision).
	function coordinator:RecordAuthoritativeProof(
		userId: number,
		proofInput: {
			operationId: string,
			operationKind: string,
			sessionId: string?,
			generation: number,
			revision: number,
			authoritativeStatus: string,
		}
	): string
		local st = getOrCreate(userId)
		proofCounter += 1
		local token = string.format("proof_%d_%d", userId, proofCounter)
		st.reconcileProof = {
			token = token,
			userId = userId,
			operationId = proofInput.operationId,
			operationKind = proofInput.operationKind,
			sessionId = proofInput.sessionId,
			generation = proofInput.generation,
			revision = proofInput.revision,
			authoritativeStatus = proofInput.authoritativeStatus,
			consumed = false,
		}
		return token
	end

	function coordinator:RecordSyncedState(userId: number, revision: number?, generation: number?)
		local st = getOrCreate(userId)
		if isNonNegInt(revision) then
			st.lastSyncedRevision = revision
		end
		if isPosInt(generation) then
			st.lastSyncedGeneration = generation
		end
	end

	function coordinator:GetLastSyncedState(userId: number): (number?, number?)
		local st = players[userId]
		if not st then
			return nil, nil
		end
		return st.lastSyncedRevision, st.lastSyncedGeneration
	end

	-- R3.3.1-C / R3.4-A3: Proof-bound single-use RAM reconciliation gate.
	-- Cannot unlock Unknown without a valid, unconsumed proofToken produced by ReconcileOperation.
	function coordinator:CompleteRamReconciliation(
		userId: number,
		opId: string,
		syncSucceeded: boolean,
		proofToken: string?,
		expectedContext: { sessionId: string?, generation: number?, revision: number? }?
	): boolean
		local st = players[userId]
		if not st or st.unknownOpId == nil or st.unknownOpId ~= opId then
			return false
		end
		local proof = st.reconcileProof
		if proof == nil or proof.consumed == true then
			return false
		end
		if type(proofToken) ~= "string" or proofToken == "" or proof.token ~= proofToken then
			return false
		end
		if proof.userId ~= userId or proof.operationId ~= opId then
			return false
		end
		-- R3.4-F02: expectedContext is MANDATORY (sessionId + generation + revision must match proof!)
		if
			type(expectedContext) ~= "table"
			or type(expectedContext.sessionId) ~= "string"
			or expectedContext.sessionId == ""
			or type(expectedContext.generation) ~= "number"
			or type(expectedContext.revision) ~= "number"
		then
			return false
		end
		if
			proof.sessionId ~= expectedContext.sessionId
			or proof.generation ~= expectedContext.generation
			or proof.revision ~= expectedContext.revision
		then
			return false
		end
		-- Always consume proof token so old verification proofs can NEVER be replayed!
		proof.consumed = true
		if syncSucceeded ~= true then
			return false
		end
		st.unknownOpId = nil
		st.unknownKind = nil
		st.unknownReason = nil
		st.reconcileProof = nil
		st.lastSyncedRevision = proof.revision
		st.lastSyncedGeneration = proof.generation
		return true
	end

	function coordinator:IsUnknownBlocked(userId: number): (boolean, string?, string?)
		local st = players[userId]
		if st and st.unknownOpId ~= nil then
			return true, st.unknownOpId, st.unknownReason
		end
		return false, nil, nil
	end

	local function failQueued(st: CoordinatorPlayerState, reason: string)
		local remaining = st.queue
		st.queue = {}
		for _, item in ipairs(remaining) do
			if not item.done then
				item.done = true
				item.result = {
					status = DurableSettlement.STATUS.DefinitiveFailure,
					reason = reason,
				}
			end
		end
	end

	function coordinator:OnSessionLost(userId: number)
		local st = getOrCreate(userId)
		st.sessionLost = true
		failQueued(st, "SessionLost: kuyruktaki mutasyon iptal edildi")
	end

	function coordinator:OnPlayerDisconnect(userId: number)
		local st = players[userId]
		if not st then
			return
		end
		st.disconnected = true
		failQueued(st, "PlayerDisconnected: kuyruktaki mutasyon iptal edildi")
		if not st.active then
			players[userId] = nil
		end
	end

	function coordinator:ResetPlayer(userId: number)
		local st = players[userId]
		if st then
			failQueued(st, "CoordinatorReset")
		end
		players[userId] = nil
	end

	function coordinator:Run(
		userId: number,
		kind: string,
		opId: string?,
		fn: () -> any,
		opts: {
			bypassUnknownGate: boolean?,
			allowOnSessionLost: boolean?,
			yieldFn: ((number) -> ())?,
			maxWaitSteps: number?,
		}?
	): any
		if not isPosInt(userId) then
			return {
				status = DurableSettlement.STATUS.DefinitiveFailure,
				reason = "Geçersiz userId",
			}
		end
		if type(kind) ~= "string" or not VALID_OP_KINDS[kind] then
			return {
				status = DurableSettlement.STATUS.DefinitiveFailure,
				reason = "Geçersiz operationKind: " .. tostring(kind),
			}
		end

		local options = if type(opts) == "table" then opts else {}
		local st = getOrCreate(userId)

		if st.testSession and kind ~= DurableSettlement.OPERATION_KINDS.SessionRelease then
			return {
				status = DurableSettlement.STATUS.DefinitiveFailure,
				reason = "TestSessionBlocked: test oturumu gerçek kayıt katmanına yazamaz",
			}
		end

		if st.sessionLost and not options.allowOnSessionLost and kind ~= DurableSettlement.OPERATION_KINDS.SessionRelease then
			return {
				status = DurableSettlement.STATUS.DefinitiveFailure,
				reason = "SessionLost: oturum kaybı sonrası mutasyon engellendi",
			}
		end

		if st.unknownOpId ~= nil and not options.bypassUnknownGate and kind ~= DurableSettlement.OPERATION_KINDS.SessionRelease then
			return {
				status = DurableSettlement.STATUS.Unknown,
				reason = "UnknownOperationPending: " .. tostring(st.unknownOpId) .. " doğrulanmadan yeni mutasyon engellendi",
				blockingOperationId = st.unknownOpId,
			}
		end

		if st.active then
			if type(options.yieldFn) ~= "function" then
				return {
					status = DurableSettlement.STATUS.DefinitiveFailure,
					reason = "ReentrantMutationBlocked: aynı oyuncu için iç içe mutasyon kilitlenmesi engellendi",
				}
			end

			local entry = {
				kind = kind,
				opId = opId,
				bypassUnknownGate = options.bypassUnknownGate == true,
				fn = fn,
				done = false,
				result = nil,
			}
			table.insert(st.queue, entry)

			local steps = 0
			local maxSteps = if isPosInt(options.maxWaitSteps) then (options.maxWaitSteps :: number) else 200
			while not entry.done and steps < maxSteps do
				steps += 1
				options.yieldFn(0.01)
			end
			if not entry.done then
				entry.done = true
				return {
					status = DurableSettlement.STATUS.DefinitiveFailure,
					reason = "MutationQueueTimeout: bekleyen mutasyon zaman aşımına uğradı",
				}
			end
			return entry.result
		end

		st.active = true
		st.activeKind = kind
		st.activeOpId = opId

		local ok, res = pcall(fn)
		local finalResult: any
		if not ok then
			finalResult = {
				status = DurableSettlement.STATUS.DefinitiveFailure,
				reason = "MutationCallbackError: " .. tostring(res),
			}
		else
			finalResult = res
		end

		while #st.queue > 0 do
			local nextEntry = table.remove(st.queue, 1)
			if nextEntry and not nextEntry.done then
				if st.sessionLost and nextEntry.kind ~= DurableSettlement.OPERATION_KINDS.SessionRelease then
					nextEntry.result = {
						status = DurableSettlement.STATUS.DefinitiveFailure,
						reason = "SessionLost: kuyruktaki mutasyon iptal edildi",
					}
					nextEntry.done = true
				elseif st.unknownOpId ~= nil and not nextEntry.bypassUnknownGate and nextEntry.kind ~= DurableSettlement.OPERATION_KINDS.SessionRelease then
					nextEntry.result = {
						status = DurableSettlement.STATUS.Unknown,
						reason = "UnknownOperationPending: " .. tostring(st.unknownOpId) .. " doğrulanmadan yeni mutasyon engellendi",
						blockingOperationId = st.unknownOpId,
					}
					nextEntry.done = true
				else
					st.activeKind = nextEntry.kind
					st.activeOpId = nextEntry.opId
					local qOk, qRes = pcall(nextEntry.fn)
					if not qOk then
						nextEntry.result = {
							status = DurableSettlement.STATUS.DefinitiveFailure,
							reason = "MutationCallbackError: " .. tostring(qRes),
						}
					else
						nextEntry.result = qRes
					end
					nextEntry.done = true
				end
			end
		end

		st.active = false
		st.activeKind = nil
		st.activeOpId = nil
		if st.disconnected then
			players[userId] = nil
		end

		return finalResult
	end

	return coordinator
end

-- ============================================================================
-- Pending Reward Classification (SchemaV8 Parity — R3.3.1-E)
-- ============================================================================

local function hasPositiveResourceMap(t: any): boolean
	if type(t) ~= "table" then
		return false
	end
	for _, v in pairs(t) do
		if isFiniteNumber(v) and v > 0 then
			return true
		end
	end
	return false
end

local function hasNonEmptyCollectionIds(v: any): boolean
	if type(v) ~= "table" then
		return false
	end
	if isArrayTable(v) then
		return #v > 0
	end
	return next(v) ~= nil
end

local function normalizePendingCollectionIds(raw: any): { string }?
	if raw == nil then
		return nil
	end
	if type(raw) ~= "table" then
		return nil
	end
	local out: { string } = {}
	local seen: { [string]: boolean } = {}
	if isArrayTable(raw) then
		for _, cid in ipairs(raw) do
			if type(cid) == "string" and cid ~= "" and not seen[cid] then
				seen[cid] = true
				table.insert(out, cid)
			end
		end
	else
		for _, k in ipairs(sortedKeys(raw)) do
			if type(k) == "string" and k ~= "" and raw[k] ~= nil and raw[k] ~= false and not seen[k] then
				seen[k] = true
				table.insert(out, k)
			end
		end
	end
	return out
end

-- Matches SchemaV8.ClassifyPendingReward exact semantics
local function classifyPendingReward(entry: any): {
	valid: boolean,
	channel: string?,
	countsAgainstNormalQuota: boolean,
	protected: boolean,
	mergePolicy: string?,
	isMixed: boolean,
	reason: string?,
}
	if type(entry) ~= "table" or type(entry.category) ~= "string" or not VALID_PENDING_CATEGORIES[entry.category] then
		return {
			valid = false,
			channel = nil,
			countsAgainstNormalQuota = false,
			protected = false,
			mergePolicy = nil,
			isMixed = false,
			reason = "Geçersiz bekleyen ödül kategorisi",
		}
	end
	local cat = entry.category
	local items = if type(entry.items) == "table" then entry.items else {}
	local hasNormalRes = hasPositiveResourceMap(items.resources)
	local hasProtectedPart = (isFiniteNumber(items.shards) and items.shards > 0)
		or hasNonEmptyCollectionIds(items.collectionIds)
		or (type(items.entitlements) == "table" and next(items.entitlements) ~= nil)

	local isPaid = (cat == "PaidEntitlement")
	local isMigrationComp = (cat == "ProtectedMigrationCompensation")
	local isMixed = (not isPaid) and (not isMigrationComp) and hasNormalRes and hasProtectedPart

	local channel = if isPaid then "paid" else "normal"
	local countsAgainstNormalQuota = (not isPaid) and (not isMigrationComp)
	local isProtected = (cat ~= "NormalResource") or hasProtectedPart

	local mergePolicy: string
	if isPaid or isMigrationComp then
		mergePolicy = "PreserveOnMerge"
	elseif isMixed then
		mergePolicy = "SplitOnMerge"
	elseif cat == "ShardOrCollection" then
		mergePolicy = "PreserveOnMerge"
	else
		mergePolicy = "ResetOnMerge"
	end

	return {
		valid = true,
		channel = channel,
		countsAgainstNormalQuota = countsAgainstNormalQuota,
		protected = isProtected,
		mergePolicy = mergePolicy,
		isMixed = isMixed,
		reason = nil,
	}
end

local function computeDeliveryState(entry: { items: any, remaining: any }): string
	local items = if type(entry.items) == "table" then entry.items else {}
	local rem = if type(entry.remaining) == "table" then entry.remaining else {}
	local anyRemaining = false
	local allEqualFull = true

	if type(items.resources) == "table" then
		local remRes = if type(rem.resources) == "table" then rem.resources else {}
		for k, totalAmt in pairs(items.resources) do
			if isFiniteNumber(totalAmt) and totalAmt > 0 then
				local rAmt = tonumber(remRes[k]) or 0
				if rAmt > 0 then
					anyRemaining = true
				end
				if rAmt ~= totalAmt then
					allEqualFull = false
				end
			end
		end
	end
	if isFiniteNumber(items.shards) and items.shards > 0 then
		local rShards = tonumber(rem.shards) or 0
		if rShards > 0 then
			anyRemaining = true
		end
		if rShards ~= items.shards then
			allEqualFull = false
		end
	end
	if type(items.collectionIds) == "table" and #items.collectionIds > 0 then
		local remCols = if type(rem.collectionIds) == "table" then rem.collectionIds else {}
		if #remCols > 0 then
			anyRemaining = true
		end
		if #remCols ~= #items.collectionIds then
			allEqualFull = false
		end
	end
	if type(items.entitlements) == "table" then
		local remEnt = if type(rem.entitlements) == "table" then rem.entitlements else {}
		for k, totalCnt in pairs(items.entitlements) do
			if isFiniteNumber(totalCnt) and totalCnt > 0 then
				local rCnt = tonumber(remEnt[k]) or 0
				if rCnt > 0 then
					anyRemaining = true
				end
				if rCnt ~= totalCnt then
					allEqualFull = false
				end
			end
		end
	end

	if not anyRemaining then
		return "FullyDelivered"
	elseif allEqualFull then
		return "Unclaimed"
	else
		return "PartiallyDelivered"
	end
end

-- ============================================================================
-- Schema v8 Record Fencing, Ledger Cross-Check & Capacity Reservation Helpers
-- ============================================================================

local function ensureRetentionTable(op: { [string]: any }): { [string]: any }
	if type(op.receiptRetention) ~= "table" then
		op.receiptRetention = {
			rewardReceiptCap = DurableSettlement.DEFAULT_REWARD_RECEIPT_CAP,
			duelReceiptCap = DurableSettlement.DEFAULT_DUEL_RECEIPT_CAP,
			purchaseReceiptCap = DurableSettlement.DEFAULT_PURCHASE_RECEIPT_CAP,
			archivedRewardEpoch = 0,
			archivedDuelEpoch = 0,
			archivedCounts = { reward = 0, duel = 0, purchase = 0 },
		}
	end
	if type(op.receiptRetention.archivedCounts) ~= "table" then
		op.receiptRetention.archivedCounts = { reward = 0, duel = 0, purchase = 0 }
	end
	return op.receiptRetention
end

local function ensurePendingIntentsTable(op: { [string]: any }): { [string]: any }
	if type(op.pendingIntents) ~= "table" then
		op.pendingIntents = {}
	end
	return op.pendingIntents
end

local function targetReceiptMapForKind(kind: string): string
	if kind == DurableSettlement.OPERATION_KINDS.DuelResult or kind == DurableSettlement.OPERATION_KINDS.ArenaResult then
		return "duelReceipts"
	elseif kind == DurableSettlement.OPERATION_KINDS.PurchaseReceipt then
		return "purchaseReceipts"
	end
	return "rewardReceipts"
end

-- R3.3.1-A: Cross-ledger receipt collision lookup (checks rewardReceipts, duelReceipts, purchaseReceipts, recentTransitions)
local function findExistingReceiptAcrossLedgers(op: { [string]: any }, opId: string): (string?, any?)
	if type(op.rewardReceipts) == "table" and op.rewardReceipts[opId] ~= nil then
		return "rewardReceipts", op.rewardReceipts[opId]
	end
	if type(op.duelReceipts) == "table" and op.duelReceipts[opId] ~= nil then
		return "duelReceipts", op.duelReceipts[opId]
	end
	if type(op.purchaseReceipts) == "table" and op.purchaseReceipts[opId] ~= nil then
		return "purchaseReceipts", op.purchaseReceipts[opId]
	end
	if type(op.recentTransitions) == "table" then
		for _, trId in ipairs(op.recentTransitions) do
			if trId == opId then
				return "recentTransitions", { operationId = opId, kind = "Transition" }
			end
		end
	end
	return nil, nil
end

-- R3.3.1-A: Verify existing pendingIntent matches expectedKind & fingerprint BEFORE any mutation or deletion
local function verifyExistingIntent(op: { [string]: any }, opId: string, expectedKind: string, fp: string): (boolean, boolean, string?)
	if type(op.pendingIntents) ~= "table" then
		return true, false, nil
	end
	local existing = op.pendingIntents[opId]
	if existing == nil then
		return true, false, nil
	end
	if type(existing) ~= "table" then
		return false, true, "IntentContentMismatch: bozuk bekleyen intent kaydı"
	end
	if existing.operationKind ~= expectedKind or existing.fingerprint ~= fp then
		return false, true, string.format(
			"IntentContentMismatch: mevcut intent (%s) ile gönderilen işlem (%s) veya içerik uyuşmuyor",
			tostring(existing.operationKind),
			tostring(expectedKind)
		)
	end
	return true, true, nil
end

local function countPendingIntentsForLedger(intents: any, ledgerMapName: string, excludeOpId: string?): number
	if type(intents) ~= "table" then
		return 0
	end
	local n = 0
	for opId, intent in pairs(intents) do
		if opId ~= excludeOpId and type(intent) == "table" and type(intent.operationKind) == "string" then
			if targetReceiptMapForKind(intent.operationKind) == ledgerMapName then
				n += 1
			end
		end
	end
	return n
end

local function countPendingIntentNormalQuota(intents: any, excludeOpId: string?): number
	if type(intents) ~= "table" then
		return 0
	end
	local n = 0
	for opId, intent in pairs(intents) do
		if opId ~= excludeOpId and type(intent) == "table" and intent.operationKind == DurableSettlement.OPERATION_KINDS.DurableReward then
			local pr = type(intent.immutableOutcome) == "table" and intent.immutableOutcome.pendingReward
			if type(pr) == "table" then
				local cls = classifyPendingReward(pr)
				if cls.valid and cls.countsAgainstNormalQuota then
					n += 1
				end
			end
		end
	end
	return n
end

local function findPendingRewardIdInIntents(intents: any, rewardId: string, excludeOpId: string?): string?
	if type(intents) ~= "table" then
		return nil
	end
	for opId, intent in pairs(intents) do
		if opId ~= excludeOpId and type(intent) == "table" and type(intent.immutableOutcome) == "table" then
			local out = intent.immutableOutcome
			if type(out.pendingReward) == "table" and out.pendingReward.rewardId == rewardId then
				return opId
			end
			if out.deliverToPaidPending == true then
				local paidRid = out.rewardId or ("Paid:" .. tostring(opId))
				if paidRid == rewardId then
					return opId
				end
			end
		end
	end
	return nil
end

-- R3.3.1-B: Defense-in-depth epoch archival guard (rejects BOTH omitted epoch and <= archivedEpoch when archive is active)
local function checkEpochArchiveBoundary(reqEpoch: any, archivedEpoch: number): (boolean, string?)
	if archivedEpoch <= 0 then
		return true, nil
	end
	if reqEpoch == nil or not isPosInt(reqEpoch) then
		return false, "EpochRequiredWhenArchiveActive: arşiv sınırı aktifken geçerli pozitif epoch zorunludur"
	end
	if reqEpoch <= archivedEpoch then
		return false, "ArchivedEpochOperationRejected: arşivlenmiş epoch işlemi tekrar uygulanamaz"
	end
	return true, nil
end

-- R3.3.1-D: Mandatory fencing for ALL authoritative player mutations
local function validateBaseRequest(req: any, expectedKind: string?, requireFence: boolean?): (boolean, string?)
	if type(req) ~= "table" then
		return false, "InvalidRequest: istek tablo olmalı"
	end
	if type(req.operationId) ~= "string" or req.operationId == "" or #req.operationId > DurableSettlement.MAX_OPERATION_ID_LENGTH then
		return false, "InvalidOperationId: geçersiz veya boş operationId"
	end
	if expectedKind ~= nil and req.operationKind ~= expectedKind then
		return false, string.format("InvalidOperationKind: beklenen '%s', gelen '%s'", expectedKind, tostring(req.operationKind))
	end
	if not isPosInt(req.userId) then
		return false, "InvalidUserId: userId pozitif tam sayı olmalı"
	end
	if type(req.source) ~= "string" or req.source == "" then
		return false, "InvalidSource: kaynak belirtilmeli"
	end
	if req.createdAt ~= nil and not isNonNegNum(req.createdAt) then
		return false, "InvalidCreatedAt: createdAt negatif olmayan sonlu sayı olmalı"
	end

	local enforceFence = (requireFence ~= false)
	if enforceFence then
		if type(req.expectedSessionId) ~= "string" or req.expectedSessionId == "" then
			return false, "MissingFenceSessionId: expectedSessionId zorunludur"
		end
		if not isNonNegInt(req.expectedRevision) then
			return false, "MissingFenceRevision: expectedRevision negatif olmayan tam sayı olarak zorunludur"
		end
		if not isPosInt(req.expectedGeneration) then
			return false, "MissingFenceGeneration: expectedGeneration pozitif tam sayı olarak zorunludur"
		end
		if not isNonNegNum(req.now) then
			return false, "MissingFenceTimestamp: now negatif olmayan sonlu zaman damgası olarak zorunludur"
		end
	else
		if req.expectedRevision ~= nil and not isNonNegInt(req.expectedRevision) then
			return false, "InvalidExpectedRevision: expectedRevision negatif olmayan tam sayı olmalı"
		end
		if req.expectedGeneration ~= nil and not isPosInt(req.expectedGeneration) then
			return false, "InvalidExpectedGeneration: expectedGeneration pozitif tam sayı olmalı"
		end
	end
	return true, nil
end

local function validateRecordAndFence(oldData: any, req: { [string]: any }, meta: { [string]: any }?): (boolean, string?)
	if type(oldData) ~= "table" then
		return false, "MissingRecord: yetkili oyuncu kaydı bulunamadı"
	end
	local ver = oldData.schemaVersion
	if ver ~= DurableSettlement.TARGET_SCHEMA_VERSION then
		if isFiniteNumber(ver) and ver < DurableSettlement.TARGET_SCHEMA_VERSION then
			return false, string.format("SchemaVersionMismatch: aktif kayıt v%d; v8 yazımı engellendi", ver)
		end
		return false, string.format("UnsupportedSchemaVersion: %s", tostring(ver))
	end
	if type(oldData.profile) ~= "table" or type(oldData.kingdom) ~= "table" or type(oldData.operations) ~= "table" then
		return false, "CorruptV8Record: zorunlu profile/kingdom/operations bölümleri eksik"
	end

	local op = oldData.operations
	local fence = op.sessionFence
	if type(fence) ~= "table" then
		return false, "CorruptV8Record: operations.sessionFence eksik"
	end

	if type(fence.sessionId) ~= "string" or fence.sessionId == "" or fence.sessionId ~= req.expectedSessionId then
		return false, "SessionFenceMismatch: aktif oturum sahipliği uyuşmuyor veya kilit serbest bırakılmış"
	end

	if not isFiniteNumber(fence.sessionLockExpiresAt) or fence.sessionLockExpiresAt <= 0 or req.now > fence.sessionLockExpiresAt then
		return false, "SessionLockExpired: oturum kilidi süresi dolmuş veya geçersiz"
	end

	local curGen = tonumber(oldData.kingdom.generation) or 0
	if curGen ~= req.expectedGeneration then
		if meta then
			meta.conflict = true
			meta.authoritativeGeneration = curGen
			meta.authoritativeRevision = tonumber(op.saveRevision) or 0
		end
		return false, string.format("GenerationMismatch: beklenen %d, mevcut %d", req.expectedGeneration, curGen)
	end

	local curRev = tonumber(op.saveRevision) or 0
	if curRev ~= req.expectedRevision then
		if meta then
			meta.conflict = true
			meta.authoritativeRevision = curRev
			meta.authoritativeGeneration = curGen
		end
		if req.expectedRevision > curRev then
			return false, string.format("FutureRevisionRejected: beklenen %d > mevcut %d", req.expectedRevision, curRev)
		end
		return false, string.format("RevisionMismatch: beklenen %d, mevcut %d", req.expectedRevision, curRev)
	end

	return true, nil
end

-- ============================================================================
-- Shared Outcome Validators (Reused by CommitIntent & Commit* — R3.3.1-A)
-- ============================================================================

local function validateGrantBag(bag: any, allowPaidEntitlements: boolean, requireArrayCollections: boolean?): (boolean, string?)
	if type(bag) ~= "table" then
		return false, "InvalidGrantBag: tablo olmalı"
	end
	if bag.resources ~= nil then
		if type(bag.resources) ~= "table" then
			return false, "InvalidResources: resources tablo olmalı"
		end
		for resId, amt in pairs(bag.resources) do
			if not NORMAL_RESOURCE_SET[resId] then
				return false, "InvalidResourceId: desteklenmeyen kaynak '" .. tostring(resId) .. "'"
			end
			if not isNonNegNum(amt) then
				return false, "InvalidResourceAmount: " .. tostring(resId) .. " negatif/NaN/Inf olamaz"
			end
		end
	end
	if bag.shards ~= nil and not isNonNegInt(bag.shards) then
		return false, "InvalidShards: shards negatif olmayan tam sayı olmalı"
	end
	if bag.collectionIds ~= nil then
		if type(bag.collectionIds) ~= "table" then
			return false, "InvalidCollectionIds: collectionIds tablo olmalı"
		end
		if isArrayTable(bag.collectionIds) then
			local seen: { [string]: boolean } = {}
			for _, cid in ipairs(bag.collectionIds) do
				if type(cid) ~= "string" or cid == "" then
					return false, "InvalidCollectionId: boş itemId"
				end
				if seen[cid] then
					return false, "DuplicateCollectionId: mükerrer koleksiyon kimliği '" .. cid .. "'"
				end
				seen[cid] = true
			end
		elseif requireArrayCollections then
			return false, "InvalidCollectionIds: bekleyen ödül collectionIds benzersiz string dizisi olmalı"
		else
			for itemId, stageOrBool in pairs(bag.collectionIds) do
				if type(itemId) ~= "string" or itemId == "" then
					return false, "InvalidCollectionId: boş itemId"
				end
				if type(stageOrBool) == "number" then
					if not isPosInt(stageOrBool) or stageOrBool > 4 then
						return false, "InvalidCollectionStage: stage 1..4 tam sayı olmalı"
					end
				elseif stageOrBool ~= true then
					return false, "InvalidCollectionValue: true veya 1..4 stage olmalı"
				end
			end
		end
	end
	if bag.entitlements ~= nil then
		if not allowPaidEntitlements then
			return false, "EntitlementsNotAllowedHere: entitlements bu kanalda desteklenmiyor"
		end
		if type(bag.entitlements) ~= "table" then
			return false, "InvalidEntitlements: entitlements tablo olmalı"
		end
		for entId, qty in pairs(bag.entitlements) do
			if type(entId) ~= "string" or entId == "" then
				return false, "InvalidEntitlementId: boş entitlement kimliği"
			end
			if not isPosInt(qty) then
				return false, "InvalidEntitlementQty: entitlement miktarı pozitif tam sayı olmalı"
			end
		end
	end
	return true, nil
end

local function validateDurableRewardOutcome(outcome: any): (boolean, string?)
	if type(outcome) ~= "table" then
		return false, "InvalidOutcome: immutableOutcome tablo olmalı"
	end
	local okBag, bagErr = validateGrantBag(outcome, false, false)
	if not okBag then
		return false, bagErr
	end
	if outcome.kingXP ~= nil and not isNonNegInt(outcome.kingXP) then
		return false, "InvalidKingXP: negatif olmayan tam sayı olmalı"
	end
	if outcome.kingLevel ~= nil and not isPosInt(outcome.kingLevel) then
		return false, "InvalidKingLevel: pozitif tam sayı olmalı"
	end
	if outcome.pendingReward ~= nil then
		local pr = outcome.pendingReward
		if type(pr) ~= "table" or type(pr.rewardId) ~= "string" or pr.rewardId == "" then
			return false, "InvalidPendingReward: rewardId gerekli"
		end
		if not VALID_PENDING_CATEGORIES[pr.category] then
			return false, "InvalidPendingCategory: geçersiz kategori"
		end
		local okPrBag, prBagErr = validateGrantBag(pr.items, pr.category == "PaidEntitlement", false)
		if not okPrBag then
			return false, "InvalidPendingItems: " .. tostring(prBagErr)
		end
	end
	return true, nil
end

local function validateCompetitiveOutcome(opId: string, expectedMode: string, outcome: any): (boolean, string?)
	if type(outcome) ~= "table" then
		return false, "InvalidOutcome: immutableOutcome tablo olmalı"
	end
	if outcome.mode ~= expectedMode then
		return false, string.format("ModeMismatch: beklenen '%s', gelen '%s'", expectedMode, tostring(outcome.mode))
	end
	if outcome.result == "Cancelled" then
		return false, "CancelledMatchProducesNoStats: iptal edilen maç istatistik üretmez"
	end
	if not VALID_DUEL_OUTCOMES[outcome.result] then
		return false, "InvalidMatchResult: Win/Loss/Draw olmalı"
	end
	local expectedPrefix = expectedMode .. ":"
	if string.sub(opId, 1, #expectedPrefix) ~= expectedPrefix then
		return false, "ModeScopedOperationIdRequired: operationId '" .. expectedPrefix .. "' ile başlamalı"
	end
	if outcome.resources ~= nil or outcome.shards ~= nil or outcome.collectionIds ~= nil or outcome.kingXP ~= nil then
		return false, "ZeroEconomicRewardPolicy: Düello/Arena ekonomik ödül üretemez"
	end
	return true, nil
end

local function validatePurchaseOutcome(outcome: any): (boolean, string?)
	if type(outcome) ~= "table" or type(outcome.productId) ~= "string" or outcome.productId == "" then
		return false, "InvalidPurchaseOutcome: productId gerekli"
	end
	local okBag, bagErr = validateGrantBag(outcome.items or outcome, true, false)
	if not okBag then
		return false, bagErr
	end
	return true, nil
end

local function countNormalPendingQuota(normalList: { any }): number
	local n = 0
	for _, entry in ipairs(normalList) do
		if type(entry) == "table" and entry.category ~= "ProtectedMigrationCompensation" then
			n += 1
		end
	end
	return n
end

local function findPendingReward(pendingRewards: { normal: { any }, paid: { any } }, rewardId: string): (string?, number?, any?)
	if type(pendingRewards.normal) == "table" then
		for idx, entry in ipairs(pendingRewards.normal) do
			if type(entry) == "table" and entry.rewardId == rewardId then
				return "normal", idx, entry
			end
		end
	end
	if type(pendingRewards.paid) == "table" then
		for idx, entry in ipairs(pendingRewards.paid) do
			if type(entry) == "table" and entry.rewardId == rewardId then
				return "paid", idx, entry
			end
		end
	end
	return nil, nil, nil
end

local function hasRemainingItems(rem: { [string]: any }): boolean
	if type(rem.resources) == "table" then
		for _, v in pairs(rem.resources) do
			if isFiniteNumber(v) and v > 0 then
				return true
			end
		end
	end
	if isFiniteNumber(rem.shards) and rem.shards > 0 then
		return true
	end
	if hasNonEmptyCollectionIds(rem.collectionIds) then
		return true
	end
	if type(rem.entitlements) == "table" then
		for _, v in pairs(rem.entitlements) do
			if isFiniteNumber(v) and v > 0 then
				return true
			end
		end
	end
	return false
end

local function applyGrantBagToRecord(rec: { [string]: any }, bag: { [string]: any })
	if type(bag.resources) == "table" then
		for resId, amt in pairs(bag.resources) do
			if NORMAL_RESOURCE_SET[resId] and amt > 0 then
				rec.kingdom.resources[resId] = (tonumber(rec.kingdom.resources[resId]) or 0) + amt
			end
		end
	end
	if isPosInt(bag.shards) then
		rec.profile.shards = (tonumber(rec.profile.shards) or 0) + bag.shards
	end
	if type(bag.collectionIds) == "table" then
		if isArrayTable(bag.collectionIds) then
			for _, itemId in ipairs(bag.collectionIds) do
				if type(itemId) == "string" and itemId ~= "" then
					local cur = rec.profile.collection[itemId]
					if type(cur) ~= "table" or not isPosInt(cur.stage) then
						rec.profile.collection[itemId] = { stage = 1 }
					end
				end
			end
		else
			for itemId, stageOrBool in pairs(bag.collectionIds) do
				local targetStage = if type(stageOrBool) == "number" then stageOrBool else 1
				local cur = rec.profile.collection[itemId]
				if type(cur) == "table" and isPosInt(cur.stage) then
					if targetStage > cur.stage then
						cur.stage = targetStage
					end
				else
					rec.profile.collection[itemId] = { stage = targetStage }
				end
			end
		end
	end
	if type(bag.entitlements) == "table" then
		if type(rec.profile.permanentUnlocks) ~= "table" then
			rec.profile.permanentUnlocks = {}
		end
		for entId, qty in pairs(bag.entitlements) do
			if entId == "RoyalSpinPaid" then
				rec.profile.royalSpinEntitlements.paid = (tonumber(rec.profile.royalSpinEntitlements.paid) or 0) + qty
			else
				local cur = rec.profile.permanentUnlocks[entId]
				if type(cur) == "number" then
					rec.profile.permanentUnlocks[entId] = cur + qty
				else
					rec.profile.permanentUnlocks[entId] = qty
				end
			end
		end
	end
end

-- R3.3.1-C: Cache-bypassing authoritative read via read-only UpdateAsync probe (matches SessionLockStore.VerifyAuthoritativeRecord)
local function readAuthoritativeRecord(adapter: any, key: string): (boolean, any?, string?)
	if type(adapter) ~= "table" or type(adapter.UpdateAsync) ~= "function" then
		return false, nil, "InvalidAdapter: yetkili okuma için UpdateAsync gerekli"
	end
	local captured: any = nil
	local probeCalled = false
	local ok, err = pcall(function()
		adapter:UpdateAsync(key, function(oldData)
			probeCalled = true
			captured = deepCopy(oldData)
			return nil -- Read-only probe: zero write, bypasses DataStore read cache
		end)
	end)
	if not ok then
		return false, nil, tostring(err)
	end
	if not probeCalled then
		return false, nil, "AuthoritativeProbeNotExecuted"
	end
	return true, captured, nil
end

-- R3.3.1-C: Fail-closed error classification. NEVER downgrade an uncertain write error to DefinitiveFailure by keyword matching!
local function classifyUncertainError(errVal: any, transformReturnedNonNil: boolean): (string, string)
	if not transformReturnedNonNil and type(errVal) == "table" and errVal.definitivePreWrite == true then
		return DurableSettlement.STATUS.DefinitiveFailure, tostring(errVal.message or errVal.reason or "PreWriteDefinitiveFailure")
	end
	-- Any other adapter error (especially after transform returned a payload, or any unrecognized error string)
	-- MUST remain Unknown until verified via cache-bypassing authoritative reconciliation!
	local errStr = if type(errVal) == "table" then tostring(errVal.message or errVal.reason or "AdapterError") else tostring(errVal)
	return DurableSettlement.STATUS.Unknown, errStr
end

local function runCoordinatedUpdate(
	adapter: any,
	coordinator: any?,
	userId: number,
	kind: string,
	opId: string,
	transformFactory: () -> ((any) -> any?, () -> any),
	coordOpts: { [string]: any }?
): any
	if type(adapter) ~= "table" or type(adapter.UpdateAsync) ~= "function" then
		return {
			status = DurableSettlement.STATUS.DefinitiveFailure,
			reason = "InvalidAdapter: UpdateAsync bulunamadı",
			purchaseDecision = "NotProcessedYet",
		}
	end

	local function execute(): any
		local key = DurableSettlement.GetPlayerKey(userId)
		local innerTransform, readOutcomeFn = transformFactory()
		local transformReturnedNonNil = false

		local wrappedTransform = function(oldData: any): any?
			local out = innerTransform(oldData)
			if out ~= nil then
				transformReturnedNonNil = true
			end
			return out
		end

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, wrappedTransform)
		end)

		local meta = readOutcomeFn()
		if meta.aborted == true then
			return {
				status = meta.abortStatus or DurableSettlement.STATUS.DefinitiveFailure,
				reason = meta.abortReason or "İşlem ön kontrolde reddedildi",
				isDuplicate = meta.isDuplicate == true,
				conflict = meta.conflict == true,
				authoritativeRevision = meta.authoritativeRevision,
				authoritativeGeneration = meta.authoritativeGeneration,
				newRevision = meta.newRevision,
				authoritativeRecord = meta.authoritativeRecord,
				purchaseDecision = meta.purchaseDecision or "NotProcessedYet",
			}
		end

		if not ok then
			local status, errStr = classifyUncertainError(updated, transformReturnedNonNil)
			if status == DurableSettlement.STATUS.Unknown and coordinator then
				coordinator:SetUnknownState(userId, opId, kind, errStr)
			end
			return {
				status = status,
				reason = errStr,
				isDuplicate = false,
				purchaseDecision = "NotProcessedYet",
			}
		end

		if updated == nil then
			if transformReturnedNonNil then
				if coordinator then
					coordinator:SetUnknownState(userId, opId, kind, "UpdateAsync returned nil after non-nil transform")
				end
				return {
					status = DurableSettlement.STATUS.Unknown,
					reason = "UpdateAsync yazım sonrası boş döndü (belirsiz)",
					isDuplicate = false,
					purchaseDecision = "NotProcessedYet",
				}
			end
			return {
				status = DurableSettlement.STATUS.DefinitiveFailure,
				reason = "UpdateAsync nil döndü",
				isDuplicate = false,
				purchaseDecision = "NotProcessedYet",
			}
		end

		local newRev = updated.operations and updated.operations.saveRevision or meta.newRevision
		local newGen = updated.kingdom and updated.kingdom.generation or nil
		if coordinator then
			coordinator:RecordSyncedState(userId, newRev, newGen)
		end

		return {
			status = DurableSettlement.STATUS.Committed,
			reason = nil,
			isDuplicate = meta.isDuplicate == true,
			newRevision = newRev,
			authoritativeRecord = deepCopy(updated),
			appliedSummary = meta.appliedSummary,
			purchaseDecision = meta.purchaseDecision or "PurchaseGranted",
		}
	end

	if coordinator then
		return coordinator:Run(userId, kind, opId, execute, coordOpts)
	end
	return execute()
end

-- ============================================================================
-- R3.3-E / R3.3.1-A: Durable Intent Registration (Pre-Commit Recovery Contract)
-- ============================================================================

function DurableSettlement.CommitIntent(adapter: any, req: { [string]: any }, coordinator: any?): any
	local okBase, baseErr = validateBaseRequest(req, nil, true)
	if not okBase then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = baseErr }
	end
	if type(req.targetKind) ~= "string" or not RECOVERABLE_INTENT_KINDS[req.targetKind] then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "UnsupportedIntentTargetKind: yalnızca kurtarılabilir işlem türleri intent olabilir" }
	end

	-- Validate immutableOutcome BEFORE persisting durable intent!
	local okOutcome, outcomeErr
	if req.targetKind == DurableSettlement.OPERATION_KINDS.DurableReward then
		okOutcome, outcomeErr = validateDurableRewardOutcome(req.immutableOutcome)
	elseif req.targetKind == DurableSettlement.OPERATION_KINDS.DuelResult then
		okOutcome, outcomeErr = validateCompetitiveOutcome(req.operationId, "ArmyDuel", req.immutableOutcome)
	elseif req.targetKind == DurableSettlement.OPERATION_KINDS.ArenaResult then
		okOutcome, outcomeErr = validateCompetitiveOutcome(req.operationId, "CollectionArena", req.immutableOutcome)
	elseif req.targetKind == DurableSettlement.OPERATION_KINDS.PurchaseReceipt then
		okOutcome, outcomeErr = validatePurchaseOutcome(req.immutableOutcome)
	end
	if not okOutcome then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = outcomeErr }
	end

	local fp = DurableSettlement.ComputeOutcomeFingerprint(req.targetKind, req.immutableOutcome)
	local now = req.createdAt or req.now

	return runCoordinatedUpdate(adapter, coordinator, req.userId, DurableSettlement.OPERATION_KINDS.CommitIntent, req.operationId, function()
		local meta: { [string]: any } = {}
		local function transform(oldData: any): any?
			meta = {}
			local okFence, fenceErr = validateRecordAndFence(oldData, req, meta)
			if not okFence then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = fenceErr
				return nil
			end

			local rec = deepCopy(oldData)
			local op = rec.operations
			local retention = ensureRetentionTable(op)
			local targetMapName = targetReceiptMapForKind(req.targetKind)

			-- Defense-in-depth archive epoch guard
			if targetMapName == "rewardReceipts" then
				local okEp, epErr = checkEpochArchiveBoundary(req.epoch, tonumber(retention.archivedRewardEpoch) or 0)
				if not okEp then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
					meta.abortReason = epErr
					return nil
				end
			elseif targetMapName == "duelReceipts" then
				local okEp, epErr = checkEpochArchiveBoundary(req.epoch, tonumber(retention.archivedDuelEpoch) or 0)
				if not okEp then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
					meta.abortReason = epErr
					return nil
				end
			end

			-- Cross-ledger receipt collision check
			local foundLedger, existingReceipt = findExistingReceiptAcrossLedgers(op, req.operationId)
			if existingReceipt ~= nil then
				if foundLedger == targetMapName and existingReceipt.kind == req.targetKind and existingReceipt.fingerprint == fp then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.Committed
					meta.isDuplicate = true
					meta.newRevision = op.saveRevision
					meta.authoritativeRecord = rec
					return nil
				end
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = if foundLedger ~= targetMapName
					then "OperationIdLedgerCollision: aynı operationId farklı makbuz defterinde kayıtlı"
					else "OperationContentMismatch: aynı operationId farklı tür veya içerikle kayıtlı"
				return nil
			end

			local intents = ensurePendingIntentsTable(op)
			local existingIntent = intents[req.operationId]
			if existingIntent ~= nil then
				if existingIntent.operationKind == req.targetKind and existingIntent.fingerprint == fp then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.Committed
					meta.isDuplicate = true
					meta.newRevision = op.saveRevision
					meta.authoritativeRecord = rec
					return nil
				end
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = "OperationContentMismatch: bekleyen intent türü veya içeriği uyuşmuyor"
				return nil
			end

			-- Reserve receipt capacity at CommitIntent time so accepted intents can NEVER be starved later!
			-- R3.4-A1: rewardReceipts cap counts only grant receipts (excludes PendingRewardClaim redemptions).
			local cap = if targetMapName == "rewardReceipts"
				then (tonumber(retention.rewardReceiptCap) or DurableSettlement.DEFAULT_REWARD_RECEIPT_CAP)
				elseif targetMapName == "duelReceipts" then (tonumber(retention.duelReceiptCap) or DurableSettlement.DEFAULT_DUEL_RECEIPT_CAP)
				else (tonumber(retention.purchaseReceiptCap) or DurableSettlement.DEFAULT_PURCHASE_RECEIPT_CAP)
			local existingLedgerCount = if targetMapName == "rewardReceipts"
				then countGrantReceiptsInRewardLedger(op.rewardReceipts)
				else countMapEntries(op[targetMapName])
			local usedSlots = existingLedgerCount + countPendingIntentsForLedger(intents, targetMapName, nil)
			if usedSlots >= cap then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = string.format("ReceiptLedgerCapReached: %s kapasitesi dolu (%d/%d, intent rezervi dahil)", targetMapName, usedSlots, cap)
				return nil
			end

			-- Reserve pending reward quota & rewardId uniqueness at CommitIntent time
			if req.targetKind == DurableSettlement.OPERATION_KINDS.DurableReward and type(req.immutableOutcome.pendingReward) == "table" then
				local pr = req.immutableOutcome.pendingReward
				local cls = classifyPendingReward(pr)
				if not cls.valid then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
					meta.abortReason = cls.reason
					return nil
				end
				if findPendingReward(rec.kingdom.pendingRewards, pr.rewardId) ~= nil or findPendingRewardIdInIntents(intents, pr.rewardId, nil) ~= nil then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
					meta.abortReason = "DuplicatePendingRewardId: bekleyen ödül kimliği zaten mevcut veya rezerve"
					return nil
				end
				if cls.countsAgainstNormalQuota then
					local usedQuota = countNormalPendingQuota(rec.kingdom.pendingRewards.normal) + countPendingIntentNormalQuota(intents, nil)
					if usedQuota >= DurableSettlement.PENDING_REWARD_QUOTA_NORMAL then
						meta.aborted = true
						meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
						meta.abortReason = string.format("PendingRewardQuotaFull: normal kota dolu (%d/%d, intent rezervi dahil)", usedQuota, DurableSettlement.PENDING_REWARD_QUOTA_NORMAL)
						return nil
					end
				end
			end

			-- R6 Task I: Validate optional serializable overflowPolicy (NO functions allowed in persistent intents!)
			local sanitizedOverflowPolicy: { [string]: any }? = nil
			if req.overflowPolicy ~= nil then
				if type(req.overflowPolicy) ~= "table" or type(req.overflowPolicy.mode) ~= "string" or req.overflowPolicy.mode == "" then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
					meta.abortReason = "InvalidOverflowPolicy: serileştirilebilir policy tablosu ve mode gerekli"
					return nil
				end
				for k, v in pairs(req.overflowPolicy) do
					if type(v) == "function" then
						meta.aborted = true
						meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
						meta.abortReason = "ForbiddenFunctionInOverflowPolicy: fonksiyon kalıcı intent içine kaydedilemez (" .. tostring(k) .. ")"
						return nil
					end
				end
				sanitizedOverflowPolicy = {
					mode = req.overflowPolicy.mode,
					rewardId = req.overflowPolicy.rewardId or ("Overflow:" .. req.operationId),
					category = req.overflowPolicy.category,
					rewardType = req.overflowPolicy.rewardType or "SpecialReward",
					source = req.overflowPolicy.source or req.source,
				}
				-- Reserve normal pending quota & rewardId uniqueness at CommitIntent time!
				if findPendingReward(rec.kingdom.pendingRewards, sanitizedOverflowPolicy.rewardId) ~= nil
					or findPendingRewardIdInIntents(intents, sanitizedOverflowPolicy.rewardId, nil) ~= nil
				then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
					meta.abortReason = "DuplicatePendingRewardId: overflowPolicy rewardId zaten mevcut veya rezerve"
					return nil
				end
				if sanitizedOverflowPolicy.category ~= "ProtectedMigrationCompensation" and sanitizedOverflowPolicy.category ~= "PaidEntitlement" then
					local usedQuota = countNormalPendingQuota(rec.kingdom.pendingRewards.normal) + countPendingIntentNormalQuota(intents, nil)
					if usedQuota >= DurableSettlement.PENDING_REWARD_QUOTA_NORMAL then
						meta.aborted = true
						meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
						meta.abortReason = string.format("PendingRewardQuotaFull: normal kota dolu (%d/%d, intent rezervi dahil)", usedQuota, DurableSettlement.PENDING_REWARD_QUOTA_NORMAL)
						return nil
					end
				end
			end

			intents[req.operationId] = {
				operationId = req.operationId,
				operationKind = req.targetKind,
				source = req.source,
				createdAt = now,
				fingerprint = fp,
				epoch = req.epoch,
				overflowPolicy = sanitizedOverflowPolicy,
				immutableOutcome = deepCopy(req.immutableOutcome),
			}
			op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
			meta.newRevision = op.saveRevision
			return rec
		end
		return transform, function()
			return meta
		end
	end)
end

-- ============================================================================
-- R3.3-D / R3.3.1-A,E: Atomic Durable Reward Commit
-- ============================================================================

function DurableSettlement.CommitDurableReward(adapter: any, req: { [string]: any }, coordinator: any?): any
	local okBase, baseErr = validateBaseRequest(req, DurableSettlement.OPERATION_KINDS.DurableReward, true)
	if not okBase then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = baseErr }
	end
	local outcome = req.immutableOutcome
	local okOutcome, outcomeErr = validateDurableRewardOutcome(outcome)
	if not okOutcome then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = outcomeErr }
	end

	local fp = DurableSettlement.ComputeOutcomeFingerprint(req.operationKind, outcome)
	local now = req.createdAt or req.now

	return runCoordinatedUpdate(adapter, coordinator, req.userId, DurableSettlement.OPERATION_KINDS.DurableReward, req.operationId, function()
		local meta: { [string]: any } = {}
		local function transform(oldData: any): any?
			meta = {}
			local okFence, fenceErr = validateRecordAndFence(oldData, req, meta)
			if not okFence then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = fenceErr
				return nil
			end

			local rec = deepCopy(oldData)
			local op = rec.operations
			local retention = ensureRetentionTable(op)

			local okEp, epErr = checkEpochArchiveBoundary(req.epoch, tonumber(retention.archivedRewardEpoch) or 0)
			if not okEp then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = epErr
				return nil
			end

			-- Cross-ledger dedup & collision check
			local foundLedger, existing = findExistingReceiptAcrossLedgers(op, req.operationId)
			if existing ~= nil then
				if foundLedger == "rewardReceipts" and existing.kind == req.operationKind and existing.fingerprint == fp then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.Committed
					meta.isDuplicate = true
					meta.newRevision = op.saveRevision
					meta.authoritativeRecord = rec
					return nil
				end
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = if foundLedger ~= "rewardReceipts"
					then "OperationIdLedgerCollision: aynı operationId farklı makbuz defterinde kayıtlı"
					else "OperationContentMismatch: aynı operationId farklı tür veya ödül içeriğiyle tekrarlandı"
				return nil
			end

			-- Verify existing intent BEFORE granting or deleting!
			local okIntent, hasMatchingIntent, intentErr = verifyExistingIntent(op, req.operationId, req.operationKind, fp)
			if not okIntent then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = intentErr
				return nil
			end

			-- Bounded ledger cap check reserving slots for OTHER accepted pendingIntents.
			-- R3.4-A1: Settling an already-accepted matching intent is NEVER blocked by cap; new non-intent grants count only grant receipts.
			if not hasMatchingIntent then
				local cap = tonumber(retention.rewardReceiptCap) or DurableSettlement.DEFAULT_REWARD_RECEIPT_CAP
				local grantCount = countGrantReceiptsInRewardLedger(op.rewardReceipts)
				local reservedByOtherIntents = countPendingIntentsForLedger(op.pendingIntents, "rewardReceipts", nil)
				if grantCount + reservedByOtherIntents >= cap then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
					meta.abortReason = string.format(
						"ReceiptLedgerCapReached: rewardReceipts kapasitesi dolu (%d+%d/%d)",
						grantCount,
						reservedByOtherIntents,
						cap
					)
					return nil
				end
			end

			-- R5 Task D: Optional atomic storage-cap split (direct grant within free cap + excess into pendingRewards)
			local grantToApply: any = outcome
			local effectivePendingSpec: any = outcome.pendingReward
			local deliveredSummary: { [string]: any }? = nil
			local overflowSummary: { [string]: any }? = nil

			if req.overflowToPending == true then
				local effCaps, capsErr = resolveEffectiveStorageCaps(req, rec)
				if capsErr ~= nil or type(effCaps) ~= "table" then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
					meta.abortReason = capsErr or "MissingStorageCapsForOverflowSplit"
					return nil
				end

				local directBag = deepCopy(outcome)
				directBag.pendingReward = nil
				local overflowItems: { [string]: any } = {}
				local hasOverflow = false

				if type(outcome.resources) == "table" then
					local directRes: { [string]: number } = {}
					local overRes: { [string]: number } = {}
					for resId, amt in pairs(outcome.resources) do
						if isFiniteNumber(amt) and amt > 0 then
							local cap = effCaps[resId]
							if cap ~= nil then
								local curBal = tonumber(rec.kingdom.resources[resId]) or 0
								local freeSpace = math.max(0, math.floor(cap) - curBal)
								local accept = math.min(amt, freeSpace)
								local excess = amt - accept
								if accept > 0 then
									directRes[resId] = accept
								end
								if excess > 0 then
									overRes[resId] = excess
									hasOverflow = true
								end
							else
								directRes[resId] = amt
							end
						end
					end
					directBag.resources = if next(directRes) ~= nil then directRes else nil
					if next(overRes) ~= nil then
						overflowItems.resources = overRes
					end
				end

				if isPosInt(outcome.shards) then
					local shardCap = effCaps.Shard
					if shardCap ~= nil then
						local curShards = tonumber(rec.profile.shards) or 0
						local freeShard = math.max(0, math.floor(shardCap) - curShards)
						local acceptShard = math.min(outcome.shards, freeShard)
						local excessShard = outcome.shards - acceptShard
						directBag.shards = if acceptShard > 0 then acceptShard else nil
						if excessShard > 0 then
							overflowItems.shards = excessShard
							hasOverflow = true
						end
					end
				end

				grantToApply = directBag
				deliveredSummary = {
					resources = if type(directBag.resources) == "table" then deepCopy(directBag.resources) else nil,
					shards = directBag.shards,
				}

				if hasOverflow then
					local ovMeta = if type(req.overflowMeta) == "table" then req.overflowMeta else {}
					local ovCategory = ovMeta.category
					if type(ovCategory) ~= "string" or ovCategory == "" then
						local hasOvRes = type(overflowItems.resources) == "table" and next(overflowItems.resources) ~= nil
						local hasOvShard = isPosInt(overflowItems.shards)
						if hasOvRes then
							ovCategory = "NormalResource" -- classifyPendingReward auto-assigns SplitOnMerge if shards/collections also present
						else
							ovCategory = "ShardOrCollection"
						end
					end
					effectivePendingSpec = {
						rewardId = ovMeta.rewardId or ("Overflow:" .. req.operationId),
						source = ovMeta.source or req.source,
						rewardType = ovMeta.rewardType or "SpecialRewardOverflow",
						category = ovCategory,
						items = overflowItems,
					}
					overflowSummary = {
						rewardId = effectivePendingSpec.rewardId,
						category = ovCategory,
						items = deepCopy(overflowItems),
					}
				end
			end

			-- Classify & validate pending reward using SchemaV8 parity rules BEFORE mutating
			local pendingEntryToInsert: any = nil
			local pendingChannel: string? = nil
			if effectivePendingSpec ~= nil then
				local pr = effectivePendingSpec
				local normalizedItems = deepCopy(pr.items)
				if normalizedItems.collectionIds ~= nil then
					normalizedItems.collectionIds = normalizePendingCollectionIds(normalizedItems.collectionIds)
				end
				local prForClassify = { category = pr.category, items = normalizedItems }
				local cls = classifyPendingReward(prForClassify)
				if not cls.valid or not cls.channel or not cls.mergePolicy then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
					meta.abortReason = cls.reason or "Geçersiz bekleyen ödül"
					return nil
				end
				if findPendingReward(rec.kingdom.pendingRewards, pr.rewardId) ~= nil
					or findPendingRewardIdInIntents(op.pendingIntents, pr.rewardId, if hasMatchingIntent then req.operationId else nil) ~= nil
				then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
					meta.abortReason = "DuplicatePendingRewardId: bekleyen ödül kimliği zaten mevcut"
					return nil
				end
				if cls.countsAgainstNormalQuota then
					local used = countNormalPendingQuota(rec.kingdom.pendingRewards.normal)
						+ countPendingIntentNormalQuota(op.pendingIntents, if hasMatchingIntent then req.operationId else nil)
					if used >= DurableSettlement.PENDING_REWARD_QUOTA_NORMAL then
						meta.aborted = true
						meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
						meta.abortReason = string.format("PendingRewardQuotaFull: normal kota dolu (%d/%d); eski ödül silinmez", used, DurableSettlement.PENDING_REWARD_QUOTA_NORMAL)
						return nil
					end
				end
				pendingChannel = cls.channel
				pendingEntryToInsert = {
					rewardId = pr.rewardId,
					source = pr.source or req.source,
					rewardType = pr.rewardType or "Reward",
					category = pr.category,
					protected = cls.protected,
					mergePolicy = cls.mergePolicy,
					operationId = req.operationId,
					createdAt = now,
					items = deepCopy(normalizedItems),
					remaining = deepCopy(normalizedItems),
					deliveryState = "Unclaimed",
					partialDelivery = { claimCount = 0 },
				}
			end

			-- Apply atomic grants
			applyGrantBagToRecord(rec, grantToApply)

			if isPosInt(outcome.kingXP) then
				rec.profile.kingXP = (tonumber(rec.profile.kingXP) or 0) + outcome.kingXP
			end
			if isPosInt(outcome.kingLevel) and outcome.kingLevel > (tonumber(rec.profile.kingLevel) or 1) then
				rec.profile.kingLevel = outcome.kingLevel
			end

			if type(outcome.firstClear) == "table" then
				local fc = outcome.firstClear
				if type(fc.stageId) == "string" and fc.stageId ~= "" then
					rec.profile.dungeon.firstClears[fc.stageId] = true
				end
				if isPosInt(fc.floor) and fc.floor > (tonumber(rec.profile.dungeon.highestFloor) or 0) then
					rec.profile.dungeon.highestFloor = fc.floor
				end
				if type(fc.stageId) == "string" and isNonNegNum(fc.clearSeconds) then
					local prev = rec.profile.dungeon.bestTimes[fc.stageId]
					if prev == nil or fc.clearSeconds < prev then
						rec.profile.dungeon.bestTimes[fc.stageId] = fc.clearSeconds
					end
				end
			end

			if type(outcome.cooldowns) == "table" then
				if type(rec.profile.rankingCounters) ~= "table" then
					rec.profile.rankingCounters = {}
				end
				for cdKey, cdUntil in pairs(outcome.cooldowns) do
					if type(cdKey) == "string" and isNonNegNum(cdUntil) then
						rec.profile.rankingCounters["cd:" .. cdKey] = cdUntil
					end
				end
			end

			if pendingEntryToInsert ~= nil and pendingChannel ~= nil then
				table.insert(rec.kingdom.pendingRewards[pendingChannel], pendingEntryToInsert)
			end

			if hasMatchingIntent and type(op.pendingIntents) == "table" then
				op.pendingIntents[req.operationId] = nil
			end

			op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
			op.rewardReceipts[req.operationId] = {
				operationId = req.operationId,
				kind = req.operationKind,
				status = DurableSettlement.STATUS.Committed,
				source = req.source,
				fingerprint = fp,
				committedAt = now,
				revision = op.saveRevision,
				epoch = req.epoch,
			}

			meta.newRevision = op.saveRevision
			meta.appliedSummary = {
				operationId = req.operationId,
				kind = req.operationKind,
				delivered = deliveredSummary,
				overflowPending = overflowSummary,
			}
			return rec
		end
		return transform, function()
			return meta
		end
	end)
end

-- ============================================================================
-- R3.3-E: Duel & CollectionArena Result Commits (Zero Economic Reward)
-- ============================================================================

local function commitCompetitiveResult(adapter: any, req: { [string]: any }, expectedKind: string, expectedMode: string, coordinator: any?): any
	local okBase, baseErr = validateBaseRequest(req, expectedKind, true)
	if not okBase then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = baseErr }
	end
	local outcome = req.immutableOutcome
	local okOutcome, outcomeErr = validateCompetitiveOutcome(req.operationId, expectedMode, outcome)
	if not okOutcome then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = outcomeErr }
	end

	local fp = DurableSettlement.ComputeOutcomeFingerprint(req.operationKind, outcome)
	local now = req.createdAt or req.now

	return runCoordinatedUpdate(adapter, coordinator, req.userId, expectedKind, req.operationId, function()
		local meta: { [string]: any } = {}
		local function transform(oldData: any): any?
			meta = {}
			local okFence, fenceErr = validateRecordAndFence(oldData, req, meta)
			if not okFence then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = fenceErr
				return nil
			end

			local rec = deepCopy(oldData)
			local op = rec.operations
			local retention = ensureRetentionTable(op)

			local okEp, epErr = checkEpochArchiveBoundary(req.epoch, tonumber(retention.archivedDuelEpoch) or 0)
			if not okEp then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = epErr
				return nil
			end

			local foundLedger, existing = findExistingReceiptAcrossLedgers(op, req.operationId)
			if existing ~= nil then
				if foundLedger == "duelReceipts" and existing.kind == expectedKind and existing.fingerprint == fp then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.Committed
					meta.isDuplicate = true
					meta.newRevision = op.saveRevision
					meta.authoritativeRecord = rec
					return nil
				end
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = if foundLedger ~= "duelReceipts"
					then "OperationIdLedgerCollision: aynı operationId farklı makbuz defterinde kayıtlı"
					else "OperationContentMismatch: aynı maç kimliği farklı tür veya sonuçla tekrarlandı"
				return nil
			end

			local okIntent, hasMatchingIntent, intentErr = verifyExistingIntent(op, req.operationId, expectedKind, fp)
			if not okIntent then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = intentErr
				return nil
			end

			if not hasMatchingIntent then
				local cap = tonumber(retention.duelReceiptCap) or DurableSettlement.DEFAULT_DUEL_RECEIPT_CAP
				local reservedByOtherIntents = countPendingIntentsForLedger(op.pendingIntents, "duelReceipts", nil)
				if countMapEntries(op.duelReceipts) + reservedByOtherIntents >= cap then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
					meta.abortReason = string.format(
						"ReceiptLedgerCapReached: duelReceipts kapasitesi dolu (%d+%d/%d)",
						countMapEntries(op.duelReceipts),
						reservedByOtherIntents,
						cap
					)
					return nil
				end
			end

			if expectedMode == "ArmyDuel" then
				local ds = rec.profile.duelStats
				if outcome.result == "Win" then
					ds.wins = (tonumber(ds.wins) or 0) + 1
				elseif outcome.result == "Loss" then
					ds.losses = (tonumber(ds.losses) or 0) + 1
				elseif outcome.result == "Draw" then
					ds.draws = (tonumber(ds.draws) or 0) + 1
				end
			else
				local as = rec.profile.arenaStats
				if outcome.result == "Win" then
					as.arenaWins = (tonumber(as.arenaWins) or 0) + 1
				elseif outcome.result == "Loss" then
					as.arenaLosses = (tonumber(as.arenaLosses) or 0) + 1
				elseif outcome.result == "Draw" then
					as.arenaDraws = (tonumber(as.arenaDraws) or 0) + 1
				end
				as.arenaMatchesPlayed = (tonumber(as.arenaMatchesPlayed) or 0) + 1
			end

			if hasMatchingIntent and type(op.pendingIntents) == "table" then
				op.pendingIntents[req.operationId] = nil
			end

			op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
			op.duelReceipts[req.operationId] = {
				operationId = req.operationId,
				kind = expectedKind,
				status = DurableSettlement.STATUS.Committed,
				mode = expectedMode,
				source = req.source,
				fingerprint = fp,
				committedAt = now,
				revision = op.saveRevision,
				epoch = req.epoch,
			}

			meta.newRevision = op.saveRevision
			meta.appliedSummary = { operationId = req.operationId, mode = expectedMode, result = outcome.result }
			return rec
		end
		return transform, function()
			return meta
		end
	end)
end

function DurableSettlement.CommitDuelResult(adapter: any, req: { [string]: any }, coordinator: any?): any
	return commitCompetitiveResult(adapter, req, DurableSettlement.OPERATION_KINDS.DuelResult, "ArmyDuel", coordinator)
end

function DurableSettlement.CommitArenaResult(adapter: any, req: { [string]: any }, coordinator: any?): any
	return commitCompetitiveResult(adapter, req, DurableSettlement.OPERATION_KINDS.ArenaResult, "CollectionArena", coordinator)
end

-- ============================================================================
-- R3.3-H: PurchaseReceipt Offline Core (ZERO MarketplaceService binding!)
-- ============================================================================

function DurableSettlement.CommitPurchaseReceipt(adapter: any, req: { [string]: any }, coordinator: any?): any
	local okBase, baseErr = validateBaseRequest(req, DurableSettlement.OPERATION_KINDS.PurchaseReceipt, true)
	if not okBase then
		return {
			status = DurableSettlement.STATUS.DefinitiveFailure,
			reason = baseErr,
			purchaseDecision = "NotProcessedYet",
		}
	end
	local outcome = req.immutableOutcome
	local okOutcome, outcomeErr = validatePurchaseOutcome(outcome)
	if not okOutcome then
		return {
			status = DurableSettlement.STATUS.DefinitiveFailure,
			reason = outcomeErr,
			purchaseDecision = "NotProcessedYet",
		}
	end

	local fp = DurableSettlement.ComputeOutcomeFingerprint(req.operationKind, outcome)
	local now = req.createdAt or req.now

	return runCoordinatedUpdate(adapter, coordinator, req.userId, DurableSettlement.OPERATION_KINDS.PurchaseReceipt, req.operationId, function()
		local meta: { [string]: any } = {}
		local function transform(oldData: any): any?
			meta = {}
			local okFence, fenceErr = validateRecordAndFence(oldData, req, meta)
			if not okFence then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = fenceErr
				meta.purchaseDecision = "NotProcessedYet"
				return nil
			end

			local rec = deepCopy(oldData)
			local op = rec.operations
			local retention = ensureRetentionTable(op)

			local foundLedger, existing = findExistingReceiptAcrossLedgers(op, req.operationId)
			if existing ~= nil then
				if foundLedger == "purchaseReceipts" and existing.kind == req.operationKind and existing.fingerprint == fp then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.Committed
					meta.isDuplicate = true
					meta.newRevision = op.saveRevision
					meta.authoritativeRecord = rec
					meta.purchaseDecision = "PurchaseGranted"
					return nil
				end
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = if foundLedger ~= "purchaseReceipts"
					then "OperationIdLedgerCollision: aynı purchaseId farklı makbuz defterinde kayıtlı"
					else "OperationContentMismatch: aynı purchaseId farklı içerikle kayıtlı"
				meta.purchaseDecision = "NotProcessedYet"
				return nil
			end

			local okIntent, hasMatchingIntent, intentErr = verifyExistingIntent(op, req.operationId, req.operationKind, fp)
			if not okIntent then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = intentErr
				meta.purchaseDecision = "NotProcessedYet"
				return nil
			end

			if not hasMatchingIntent then
				local cap = tonumber(retention.purchaseReceiptCap) or DurableSettlement.DEFAULT_PURCHASE_RECEIPT_CAP
				local reservedByOtherIntents = countPendingIntentsForLedger(op.pendingIntents, "purchaseReceipts", nil)
				if countMapEntries(op.purchaseReceipts) + reservedByOtherIntents >= cap then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
					meta.abortReason = string.format(
						"PurchaseReceiptCapReached: purchaseReceipts kapasitesi dolu (%d+%d/%d); ücretli makbuz silinmez",
						countMapEntries(op.purchaseReceipts),
						reservedByOtherIntents,
						cap
					)
					meta.purchaseDecision = "NotProcessedYet"
					return nil
				end
			end

			local grantBag = deepCopy(outcome.items or outcome)
			if outcome.deliverToPaidPending == true then
				if grantBag.collectionIds ~= nil then
					grantBag.collectionIds = normalizePendingCollectionIds(grantBag.collectionIds)
				end
				local rewardId = outcome.rewardId or ("Paid:" .. req.operationId)
				if findPendingReward(rec.kingdom.pendingRewards, rewardId) ~= nil
					or findPendingRewardIdInIntents(op.pendingIntents, rewardId, if hasMatchingIntent then req.operationId else nil) ~= nil
				then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
					meta.abortReason = "DuplicatePendingRewardId: paid kanalında rewardId zaten mevcut"
					meta.purchaseDecision = "NotProcessedYet"
					return nil
				end
				table.insert(rec.kingdom.pendingRewards.paid, {
					rewardId = rewardId,
					source = req.source,
					rewardType = "PaidPurchase",
					category = "PaidEntitlement",
					protected = true,
					mergePolicy = "PreserveOnMerge",
					operationId = req.operationId,
					createdAt = now,
					items = deepCopy(grantBag),
					remaining = deepCopy(grantBag),
					deliveryState = "Unclaimed",
					partialDelivery = { claimCount = 0 },
				})
			else
				applyGrantBagToRecord(rec, grantBag)
			end

			if hasMatchingIntent and type(op.pendingIntents) == "table" then
				op.pendingIntents[req.operationId] = nil
			end

			op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
			op.purchaseReceipts[req.operationId] = {
				operationId = req.operationId,
				kind = req.operationKind,
				status = DurableSettlement.STATUS.Committed,
				productId = outcome.productId,
				source = req.source,
				fingerprint = fp,
				committedAt = now,
				revision = op.saveRevision,
			}

			meta.newRevision = op.saveRevision
			meta.purchaseDecision = "PurchaseGranted"
			meta.appliedSummary = { operationId = req.operationId, productId = outcome.productId }
			return rec
		end
		return transform, function()
			return meta
		end
	end)
end

-- ============================================================================
-- R3.3-G / R3.3.1-E: Atomic Pending Reward Claim (Storage-Cap Aware, Ledger-Full Safe)
-- ============================================================================

function DurableSettlement.ClaimPendingReward(adapter: any, req: { [string]: any }, coordinator: any?): any
	local okBase, baseErr = validateBaseRequest(req, DurableSettlement.OPERATION_KINDS.PendingRewardClaim, true)
	if not okBase then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = baseErr }
	end
	local outcome = req.immutableOutcome
	if type(outcome) ~= "table" or type(outcome.rewardId) ~= "string" or outcome.rewardId == "" then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidClaimOutcome: rewardId gerekli" }
	end
	if outcome.deliverItems ~= nil then
		local okBag, bagErr = validateGrantBag(outcome.deliverItems, true, false)
		if not okBag then
			return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidDeliverItems: " .. tostring(bagErr) }
		end
	end
	if req.storageCaps ~= nil then
		local okCaps, capsErr = validateStorageCapsTable(req.storageCaps)
		if not okCaps then
			return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = capsErr }
		end
	end

	local fp = DurableSettlement.ComputeOutcomeFingerprint(req.operationKind, outcome)
	local now = req.createdAt or req.now

	return runCoordinatedUpdate(adapter, coordinator, req.userId, DurableSettlement.OPERATION_KINDS.PendingRewardClaim, req.operationId, function()
		local meta: { [string]: any } = {}
		local function transform(oldData: any): any?
			meta = {}
			local okFence, fenceErr = validateRecordAndFence(oldData, req, meta)
			if not okFence then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = fenceErr
				return nil
			end

			local rec = deepCopy(oldData)
			local op = rec.operations

			-- Claim idempotency & cross-ledger collision check FIRST
			local foundLedger, existing = findExistingReceiptAcrossLedgers(op, req.operationId)
			if existing ~= nil then
				if foundLedger == "rewardReceipts" and existing.kind == req.operationKind and existing.fingerprint == fp then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.Committed
					meta.isDuplicate = true
					meta.newRevision = op.saveRevision
					meta.authoritativeRecord = rec
					return nil
				end
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = if foundLedger ~= "rewardReceipts"
					then "OperationIdLedgerCollision: aynı claim operationId farklı defterde kayıtlı"
					else "OperationContentMismatch: aynı claim operationId farklı içerikle tekrarlandı"
				return nil
			end

			-- R3.4-A1: Prevent ClaimPendingReward operationId from colliding with an existing pendingIntent
			if type(op.pendingIntents) == "table" and op.pendingIntents[req.operationId] ~= nil then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = "IntentOperationIdCollision: claim operationId bekleyen bir intent ile çakışıyor"
				return nil
			end

			-- R3.3.1-B/E & R3.4-A1: Already-earned pending rewards MUST NEVER be permanently blocked by rewardReceiptCap!
			-- (New grants/intents count only non-claim receipts against rewardReceiptCap; claim redemption writes dedup receipt.)

			local channel, idx, entry = findPendingReward(rec.kingdom.pendingRewards, outcome.rewardId)
			if not channel or not idx or not entry then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = "PendingRewardNotFound: bekleyen ödül bulunamadı veya zaten tamamen teslim edildi"
				return nil
			end

			local rem = entry.remaining
			if type(rem) ~= "table" or not hasRemainingItems(rem) then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = "PendingRewardEmpty: teslim edilecek kalan öğe yok"
				return nil
			end

			local effectiveCaps, capsErr = resolveEffectiveStorageCaps(req, rec)
			if capsErr ~= nil then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = capsErr
				return nil
			end

			local toDeliver = if outcome.deliverItems ~= nil then deepCopy(outcome.deliverItems) else deepCopy(rem)
			local deliveredBag: { [string]: any } = {}
			local deliveredAnything = false

			-- Validate & deduct resources (respecting optional storageCaps / storageCapResolver contract)
			if type(toDeliver.resources) == "table" then
				local delRes: { [string]: number } = {}
				for resId, reqAmt in pairs(toDeliver.resources) do
					if reqAmt > 0 then
						local avail = if type(rem.resources) == "table" then (tonumber(rem.resources[resId]) or 0) else 0
						if reqAmt > avail then
							meta.aborted = true
							meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
							meta.abortReason = string.format("ClaimExceedsRemaining: %s (%s > %s)", resId, tostring(reqAmt), tostring(avail))
							return nil
						end
						local actualAmt = reqAmt
						if type(effectiveCaps) == "table" and effectiveCaps[resId] ~= nil then
							local curStored = tonumber(rec.kingdom.resources[resId]) or 0
							local freeSpace = math.max(0, math.floor(effectiveCaps[resId]) - curStored)
							if outcome.deliverItems == nil or req.clampToStorageCap == true then
								actualAmt = math.min(reqAmt, freeSpace)
							elseif reqAmt > freeSpace then
								meta.aborted = true
								meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
								meta.abortReason = string.format("StorageCapExceeded: %s (%s > boş kapasite %s)", resId, tostring(reqAmt), tostring(freeSpace))
								return nil
							end
						end
						if actualAmt > 0 then
							rem.resources[resId] = avail - actualAmt
							if rem.resources[resId] <= 0 then
								rem.resources[resId] = nil
							end
							delRes[resId] = actualAmt
							deliveredAnything = true
						end
					end
				end
				if next(delRes) ~= nil then
					deliveredBag.resources = delRes
				end
			end

			-- Validate & deduct shards (R5 Task D: Shard capacity CANNOT be bypassed on claim!)
			if isPosInt(toDeliver.shards) then
				local avail = tonumber(rem.shards) or 0
				if toDeliver.shards > avail then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
					meta.abortReason = "ClaimExceedsRemaining: shards"
					return nil
				end
				local actualShards = toDeliver.shards
				if type(effectiveCaps) == "table" and effectiveCaps.Shard ~= nil then
					local curShards = tonumber(rec.profile.shards) or 0
					local freeShardSpace = math.max(0, math.floor(effectiveCaps.Shard) - curShards)
					if outcome.deliverItems == nil or req.clampToStorageCap == true then
						actualShards = math.min(toDeliver.shards, freeShardSpace)
					elseif toDeliver.shards > freeShardSpace then
						meta.aborted = true
						meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
						meta.abortReason = string.format("StorageCapExceeded: Shard (%s > boş kapasite %s)", tostring(toDeliver.shards), tostring(freeShardSpace))
						return nil
					end
				end
				if actualShards > 0 then
					rem.shards = avail - actualShards
					if rem.shards <= 0 then
						rem.shards = nil
					end
					deliveredBag.shards = actualShards
					deliveredAnything = true
				end
			end

			-- Validate & deduct collectionIds (supports canonical SchemaV8 string array AND legacy map)
			if type(toDeliver.collectionIds) == "table" then
				local reqCols = normalizePendingCollectionIds(toDeliver.collectionIds) or {}
				if #reqCols > 0 then
					local remArr = normalizePendingCollectionIds(rem.collectionIds) or {}
					local remSet: { [string]: boolean } = {}
					for _, cid in ipairs(remArr) do
						remSet[cid] = true
					end
					local delCols: { string } = {}
					for _, cid in ipairs(reqCols) do
						if not remSet[cid] then
							meta.aborted = true
							meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
							meta.abortReason = "ClaimExceedsRemaining: collectionId '" .. cid .. "' kalan listede yok"
							return nil
						end
						remSet[cid] = false
						table.insert(delCols, cid)
						deliveredAnything = true
					end
					local nextRemCols: { string } = {}
					for _, cid in ipairs(remArr) do
						if remSet[cid] then
							table.insert(nextRemCols, cid)
						end
					end
					rem.collectionIds = if #nextRemCols > 0 then nextRemCols else nil
					deliveredBag.collectionIds = delCols
				end
			end

			-- Validate & deduct entitlements
			if type(toDeliver.entitlements) == "table" then
				local delEnt: { [string]: number } = {}
				for entId, qty in pairs(toDeliver.entitlements) do
					local avail = if type(rem.entitlements) == "table" then (tonumber(rem.entitlements[entId]) or 0) else 0
					if qty > avail then
						meta.aborted = true
						meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
						meta.abortReason = "ClaimExceedsRemaining: entitlement '" .. tostring(entId) .. "'"
						return nil
					end
					rem.entitlements[entId] = avail - qty
					if rem.entitlements[entId] <= 0 then
						rem.entitlements[entId] = nil
					end
					delEnt[entId] = qty
					deliveredAnything = true
				end
				if next(delEnt) ~= nil then
					deliveredBag.entitlements = delEnt
				end
			end

			if not deliveredAnything then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = "StorageCapFullNothingDeliverable: depo kapasitesi dolu olduğundan teslim edilebilir öğe yok"
				return nil
			end

			-- Apply delivered items to player record
			applyGrantBagToRecord(rec, deliveredBag)

			if type(entry.partialDelivery) ~= "table" then
				entry.partialDelivery = { claimCount = 0 }
			end
			entry.partialDelivery.claimCount = (tonumber(entry.partialDelivery.claimCount) or 0) + 1
			entry.partialDelivery.lastClaimOpId = req.operationId

			local stillRemaining = hasRemainingItems(rem)
			local newState: string
			if stillRemaining then
				entry.deliveryState = computeDeliveryState(entry)
				newState = entry.deliveryState
			else
				entry.deliveryState = "FullyDelivered"
				newState = "FullyDelivered"
				table.remove(rec.kingdom.pendingRewards[channel], idx)
			end

			op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
			op.rewardReceipts[req.operationId] = {
				operationId = req.operationId,
				kind = req.operationKind,
				status = DurableSettlement.STATUS.Committed,
				source = req.source,
				rewardId = outcome.rewardId,
				fingerprint = fp,
				committedAt = now,
				revision = op.saveRevision,
				epoch = req.epoch,
			}

			meta.newRevision = op.saveRevision
			meta.appliedSummary = {
				rewardId = outcome.rewardId,
				channel = channel,
				deliveryState = newState,
				delivered = deliveredBag,
			}
			return rec
		end
		return transform, function()
			return meta
		end
	end)
end

-- ============================================================================
-- R3.3-D / R3.3.1-C: Cache-Bypassing Reconciliation & RAM Sync Gate
-- ============================================================================

function DurableSettlement.ReconcileOperation(adapter: any, req: { [string]: any }, coordinator: any?): any
	if type(adapter) ~= "table" or type(adapter.UpdateAsync) ~= "function" then
		return {
			status = DurableSettlement.STATUS.Unknown,
			reason = "InvalidAdapter: önbellek atlayan yetkili okuma için UpdateAsync gerekli",
			reconciled = false,
			ramSynced = false,
		}
	end
	if not isPosInt(req.userId) or type(req.operationId) ~= "string" or req.operationId == "" then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidReconcileRequest", reconciled = false, ramSynced = false }
	end
	if type(req.operationKind) ~= "string" or not VALID_OP_KINDS[req.operationKind] then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidReconcileRequest: geçerli operationKind zorunludur", reconciled = false, ramSynced = false }
	end

	local function execute(): any
		local key = DurableSettlement.GetPlayerKey(req.userId)
		-- Cache-bypassing read-only UpdateAsync probe (NEVER trust cached GetAsync alone!)
		local okRead, rec, readErr = readAuthoritativeRecord(adapter, key)
		if not okRead then
			return {
				status = DurableSettlement.STATUS.Unknown,
				reason = "ReconcileReadFailed: " .. tostring(readErr),
				reconciled = false,
				ramSynced = false,
			}
		end
		if type(rec) ~= "table" or rec.schemaVersion ~= DurableSettlement.TARGET_SCHEMA_VERSION or type(rec.operations) ~= "table" then
			return {
				status = DurableSettlement.STATUS.Unknown,
				reason = "ReconcileRecordMissingOrCorrupt: yetkili v8 kayıt doğrulanamadı; Unknown kilidi korunur",
				reconciled = false,
				ramSynced = false,
			}
		end

		local op = rec.operations
		local curRev = tonumber(op.saveRevision) or 0
		if req.minExpectedRevision ~= nil and isNonNegInt(req.minExpectedRevision) and curRev < req.minExpectedRevision then
			return {
				status = DurableSettlement.STATUS.Unknown,
				reason = string.format("StaleAuthoritativeRead: okunan rev %d < minExpectedRevision %d; Unknown kilidi korunur", curRev, req.minExpectedRevision),
				reconciled = false,
				ramSynced = false,
			}
		end

		-- Evaluate durable evidence strictly by operationKind
		local kind = req.operationKind
		local resolvedStatus: string = DurableSettlement.STATUS.NotCommitted
		local wasAlreadyCommitted = false

		if kind == DurableSettlement.OPERATION_KINDS.CommitIntent then
			local intent = type(op.pendingIntents) == "table" and op.pendingIntents[req.operationId]
			if type(intent) == "table" then
				if req.expectedFingerprint ~= nil and intent.fingerprint ~= req.expectedFingerprint then
					return {
						status = DurableSettlement.STATUS.DefinitiveFailure,
						reason = "OperationContentMismatch: yetkili intent parmak izi uyuşmuyor",
						reconciled = false,
						ramSynced = false,
					}
				end
				resolvedStatus = DurableSettlement.STATUS.Committed
				wasAlreadyCommitted = true
			else
				local _, receipt = findExistingReceiptAcrossLedgers(op, req.operationId)
				if receipt ~= nil then
					if req.expectedFingerprint ~= nil and receipt.fingerprint ~= req.expectedFingerprint then
						return {
							status = DurableSettlement.STATUS.DefinitiveFailure,
							reason = "OperationContentMismatch: yetkili makbuz parmak izi uyuşmuyor",
							reconciled = false,
							ramSynced = false,
						}
					end
					resolvedStatus = DurableSettlement.STATUS.Committed
					wasAlreadyCommitted = true
				end
			end
		elseif kind == DurableSettlement.OPERATION_KINDS.SavePlayer or kind == DurableSettlement.OPERATION_KINDS.ExitSave then
			-- R3.4-A2: Never infer SavePlayer success solely from revision advancement!
			-- Require operation-specific lastSaveOperationId proof; if revision moved without matching ID, keep Unknown!
			if op.lastSaveOperationId == req.operationId then
				resolvedStatus = DurableSettlement.STATUS.Committed
				wasAlreadyCommitted = true
			elseif req.minExpectedRevision ~= nil and isNonNegInt(req.minExpectedRevision) and curRev == req.minExpectedRevision then
				resolvedStatus = DurableSettlement.STATUS.NotCommitted
				wasAlreadyCommitted = false
			else
				return {
					status = DurableSettlement.STATUS.Unknown,
					reason = "SaveOutcomeIndeterminate: revision başka bir işlemle ilerlemiş ve lastSaveOperationId eşleşmiyor; Unknown korunur",
					reconciled = false,
					ramSynced = false,
					newRevision = curRev,
					authoritativeRecord = deepCopy(rec),
				}
			end
		elseif kind == DurableSettlement.OPERATION_KINDS.Merge or kind == DurableSettlement.OPERATION_KINDS.NewWorld then
			if type(op.recentTransitions) == "table" then
				for _, trId in ipairs(op.recentTransitions) do
					if trId == req.operationId then
						resolvedStatus = DurableSettlement.STATUS.Committed
						wasAlreadyCommitted = true
						break
					end
				end
			end
		else
			-- Reward / Claim / Duel / Arena / Purchase (or generic lookup when kind omitted)
			local targetLedger = if kind ~= nil then targetReceiptMapForKind(kind) else nil
			local foundLedger, receipt = findExistingReceiptAcrossLedgers(op, req.operationId)
			if receipt ~= nil then
				if targetLedger ~= nil and foundLedger ~= targetLedger then
					return {
						status = DurableSettlement.STATUS.DefinitiveFailure,
						reason = "OperationIdLedgerCollision: yetkili kayıtta farklı makbuz defterinde bulundu",
						reconciled = false,
						ramSynced = false,
					}
				end
				if req.expectedFingerprint ~= nil and receipt.fingerprint ~= req.expectedFingerprint then
					return {
						status = DurableSettlement.STATUS.DefinitiveFailure,
						reason = "OperationContentMismatch: yetkili kayıttaki makbuz parmak izi uyuşmuyor",
						reconciled = false,
						ramSynced = false,
					}
				end
				resolvedStatus = DurableSettlement.STATUS.Committed
				wasAlreadyCommitted = true
			end
		end

		-- R3.3.1-C / R3.4-A3: Proof-bound mandatory RAM Reconciliation Gate before clearing Unknown!
		local authCopy = deepCopy(rec)
		local ramSynced = false
		local proofToken: string? = nil
		if coordinator then
			local authCtx = {
				sessionId = type(op.sessionFence) == "table" and op.sessionFence.sessionId or nil,
				generation = tonumber(rec.kingdom and rec.kingdom.generation) or 1,
				revision = curRev,
			}
			proofToken = coordinator:RecordAuthoritativeProof(req.userId, {
				operationId = req.operationId,
				operationKind = kind,
				sessionId = authCtx.sessionId,
				generation = authCtx.generation,
				revision = authCtx.revision,
				authoritativeStatus = resolvedStatus,
			})
			if type(req.applyRamSync) == "function" then
				local syncCallOk, syncResult, syncErr = pcall(req.applyRamSync, deepCopy(authCopy), resolvedStatus)
				if not syncCallOk or syncResult ~= true then
					-- RAM sync failed -> invalidate proof & KEEP Unknown gate LOCKED!
					coordinator:CompleteRamReconciliation(req.userId, req.operationId, false, proofToken, authCtx)
					return {
						status = DurableSettlement.STATUS.Unknown,
						reason = "RamSyncFailed: " .. tostring(if not syncCallOk then syncResult else (syncErr or "RAM uzlaştırması false döndü")),
						reconciled = false,
						ramSynced = false,
						authoritativeStatus = resolvedStatus,
						authoritativeRecord = authCopy,
						newRevision = curRev,
					}
				end
				ramSynced = coordinator:CompleteRamReconciliation(req.userId, req.operationId, true, proofToken, authCtx)
				if not ramSynced then
					return {
						status = DurableSettlement.STATUS.Unknown,
						reason = "RamSyncProofValidationFailed: yetkili doğrulama kanıtı eşleşmedi",
						reconciled = false,
						ramSynced = false,
						authoritativeRecord = authCopy,
						newRevision = curRev,
					}
				end
			else
				-- No applyRamSync callback provided -> return single-use proofToken & keep Unknown LOCKED!
				return {
					status = resolvedStatus,
					reconciled = false,
					reconciledRead = true,
					ramSynced = false,
					awaitingRamSync = true,
					proofToken = proofToken,
					wasAlreadyCommitted = wasAlreadyCommitted,
					newRevision = curRev,
					authoritativeRecord = authCopy,
				}
			end
		end

		return {
			status = resolvedStatus,
			reconciled = true,
			reconciledRead = true,
			ramSynced = ramSynced,
			proofToken = proofToken,
			wasAlreadyCommitted = wasAlreadyCommitted,
			newRevision = curRev,
			authoritativeRecord = authCopy,
		}
	end

	if coordinator then
		return coordinator:Run(
			req.userId,
			req.operationKind or DurableSettlement.OPERATION_KINDS.DurableReward,
			req.operationId,
			execute,
			{ bypassUnknownGate = true }
		)
	end
	return execute()
end

function DurableSettlement.RecoverPendingIntents(
	adapter: any,
	userId: number,
	sessionFence: { sessionId: string, expectedGeneration: number, now: number },
	coordinator: any?,
	recoveryContext: { storageCapResolver: ((any) -> { [string]: number })? }?
): {
	recovered: { string },
	failed: { { operationId: string, reason: string } },
	unknown: { { operationId: string, reason: string } },
	haltedOnUnknown: boolean,
}
	local report = {
		recovered = {} :: { string },
		failed = {} :: { { operationId: string, reason: string } },
		unknown = {} :: { { operationId: string, reason: string } },
		haltedOnUnknown = false,
	}
	if type(sessionFence) ~= "table"
		or type(sessionFence.sessionId) ~= "string"
		or sessionFence.sessionId == ""
		or not isPosInt(sessionFence.expectedGeneration)
		or not isNonNegNum(sessionFence.now)
	then
		table.insert(report.failed, { operationId = "*", reason = "MissingFenceForRecovery: sessionId, expectedGeneration ve now zorunludur" })
		return report
	end

	local key = DurableSettlement.GetPlayerKey(userId)
	local okRead, rec, readErr = readAuthoritativeRecord(adapter, key)
	if not okRead then
		table.insert(report.unknown, { operationId = "*", reason = "RecoveryReadFailed: " .. tostring(readErr) })
		report.haltedOnUnknown = true
		return report
	end
	if type(rec) ~= "table" or rec.schemaVersion ~= DurableSettlement.TARGET_SCHEMA_VERSION or type(rec.operations) ~= "table" then
		table.insert(report.failed, { operationId = "*", reason = "RecoveryRecordMissingOrCorrupt" })
		return report
	end
	if type(rec.operations.pendingIntents) ~= "table" then
		return report
	end

	local intents = rec.operations.pendingIntents
	local curRev = tonumber(rec.operations.saveRevision) or 0
	for _, opId in ipairs(sortedKeys(intents)) do
		local intent = intents[opId]
		if type(intent) == "table" then
			local commitReq = {
				operationId = intent.operationId,
				operationKind = intent.operationKind,
				userId = userId,
				source = intent.source,
				expectedSessionId = sessionFence.sessionId,
				expectedRevision = curRev,
				expectedGeneration = sessionFence.expectedGeneration,
				now = sessionFence.now,
				createdAt = intent.createdAt,
				epoch = intent.epoch,
				immutableOutcome = deepCopy(intent.immutableOutcome),
			}
			local res: any
			if intent.operationKind == DurableSettlement.OPERATION_KINDS.DurableReward then
				-- R6 Task I: Reconstruct R5 overflow & storageCapResolver contract from durable overflowPolicy!
				if type(intent.overflowPolicy) == "table" then
					if type(recoveryContext) ~= "table" or type(recoveryContext.storageCapResolver) ~= "function" then
						res = {
							status = DurableSettlement.STATUS.DefinitiveFailure,
							reason = "MissingStorageCapResolverForRecovery: overflowPolicy taşıyan intent kapasite çözümleyici olmadan kurtarılamaz",
						}
					else
						commitReq.overflowToPending = true
						commitReq.overflowMeta = deepCopy(intent.overflowPolicy)
						commitReq.storageCapResolver = recoveryContext.storageCapResolver
						res = DurableSettlement.CommitDurableReward(adapter, commitReq, coordinator)
					end
				else
					res = DurableSettlement.CommitDurableReward(adapter, commitReq, coordinator)
				end
			elseif intent.operationKind == DurableSettlement.OPERATION_KINDS.DuelResult then
				res = DurableSettlement.CommitDuelResult(adapter, commitReq, coordinator)
			elseif intent.operationKind == DurableSettlement.OPERATION_KINDS.ArenaResult then
				res = DurableSettlement.CommitArenaResult(adapter, commitReq, coordinator)
			elseif intent.operationKind == DurableSettlement.OPERATION_KINDS.PurchaseReceipt then
				res = DurableSettlement.CommitPurchaseReceipt(adapter, commitReq, coordinator)
			else
				res = { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "UnsupportedIntentKind" }
			end

			if res.status == DurableSettlement.STATUS.Committed then
				table.insert(report.recovered, opId)
				if isNonNegInt(res.newRevision) then
					curRev = res.newRevision
				end
			elseif res.status == DurableSettlement.STATUS.Unknown then
				table.insert(report.unknown, { operationId = opId, reason = tostring(res.reason) })
				report.haltedOnUnknown = true
				break -- Stop immediately so remaining intents are never attempted under Unknown!
			else
				table.insert(report.failed, { operationId = opId, reason = tostring(res.reason) })
			end
		end
	end

	return report
end

-- ============================================================================
-- R3.3.1-B: Receipt Compaction Disabled (Safe Non-Destructive Guard)
-- ============================================================================

-- Disabled in R3.3.1 because in-record epoch deletion without server-assigned monotonic epoch tokens
-- or external archival allows omitted-epoch replay risks. Deletes ZERO receipts and never advances epochs.
function DurableSettlement.CompactReceipts(_adapter: any, req: { [string]: any }, _coordinator: any?): any
	local okBase, baseErr = validateBaseRequest(req, DurableSettlement.OPERATION_KINDS.CompactReceipts, false)
	if not okBase then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = baseErr }
	end
	return {
		status = DurableSettlement.STATUS.DefinitiveFailure,
		reason = "ReceiptCompactionDisabled: güvenli harici arşiv altyapısı olmadan receipt sıkıştırması kapalıdır; hiçbir makbuz silinmez ve archivedEpoch ilerletilmez",
	}
end

-- R20-A TD01: Receipt retention diagnostics (counts, pending intents, warning state, rollover eligibility)
function DurableSettlement.EvaluateReceiptRetentionStatus(record: any): {
	rewardCount: number,
	duelCount: number,
	purchaseCount: number,
	pendingIntentCount: number,
	archivedRewardEpoch: number,
	archivedDuelEpoch: number,
	rewardNearCap: boolean,
	duelNearCap: boolean,
}
	local op = (type(record) == "table" and type(record.operations) == "table") and record.operations or {}
	local ret = ensureRetentionTable(op)
	local rCnt = countMapEntries(op.rewardReceipts)
	local dCnt = countMapEntries(op.duelReceipts)
	local pCnt = countMapEntries(op.purchaseReceipts)
	local iCnt = countMapEntries(op.pendingIntents)
	local rCap = tonumber(ret.rewardReceiptCap) or DurableSettlement.DEFAULT_REWARD_RECEIPT_CAP
	local dCap = tonumber(ret.duelReceiptCap) or DurableSettlement.DEFAULT_DUEL_RECEIPT_CAP
	return {
		rewardCount = rCnt,
		duelCount = dCnt,
		purchaseCount = pCnt,
		pendingIntentCount = iCnt,
		archivedRewardEpoch = tonumber(ret.archivedRewardEpoch) or 0,
		archivedDuelEpoch = tonumber(ret.archivedDuelEpoch) or 0,
		rewardNearCap = rCnt >= math.floor(rCap * 0.8),
		duelNearCap = dCnt >= math.floor(dCap * 0.8),
	}
end

-- R20-A TD01: Safe monotonic epoch-floor rollover (NEVER deletes purchaseReceipts,
-- NEVER deletes receipts while an unresolved pendingIntent exists in <= targetArchiveEpoch,
-- ONLY rolls over receipts with explicit numeric epoch <= targetArchiveEpoch, and advances
-- archivedRewardEpoch/archivedDuelEpoch so old retries are permanently rejected via StaleArchivedEpoch!)
function DurableSettlement.RolloverArchivedEpoch(
	adapter: any,
	req: {
		userId: number,
		ledger: string, -- "rewardReceipts" | "duelReceipts" (NEVER "purchaseReceipts"!)
		targetArchiveEpoch: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
	},
	coordinator: any?
): { [string]: any }
	if type(req) ~= "table" or (req.ledger ~= "rewardReceipts" and req.ledger ~= "duelReceipts") then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidRolloverLedger: purchaseReceipts asla arşivlenip silinemez" }
	end
	if type(req.targetArchiveEpoch) ~= "number" or req.targetArchiveEpoch < 1 or math.floor(req.targetArchiveEpoch) ~= req.targetArchiveEpoch then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidTargetArchiveEpoch" }
	end

	local function execute()
		local key = "player_" .. tostring(req.userId)
		local abortReason: string? = nil
		local archivedNow = 0

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				archivedNow = 0
				if type(oldData) ~= "table" or oldData.schemaVersion ~= 8 then
					abortReason = "InvalidSchema"
					return nil
				end
				local fence = oldData.operations and oldData.operations.sessionFence
				if not fence or fence.sessionId ~= req.expectedSessionId then
					abortReason = "SessionFenceMismatch"
					return nil
				end
				if (oldData.kingdom.generation or 0) ~= req.expectedGeneration then
					abortReason = "GenerationMismatch"
					return nil
				end
				if (oldData.operations.saveRevision or 0) ~= req.expectedRevision then
					abortReason = "RevisionMismatch"
					return nil
				end

				local rec = deepCopy(oldData)
				local op = rec.operations
				local ret = ensureRetentionTable(op)
				local epochField = if req.ledger == "duelReceipts" then "archivedDuelEpoch" else "archivedRewardEpoch"
				local countField = if req.ledger == "duelReceipts" then "duel" else "reward"
				local curFloor = tonumber(ret[epochField]) or 0
				if req.targetArchiveEpoch <= curFloor then
					abortReason = "NonMonotonicArchiveEpoch"
					return nil
				end

				-- Block rollover if ANY unresolved pendingIntent belongs to <= targetArchiveEpoch!
				if type(op.pendingIntents) == "table" then
					for _, intent in pairs(op.pendingIntents) do
						if type(intent) == "table" then
							local iEpoch = tonumber(intent.epoch)
							if iEpoch == nil or iEpoch <= req.targetArchiveEpoch then
								abortReason = "UnresolvedPendingIntentBlocksRollover"
								return nil
							end
						end
					end
				end

				local map = op[req.ledger]
				if type(map) == "table" then
					local toArchive = {}
					for opId, entry in pairs(map) do
						if type(entry) == "table" and type(entry.epoch) == "number" and entry.epoch <= req.targetArchiveEpoch then
							table.insert(toArchive, opId)
						end
					end
					for _, opId in ipairs(toArchive) do
						map[opId] = nil
						archivedNow += 1
					end
				end

				ret[epochField] = req.targetArchiveEpoch
				ret.archivedCounts[countField] = (tonumber(ret.archivedCounts[countField]) or 0) + archivedNow
				op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
				return rec
			end)
		end)

		if abortReason ~= nil then
			return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = abortReason }
		end
		if not ok or type(updated) ~= "table" then
			return { status = DurableSettlement.STATUS.Unknown, reason = tostring(updated) }
		end
		return {
			status = DurableSettlement.STATUS.Committed,
			archivedCount = archivedNow,
			newArchivedEpoch = req.targetArchiveEpoch,
			newRevision = updated.operations.saveRevision,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "SavePlayer", "Rollover:" .. req.ledger .. ":" .. tostring(req.targetArchiveEpoch), execute)
	end
	return execute()
end

-- ============================================================================
-- R3.3-C / R3.3.1-D,E: Coordinated SaveSnapshot & Merge Transition Helpers
-- ============================================================================

-- U03 #9 / R3.3.1-E: Re-classifies every normal pending reward using SchemaV8 parity rules.
-- NormalResource -> ResetOnMerge; SplitOnMerge -> resets ONLY remaining.resources while preserving
-- original items accounting, remaining protected items, and partialDelivery.mergeResetResources;
-- ShardOrCollection, ProtectedMigrationCompensation, and ALL paid-channel entries -> preserved!
function DurableSettlement.ApplyMergePendingRewardPolicy(pendingRewards: { normal: { any }, paid: { any } }): {
	nextPendingRewards: { normal: { any }, paid: { any } },
	removedCount: number,
	splitCount: number,
	preservedCount: number,
}
	local nextNormal = {}
	local nextPaid = deepCopy(if type(pendingRewards.paid) == "table" then pendingRewards.paid else {})
	local removedCount = 0
	local splitCount = 0
	local preservedCount = #nextPaid

	if type(pendingRewards.normal) == "table" then
		for _, entry in ipairs(pendingRewards.normal) do
			if type(entry) == "table" then
				local cls = classifyPendingReward(entry)
				local policy = if cls.valid and cls.mergePolicy then cls.mergePolicy else entry.mergePolicy

				if policy == "ResetOnMerge" then
					removedCount += 1
				elseif policy == "SplitOnMerge" then
					local copy = deepCopy(entry)
					local removedRes = if type(copy.remaining) == "table" and type(copy.remaining.resources) == "table"
						then deepCopy(copy.remaining.resources)
						else nil
					if type(copy.remaining) == "table" then
						copy.remaining.resources = nil
					end
					-- Preserve copy.items intact (original grant accounting NEVER erased!)
					if type(copy.remaining) == "table" and hasRemainingItems(copy.remaining) then
						copy.protected = true
						copy.mergePolicy = "SplitOnMerge"
						copy.deliveryState = computeDeliveryState(copy)
						if type(copy.partialDelivery) ~= "table" then
							copy.partialDelivery = { claimCount = 0 }
						end
						if removedRes ~= nil then
							copy.partialDelivery.mergeResetResources = removedRes
							copy.partialDelivery.mergeResetCount = (tonumber(copy.partialDelivery.mergeResetCount) or 0) + 1
						end
						table.insert(nextNormal, copy)
						splitCount += 1
						preservedCount += 1
					else
						removedCount += 1
					end
				else
					-- PreserveOnMerge (ShardOrCollection, ProtectedMigrationCompensation)
					table.insert(nextNormal, deepCopy(entry))
					preservedCount += 1
				end
			end
		end
	end

	return {
		nextPendingRewards = {
			normal = nextNormal,
			paid = nextPaid,
		},
		removedCount = removedCount,
		splitCount = splitCount,
		preservedCount = preservedCount,
	}
end

-- Coordinates a normal SavePlayer / ExitSave with strict allowlist & mandatory fencing.
function DurableSettlement.CoordinateSaveSnapshot(adapter: any, req: { [string]: any }, coordinator: any?): any
	local kind = if req.isExitSave then DurableSettlement.OPERATION_KINDS.ExitSave else DurableSettlement.OPERATION_KINDS.SavePlayer
	local okBase, baseErr = validateBaseRequest(req, kind, true)
	if not okBase then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = baseErr }
	end
	if type(req.kingdomPatch) ~= "table" then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidKingdomPatch: tablo olmalı" }
	end
	-- R3.3.1-D: Strict explicit allowlist — reject ANY forbidden or unknown field before DataStore write!
	for k, v in pairs(req.kingdomPatch) do
		if not ALLOWED_SNAPSHOT_KINGDOM_KEYS[k] then
			return {
				status = DurableSettlement.STATUS.DefinitiveFailure,
				reason = "ForbiddenSnapshotField: snapshot '" .. tostring(k) .. "' alanını değiştiremez",
			}
		end
		if k == "resources" then
			local okRes, resErr = validateGrantBag({ resources = v }, false, false)
			if not okRes then
				return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidSnapshotResources: " .. tostring(resErr) }
			end
		end
	end

	return runCoordinatedUpdate(adapter, coordinator, req.userId, kind, req.operationId, function()
		local meta: { [string]: any } = {}
		local function transform(oldData: any): any?
			meta = {}
			local okFence, fenceErr = validateRecordAndFence(oldData, req, meta)
			if not okFence then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = fenceErr
				return nil
			end

			local rec = deepCopy(oldData)
			for k, v in pairs(req.kingdomPatch) do
				rec.kingdom[k] = deepCopy(v)
			end
			if req.releaseLock == true then
				rec.operations.sessionFence.sessionId = nil
				rec.operations.sessionFence.sessionLockExpiresAt = 0
			elseif isNonNegNum(req.nextLockExpiresAt) then
				rec.operations.sessionFence.sessionLockExpiresAt = req.nextLockExpiresAt
			end

			rec.operations.lastSaveOperationId = req.operationId
			rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
			meta.newRevision = rec.operations.saveRevision
			return rec
		end
		return transform, function()
			return meta
		end
	end)
end

-- Coordinates a Merge transition under mandatory fencing, enforcing U03 #9 and pendingIntent settlement.
function DurableSettlement.CoordinateMergeTransition(adapter: any, req: { [string]: any }, coordinator: any?): any
	local okBase, baseErr = validateBaseRequest(req, DurableSettlement.OPERATION_KINDS.Merge, true)
	if not okBase then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = baseErr }
	end

	return runCoordinatedUpdate(adapter, coordinator, req.userId, DurableSettlement.OPERATION_KINDS.Merge, req.operationId, function()
		local meta: { [string]: any } = {}
		local function transform(oldData: any): any?
			meta = {}
			local okFence, fenceErr = validateRecordAndFence(oldData, req, meta)
			if not okFence then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = fenceErr
				return nil
			end

			local rec = deepCopy(oldData)
			local op = rec.operations
			for _, trId in ipairs(op.recentTransitions) do
				if trId == req.operationId then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.Committed
					meta.isDuplicate = true
					meta.newRevision = op.saveRevision
					meta.authoritativeRecord = rec
					return nil
				end
			end

			-- R3.3.1-E: Fail-closed if unsettled pendingIntents exist (must recover/settle before generation bump!)
			if type(op.pendingIntents) == "table" and next(op.pendingIntents) ~= nil then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = "PendingIntentsMustBeSettledBeforeMerge: bekleyen intent'ler sonuçlanmadan Merge yapılamaz"
				return nil
			end

			local policyRes = DurableSettlement.ApplyMergePendingRewardPolicy(rec.kingdom.pendingRewards)
			rec.kingdom.pendingRewards = policyRes.nextPendingRewards

			rec.kingdom.trainingJobs = {}
			rec.kingdom.resources = { Wood = 0, Stone = 0, Food = 0, Gold = 0, Iron = 0 }
			rec.kingdom.generation = (tonumber(rec.kingdom.generation) or 1) + 1
			rec.profile.mergeCount = (tonumber(rec.profile.mergeCount) or 0) + 1

			table.insert(op.recentTransitions, req.operationId)
			if #op.recentTransitions > 32 then
				table.remove(op.recentTransitions, 1)
			end
			op.saveRevision = (tonumber(op.saveRevision) or 0) + 1

			meta.newRevision = op.saveRevision
			meta.appliedSummary = {
				mergeCount = rec.profile.mergeCount,
				generation = rec.kingdom.generation,
				pendingPolicy = {
					removedCount = policyRes.removedCount,
					splitCount = policyRes.splitCount,
					preservedCount = policyRes.preservedCount,
				},
			}
			return rec
		end
		return transform, function()
			return meta
		end
	end)
end

-- ============================================================================
-- R3.3-E: Domain Outcome Builders & Multi-Player Partial Settlement
-- ============================================================================

function DurableSettlement.BuildEncounterOutcome(params: {
	encounterRunId: string,
	stageId: string,
	userId: number,
	floor: number?,
	clearSeconds: number?,
	isFirstClear: boolean?,
	resources: { [string]: number }?,
	shards: number?,
	collectionIds: { [any]: any }?,
	kingXP: number?,
	kingLevel: number?,
	expectedSessionId: string?,
	expectedRevision: number?,
	expectedGeneration: number?,
	now: number?,
	createdAt: number?,
	epoch: number?,
}): { [string]: any }
	local opId = string.format("Encounter:%s:%s:%d", tostring(params.encounterRunId), tostring(params.stageId), params.userId)
	local outcome: { [string]: any } = {
		resources = if params.resources then deepCopy(params.resources) else nil,
		shards = params.shards,
		collectionIds = if params.collectionIds then deepCopy(params.collectionIds) else nil,
		kingXP = params.kingXP,
		kingLevel = params.kingLevel,
	}
	if params.isFirstClear or params.floor ~= nil or params.clearSeconds ~= nil then
		outcome.firstClear = {
			stageId = params.stageId,
			floor = params.floor,
			clearSeconds = params.clearSeconds,
		}
	end
	return {
		operationId = opId,
		operationKind = DurableSettlement.OPERATION_KINDS.DurableReward,
		userId = params.userId,
		source = "Encounter:" .. tostring(params.stageId),
		expectedSessionId = params.expectedSessionId,
		expectedRevision = params.expectedRevision,
		expectedGeneration = params.expectedGeneration,
		now = params.now or params.createdAt,
		createdAt = params.createdAt or params.now or 0,
		epoch = params.epoch,
		immutableOutcome = outcome,
	}
end

function DurableSettlement.BuildWorldBossOutcome(params: {
	bossSpawnId: string,
	userId: number,
	contributionRatio: number,
	resources: { [string]: number }?,
	shards: number?,
	kingXP: number?,
	expectedSessionId: string?,
	expectedRevision: number?,
	expectedGeneration: number?,
	now: number?,
	createdAt: number?,
	epoch: number?,
}): { [string]: any }
	local opId = string.format("WorldBoss:%s:%d", tostring(params.bossSpawnId), params.userId)
	return {
		operationId = opId,
		operationKind = DurableSettlement.OPERATION_KINDS.DurableReward,
		userId = params.userId,
		source = "WorldBoss:" .. tostring(params.bossSpawnId),
		expectedSessionId = params.expectedSessionId,
		expectedRevision = params.expectedRevision,
		expectedGeneration = params.expectedGeneration,
		now = params.now or params.createdAt,
		createdAt = params.createdAt or params.now or 0,
		epoch = params.epoch,
		immutableOutcome = {
			resources = if params.resources then deepCopy(params.resources) else nil,
			shards = params.shards,
			kingXP = params.kingXP,
			contributionSnapshot = params.contributionRatio,
		},
	}
end

function DurableSettlement.SettleMultiPlayerWorldBoss(
	adapter: any,
	bossSpawnId: string,
	playerRequests: { { [string]: any } },
	coordinator: any?
): {
	bossSpawnId: string,
	allCommitted: boolean,
	committed: { [number]: any },
	failed: { [number]: any },
	unknown: { [number]: any },
}
	local report = {
		bossSpawnId = bossSpawnId,
		allCommitted = true,
		committed = {} :: { [number]: any },
		failed = {} :: { [number]: any },
		unknown = {} :: { [number]: any },
	}
	for _, req in ipairs(playerRequests) do
		local res = DurableSettlement.CommitDurableReward(adapter, req, coordinator)
		if res.status == DurableSettlement.STATUS.Committed then
			report.committed[req.userId] = res
		elseif res.status == DurableSettlement.STATUS.Unknown then
			report.unknown[req.userId] = res
			report.allCommitted = false
		else
			report.failed[req.userId] = res
			report.allCommitted = false
		end
	end
	return report
end

function DurableSettlement.BuildDuelOrArenaOutcome(params: {
	mode: string,
	duelId: string,
	userId: number,
	result: string,
	expectedSessionId: string?,
	expectedRevision: number?,
	expectedGeneration: number?,
	now: number?,
	createdAt: number?,
	epoch: number?,
}): { [string]: any }
	local opKind = if params.mode == "CollectionArena"
		then DurableSettlement.OPERATION_KINDS.ArenaResult
		else DurableSettlement.OPERATION_KINDS.DuelResult
	return {
		operationId = string.format("%s:%s:%d", tostring(params.mode), tostring(params.duelId), params.userId),
		operationKind = opKind,
		userId = params.userId,
		source = tostring(params.mode) .. ":" .. tostring(params.duelId),
		expectedSessionId = params.expectedSessionId,
		expectedRevision = params.expectedRevision,
		expectedGeneration = params.expectedGeneration,
		now = params.now or params.createdAt,
		createdAt = params.createdAt or params.now or 0,
		epoch = params.epoch,
		immutableOutcome = {
			mode = params.mode,
			duelId = params.duelId,
			result = params.result,
		},
	}
end

return DurableSettlement
