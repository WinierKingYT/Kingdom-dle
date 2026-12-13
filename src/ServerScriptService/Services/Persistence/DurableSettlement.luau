-- ServerScriptService/Services/Persistence/DurableSettlement.luau
-- R3.3: Isolated DurableSettlement core, per-player MutationCoordinator, receipt ledger,
-- pending-reward atomic claim, intent recovery, and crash/concurrency contracts.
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

local NORMAL_RESOURCE_SET: { [string]: boolean } = {
	Wood = true,
	Stone = true,
	Food = true,
	Gold = true,
	Iron = true,
}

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
-- Per-Player Mutation Coordinator (R3.3-C)
-- ============================================================================

export type CoordinatorPlayerState = {
	active: boolean,
	activeKind: string?,
	activeOpId: string?,
	unknownOpId: string?,
	unknownKind: string?,
	unknownReason: string?,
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
		end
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

	-- Executes fn under per-player exclusive serialization.
	-- Never uses a global lock; different userIds execute independently.
	-- Prevents re-entrant deadlock inside the same userId's active callback.
	-- Supports cooperative FIFO queueing if a concurrent coroutine calls Run while active.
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

		-- Re-entrancy guard: if we are already inside an active call for this userId and no yieldFn is available,
		-- or if the same coroutine attempts nested re-entry, fail immediately instead of deadlocking.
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

		-- Acquire per-player lock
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

		-- Drain any queued entries in strict FIFO order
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
-- Schema v8 Record Validation & Receipt Retention Helpers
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

local function validateRecordAndFence(oldData: any, req: { [string]: any }): (boolean, string?)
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

	if req.expectedSessionId ~= nil then
		if fence.sessionId ~= req.expectedSessionId then
			return false, "SessionFenceMismatch: aktif oturum sahipliği uyuşmuyor"
		end
	end

	local curRev = tonumber(op.saveRevision) or 0
	if req.expectedRevision ~= nil then
		if req.strictRevision == true then
			if curRev ~= req.expectedRevision then
				return false, string.format("RevisionMismatch: beklenen %d, mevcut %d", req.expectedRevision, curRev)
			end
		else
			if curRev > req.expectedRevision then
				return false, string.format("StaleRevisionConflict: mevcut %d > beklenen %d", curRev, req.expectedRevision)
			end
		end
	end

	if req.expectedGeneration ~= nil then
		local curGen = tonumber(oldData.kingdom.generation) or 0
		if curGen ~= req.expectedGeneration then
			return false, string.format("GenerationMismatch: beklenen %d, mevcut %d", req.expectedGeneration, curGen)
		end
	end

	if req.now ~= nil and isFiniteNumber(fence.sessionLockExpiresAt) and fence.sessionLockExpiresAt > 0 then
		if req.enforceLockExpiry == true and req.now > fence.sessionLockExpiresAt then
			return false, "SessionLockExpired: oturum kilidi süresi dolmuş"
		end
	end

	return true, nil
end

local function validateBaseRequest(req: any, expectedKind: string?): (boolean, string?)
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
	if req.expectedRevision ~= nil and not isNonNegInt(req.expectedRevision) then
		return false, "InvalidExpectedRevision: expectedRevision negatif olmayan tam sayı olmalı"
	end
	if req.expectedGeneration ~= nil and not isPosInt(req.expectedGeneration) then
		return false, "InvalidExpectedGeneration: expectedGeneration pozitif tam sayı olmalı"
	end
	return true, nil
end

local function validateGrantBag(bag: any, allowPaidEntitlements: boolean): (boolean, string?)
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
	if type(rem.collectionIds) == "table" and next(rem.collectionIds) ~= nil then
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

local function classifyAdapterError(errMsg: string): string
	local lower = string.lower(errMsg)
	if string.find(lower, "timeout", 1, true)
		or string.find(lower, "unknown", 1, true)
		or string.find(lower, "postwrite", 1, true)
		or string.find(lower, "network", 1, true)
		or string.find(lower, "502", 1, true)
		or string.find(lower, "503", 1, true)
	then
		return DurableSettlement.STATUS.Unknown
	end
	return DurableSettlement.STATUS.DefinitiveFailure
end

-- Executes a single atomic UpdateAsync call safely, wrapping coordinator serialization & Unknown handling.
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
		}
	end

	local function execute(): any
		local key = DurableSettlement.GetPlayerKey(userId)
		local transformFn, readOutcomeFn = transformFactory()

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, transformFn)
		end)

		local meta = readOutcomeFn()
		if meta.aborted == true then
			return {
				status = meta.abortStatus or DurableSettlement.STATUS.DefinitiveFailure,
				reason = meta.abortReason or "İşlem ön kontrolde reddedildi",
				isDuplicate = meta.isDuplicate == true,
				newRevision = meta.newRevision,
				authoritativeRecord = meta.authoritativeRecord,
				purchaseDecision = meta.purchaseDecision,
			}
		end

		if not ok then
			local errStr = tostring(updated)
			local status = classifyAdapterError(errStr)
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
			-- Transform returned nil without setting abort metadata -> treat as definitive no-op failure
			return {
				status = DurableSettlement.STATUS.DefinitiveFailure,
				reason = "UpdateAsync nil döndü",
				isDuplicate = false,
				purchaseDecision = "NotProcessedYet",
			}
		end

		return {
			status = DurableSettlement.STATUS.Committed,
			reason = nil,
			isDuplicate = meta.isDuplicate == true,
			newRevision = updated.operations and updated.operations.saveRevision or meta.newRevision,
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
-- R3.3-E: Durable Intent Registration (Pre-Commit Recovery Contract)
-- ============================================================================

function DurableSettlement.CommitIntent(adapter: any, req: { [string]: any }, coordinator: any?): any
	local okBase, baseErr = validateBaseRequest(req, nil)
	if not okBase then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = baseErr }
	end
	if type(req.targetKind) ~= "string" or not VALID_OP_KINDS[req.targetKind] then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidTargetKind: geçersiz hedef işlem türü" }
	end
	if type(req.immutableOutcome) ~= "table" then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidOutcome: immutableOutcome tablo olmalı" }
	end

	local fp = DurableSettlement.ComputeOutcomeFingerprint(req.targetKind, req.immutableOutcome)
	local now = req.createdAt or 0

	return runCoordinatedUpdate(adapter, coordinator, req.userId, DurableSettlement.OPERATION_KINDS.CommitIntent, req.operationId, function()
		local meta: { [string]: any } = {}
		local function transform(oldData: any): any?
			meta = {}
			local okFence, fenceErr = validateRecordAndFence(oldData, req)
			if not okFence then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = fenceErr
				return nil
			end

			local rec = deepCopy(oldData)
			local op = rec.operations
			local receiptMapName = if req.targetKind == DurableSettlement.OPERATION_KINDS.DuelResult
					or req.targetKind == DurableSettlement.OPERATION_KINDS.ArenaResult
				then "duelReceipts"
				elseif req.targetKind == DurableSettlement.OPERATION_KINDS.PurchaseReceipt then "purchaseReceipts"
				else "rewardReceipts"

			local existingReceipt = op[receiptMapName] and op[receiptMapName][req.operationId]
			if existingReceipt ~= nil then
				if existingReceipt.fingerprint == fp then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.Committed
					meta.isDuplicate = true
					meta.newRevision = op.saveRevision
					meta.authoritativeRecord = rec
					return nil
				end
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = "OperationContentMismatch: aynı operationId farklı içerikle kayıtlı"
				return nil
			end

			local intents = ensurePendingIntentsTable(op)
			local existingIntent = intents[req.operationId]
			if existingIntent ~= nil then
				if existingIntent.fingerprint == fp then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.Committed
					meta.isDuplicate = true
					meta.newRevision = op.saveRevision
					meta.authoritativeRecord = rec
					return nil
				end
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = "OperationContentMismatch: bekleyen intent içeriği uyuşmuyor"
				return nil
			end

			intents[req.operationId] = {
				operationId = req.operationId,
				operationKind = req.targetKind,
				source = req.source,
				createdAt = now,
				fingerprint = fp,
				epoch = req.epoch,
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
-- R3.3-D: Atomic Durable Reward Commit (Encounter / WorldBoss / General)
-- ============================================================================

function DurableSettlement.CommitDurableReward(adapter: any, req: { [string]: any }, coordinator: any?): any
	local okBase, baseErr = validateBaseRequest(req, DurableSettlement.OPERATION_KINDS.DurableReward)
	if not okBase then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = baseErr }
	end
	local outcome = req.immutableOutcome
	if type(outcome) ~= "table" then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidOutcome: immutableOutcome tablo olmalı" }
	end

	-- Validate direct grants
	local okBag, bagErr = validateGrantBag(outcome, false)
	if not okBag then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = bagErr }
	end
	if outcome.kingXP ~= nil and not isNonNegInt(outcome.kingXP) then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidKingXP: negatif olmayan tam sayı olmalı" }
	end
	if outcome.kingLevel ~= nil and not isPosInt(outcome.kingLevel) then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidKingLevel: pozitif tam sayı olmalı" }
	end
	if outcome.pendingReward ~= nil then
		local pr = outcome.pendingReward
		if type(pr) ~= "table" or type(pr.rewardId) ~= "string" or pr.rewardId == "" then
			return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidPendingReward: rewardId gerekli" }
		end
		if not VALID_PENDING_CATEGORIES[pr.category] then
			return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidPendingCategory: geçersiz kategori" }
		end
		local okPrBag, prBagErr = validateGrantBag(pr.items, pr.category == "PaidEntitlement")
		if not okPrBag then
			return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidPendingItems: " .. tostring(prBagErr) }
		end
	end

	local fp = DurableSettlement.ComputeOutcomeFingerprint(req.operationKind, outcome)
	local now = req.createdAt or 0

	return runCoordinatedUpdate(adapter, coordinator, req.userId, DurableSettlement.OPERATION_KINDS.DurableReward, req.operationId, function()
		local meta: { [string]: any } = {}
		local function transform(oldData: any): any?
			meta = {}
			local okFence, fenceErr = validateRecordAndFence(oldData, req)
			if not okFence then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = fenceErr
				return nil
			end

			local rec = deepCopy(oldData)
			local op = rec.operations
			local retention = ensureRetentionTable(op)

			-- Epoch archival rejection (R3.3-F)
			if req.epoch ~= nil and isPosInt(req.epoch) and req.epoch <= (tonumber(retention.archivedRewardEpoch) or 0) then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = "ArchivedEpochOperationRejected: arşivlenmiş epoch işlemi tekrar uygulanamaz"
				return nil
			end

			-- Dedup check (same ID + same content = idempotent replay; same ID + diff content = fail)
			local existing = op.rewardReceipts[req.operationId]
			if existing ~= nil then
				if existing.fingerprint == fp then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.Committed
					meta.isDuplicate = true
					meta.newRevision = op.saveRevision
					meta.authoritativeRecord = rec
					return nil
				end
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = "OperationContentMismatch: aynı operationId farklı ödül içeriğiyle tekrarlandı"
				return nil
			end

			-- Bounded ledger cap check BEFORE mutating (NEVER silently evict old receipts!)
			local cap = tonumber(retention.rewardReceiptCap) or DurableSettlement.DEFAULT_REWARD_RECEIPT_CAP
			if countMapEntries(op.rewardReceipts) >= cap then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = string.format("ReceiptLedgerCapReached: rewardReceipts kapasitesi dolu (%d/%d); güvenli arşivleme gerekli", countMapEntries(op.rewardReceipts), cap)
				return nil
			end

			-- Check pending reward quota BEFORE mutating
			if outcome.pendingReward ~= nil then
				local pr = outcome.pendingReward
				local channel = if pr.category == "PaidEntitlement" then "paid" else "normal"
				local existCh = findPendingReward(rec.kingdom.pendingRewards, pr.rewardId)
				if existCh ~= nil then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
					meta.abortReason = "DuplicatePendingRewardId: bekleyen ödül kimliği zaten mevcut"
					return nil
				end
				if channel == "normal" and pr.category ~= "ProtectedMigrationCompensation" then
					local used = countNormalPendingQuota(rec.kingdom.pendingRewards.normal)
					if used >= DurableSettlement.PENDING_REWARD_QUOTA_NORMAL then
						meta.aborted = true
						meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
						meta.abortReason = string.format("PendingRewardQuotaFull: normal kota dolu (%d/%d); eski ödül silinmez", used, DurableSettlement.PENDING_REWARD_QUOTA_NORMAL)
						return nil
					end
				end
			end

			-- Apply atomic grants
			applyGrantBagToRecord(rec, outcome)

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

			if outcome.pendingReward ~= nil then
				local pr = outcome.pendingReward
				local channel = if pr.category == "PaidEntitlement" then "paid" else "normal"
				local isProtected = (pr.category ~= "NormalResource")
				local mergePolicy = if pr.category == "NormalResource" then "ResetOnMerge" else "PreserveOnMerge"
				local entry = {
					rewardId = pr.rewardId,
					source = pr.source or req.source,
					rewardType = pr.rewardType or "Reward",
					category = pr.category,
					protected = isProtected,
					mergePolicy = mergePolicy,
					operationId = req.operationId,
					createdAt = now,
					items = deepCopy(pr.items),
					remaining = deepCopy(pr.items),
					deliveryState = "Unclaimed",
				}
				table.insert(rec.kingdom.pendingRewards[channel], entry)
			end

			-- Clear matching pending intent if present
			if type(op.pendingIntents) == "table" then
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
			meta.appliedSummary = { operationId = req.operationId, kind = req.operationKind }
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
	local okBase, baseErr = validateBaseRequest(req, expectedKind)
	if not okBase then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = baseErr }
	end
	local outcome = req.immutableOutcome
	if type(outcome) ~= "table" then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidOutcome: immutableOutcome tablo olmalı" }
	end
	if outcome.mode ~= expectedMode then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = string.format("ModeMismatch: beklenen '%s', gelen '%s'", expectedMode, tostring(outcome.mode)) }
	end
	if outcome.result == "Cancelled" then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "CancelledMatchProducesNoStats: iptal edilen maç istatistik üretmez" }
	end
	if not VALID_DUEL_OUTCOMES[outcome.result] then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidMatchResult: Win/Loss/Draw olmalı" }
	end
	-- Enforce mode-scoped operationId prefix to guarantee ArmyDuel vs CollectionArena isolation
	local expectedPrefix = expectedMode .. ":"
	if string.sub(req.operationId, 1, #expectedPrefix) ~= expectedPrefix then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "ModeScopedOperationIdRequired: operationId '" .. expectedPrefix .. "' ile başlamalı" }
	end
	-- Enforce zero economic rewards in Duel / Arena (R3.3-E)
	if outcome.resources ~= nil or outcome.shards ~= nil or outcome.collectionIds ~= nil or outcome.kingXP ~= nil then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "ZeroEconomicRewardPolicy: Düello/Arena ekonomik ödül üretemez" }
	end

	local fp = DurableSettlement.ComputeOutcomeFingerprint(req.operationKind, outcome)
	local now = req.createdAt or 0

	return runCoordinatedUpdate(adapter, coordinator, req.userId, expectedKind, req.operationId, function()
		local meta: { [string]: any } = {}
		local function transform(oldData: any): any?
			meta = {}
			local okFence, fenceErr = validateRecordAndFence(oldData, req)
			if not okFence then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = fenceErr
				return nil
			end

			local rec = deepCopy(oldData)
			local op = rec.operations
			local retention = ensureRetentionTable(op)

			if req.epoch ~= nil and isPosInt(req.epoch) and req.epoch <= (tonumber(retention.archivedDuelEpoch) or 0) then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = "ArchivedEpochOperationRejected: arşivlenmiş düello epoch'u tekrar uygulanamaz"
				return nil
			end

			local existing = op.duelReceipts[req.operationId]
			if existing ~= nil then
				if existing.fingerprint == fp then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.Committed
					meta.isDuplicate = true
					meta.newRevision = op.saveRevision
					meta.authoritativeRecord = rec
					return nil
				end
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = "OperationContentMismatch: aynı maç kimliği farklı sonuçla tekrarlandı"
				return nil
			end

			local cap = tonumber(retention.duelReceiptCap) or DurableSettlement.DEFAULT_DUEL_RECEIPT_CAP
			if countMapEntries(op.duelReceipts) >= cap then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = string.format("ReceiptLedgerCapReached: duelReceipts kapasitesi dolu (%d/%d); güvenli arşivleme gerekli", countMapEntries(op.duelReceipts), cap)
				return nil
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

			if type(op.pendingIntents) == "table" then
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
	local okBase, baseErr = validateBaseRequest(req, DurableSettlement.OPERATION_KINDS.PurchaseReceipt)
	if not okBase then
		return {
			status = DurableSettlement.STATUS.DefinitiveFailure,
			reason = baseErr,
			purchaseDecision = "NotProcessedYet",
		}
	end
	local outcome = req.immutableOutcome
	if type(outcome) ~= "table" or type(outcome.productId) ~= "string" or outcome.productId == "" then
		return {
			status = DurableSettlement.STATUS.DefinitiveFailure,
			reason = "InvalidPurchaseOutcome: productId gerekli",
			purchaseDecision = "NotProcessedYet",
		}
	end
	local okBag, bagErr = validateGrantBag(outcome.items or outcome, true)
	if not okBag then
		return {
			status = DurableSettlement.STATUS.DefinitiveFailure,
			reason = bagErr,
			purchaseDecision = "NotProcessedYet",
		}
	end

	local fp = DurableSettlement.ComputeOutcomeFingerprint(req.operationKind, outcome)
	local now = req.createdAt or 0

	return runCoordinatedUpdate(adapter, coordinator, req.userId, DurableSettlement.OPERATION_KINDS.PurchaseReceipt, req.operationId, function()
		local meta: { [string]: any } = {}
		local function transform(oldData: any): any?
			meta = {}
			local okFence, fenceErr = validateRecordAndFence(oldData, req)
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

			-- Dedicated purchaseReceipts ledger (NEVER shares cap or ring with reward/duel receipts!)
			local existing = op.purchaseReceipts[req.operationId]
			if existing ~= nil then
				if existing.fingerprint == fp then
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
				meta.abortReason = "OperationContentMismatch: aynı purchaseId farklı içerikle kayıtlı"
				meta.purchaseDecision = "NotProcessedYet"
				return nil
			end

			local cap = tonumber(retention.purchaseReceiptCap) or DurableSettlement.DEFAULT_PURCHASE_RECEIPT_CAP
			if countMapEntries(op.purchaseReceipts) >= cap then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = string.format("PurchaseReceiptCapReached: purchaseReceipts kapasitesi dolu (%d/%d); ücretli makbuz silinmez", countMapEntries(op.purchaseReceipts), cap)
				meta.purchaseDecision = "NotProcessedYet"
				return nil
			end

			local grantBag = outcome.items or outcome
			if outcome.deliverToPaidPending == true then
				local rewardId = outcome.rewardId or ("Paid:" .. req.operationId)
				local existCh = findPendingReward(rec.kingdom.pendingRewards, rewardId)
				if existCh ~= nil then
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
				})
			else
				applyGrantBagToRecord(rec, grantBag)
			end

			if type(op.pendingIntents) == "table" then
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
-- R3.3-G: Atomic Pending Reward Claim (Full & Partial Delivery)
-- ============================================================================

function DurableSettlement.ClaimPendingReward(adapter: any, req: { [string]: any }, coordinator: any?): any
	local okBase, baseErr = validateBaseRequest(req, DurableSettlement.OPERATION_KINDS.PendingRewardClaim)
	if not okBase then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = baseErr }
	end
	local outcome = req.immutableOutcome
	if type(outcome) ~= "table" or type(outcome.rewardId) ~= "string" or outcome.rewardId == "" then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidClaimOutcome: rewardId gerekli" }
	end
	if outcome.deliverItems ~= nil then
		local okBag, bagErr = validateGrantBag(outcome.deliverItems, true)
		if not okBag then
			return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidDeliverItems: " .. tostring(bagErr) }
		end
	end

	local fp = DurableSettlement.ComputeOutcomeFingerprint(req.operationKind, outcome)
	local now = req.createdAt or 0

	return runCoordinatedUpdate(adapter, coordinator, req.userId, DurableSettlement.OPERATION_KINDS.PendingRewardClaim, req.operationId, function()
		local meta: { [string]: any } = {}
		local function transform(oldData: any): any?
			meta = {}
			local okFence, fenceErr = validateRecordAndFence(oldData, req)
			if not okFence then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = fenceErr
				return nil
			end

			local rec = deepCopy(oldData)
			local op = rec.operations
			local retention = ensureRetentionTable(op)

			-- Claim idempotency check
			local existing = op.rewardReceipts[req.operationId]
			if existing ~= nil then
				if existing.fingerprint == fp then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.Committed
					meta.isDuplicate = true
					meta.newRevision = op.saveRevision
					meta.authoritativeRecord = rec
					return nil
				end
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = "OperationContentMismatch: aynı claim operationId farklı içerikle tekrarlandı"
				return nil
			end

			local cap = tonumber(retention.rewardReceiptCap) or DurableSettlement.DEFAULT_REWARD_RECEIPT_CAP
			if countMapEntries(op.rewardReceipts) >= cap then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = "ReceiptLedgerCapReached: claim makbuzu için rewardReceipts dolu"
				return nil
			end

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

			-- If deliverItems omitted, claim ALL remaining items atomically
			local toDeliver = if outcome.deliverItems ~= nil then outcome.deliverItems else deepCopy(rem)
			local deliveredBag: { [string]: any } = {}

			-- Validate & deduct resources
			if type(toDeliver.resources) == "table" then
				deliveredBag.resources = {}
				for resId, amt in pairs(toDeliver.resources) do
					if amt > 0 then
						local avail = if type(rem.resources) == "table" then (tonumber(rem.resources[resId]) or 0) else 0
						if amt > avail then
							meta.aborted = true
							meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
							meta.abortReason = string.format("ClaimExceedsRemaining: %s (%s > %s)", resId, tostring(amt), tostring(avail))
							return nil
						end
						rem.resources[resId] = avail - amt
						if rem.resources[resId] <= 0 then
							rem.resources[resId] = nil
						end
						deliveredBag.resources[resId] = amt
					end
				end
			end

			-- Validate & deduct shards
			if isPosInt(toDeliver.shards) then
				local avail = tonumber(rem.shards) or 0
				if toDeliver.shards > avail then
					meta.aborted = true
					meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
					meta.abortReason = "ClaimExceedsRemaining: shards"
					return nil
				end
				rem.shards = avail - toDeliver.shards
				if rem.shards <= 0 then
					rem.shards = nil
				end
				deliveredBag.shards = toDeliver.shards
			end

			-- Validate & deduct collectionIds
			if type(toDeliver.collectionIds) == "table" then
				deliveredBag.collectionIds = {}
				for itemId, stVal in pairs(toDeliver.collectionIds) do
					if type(rem.collectionIds) ~= "table" or rem.collectionIds[itemId] == nil then
						meta.aborted = true
						meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
						meta.abortReason = "ClaimExceedsRemaining: collectionId '" .. tostring(itemId) .. "' kalan listede yok"
						return nil
					end
					deliveredBag.collectionIds[itemId] = rem.collectionIds[itemId]
					rem.collectionIds[itemId] = nil
				end
			end

			-- Validate & deduct entitlements
			if type(toDeliver.entitlements) == "table" then
				deliveredBag.entitlements = {}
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
					deliveredBag.entitlements[entId] = qty
				end
			end

			-- Apply delivered items to player record
			applyGrantBagToRecord(rec, deliveredBag)

			-- Update deliveryState or clean up FullyDelivered entry (original grant receipt stays in ledger!)
			local stillRemaining = hasRemainingItems(rem)
			local newState: string
			if stillRemaining then
				entry.deliveryState = "PartiallyDelivered"
				newState = "PartiallyDelivered"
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
-- R3.3-D: Authoritative Reconciliation & Pending Intent Recovery
-- ============================================================================

function DurableSettlement.ReconcileOperation(adapter: any, req: { [string]: any }, coordinator: any?): any
	if type(adapter) ~= "table" or type(adapter.GetAsync) ~= "function" then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidAdapter: GetAsync bulunamadı" }
	end
	if not isPosInt(req.userId) or type(req.operationId) ~= "string" or req.operationId == "" then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidReconcileRequest" }
	end

	local function execute(): any
		local key = DurableSettlement.GetPlayerKey(req.userId)
		local ok, rec = pcall(function()
			return adapter:GetAsync(key)
		end)
		if not ok then
			return {
				status = DurableSettlement.STATUS.Unknown,
				reason = "ReconcileReadFailed: " .. tostring(rec),
				reconciled = false,
			}
		end
		if type(rec) ~= "table" or type(rec.operations) ~= "table" then
			return {
				status = DurableSettlement.STATUS.DefinitiveFailure,
				reason = "ReconcileRecordMissing: yetkili kayıt bulunamadı",
				reconciled = false,
			}
		end

		local op = rec.operations
		local receipt = (type(op.rewardReceipts) == "table" and op.rewardReceipts[req.operationId])
			or (type(op.duelReceipts) == "table" and op.duelReceipts[req.operationId])
			or (type(op.purchaseReceipts) == "table" and op.purchaseReceipts[req.operationId])

		if receipt ~= nil then
			if req.expectedFingerprint ~= nil and receipt.fingerprint ~= req.expectedFingerprint then
				return {
					status = DurableSettlement.STATUS.DefinitiveFailure,
					reason = "OperationContentMismatch: yetkili kayıttaki makbuz parmak izi uyuşmuyor",
					reconciled = false,
				}
			end
			if coordinator then
				coordinator:ClearUnknownState(req.userId, req.operationId)
			end
			return {
				status = DurableSettlement.STATUS.Committed,
				reconciled = true,
				wasAlreadyCommitted = true,
				newRevision = op.saveRevision,
				authoritativeRecord = deepCopy(rec),
			}
		end

		-- Check recentTransitions as well (e.g., Merge/NewWorld reconciliation)
		if type(op.recentTransitions) == "table" then
			for _, trId in ipairs(op.recentTransitions) do
				if trId == req.operationId then
					if coordinator then
						coordinator:ClearUnknownState(req.userId, req.operationId)
					end
					return {
						status = DurableSettlement.STATUS.Committed,
						reconciled = true,
						wasAlreadyCommitted = true,
						newRevision = op.saveRevision,
						authoritativeRecord = deepCopy(rec),
					}
				end
			end
		end

		if coordinator then
			coordinator:ClearUnknownState(req.userId, req.operationId)
		end
		return {
			status = DurableSettlement.STATUS.NotCommitted,
			reconciled = true,
			wasAlreadyCommitted = false,
			newRevision = op.saveRevision,
			authoritativeRecord = deepCopy(rec),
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
	sessionFence: { sessionId: string?, expectedGeneration: number? },
	coordinator: any?
): {
	recovered: { string },
	failed: { { operationId: string, reason: string } },
	unknown: { { operationId: string, reason: string } },
}
	local report = {
		recovered = {} :: { string },
		failed = {} :: { { operationId: string, reason: string } },
		unknown = {} :: { { operationId: string, reason: string } },
	}
	local key = DurableSettlement.GetPlayerKey(userId)
	local ok, rec = pcall(function()
		return adapter:GetAsync(key)
	end)
	if not ok or type(rec) ~= "table" or type(rec.operations) ~= "table" or type(rec.operations.pendingIntents) ~= "table" then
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
				createdAt = intent.createdAt,
				epoch = intent.epoch,
				immutableOutcome = deepCopy(intent.immutableOutcome),
			}
			local res: any
			if intent.operationKind == DurableSettlement.OPERATION_KINDS.DurableReward then
				res = DurableSettlement.CommitDurableReward(adapter, commitReq, coordinator)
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
			else
				table.insert(report.failed, { operationId = opId, reason = tostring(res.reason) })
			end
		end
	end

	return report
end

-- ============================================================================
-- R3.3-F: Safe Epoch-Based Receipt Compaction (NEVER unsafe FIFO eviction)
-- ============================================================================

function DurableSettlement.CompactReceipts(adapter: any, req: { [string]: any }, coordinator: any?): any
	local okBase, baseErr = validateBaseRequest(req, DurableSettlement.OPERATION_KINDS.CompactReceipts)
	if not okBase then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = baseErr }
	end
	if req.ledger ~= "reward" and req.ledger ~= "duel" then
		-- purchaseReceipts are NEVER compacted without a dedicated external archival mechanism
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "UnsupportedCompactionLedger: yalnızca reward veya duel epoch arşivlemesi desteklenir; purchaseReceipts silinmez" }
	end
	if not isPosInt(req.archiveUpToEpoch) then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidArchiveEpoch: archiveUpToEpoch pozitif tam sayı olmalı" }
	end

	return runCoordinatedUpdate(adapter, coordinator, req.userId, DurableSettlement.OPERATION_KINDS.CompactReceipts, req.operationId, function()
		local meta: { [string]: any } = {}
		local function transform(oldData: any): any?
			meta = {}
			local okFence, fenceErr = validateRecordAndFence(oldData, req)
			if not okFence then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = fenceErr
				return nil
			end

			local rec = deepCopy(oldData)
			local op = rec.operations
			local retention = ensureRetentionTable(op)

			local mapKey = if req.ledger == "reward" then "rewardReceipts" else "duelReceipts"
			local epochKey = if req.ledger == "reward" then "archivedRewardEpoch" else "archivedDuelEpoch"
			local curEpoch = tonumber(retention[epochKey]) or 0
			if req.archiveUpToEpoch < curEpoch then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = "EpochRegressionBlocked: arşivlenmiş epoch geri alınamaz"
				return nil
			end

			local removed = 0
			for receiptId, entry in pairs(op[mapKey]) do
				if type(entry) == "table" and isPosInt(entry.epoch) and entry.epoch <= req.archiveUpToEpoch then
					op[mapKey][receiptId] = nil
					removed += 1
				end
			end

			retention[epochKey] = req.archiveUpToEpoch
			retention.archivedCounts[req.ledger] = (tonumber(retention.archivedCounts[req.ledger]) or 0) + removed
			op.saveRevision = (tonumber(op.saveRevision) or 0) + 1

			meta.newRevision = op.saveRevision
			meta.appliedSummary = { ledger = req.ledger, archivedUpToEpoch = req.archiveUpToEpoch, removedCount = removed }
			return rec
		end
		return transform, function()
			return meta
		end
	end)
end

-- ============================================================================
-- R3.3-C & U03 #9: Coordinated SaveSnapshot & Merge Transition Helpers
-- ============================================================================

-- U03 #9: Resets NormalResource pending rewards on Merge, splits mixed rewards keeping protected items,
-- and preserves ShardOrCollection, ProtectedMigrationCompensation, and ALL paid-channel rewards.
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
				if entry.mergePolicy == "ResetOnMerge" or entry.category == "NormalResource" then
					removedCount += 1
				elseif entry.mergePolicy == "SplitOnMerge" then
					local copy = deepCopy(entry)
					if type(copy.remaining) == "table" then
						copy.remaining.resources = nil
					end
					if type(copy.items) == "table" then
						copy.items.resources = nil
					end
					if type(copy.remaining) == "table" and hasRemainingItems(copy.remaining) then
						copy.category = "ShardOrCollection"
						copy.protected = true
						copy.mergePolicy = "PreserveOnMerge"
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

-- Coordinates a normal SavePlayer / ExitSave so it NEVER overwrites newer durable rewards/receipts!
function DurableSettlement.CoordinateSaveSnapshot(adapter: any, req: { [string]: any }, coordinator: any?): any
	local kind = if req.isExitSave then DurableSettlement.OPERATION_KINDS.ExitSave else DurableSettlement.OPERATION_KINDS.SavePlayer
	local okBase, baseErr = validateBaseRequest(req, kind)
	if not okBase then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = baseErr }
	end
	if type(req.kingdomPatch) ~= "table" then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = "InvalidKingdomPatch: tablo olmalı" }
	end

	-- SavePlayer MUST enforce strict revision so an older RAM snapshot cannot clobber a newer durable reward!
	local strictReq = deepCopy(req)
	strictReq.strictRevision = true

	return runCoordinatedUpdate(adapter, coordinator, req.userId, kind, req.operationId, function()
		local meta: { [string]: any } = {}
		local function transform(oldData: any): any?
			meta = {}
			local okFence, fenceErr = validateRecordAndFence(oldData, strictReq)
			if not okFence then
				meta.aborted = true
				meta.abortStatus = DurableSettlement.STATUS.DefinitiveFailure
				meta.abortReason = fenceErr
				return nil
			end

			local rec = deepCopy(oldData)
			-- Apply allowed gameplay snapshot fields WITHOUT touching receipts, pendingIntents, or paid rewards
			for k, v in pairs(req.kingdomPatch) do
				if k ~= "pendingRewards" and k ~= "kingdomId" and k ~= "generation" then
					rec.kingdom[k] = deepCopy(v)
				end
			end
			if req.releaseLock == true then
				rec.operations.sessionFence.sessionId = nil
				rec.operations.sessionFence.sessionLockExpiresAt = 0
			elseif isNonNegNum(req.nextLockExpiresAt) then
				rec.operations.sessionFence.sessionLockExpiresAt = req.nextLockExpiresAt
			end

			rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
			meta.newRevision = rec.operations.saveRevision
			return rec
		end
		return transform, function()
			return meta
		end
	end)
end

-- Coordinates a Merge transition under the same per-player lock & revision fence, enforcing U03 #9.
function DurableSettlement.CoordinateMergeTransition(adapter: any, req: { [string]: any }, coordinator: any?): any
	local okBase, baseErr = validateBaseRequest(req, DurableSettlement.OPERATION_KINDS.Merge)
	if not okBase then
		return { status = DurableSettlement.STATUS.DefinitiveFailure, reason = baseErr }
	end

	local strictReq = deepCopy(req)
	strictReq.strictRevision = true

	return runCoordinatedUpdate(adapter, coordinator, req.userId, DurableSettlement.OPERATION_KINDS.Merge, req.operationId, function()
		local meta: { [string]: any } = {}
		local function transform(oldData: any): any?
			meta = {}
			local okFence, fenceErr = validateRecordAndFence(oldData, strictReq)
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

			-- U03 #9: Filter pending rewards cleanly (reset NormalResource, preserve Shard/Collection/Paid/Migration)
			local policyRes = DurableSettlement.ApplyMergePendingRewardPolicy(rec.kingdom.pendingRewards)
			rec.kingdom.pendingRewards = policyRes.nextPendingRewards

			-- U03 #11: Reset trainingJobs, preserve constructionJobs, keep kingdomId, bump generation & mergeCount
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
	collectionIds: { [string]: any }?,
	kingXP: number?,
	kingLevel: number?,
	expectedSessionId: string?,
	expectedRevision: number?,
	expectedGeneration: number?,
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
		createdAt = params.createdAt or 0,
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
		createdAt = params.createdAt or 0,
		epoch = params.epoch,
		immutableOutcome = {
			resources = if params.resources then deepCopy(params.resources) else nil,
			shards = params.shards,
			kingXP = params.kingXP,
			contributionSnapshot = params.contributionRatio,
		},
	}
end

-- Settles each WorldBoss participant independently on their own DataStore key.
-- One player's failure or Unknown NEVER rolls back another player's committed reward.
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
	mode: string, -- "ArmyDuel" | "CollectionArena"
	duelId: string,
	userId: number,
	result: string, -- "Win" | "Loss" | "Draw" | "Cancelled"
	expectedSessionId: string?,
	expectedRevision: number?,
	expectedGeneration: number?,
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
		createdAt = params.createdAt or 0,
		epoch = params.epoch,
		immutableOutcome = {
			mode = params.mode,
			duelId = params.duelId,
			result = params.result,
		},
	}
end

return DurableSettlement
