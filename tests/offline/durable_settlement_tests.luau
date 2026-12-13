-- tests/offline/durable_settlement_tests.luau
-- R3.3 / R3.3.1: Offline DurableSettlement, MutationCoordinator, receipt ledger, pending-reward claim,
-- crash/timeout/reconciliation, strict fencing, RAM sync gate, storage cap, and v7 future-schema guard tests.
-- Loads REAL production SchemaV8, DurableSettlement, and SessionLockStore in Lune Luau VM.
-- NOTE: In-memory DataStore adapter tests verify logic & contracts offline; they are NOT a live Roblox DataStore guarantee.
-- Usage: lune run tests/offline/durable_settlement_tests.luau

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local passed = 0
local failed = 0

local function check(name: string, cond: boolean, detail: string?)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL [" .. name .. "]: " .. tostring(detail or "assertion failed"))
	end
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

local baseEnv: { [string]: any } = {
	math = math,
	table = table,
	string = string,
	bit32 = bit32,
	pairs = pairs,
	ipairs = ipairs,
	type = type,
	tonumber = tonumber,
	tostring = tostring,
	next = next,
	pcall = pcall,
	xpcall = xpcall,
	error = error,
	assert = assert,
	select = select,
	unpack = table.unpack,
	os = os,
	warn = function() end,
	print = print,
	task = {
		wait = function() end,
	},
}

local function loadModule(path: string): any
	local src = fs.readFile(path)
	local fn = luau.load(src, { debugName = path, environment = baseEnv })
	return fn()
end

local SchemaV8 = loadModule("src/ServerScriptService/Services/Persistence/SchemaV8.luau")
local DurableSettlement = loadModule("src/ServerScriptService/Services/Persistence/DurableSettlement.luau")
local SessionLockStore = loadModule("src/ServerScriptService/Services/Persistence/SessionLockStore.luau")

-- ============================================================================
-- In-Memory DataStore Adapter with Fault Injection, Stale Cache & CAS Retry
-- ============================================================================

local function createMemoryAdapter()
	local store: { [string]: any } = {}
	local staleGetCache: { [string]: any } = {}
	local adapter = {
		store = store,
		updateCalls = 0,
		getCalls = 0,
		failNextPreWrite = nil :: any?,
		failNextPostWriteError = nil :: any?,
		failNextReadTimeout = nil :: string?,
		retryTransformOnce = false,
		onBeforeUpdate = nil :: ((string) -> ())?,
	}

	function adapter:Seed(userId: number, record: any)
		local key = DurableSettlement.GetPlayerKey(userId)
		store[key] = deepCopy(record)
		staleGetCache[key] = deepCopy(record)
	end

	function adapter:SeedStaleGetCache(userId: number, staleRecord: any)
		staleGetCache[DurableSettlement.GetPlayerKey(userId)] = deepCopy(staleRecord)
	end

	function adapter:Peek(userId: number): any
		return deepCopy(store[DurableSettlement.GetPlayerKey(userId)])
	end

	function adapter:GetAsync(key: string): any
		adapter.getCalls += 1
		if adapter.failNextReadTimeout then
			local err = adapter.failNextReadTimeout
			adapter.failNextReadTimeout = nil
			error(err)
		end
		-- Intentionally returns staleGetCache if populated to prove GetAsync cannot be trusted for reconciliation
		return deepCopy(staleGetCache[key] or store[key])
	end

	function adapter:UpdateAsync(key: string, transformFn: (any) -> any?): any
		adapter.updateCalls += 1
		if adapter.onBeforeUpdate then
			adapter.onBeforeUpdate(key)
		end
		if adapter.failNextPreWrite ~= nil then
			local err = adapter.failNextPreWrite
			adapter.failNextPreWrite = nil
			error(err)
		end

		if adapter.retryTransformOnce then
			adapter.retryTransformOnce = false
			local _firstAttempt = transformFn(deepCopy(store[key]))
		end

		local result = transformFn(deepCopy(store[key]))
		if result ~= nil then
			store[key] = deepCopy(result)
		end

		if adapter.failNextPostWriteError ~= nil then
			local err = adapter.failNextPostWriteError
			adapter.failNextPostWriteError = nil
			error(err)
		end

		return if result ~= nil then deepCopy(result) else nil
	end

	return adapter
end

local function makeV8Record(userId: number, sessionId: string?, rev: number?, lockExpiresAt: number?): any
	local rec = SchemaV8.CreateDefaultRecord({
		kingdomId = "K_" .. tostring(userId),
		starterCollection = { StandardInfantry = true, StandardArcher = true },
	})
	rec.operations.sessionFence.sessionId = sessionId or ("S_" .. tostring(userId))
	rec.operations.sessionFence.sessionLockExpiresAt = lockExpiresAt or 9999999999
	rec.operations.saveRevision = rev or 1
	return rec
end

local function okRamSync(_authRec: any, _status: string): boolean
	return true
end

-- ============================================================================
-- 1..6: Atomicity, Crash, Timeout, Reconciliation, CAS Retry, Intent Recovery
-- ============================================================================

do
	local adapter = createMemoryAdapter()
	local coord = DurableSettlement.CreateCoordinator()
	local uid = 1001
	adapter:Seed(uid, makeV8Record(uid, "S1", 1))

	-- [1] Single atomic durable reward commit
	local res = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Reward:Atomic:1",
		operationKind = "DurableReward",
		userId = uid,
		source = "Encounter:Floor1",
		expectedSessionId = "S1",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = 1000,
		createdAt = 1000,
		epoch = 1,
		immutableOutcome = {
			resources = { Gold = 250, Wood = 100 },
			shards = 15,
			collectionIds = { EpicKnight = 2 },
			kingXP = 80,
			kingLevel = 2,
			firstClear = { stageId = "DungeonF1", floor = 1, clearSeconds = 42.5 },
			cooldowns = { DungeonF1 = 1600 },
		},
	}, coord)

	check("01_atomic_committed", res.status == "Committed" and res.isDuplicate == false and res.newRevision == 2)
	local stored = adapter:Peek(uid)
	check("01_atomic_resources", stored.kingdom.resources.Gold == 250 and stored.kingdom.resources.Wood == 100)
	check("01_atomic_shards_col", stored.profile.shards == 15 and stored.profile.collection.EpicKnight.stage == 2)
	check("01_atomic_xp_level", stored.profile.kingXP == 80 and stored.profile.kingLevel == 2)
	check("01_atomic_firstclear", stored.profile.dungeon.firstClears.DungeonF1 == true and stored.profile.dungeon.highestFloor == 1 and stored.profile.dungeon.bestTimes.DungeonF1 == 42.5)
	check("01_atomic_receipt_written", stored.operations.rewardReceipts["Reward:Atomic:1"] ~= nil and stored.operations.saveRevision == 2)
	local validAfter, errsAfter = SchemaV8.ValidateRecord(stored)
	check("01_atomic_record_valid_v8", validAfter == true, errsAfter[1] and errsAfter[1].detail)

	-- [2] Explicit pre-write definitive rejection -> DefinitiveFailure, zero mutation, zero receipt
	adapter.failNextPreWrite = { definitivePreWrite = true, message = "LocalPreWriteReject" }
	local res2 = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Reward:PreFail:2",
		operationKind = "DurableReward",
		userId = uid,
		source = "Encounter:Floor2",
		expectedSessionId = "S1",
		expectedRevision = 2,
		expectedGeneration = 1,
		now = 1010,
		createdAt = 1010,
		immutableOutcome = { resources = { Gold = 500 }, shards = 50 },
	}, coord)
	check("02_prewrite_definitive_failure", res2.status == "DefinitiveFailure")
	local afterFail = adapter:Peek(uid)
	check("02_prewrite_zero_mutation", afterFail.kingdom.resources.Gold == 250 and afterFail.profile.shards == 15 and afterFail.operations.rewardReceipts["Reward:PreFail:2"] == nil)

	-- [3] Post-write timeout -> Unknown, blocks new mutations until reconciled + RAM synced, reconciles to Committed without double grant
	adapter.failNextPostWriteError = "PostWriteTimeout: simulated RPC timeout after write"
	local req3 = {
		operationId = "Reward:PostTimeout:3",
		operationKind = "DurableReward",
		userId = uid,
		source = "Encounter:Floor2",
		expectedSessionId = "S1",
		expectedRevision = 2,
		expectedGeneration = 1,
		now = 1020,
		createdAt = 1020,
		immutableOutcome = { resources = { Gold = 300 }, shards = 20 },
	}
	local res3 = DurableSettlement.CommitDurableReward(adapter, req3, coord)
	check("03_post_timeout_returns_unknown", res3.status == "Unknown")
	local isBlocked, blockingId = coord:IsUnknownBlocked(uid)
	check("03_unknown_blocks_coordinator", isBlocked == true and blockingId == "Reward:PostTimeout:3")

	local blockedAttempt = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Reward:BlockedWhileUnknown:3b",
		operationKind = "DurableReward",
		userId = uid,
		source = "Encounter:Floor3",
		expectedSessionId = "S1",
		expectedRevision = 3,
		expectedGeneration = 1,
		now = 1025,
		createdAt = 1025,
		immutableOutcome = { resources = { Wood = 10 } },
	}, coord)
	check("03_conflicting_mutation_blocked_by_unknown", blockedAttempt.status == "Unknown")

	local fp3 = DurableSettlement.ComputeOutcomeFingerprint("DurableReward", req3.immutableOutcome)
	local rec3 = DurableSettlement.ReconcileOperation(adapter, {
		userId = uid,
		operationId = "Reward:PostTimeout:3",
		operationKind = "DurableReward",
		expectedFingerprint = fp3,
		minExpectedRevision = 2,
		applyRamSync = okRamSync,
	}, coord)
	check("03_reconcile_confirms_committed", rec3.status == "Committed" and rec3.wasAlreadyCommitted == true and rec3.ramSynced == true and rec3.newRevision == 3)
	check("03_unknown_cleared_after_reconcile", coord:IsUnknownBlocked(uid) == false)
	check("03_no_double_grant_on_post_timeout", adapter:Peek(uid).kingdom.resources.Gold == 550 and adapter:Peek(uid).profile.shards == 35)

	-- [4] Unknown when write actually did NOT persist -> Reconcile returns NotCommitted, clears Unknown after RAM sync, same operationId retry succeeds
	adapter.failNextPreWrite = "NetworkTimeout: connection dropped before write"
	local req4 = {
		operationId = "Reward:NotWrittenTimeout:4",
		operationKind = "DurableReward",
		userId = uid,
		source = "WorldBoss:B1",
		expectedSessionId = "S1",
		expectedRevision = 3,
		expectedGeneration = 1,
		now = 1030,
		createdAt = 1030,
		immutableOutcome = { resources = { Iron = 40 }, shards = 5 },
	}
	local res4 = DurableSettlement.CommitDurableReward(adapter, req4, coord)
	check("04_network_timeout_returns_unknown", res4.status == "Unknown")
	local rec4 = DurableSettlement.ReconcileOperation(adapter, {
		userId = uid,
		operationId = req4.operationId,
		operationKind = "DurableReward",
		minExpectedRevision = 3,
		applyRamSync = okRamSync,
	}, coord)
	check("04_reconcile_reports_not_committed", rec4.status == "NotCommitted" and rec4.wasAlreadyCommitted == false and rec4.ramSynced == true)
	check("04_unknown_cleared_for_retry", coord:IsUnknownBlocked(uid) == false)
	local retry4 = DurableSettlement.CommitDurableReward(adapter, req4, coord)
	check("04_same_id_retry_succeeds", retry4.status == "Committed" and retry4.isDuplicate == false and adapter:Peek(uid).kingdom.resources.Iron == 40)

	-- [5] UpdateAsync CAS callback invoked twice -> single grant, zero double application
	adapter.retryTransformOnce = true
	local res5 = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Reward:CasRetry:5",
		operationKind = "DurableReward",
		userId = uid,
		source = "Encounter:Floor3",
		expectedSessionId = "S1",
		expectedRevision = 4,
		expectedGeneration = 1,
		now = 1040,
		createdAt = 1040,
		immutableOutcome = { resources = { Stone = 75 }, shards = 10 },
	}, coord)
	check("05_cas_retry_commits_once", res5.status == "Committed" and adapter:Peek(uid).kingdom.resources.Stone == 75 and adapter:Peek(uid).profile.shards == 50)

	-- [6] Pre-commit durable intent + crash recovery via RecoverPendingIntents
	local intentRes = DurableSettlement.CommitIntent(adapter, {
		operationId = "Reward:IntentRecover:6",
		targetKind = "DurableReward",
		userId = uid,
		source = "WorldBoss:Spawn99",
		expectedSessionId = "S1",
		expectedRevision = 5,
		expectedGeneration = 1,
		now = 1050,
		createdAt = 1050,
		immutableOutcome = { resources = { Food = 120 }, shards = 8 },
	}, coord)
	check("06_intent_persisted", intentRes.status == "Committed" and adapter:Peek(uid).operations.pendingIntents["Reward:IntentRecover:6"] ~= nil)

	local newCoord = DurableSettlement.CreateCoordinator()
	local recov = DurableSettlement.RecoverPendingIntents(adapter, uid, { sessionId = "S1", expectedGeneration = 1, now = 1060 }, newCoord)
	check("06_intent_recovered", #recov.recovered == 1 and recov.recovered[1] == "Reward:IntentRecover:6" and recov.haltedOnUnknown == false)
	local afterRecov = adapter:Peek(uid)
	check("06_intent_applied_and_cleared", afterRecov.kingdom.resources.Food == 120 and afterRecov.profile.shards == 58 and afterRecov.operations.pendingIntents["Reward:IntentRecover:6"] == nil and afterRecov.operations.rewardReceipts["Reward:IntentRecover:6"] ~= nil)
end

-- ============================================================================
-- 7..11: Dedup, Content Mismatch, 35+ Duel Isolation, Cap Blocking, Disabled Compaction
-- ============================================================================

do
	local adapter = createMemoryAdapter()
	local coord = DurableSettlement.CreateCoordinator()
	local uid = 1002
	local rec = makeV8Record(uid, "S2", 1)
	rec.operations.receiptRetention.rewardReceiptCap = 3
	adapter:Seed(uid, rec)

	local baseRewardReq = {
		operationId = "Reward:Dedup:1",
		operationKind = "DurableReward",
		userId = uid,
		source = "Encounter:F1",
		expectedSessionId = "S2",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = 2000,
		createdAt = 2000,
		epoch = 1,
		immutableOutcome = { resources = { Gold = 100 }, shards = 5 },
	}
	local r1 = DurableSettlement.CommitDurableReward(adapter, baseRewardReq, coord)
	check("07_first_apply_ok", r1.status == "Committed" and r1.isDuplicate == false)

	-- [7] Same operationId + same outcome -> idempotent replay, zero double grant
	local replayReq = deepCopy(baseRewardReq)
	replayReq.expectedRevision = 2
	local rReplay = DurableSettlement.CommitDurableReward(adapter, replayReq, coord)
	check("07_idempotent_replay_ok", rReplay.status == "Committed" and rReplay.isDuplicate == true and adapter:Peek(uid).kingdom.resources.Gold == 100 and adapter:Peek(uid).profile.shards == 5)

	-- [8] Same operationId + DIFFERENT outcome -> DefinitiveFailure OperationContentMismatch
	local mismatchReq = deepCopy(baseRewardReq)
	mismatchReq.expectedRevision = 2
	mismatchReq.immutableOutcome.resources.Gold = 9999
	local rMismatch = DurableSettlement.CommitDurableReward(adapter, mismatchReq, coord)
	check("08_content_mismatch_rejected", rMismatch.status == "DefinitiveFailure" and string.find(tostring(rMismatch.reason), "OperationContentMismatch", 1, true) ~= nil)
	check("08_content_mismatch_zero_mutation", adapter:Peek(uid).kingdom.resources.Gold == 100)

	-- [9] 35 Duel/Arena matches NEVER evict or allow replaying earlier reward receipt!
	local curRev = 2
	for i = 1, 35 do
		local dReq = DurableSettlement.BuildDuelOrArenaOutcome({
			mode = if i % 2 == 0 then "CollectionArena" else "ArmyDuel",
			duelId = "D_" .. tostring(i),
			userId = uid,
			result = "Win",
			expectedSessionId = "S2",
			expectedRevision = curRev,
			expectedGeneration = 1,
			now = 2000 + i,
			createdAt = 2000 + i,
			epoch = 1,
		})
		local dRes = if i % 2 == 0
			then DurableSettlement.CommitArenaResult(adapter, dReq, coord)
			else DurableSettlement.CommitDuelResult(adapter, dReq, coord)
		if dRes.status == "Committed" then
			curRev = dRes.newRevision
		end
	end
	local afterDuels = adapter:Peek(uid)
	check("09_35_duels_committed", afterDuels.profile.duelStats.wins == 18 and afterDuels.profile.arenaStats.arenaWins == 17 and afterDuels.profile.arenaStats.arenaMatchesPlayed == 17)
	local replayAfterDuels = deepCopy(baseRewardReq)
	replayAfterDuels.expectedRevision = curRev
	local rAfterDuels = DurableSettlement.CommitDurableReward(adapter, replayAfterDuels, coord)
	check("09_old_reward_still_deduped_after_35_duels", rAfterDuels.status == "Committed" and rAfterDuels.isDuplicate == true and adapter:Peek(uid).kingdom.resources.Gold == 100)

	-- [10] Reward receipt cap (set to 3) blocks 4th distinct receipt instead of silently evicting!
	for idx = 2, 3 do
		local rr = DurableSettlement.CommitDurableReward(adapter, {
			operationId = "Reward:Dedup:" .. tostring(idx),
			operationKind = "DurableReward",
			userId = uid,
			source = "Encounter:F1",
			expectedSessionId = "S2",
			expectedRevision = curRev,
			expectedGeneration = 1,
			now = 2100 + idx,
			createdAt = 2100 + idx,
			epoch = 1,
			immutableOutcome = { resources = { Wood = 10 } },
		}, coord)
		check("10_fill_cap_" .. tostring(idx), rr.status == "Committed")
		curRev = rr.newRevision
	end
	local capBlocked = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Reward:CapOverflow:4",
		operationKind = "DurableReward",
		userId = uid,
		source = "Encounter:F1",
		expectedSessionId = "S2",
		expectedRevision = curRev,
		expectedGeneration = 1,
		now = 2110,
		createdAt = 2110,
		epoch = 2,
		immutableOutcome = { resources = { Wood = 99 } },
	}, coord)
	check("10_cap_blocks_instead_of_evicting", capBlocked.status == "DefinitiveFailure" and string.find(tostring(capBlocked.reason), "ReceiptLedgerCapReached", 1, true) ~= nil)
	check("10_oldest_receipt_not_evicted", adapter:Peek(uid).operations.rewardReceipts["Reward:Dedup:1"] ~= nil)

	-- [11] R3.3.1-B: CompactReceipts is DISABLED safely (0 DataStore calls, 0 deleted receipts, epoch unchanged)
	local callsBeforeCompact = adapter.updateCalls
	local compactRes = DurableSettlement.CompactReceipts(adapter, {
		operationId = "Compact:Reward:E1",
		operationKind = "CompactReceipts",
		userId = uid,
		source = "Maintenance",
		ledger = "reward",
		archiveUpToEpoch = 1,
		expectedSessionId = "S2",
		expectedRevision = curRev,
		expectedGeneration = 1,
		now = 2200,
		createdAt = 2200,
	}, coord)
	check("11_compaction_safely_disabled", compactRes.status == "DefinitiveFailure" and string.find(tostring(compactRes.reason), "ReceiptCompactionDisabled", 1, true) ~= nil)
	check("11_compaction_zero_writes_zero_deletes", adapter.updateCalls == callsBeforeCompact and adapter:Peek(uid).operations.rewardReceipts["Reward:Dedup:1"] ~= nil and adapter:Peek(uid).operations.receiptRetention.archivedRewardEpoch == 0)
end

-- ============================================================================
-- 12..17: Concurrency, Autosave Stale-Overwrite Guard, Re-entrancy, SessionLost, Fence, Test Isolation
-- ============================================================================

do
	local adapter = createMemoryAdapter()
	local coord = DurableSettlement.CreateCoordinator()
	local uidA, uidB = 2001, 2002
	adapter:Seed(uidA, makeV8Record(uidA, "SA", 1))
	adapter:Seed(uidB, makeV8Record(uidB, "SB", 1))

	-- [12] Different players NEVER block each other
	local bRanDuringA = false
	local reentrantBlocked = false
	coord:Run(uidA, "SavePlayer", "OpA", function()
		local bRes = DurableSettlement.CommitDurableReward(adapter, {
			operationId = "Reward:PlayerB:1",
			operationKind = "DurableReward",
			userId = uidB,
			source = "Encounter:F1",
			expectedSessionId = "SB",
			expectedRevision = 1,
			expectedGeneration = 1,
			now = 3000,
			createdAt = 3000,
			immutableOutcome = { resources = { Gold = 50 } },
		}, coord)
		bRanDuringA = (bRes.status == "Committed")

		-- [14] Re-entrant call for SAME uidA inside active callback is blocked cleanly (zero deadlock!)
		local reRes = coord:Run(uidA, "DurableReward", "OpA_Nested", function()
			return { status = "Committed" }
		end)
		reentrantBlocked = (reRes.status == "DefinitiveFailure" and string.find(tostring(reRes.reason), "ReentrantMutationBlocked", 1, true) ~= nil)
		return { status = "Committed" }
	end)
	check("12_different_players_not_globally_blocked", bRanDuringA == true and adapter:Peek(uidB).kingdom.resources.Gold == 50)
	check("14_reentrant_deadlock_prevented", reentrantBlocked == true)

	-- [13] Autosave with stale revision CANNOT overwrite a newer durable reward!
	local rewA = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Reward:BeforeStaleAutosave:1",
		operationKind = "DurableReward",
		userId = uidA,
		source = "Encounter:F1",
		expectedSessionId = "SA",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = 3010,
		createdAt = 3010,
		immutableOutcome = { resources = { Gold = 400 }, shards = 12 },
	}, coord)
	check("13_reward_advances_revision_to_2", rewA.status == "Committed" and rewA.newRevision == 2)

	local staleAutosave = DurableSettlement.CoordinateSaveSnapshot(adapter, {
		operationId = "Save:Stale:1",
		operationKind = "SavePlayer",
		userId = uidA,
		source = "Autosave",
		expectedSessionId = "SA",
		expectedRevision = 1, -- stale! authoritative is now 2
		expectedGeneration = 1,
		now = 3011,
		createdAt = 3011,
		kingdomPatch = { resources = { Wood = 0, Stone = 0, Food = 0, Gold = 0, Iron = 0 } },
	}, coord)
	check("13_stale_autosave_rejected", staleAutosave.status == "DefinitiveFailure" and staleAutosave.conflict == true and staleAutosave.authoritativeRevision == 2)
	check("13_durable_reward_survives_stale_autosave", adapter:Peek(uidA).kingdom.resources.Gold == 400 and adapter:Peek(uidA).operations.rewardReceipts["Reward:BeforeStaleAutosave:1"] ~= nil)

	-- [15] SessionLost & OnPlayerDisconnect block mutations & clean up coordinator state
	coord:OnSessionLost(uidA)
	local afterLost = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Reward:AfterSessionLost:1",
		operationKind = "DurableReward",
		userId = uidA,
		source = "Encounter:F2",
		expectedSessionId = "SA",
		expectedRevision = 2,
		expectedGeneration = 1,
		now = 3020,
		createdAt = 3020,
		immutableOutcome = { resources = { Gold = 100 } },
	}, coord)
	check("15_session_lost_blocks_mutation", afterLost.status == "DefinitiveFailure" and string.find(tostring(afterLost.reason), "SessionLost", 1, true) ~= nil)
	coord:OnPlayerDisconnect(uidA)
	check("15_disconnect_cleans_coordinator_state", coord:GetPlayerState(uidA) == nil)

	-- [16] Stale sessionId / generation fence rejected
	local badFence = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Reward:BadFence:1",
		operationKind = "DurableReward",
		userId = uidB,
		source = "Encounter:F2",
		expectedSessionId = "WRONG_SESSION",
		expectedRevision = 2,
		expectedGeneration = 1,
		now = 3030,
		createdAt = 3030,
		immutableOutcome = { resources = { Gold = 10 } },
	}, coord)
	check("16_wrong_session_fence_rejected", badFence.status == "DefinitiveFailure" and string.find(tostring(badFence.reason), "SessionFenceMismatch", 1, true) ~= nil)

	local badGen = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Reward:BadGen:1",
		operationKind = "DurableReward",
		userId = uidB,
		source = "Encounter:F2",
		expectedSessionId = "SB",
		expectedRevision = 2,
		expectedGeneration = 99,
		now = 3031,
		createdAt = 3031,
		immutableOutcome = { resources = { Gold = 10 } },
	}, coord)
	check("16_wrong_generation_rejected", badGen.status == "DefinitiveFailure" and string.find(tostring(badGen.reason), "GenerationMismatch", 1, true) ~= nil)

	-- [17] Test session isolation -> zero DataStore writes
	local callsBefore = adapter.updateCalls
	coord:SetTestSession(uidB, true)
	local testBlocked = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Reward:TestSession:1",
		operationKind = "DurableReward",
		userId = uidB,
		source = "StudioTest",
		expectedSessionId = "SB",
		expectedRevision = 2,
		expectedGeneration = 1,
		now = 3040,
		createdAt = 3040,
		immutableOutcome = { resources = { Gold = 999 } },
	}, coord)
	check("17_test_session_blocked", testBlocked.status == "DefinitiveFailure" and string.find(tostring(testBlocked.reason), "TestSessionBlocked", 1, true) ~= nil)
	check("17_test_session_zero_datastore_calls", adapter.updateCalls == callsBefore)
end

-- ============================================================================
-- 18..22: Pending Rewards Quota, Exemptions, Partial & Final Claims, Merge Policy (U03 #9)
-- ============================================================================

do
	local adapter = createMemoryAdapter()
	local coord = DurableSettlement.CreateCoordinator()
	local uid = 3001
	local rec = makeV8Record(uid, "S3", 1)
	for i = 1, 50 do
		table.insert(rec.kingdom.pendingRewards.normal, {
			rewardId = "PR_Normal_" .. tostring(i),
			source = "Event",
			rewardType = "Normal",
			category = "NormalResource",
			protected = false,
			mergePolicy = "ResetOnMerge",
			operationId = "Op_PR_" .. tostring(i),
			createdAt = 4000 + i,
			items = { resources = { Wood = 10 } },
			remaining = { resources = { Wood = 10 } },
			deliveryState = "Unclaimed",
		})
	end
	adapter:Seed(uid, rec)

	-- [18] 51st normal pending reward rejected without evicting existing entries
	local overQuota = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Reward:PR51",
		operationKind = "DurableReward",
		userId = uid,
		source = "Event",
		expectedSessionId = "S3",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = 4100,
		createdAt = 4100,
		immutableOutcome = {
			pendingReward = {
				rewardId = "PR_Normal_51",
				category = "NormalResource",
				items = { resources = { Gold = 100 } },
			},
		},
	}, coord)
	check("18_normal_quota_50_enforced", overQuota.status == "DefinitiveFailure" and string.find(tostring(overQuota.reason), "PendingRewardQuotaFull", 1, true) ~= nil)
	check("18_existing_50_not_evicted", #adapter:Peek(uid).kingdom.pendingRewards.normal == 50)

	-- [19] ProtectedMigrationCompensation & PaidEntitlement are exempt from 50 normal quota!
	local migComp = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Reward:MigComp:1",
		operationKind = "DurableReward",
		userId = uid,
		source = "MigrationV8",
		expectedSessionId = "S3",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = 4101,
		createdAt = 4101,
		immutableOutcome = {
			pendingReward = {
				rewardId = "PR_MigComp_1",
				category = "ProtectedMigrationCompensation",
				items = { resources = { Iron = 60 }, shards = 25 },
			},
		},
	}, coord)
	check("19_migration_comp_exempt_from_50_quota", migComp.status == "Committed" and #adapter:Peek(uid).kingdom.pendingRewards.normal == 51)

	local paidRes = DurableSettlement.CommitPurchaseReceipt(adapter, {
		operationId = "Purchase:Pack1:3001",
		operationKind = "PurchaseReceipt",
		userId = uid,
		source = "Shop",
		expectedSessionId = "S3",
		expectedRevision = migComp.newRevision,
		expectedGeneration = 1,
		now = 4102,
		createdAt = 4102,
		immutableOutcome = {
			productId = "royal_spin_bundle_5",
			deliverToPaidPending = true,
			rewardId = "PR_Paid_1",
			items = { shards = 100, entitlements = { RoyalSpinPaid = 5 } },
		},
	}, coord)
	check("19_paid_channel_exempt_from_50_quota", paidRes.status == "Committed" and #adapter:Peek(uid).kingdom.pendingRewards.paid == 1)

	-- [20] Partial pending reward claim + idempotent retry
	local claim1Req = {
		operationId = "Claim:MigComp:Part1",
		operationKind = "PendingRewardClaim",
		userId = uid,
		source = "PendingClaimUI",
		expectedSessionId = "S3",
		expectedRevision = paidRes.newRevision,
		expectedGeneration = 1,
		now = 4110,
		createdAt = 4110,
		immutableOutcome = {
			rewardId = "PR_MigComp_1",
			deliverItems = { resources = { Iron = 20 } },
		},
	}
	local c1 = DurableSettlement.ClaimPendingReward(adapter, claim1Req, coord)
	check("20_partial_claim_committed", c1.status == "Committed" and c1.appliedSummary.deliveryState == "PartiallyDelivered")
	check("20_partial_claim_applied_iron_20", adapter:Peek(uid).kingdom.resources.Iron == 20)

	local c1ReplayReq = deepCopy(claim1Req)
	c1ReplayReq.expectedRevision = c1.newRevision
	local c1Replay = DurableSettlement.ClaimPendingReward(adapter, c1ReplayReq, coord)
	check("20_partial_claim_retry_idempotent", c1Replay.status == "Committed" and c1Replay.isDuplicate == true and adapter:Peek(uid).kingdom.resources.Iron == 20)

	-- [21] Final claim delivers remainder & cleans up FullyDelivered entry while preserving receipts
	local c2 = DurableSettlement.ClaimPendingReward(adapter, {
		operationId = "Claim:MigComp:Part2",
		operationKind = "PendingRewardClaim",
		userId = uid,
		source = "PendingClaimUI",
		expectedSessionId = "S3",
		expectedRevision = c1.newRevision,
		expectedGeneration = 1,
		now = 4120,
		createdAt = 4120,
		immutableOutcome = {
			rewardId = "PR_MigComp_1",
		},
	}, coord)
	check("21_final_claim_fully_delivered", c2.status == "Committed" and c2.appliedSummary.deliveryState == "FullyDelivered")
	local afterFinal = adapter:Peek(uid)
	check("21_final_claim_totals_exact", afterFinal.kingdom.resources.Iron == 60 and afterFinal.profile.shards == 25)
	check("21_fully_delivered_cleaned_from_pending", #afterFinal.kingdom.pendingRewards.normal == 50)
	check("21_grant_and_claim_receipts_preserved", afterFinal.operations.rewardReceipts["Reward:MigComp:1"] ~= nil and afterFinal.operations.rewardReceipts["Claim:MigComp:Part2"] ~= nil)

	-- [22] Merge pending reward policy (U03 #9): NormalResource reset, SplitOnMerge keeps shards & original items, Paid preserved
	local preMerge = adapter:Peek(uid)
	table.insert(preMerge.kingdom.pendingRewards.normal, {
		rewardId = "PR_Mixed_1",
		source = "Boss",
		rewardType = "Mixed",
		category = "ShardOrCollection",
		protected = true,
		mergePolicy = "SplitOnMerge",
		operationId = "Op_Mixed_1",
		createdAt = 4130,
		items = { resources = { Gold = 500 }, shards = 30 },
		remaining = { resources = { Gold = 500 }, shards = 30 },
		deliveryState = "Unclaimed",
	})
	adapter:Seed(uid, preMerge)

	local mergeRes = DurableSettlement.CoordinateMergeTransition(adapter, {
		operationId = "Merge:3001:1",
		operationKind = "Merge",
		userId = uid,
		source = "MergeService",
		expectedSessionId = "S3",
		expectedRevision = c2.newRevision,
		expectedGeneration = 1,
		now = 4140,
		createdAt = 4140,
	}, coord)
	check("22_merge_committed", mergeRes.status == "Committed" and mergeRes.appliedSummary.mergeCount == 1 and mergeRes.appliedSummary.generation == 2)
	local postMerge = adapter:Peek(uid)
	check("22_merge_reset_50_normal_and_split_mixed", #postMerge.kingdom.pendingRewards.normal == 1 and postMerge.kingdom.pendingRewards.normal[1].rewardId == "PR_Mixed_1")
	check("22_merge_split_dropped_rem_resources_kept_shards_and_items", postMerge.kingdom.pendingRewards.normal[1].remaining.resources == nil and postMerge.kingdom.pendingRewards.normal[1].remaining.shards == 30 and postMerge.kingdom.pendingRewards.normal[1].items.resources.Gold == 500)
	check("22_merge_preserved_paid_channel", #postMerge.kingdom.pendingRewards.paid == 1 and postMerge.kingdom.pendingRewards.paid[1].rewardId == "PR_Paid_1")
	local postMergeValid, postMergeErrs = SchemaV8.ValidateRecord(postMerge)
	check("22_post_merge_record_valid_v8", postMergeValid == true, postMergeErrs[1] and postMergeErrs[1].detail)
end

-- ============================================================================
-- 23..27: Encounter, WorldBoss Multi-Player Partial Settlement, Duel/Arena, Cancelled, v7 Guard
-- ============================================================================

do
	local adapter = createMemoryAdapter()
	local coord = DurableSettlement.CreateCoordinator()
	local p1, p2, p3 = 4001, 4002, 4003
	adapter:Seed(p1, makeV8Record(p1, "SP1", 1))
	adapter:Seed(p2, makeV8Record(p2, "SP2", 1))
	adapter:Seed(p3, makeV8Record(p3, "SP3", 1))

	-- [23] Encounter outcome builder (first-clear + repeat)
	local encReq = DurableSettlement.BuildEncounterOutcome({
		encounterRunId = "RunA",
		stageId = "Dungeon_F5",
		userId = p1,
		floor = 5,
		clearSeconds = 31.2,
		isFirstClear = true,
		resources = { Gold = 600 },
		shards = 20,
		kingXP = 150,
		expectedSessionId = "SP1",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = 5000,
		createdAt = 5000,
	})
	local encRes = DurableSettlement.CommitDurableReward(adapter, encReq, coord)
	check("23_encounter_atomic_firstclear", encRes.status == "Committed" and adapter:Peek(p1).profile.dungeon.highestFloor == 5 and adapter:Peek(p1).profile.dungeon.firstClears.Dungeon_F5 == true)

	-- [24] WorldBoss multi-player partial settlement: P1 commits, P2 fails (wrong session), P3 Unknown (post-timeout)
	local wbReqs = {
		DurableSettlement.BuildWorldBossOutcome({
			bossSpawnId = "Boss_77",
			userId = p1,
			contributionRatio = 0.5,
			resources = { Gold = 1000 },
			shards = 30,
			expectedSessionId = "SP1",
			expectedRevision = 2,
			expectedGeneration = 1,
			now = 5010,
			createdAt = 5010,
		}),
		DurableSettlement.BuildWorldBossOutcome({
			bossSpawnId = "Boss_77",
			userId = p2,
			contributionRatio = 0.3,
			resources = { Gold = 600 },
			shards = 18,
			expectedSessionId = "STALE_SESSION_P2",
			expectedRevision = 1,
			expectedGeneration = 1,
			now = 5010,
			createdAt = 5010,
		}),
		DurableSettlement.BuildWorldBossOutcome({
			bossSpawnId = "Boss_77",
			userId = p3,
			contributionRatio = 0.2,
			resources = { Gold = 400 },
			shards = 12,
			expectedSessionId = "SP3",
			expectedRevision = 1,
			expectedGeneration = 1,
			now = 5010,
			createdAt = 5010,
		}),
	}
	adapter.onBeforeUpdate = function(key: string)
		if key == DurableSettlement.GetPlayerKey(p3) then
			adapter.failNextPostWriteError = "PostWriteTimeout: P3"
		end
	end
	local wbReport = DurableSettlement.SettleMultiPlayerWorldBoss(adapter, "Boss_77", wbReqs, coord)
	adapter.onBeforeUpdate = nil

	check("24_worldboss_partial_success_reported", wbReport.allCommitted == false)
	check("24_worldboss_p1_committed_preserved", wbReport.committed[p1] ~= nil and adapter:Peek(p1).kingdom.resources.Gold == 1600)
	check("24_worldboss_p2_failed_isolated", wbReport.failed[p2] ~= nil and adapter:Peek(p2).kingdom.resources.Gold == 0)
	check("24_worldboss_p3_unknown_isolated", wbReport.unknown[p3] ~= nil)

	wbReqs[2].expectedSessionId = "SP2"
	local p2Retry = DurableSettlement.CommitDurableReward(adapter, wbReqs[2], coord)
	check("24_worldboss_p2_independent_retry_ok", p2Retry.status == "Committed" and adapter:Peek(p2).kingdom.resources.Gold == 600)
	local p3Rec = DurableSettlement.ReconcileOperation(adapter, {
		userId = p3,
		operationId = wbReqs[3].operationId,
		operationKind = "DurableReward",
		applyRamSync = okRamSync,
	}, coord)
	check("24_worldboss_p3_reconciled_committed", p3Rec.status == "Committed" and p3Rec.wasAlreadyCommitted == true and adapter:Peek(p3).kingdom.resources.Gold == 400)

	-- [25] ArmyDuel vs CollectionArena mode-scoped IDs + zero economic reward enforcement
	local badModePrefix = DurableSettlement.CommitArenaResult(adapter, {
		operationId = "ArmyDuel:WrongPrefix:4001",
		operationKind = "ArenaResult",
		userId = p1,
		source = "Arena",
		expectedSessionId = "SP1",
		expectedRevision = 3,
		expectedGeneration = 1,
		now = 5020,
		createdAt = 5020,
		immutableOutcome = { mode = "CollectionArena", duelId = "WrongPrefix", result = "Win" },
	}, coord)
	check("25_mode_prefix_enforced", badModePrefix.status == "DefinitiveFailure" and string.find(tostring(badModePrefix.reason), "ModeScopedOperationIdRequired", 1, true) ~= nil)

	local badEconDuel = DurableSettlement.CommitDuelResult(adapter, {
		operationId = "ArmyDuel:EconAttempt:4001",
		operationKind = "DuelResult",
		userId = p1,
		source = "Duel",
		expectedSessionId = "SP1",
		expectedRevision = 3,
		expectedGeneration = 1,
		now = 5021,
		createdAt = 5021,
		immutableOutcome = { mode = "ArmyDuel", duelId = "EconAttempt", result = "Win", resources = { Gold = 500 } },
	}, coord)
	check("25_zero_economic_reward_enforced", badEconDuel.status == "DefinitiveFailure" and string.find(tostring(badEconDuel.reason), "ZeroEconomicRewardPolicy", 1, true) ~= nil)

	-- [26] Cancelled match produces ZERO stats & ZERO receipts
	local cancelledReq = DurableSettlement.BuildDuelOrArenaOutcome({
		mode = "CollectionArena",
		duelId = "ArenaCancel_1",
		userId = p1,
		result = "Cancelled",
		expectedSessionId = "SP1",
		expectedRevision = 3,
		expectedGeneration = 1,
		now = 5022,
		createdAt = 5022,
	})
	local cancelRes = DurableSettlement.CommitArenaResult(adapter, cancelledReq, coord)
	check("26_cancelled_match_produces_no_stats", cancelRes.status == "DefinitiveFailure" and adapter:Peek(p1).profile.arenaStats.arenaMatchesPlayed == 0)

	-- [27] Active Schema v7 record CANNOT be overwritten by DurableSettlement v8!
	local uidV7 = 4999
	adapter:Seed(uidV7, {
		schemaVersion = 7,
		sessionId = "SV7",
		saveRevision = 5,
		persistentProfile = { mergeCount = 2 },
		activeCivilization = { age = 2 },
	})
	local v7Reject = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Reward:WrongV7:1",
		operationKind = "DurableReward",
		userId = uidV7,
		source = "Encounter:F1",
		expectedSessionId = "SV7",
		expectedRevision = 5,
		expectedGeneration = 1,
		now = 5030,
		createdAt = 5030,
		immutableOutcome = { resources = { Gold = 100 } },
	}, coord)
	check("27_v8_refuses_to_overwrite_v7_record", v7Reject.status == "DefinitiveFailure" and string.find(tostring(v7Reject.reason), "SchemaVersionMismatch", 1, true) ~= nil)
	check("27_v7_record_untouched", adapter:Peek(uidV7).schemaVersion == 7 and adapter:Peek(uidV7).saveRevision == 5)
end

-- ============================================================================
-- 28..31: PurchaseReceipt Offline Core, Compaction Protection, Heavy Receipt Size/Timing
-- ============================================================================

do
	local adapter = createMemoryAdapter()
	local coord = DurableSettlement.CreateCoordinator()
	local uid = 5001
	adapter:Seed(uid, makeV8Record(uid, "S5", 1))

	-- [28] PurchaseReceipt offline core
	local pReq = {
		operationId = "RbxPurchase_998877",
		operationKind = "PurchaseReceipt",
		userId = uid,
		source = "DevProductOffline",
		expectedSessionId = "S5",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = 6000,
		createdAt = 6000,
		immutableOutcome = {
			productId = "starter_shards_500",
			items = { shards = 500, entitlements = { RoyalSpinPaid = 3 } },
		},
	}
	local pr1 = DurableSettlement.CommitPurchaseReceipt(adapter, pReq, coord)
	check("28_purchase_granted_and_applied", pr1.status == "Committed" and pr1.purchaseDecision == "PurchaseGranted" and adapter:Peek(uid).profile.shards == 500 and adapter:Peek(uid).profile.royalSpinEntitlements.paid == 3)

	local pReplay = deepCopy(pReq)
	pReplay.expectedRevision = pr1.newRevision
	local prReplay = DurableSettlement.CommitPurchaseReceipt(adapter, pReplay, coord)
	check("28_purchase_idempotent_replay_granted_once", prReplay.status == "Committed" and prReplay.isDuplicate == true and prReplay.purchaseDecision == "PurchaseGranted" and adapter:Peek(uid).profile.shards == 500)

	-- [29] PurchaseReceipt mismatch returns NotProcessedYet
	local pBad = deepCopy(pReq)
	pBad.expectedRevision = pr1.newRevision
	pBad.immutableOutcome.items.shards = 99999
	local prBad = DurableSettlement.CommitPurchaseReceipt(adapter, pBad, coord)
	check("29_purchase_mismatch_not_processed_yet", prBad.status == "DefinitiveFailure" and prBad.purchaseDecision == "NotProcessedYet" and adapter:Peek(uid).profile.shards == 500)

	-- [30] CompactReceipts disabled & refuses to compact purchaseReceipts
	local compactPurchase = DurableSettlement.CompactReceipts(adapter, {
		operationId = "Compact:Purchase:Forbidden",
		operationKind = "CompactReceipts",
		userId = uid,
		source = "Maintenance",
		ledger = "purchase",
		archiveUpToEpoch = 1,
		expectedSessionId = "S5",
		expectedRevision = pr1.newRevision,
		expectedGeneration = 1,
		now = 6010,
		createdAt = 6010,
	}, coord)
	check("30_purchase_receipts_refuse_compaction", compactPurchase.status == "DefinitiveFailure" and adapter:Peek(uid).operations.purchaseReceipts["RbxPurchase_998877"] ~= nil)

	-- [31] Heavy receipt ledger size & timing benchmark (200 reward + 100 duel + 50 purchase receipts)
	local uidHeavy = 5002
	local heavyRec = makeV8Record(uidHeavy, "SH", 1)
	adapter:Seed(uidHeavy, heavyRec)
	local t0 = os.clock()
	local revH = 1
	for i = 1, 200 do
		local r = DurableSettlement.CommitDurableReward(adapter, {
			operationId = "Reward:Bench:" .. tostring(i),
			operationKind = "DurableReward",
			userId = uidHeavy,
			source = "Bench",
			expectedSessionId = "SH",
			expectedRevision = revH,
			expectedGeneration = 1,
			now = 7000 + i,
			createdAt = 7000 + i,
			epoch = 1,
			immutableOutcome = { resources = { Gold = 1 } },
		}, coord)
		revH = r.newRevision
	end
	for i = 1, 100 do
		local dReq = DurableSettlement.BuildDuelOrArenaOutcome({
			mode = "CollectionArena",
			duelId = "Bench_" .. tostring(i),
			userId = uidHeavy,
			result = "Win",
			expectedSessionId = "SH",
			expectedRevision = revH,
			expectedGeneration = 1,
			now = 7300 + i,
			createdAt = 7300 + i,
			epoch = 1,
		})
		local d = DurableSettlement.CommitArenaResult(adapter, dReq, coord)
		revH = d.newRevision
	end
	for i = 1, 50 do
		local p = DurableSettlement.CommitPurchaseReceipt(adapter, {
			operationId = "Purch:Bench:" .. tostring(i),
			operationKind = "PurchaseReceipt",
			userId = uidHeavy,
			source = "Bench",
			expectedSessionId = "SH",
			expectedRevision = revH,
			expectedGeneration = 1,
			now = 7500 + i,
			createdAt = 7500 + i,
			immutableOutcome = { productId = "p1", items = { shards = 1 } },
		}, coord)
		revH = p.newRevision
	end
	local elapsedMs = (os.clock() - t0) * 1000
	local finalHeavy = adapter:Peek(uidHeavy)
	local sizeInfo = SchemaV8.EstimateSerializedSize(finalHeavy)
	local heavyValid, heavyErrs = SchemaV8.ValidateRecord(finalHeavy)

	check("31_heavy_ledger_valid_v8", heavyValid == true, heavyErrs[1] and heavyErrs[1].detail)
	check("31_heavy_ledger_under_warn_limit", sizeInfo.overWarnLimit == false and sizeInfo.overHardLimit == false, "bytes=" .. tostring(sizeInfo.bytes))
	check("31_heavy_ledger_exact_counts", finalHeavy.kingdom.resources.Gold == 200 and finalHeavy.profile.arenaStats.arenaWins == 100 and finalHeavy.profile.shards == 50)
	print(string.format("[BENCH] 350 commits (200 reward + 100 duel + 50 purchase): %d bytes (operations=%d B, warn=262144 B), %.1f ms", sizeInfo.bytes, sizeInfo.bySection.operations, elapsedMs))
end

-- ============================================================================
-- 32: Active v7 SessionLockStore Future-Schema (v8) Overwrite Guard (R3.3-I)
-- ============================================================================

do
	local adapter = createMemoryAdapter()
	local uid = 6001
	local v8Rec = makeV8Record(uid, "SV8_LIVE", 10)
	v8Rec.profile.shards = 777
	adapter:Seed(uid, v8Rec)

	local sessionLostFired = false
	local lockedPlayer = false
	local fakePlayer = { UserId = uid, Name = "V8Player" }
	local ctx = {
		state = {
			dataStore = adapter,
			loadStatus = { [uid] = "Loaded" },
			loadErrors = {},
			playerInitialized = { [uid] = true },
			sessionIds = { [uid] = "OLD_V7_SESSION" },
			sessionRevisions = { [uid] = 5 },
			lastTransitions = {},
			transitionUnknownUsers = {},
			testSeededUsers = {},
			saveInProgress = {},
			faultHooks = {},
			callbacks = {
				onSessionLost = function()
					sessionLostFired = true
				end,
				onSaveSucceededListeners = {},
			},
		},
		services = {
			RunService = {
				IsStudio = function()
					return true
				end,
			},
			EconomyService = {
				LockPlayer = function()
					lockedPlayer = true
				end,
			},
		},
		persistence = {
			SchemaMigrations = { SCHEMA_VERSION = 7 },
		},
		helpers = {
			buildPersistentProfilePayload = function()
				return { mergeCount = 0 }
			end,
			buildActiveCivilizationPayload = function()
				return { age = 1 }
			end,
		},
	}

	local saveOk, saveErr = SessionLockStore.SavePlayer(ctx, fakePlayer :: any, false)
	check("32_v7_save_aborts_on_v8_record", saveOk == false and sessionLostFired == true and lockedPlayer == true, tostring(saveErr))
	local stillV8 = adapter:Peek(uid)
	check("32_v8_record_completely_untouched_by_v7_save", stillV8.schemaVersion == 8 and stillV8.profile.shards == 777 and stillV8.operations.saveRevision == 10)

	ctx.state.sessionIds[uid] = "OLD_V7_SESSION"
	local relOk, relErr = SessionLockStore.ReleaseSessionLockOnly(ctx, fakePlayer :: any)
	check("32_v7_release_lock_aborts_on_v8_record", relOk == false, tostring(relErr))
	check("32_v8_session_fence_untouched_by_v7_release", adapter:Peek(uid).operations.sessionFence.sessionId == "SV8_LIVE")
end

-- ============================================================================
-- R3.3.1 Targeted Security Regression Suite (Scenarios 33..41)
-- ============================================================================

-- [33] Task A: Intent kind/outcome validation, mismatched existing intent preservation & cross-ledger collision
do
	local adapter = createMemoryAdapter()
	local coord = DurableSettlement.CreateCoordinator()
	local uid = 7001
	adapter:Seed(uid, makeV8Record(uid, "S7A", 1))

	-- Unsupported targetKind (SavePlayer) rejected by CommitIntent
	local badKind = DurableSettlement.CommitIntent(adapter, {
		operationId = "Intent:BadKind:1",
		targetKind = "SavePlayer",
		userId = uid,
		source = "Test",
		expectedSessionId = "S7A",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = 8000,
		immutableOutcome = {},
	}, coord)
	check("33_intent_rejects_unsupported_target_kind", badKind.status == "DefinitiveFailure" and string.find(tostring(badKind.reason), "UnsupportedIntentTargetKind", 1, true) ~= nil)

	-- Invalid immutableOutcome (negative Gold) rejected BEFORE persisting intent
	local badOut = DurableSettlement.CommitIntent(adapter, {
		operationId = "Intent:BadOut:1",
		targetKind = "DurableReward",
		userId = uid,
		source = "Test",
		expectedSessionId = "S7A",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = 8000,
		immutableOutcome = { resources = { Gold = -50 } },
	}, coord)
	check("33_intent_validates_outcome_before_persist", badOut.status == "DefinitiveFailure" and adapter:Peek(uid).operations.pendingIntents["Intent:BadOut:1"] == nil)

	-- Register valid DurableReward intent
	local okInt = DurableSettlement.CommitIntent(adapter, {
		operationId = "SharedOp:7001",
		targetKind = "DurableReward",
		userId = uid,
		source = "Boss",
		expectedSessionId = "S7A",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = 8001,
		immutableOutcome = { resources = { Gold = 100 }, shards = 5 },
	}, coord)
	check("33_valid_intent_registered", okInt.status == "Committed")

	-- Attempt CommitDurableReward with DIFFERENT outcome on same operationId -> MUST reject AND preserve original intent!
	local mismatchCommit = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "SharedOp:7001",
		operationKind = "DurableReward",
		userId = uid,
		source = "Boss",
		expectedSessionId = "S7A",
		expectedRevision = okInt.newRevision,
		expectedGeneration = 1,
		now = 8002,
		immutableOutcome = { resources = { Gold = 9999 }, shards = 5 },
	}, coord)
	check("33_mismatched_commit_rejected_intent_preserved", mismatchCommit.status == "DefinitiveFailure" and string.find(tostring(mismatchCommit.reason), "IntentContentMismatch", 1, true) ~= nil)
	check("33_original_intent_not_deleted", adapter:Peek(uid).operations.pendingIntents["SharedOp:7001"] ~= nil and adapter:Peek(uid).kingdom.resources.Gold == 0)

	-- Attempt CommitPurchaseReceipt with SAME operationId as DurableReward intent -> rejected!
	local crossKindIntent = DurableSettlement.CommitPurchaseReceipt(adapter, {
		operationId = "SharedOp:7001",
		operationKind = "PurchaseReceipt",
		userId = uid,
		source = "Shop",
		expectedSessionId = "S7A",
		expectedRevision = okInt.newRevision,
		expectedGeneration = 1,
		now = 8003,
		immutableOutcome = { productId = "p1", items = { shards = 5 } },
	}, coord)
	check("33_cross_kind_against_intent_rejected", crossKindIntent.status == "DefinitiveFailure" and string.find(tostring(crossKindIntent.reason), "IntentContentMismatch", 1, true) ~= nil)

	-- Commit the real reward, then try colliding operationId in PurchaseReceipt ledger -> OperationIdLedgerCollision!
	local realCommit = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "SharedOp:7001",
		operationKind = "DurableReward",
		userId = uid,
		source = "Boss",
		expectedSessionId = "S7A",
		expectedRevision = okInt.newRevision,
		expectedGeneration = 1,
		now = 8004,
		immutableOutcome = { resources = { Gold = 100 }, shards = 5 },
	}, coord)
	check("33_real_intent_commit_ok", realCommit.status == "Committed" and adapter:Peek(uid).operations.pendingIntents["SharedOp:7001"] == nil)

	local crossLedger = DurableSettlement.CommitPurchaseReceipt(adapter, {
		operationId = "SharedOp:7001",
		operationKind = "PurchaseReceipt",
		userId = uid,
		source = "Shop",
		expectedSessionId = "S7A",
		expectedRevision = realCommit.newRevision,
		expectedGeneration = 1,
		now = 8005,
		immutableOutcome = { productId = "p1", items = { shards = 5 } },
	}, coord)
	check("33_cross_ledger_collision_rejected", crossLedger.status == "DefinitiveFailure" and string.find(tostring(crossLedger.reason), "OperationIdLedgerCollision", 1, true) ~= nil)
end

-- [34] Task B: Defense-in-depth archive epoch guard blocks omitted-epoch & old-epoch replay
do
	local adapter = createMemoryAdapter()
	local coord = DurableSettlement.CreateCoordinator()
	local uid = 7002
	local rec = makeV8Record(uid, "S7B", 1)
	rec.operations.receiptRetention.archivedRewardEpoch = 5
	adapter:Seed(uid, rec)

	-- Omitted epoch (nil) MUST be rejected when archivedRewardEpoch > 0!
	local noEpoch = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Reward:NoEpochBypass:1",
		operationKind = "DurableReward",
		userId = uid,
		source = "Encounter",
		expectedSessionId = "S7B",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = 8100,
		immutableOutcome = { resources = { Gold = 50 } },
	}, coord)
	check("34_omitted_epoch_rejected_when_archive_active", noEpoch.status == "DefinitiveFailure" and string.find(tostring(noEpoch.reason), "EpochRequiredWhenArchiveActive", 1, true) ~= nil)

	local oldEpoch = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Reward:OldEpochBypass:1",
		operationKind = "DurableReward",
		userId = uid,
		source = "Encounter",
		expectedSessionId = "S7B",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = 8101,
		epoch = 5,
		immutableOutcome = { resources = { Gold = 50 } },
	}, coord)
	check("34_old_epoch_rejected_when_archive_active", oldEpoch.status == "DefinitiveFailure" and string.find(tostring(oldEpoch.reason), "ArchivedEpochOperationRejected", 1, true) ~= nil)
end

-- [35] Task C: Unrecognized post-write error -> Unknown; cache-bypassing UpdateAsync probe ignores stale GetAsync; stale minExpectedRevision keeps Unknown locked
do
	local adapter = createMemoryAdapter()
	local coord = DurableSettlement.CreateCoordinator()
	local uid = 7003
	local initialRec = makeV8Record(uid, "S7C", 2)
	adapter:Seed(uid, initialRec)

	-- Unrecognized error string (NO "timeout"/"unknown"/"502"/"503" keywords!) after write -> MUST be Unknown!
	adapter.failNextPostWriteError = "HTTP 500 Internal Backend Glitch"
	local rUnrec = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Reward:Unrec500:1",
		operationKind = "DurableReward",
		userId = uid,
		source = "Encounter",
		expectedSessionId = "S7C",
		expectedRevision = 2,
		expectedGeneration = 1,
		now = 8200,
		immutableOutcome = { resources = { Gold = 77 } },
	}, coord)
	check("35_unrecognized_post_write_error_is_unknown", rUnrec.status == "Unknown" and coord:IsUnknownBlocked(uid) == true)

	-- Stale GetAsync cache still holds rev=2 (without receipt), while real store has rev=3 (with receipt).
	-- ReconcileOperation MUST use cache-bypassing UpdateAsync probe and find Committed (NOT stale NotCommitted)!
	adapter:SeedStaleGetCache(uid, initialRec)
	local getsBefore = adapter.getCalls
	local recStaleRev = DurableSettlement.ReconcileOperation(adapter, {
		userId = uid,
		operationId = "Reward:Unrec500:1",
		operationKind = "DurableReward",
		minExpectedRevision = 99, -- simulate stale read where curRev (3) < minExpectedRevision (99)
		applyRamSync = okRamSync,
	}, coord)
	check("35_stale_read_keeps_unknown_locked", recStaleRev.status == "Unknown" and coord:IsUnknownBlocked(uid) == true)

	local recAuth = DurableSettlement.ReconcileOperation(adapter, {
		userId = uid,
		operationId = "Reward:Unrec500:1",
		operationKind = "DurableReward",
		minExpectedRevision = 2,
		applyRamSync = okRamSync,
	}, coord)
	check("35_reconcile_bypasses_stale_get_cache", adapter.getCalls == getsBefore and recAuth.status == "Committed" and recAuth.wasAlreadyCommitted == true and coord:IsUnknownBlocked(uid) == false)
end

-- [36] Task D: Mandatory fencing rejects missing session/rev/gen/now, future revision, and expired lock
do
	local adapter = createMemoryAdapter()
	local coord = DurableSettlement.CreateCoordinator()
	local uid = 7004
	adapter:Seed(uid, makeV8Record(uid, "S7D", 3, 5000)) -- lock expires at 5000

	local missingSession = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Fence:NoSess",
		operationKind = "DurableReward",
		userId = uid,
		source = "Test",
		expectedRevision = 3,
		expectedGeneration = 1,
		now = 4000,
		immutableOutcome = { resources = { Gold = 10 } },
	}, coord)
	check("36_missing_session_rejected", missingSession.status == "DefinitiveFailure" and string.find(tostring(missingSession.reason), "MissingFenceSessionId", 1, true) ~= nil)

	local missingNow = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Fence:NoNow",
		operationKind = "DurableReward",
		userId = uid,
		source = "Test",
		expectedSessionId = "S7D",
		expectedRevision = 3,
		expectedGeneration = 1,
		immutableOutcome = { resources = { Gold = 10 } },
	}, coord)
	check("36_missing_now_rejected", missingNow.status == "DefinitiveFailure" and string.find(tostring(missingNow.reason), "MissingFenceTimestamp", 1, true) ~= nil)

	local futureRev = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Fence:FutureRev",
		operationKind = "DurableReward",
		userId = uid,
		source = "Test",
		expectedSessionId = "S7D",
		expectedRevision = 9, -- future > 3!
		expectedGeneration = 1,
		now = 4000,
		immutableOutcome = { resources = { Gold = 10 } },
	}, coord)
	check("36_future_revision_rejected_with_conflict", futureRev.status == "DefinitiveFailure" and futureRev.conflict == true and futureRev.authoritativeRevision == 3 and string.find(tostring(futureRev.reason), "FutureRevisionRejected", 1, true) ~= nil)

	local expiredLock = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Fence:Expired",
		operationKind = "DurableReward",
		userId = uid,
		source = "Test",
		expectedSessionId = "S7D",
		expectedRevision = 3,
		expectedGeneration = 1,
		now = 5001, -- > 5000!
		immutableOutcome = { resources = { Gold = 10 } },
	}, coord)
	check("36_expired_lock_rejected", expiredLock.status == "DefinitiveFailure" and string.find(tostring(expiredLock.reason), "SessionLockExpired", 1, true) ~= nil)
end

-- [37] Task D: CoordinateSaveSnapshot allowlist + lastSaveOperationId reconciliation
do
	local adapter = createMemoryAdapter()
	local coord = DurableSettlement.CreateCoordinator()
	local uid = 7005
	adapter:Seed(uid, makeV8Record(uid, "S7E", 1))

	local forbiddenSave = DurableSettlement.CoordinateSaveSnapshot(adapter, {
		operationId = "Save:Forbidden:1",
		operationKind = "SavePlayer",
		userId = uid,
		source = "Autosave",
		expectedSessionId = "S7E",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = 8300,
		kingdomPatch = { pendingRewards = { normal = {}, paid = {} } },
	}, coord)
	check("37_snapshot_rejects_forbidden_field", forbiddenSave.status == "DefinitiveFailure" and string.find(tostring(forbiddenSave.reason), "ForbiddenSnapshotField", 1, true) ~= nil)

	local unknownFieldSave = DurableSettlement.CoordinateSaveSnapshot(adapter, {
		operationId = "Save:UnknownField:1",
		operationKind = "SavePlayer",
		userId = uid,
		source = "Autosave",
		expectedSessionId = "S7E",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = 8301,
		kingdomPatch = { hackedFlag = true },
	}, coord)
	check("37_snapshot_rejects_unknown_field", unknownFieldSave.status == "DefinitiveFailure" and string.find(tostring(unknownFieldSave.reason), "ForbiddenSnapshotField", 1, true) ~= nil)

	-- Valid save with post-write error -> ReconcileOperation verifies via lastSaveOperationId!
	adapter.failNextPostWriteError = "OpaquePostWriteErr"
	local saveUnknown = DurableSettlement.CoordinateSaveSnapshot(adapter, {
		operationId = "Save:Valid:1",
		operationKind = "SavePlayer",
		userId = uid,
		source = "Autosave",
		expectedSessionId = "S7E",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = 8302,
		kingdomPatch = { keepLevel = 2 },
	}, coord)
	check("37_save_post_write_err_is_unknown", saveUnknown.status == "Unknown")

	local saveRec = DurableSettlement.ReconcileOperation(adapter, {
		userId = uid,
		operationId = "Save:Valid:1",
		operationKind = "SavePlayer",
		minExpectedRevision = 1,
		applyRamSync = okRamSync,
	}, coord)
	check("37_save_reconciled_via_lastSaveOperationId", saveRec.status == "Committed" and saveRec.wasAlreadyCommitted == true and adapter:Peek(uid).operations.lastSaveOperationId == "Save:Valid:1")
end

-- [38] Task E: Mixed pending reward (NormalResource + shards + collectionIds) auto-SplitOnMerge + Merge blocks on pendingIntents
do
	local adapter = createMemoryAdapter()
	local coord = DurableSettlement.CreateCoordinator()
	local uid = 7006
	adapter:Seed(uid, makeV8Record(uid, "S7F", 1))

	-- Create a mixed reward labeled NormalResource -> CommitDurableReward MUST classify it as SplitOnMerge & protected=true!
	local mixedRes = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Reward:MixedAutoClassify:1",
		operationKind = "DurableReward",
		userId = uid,
		source = "DungeonBoss",
		expectedSessionId = "S7F",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = 8400,
		immutableOutcome = {
			pendingReward = {
				rewardId = "PR_MixedAuto_1",
				category = "NormalResource",
				items = {
					resources = { Gold = 300, Wood = 150 },
					shards = 40,
					collectionIds = { "EpicKnight" },
				},
			},
		},
	}, coord)
	check("38_mixed_reward_classified_split_on_merge", mixedRes.status == "Committed")
	local createdPr = adapter:Peek(uid).kingdom.pendingRewards.normal[1]
	check("38_mixed_entry_has_split_policy_and_array_cols", createdPr.mergePolicy == "SplitOnMerge" and createdPr.protected == true and createdPr.items.collectionIds[1] == "EpicKnight")

	-- Register an unsettled pendingIntent -> Merge MUST block until intent is settled!
	local intRes = DurableSettlement.CommitIntent(adapter, {
		operationId = "Intent:BlocksMerge:1",
		targetKind = "DurableReward",
		userId = uid,
		source = "WorldBoss",
		expectedSessionId = "S7F",
		expectedRevision = mixedRes.newRevision,
		expectedGeneration = 1,
		now = 8401,
		immutableOutcome = { shards = 10 },
	}, coord)
	check("38_intent_created_before_merge", intRes.status == "Committed")

	local blockedMerge = DurableSettlement.CoordinateMergeTransition(adapter, {
		operationId = "Merge:BlockedByIntent:1",
		operationKind = "Merge",
		userId = uid,
		source = "MergeService",
		expectedSessionId = "S7F",
		expectedRevision = intRes.newRevision,
		expectedGeneration = 1,
		now = 8402,
	}, coord)
	check("38_merge_blocked_while_pending_intents_exist", blockedMerge.status == "DefinitiveFailure" and string.find(tostring(blockedMerge.reason), "PendingIntentsMustBeSettledBeforeMerge", 1, true) ~= nil)

	-- Recover intent, then Merge succeeds and splits the mixed reward cleanly while passing SchemaV8.ValidateRecord!
	local recov = DurableSettlement.RecoverPendingIntents(adapter, uid, { sessionId = "S7F", expectedGeneration = 1, now = 8403 }, coord)
	check("38_intent_recovered_before_merge", #recov.recovered == 1)

	local mergeOk = DurableSettlement.CoordinateMergeTransition(adapter, {
		operationId = "Merge:AfterIntentSettled:1",
		operationKind = "Merge",
		userId = uid,
		source = "MergeService",
		expectedSessionId = "S7F",
		expectedRevision = adapter:Peek(uid).operations.saveRevision,
		expectedGeneration = 1,
		now = 8404,
	}, coord)
	check("38_merge_succeeds_after_intent_settled", mergeOk.status == "Committed")
	local afterM = adapter:Peek(uid)
	local keptMixed = afterM.kingdom.pendingRewards.normal[1]
	check("38_split_preserved_items_and_protected_reset_only_rem_resources", keptMixed ~= nil and keptMixed.remaining.resources == nil and keptMixed.remaining.shards == 40 and keptMixed.remaining.collectionIds[1] == "EpicKnight" and keptMixed.items.resources.Gold == 300 and keptMixed.partialDelivery.mergeResetResources.Gold == 300)
	local vOk, vErrs = SchemaV8.ValidateRecord(afterM)
	check("38_post_split_merge_valid_v8", vOk == true, vErrs[1] and vErrs[1].detail)
end

-- [39] Task A+B+E: Capacity reservation for accepted intents + ClaimPendingReward works even when rewardReceipts is at cap!
do
	local adapter = createMemoryAdapter()
	local coord = DurableSettlement.CreateCoordinator()
	local uid = 7007
	local rec = makeV8Record(uid, "S7G", 1)
	rec.operations.receiptRetention.rewardReceiptCap = 2
	adapter:Seed(uid, rec)

	-- Slot 1/2: direct reward creating a pending reward
	local r1 = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Cap:GrantPending:1",
		operationKind = "DurableReward",
		userId = uid,
		source = "Event",
		expectedSessionId = "S7G",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = 8500,
		immutableOutcome = {
			pendingReward = {
				rewardId = "PR_CapTest_1",
				category = "ShardOrCollection",
				items = { shards = 15 },
			},
		},
	}, coord)
	check("39_slot1_committed", r1.status == "Committed")

	-- Slot 2/2: accepted CommitIntent reserves the final slot!
	local rInt = DurableSettlement.CommitIntent(adapter, {
		operationId = "Cap:ReservedIntent:2",
		targetKind = "DurableReward",
		userId = uid,
		source = "Boss",
		expectedSessionId = "S7G",
		expectedRevision = r1.newRevision,
		expectedGeneration = 1,
		now = 8501,
		immutableOutcome = { shards = 20 },
	}, coord)
	check("39_slot2_reserved_by_intent", rInt.status == "Committed")

	-- A new non-intent direct commit MUST be blocked because 1 receipt + 1 reserved intent == cap (2)!
	local stealSlot = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Cap:DirectSteal:3",
		operationKind = "DurableReward",
		userId = uid,
		source = "Mob",
		expectedSessionId = "S7G",
		expectedRevision = rInt.newRevision,
		expectedGeneration = 1,
		now = 8502,
		immutableOutcome = { resources = { Gold = 10 } },
	}, coord)
	check("39_direct_commit_cannot_starve_accepted_intent", stealSlot.status == "DefinitiveFailure" and string.find(tostring(stealSlot.reason), "ReceiptLedgerCapReached", 1, true) ~= nil)

	-- RecoverPendingIntents STILL settles the reserved intent cleanly (filling receipt cap 2/2)!
	local recov = DurableSettlement.RecoverPendingIntents(adapter, uid, { sessionId = "S7G", expectedGeneration = 1, now = 8503 }, coord)
	check("39_reserved_intent_recovers_cleanly", #recov.recovered == 1 and adapter:Peek(uid).profile.shards == 20)

	-- Now rewardReceipts is FULL (2/2): claiming the ALREADY-EARNED pending reward MUST STILL SUCCEED!
	local claimAtFullCap = DurableSettlement.ClaimPendingReward(adapter, {
		operationId = "Claim:AtFullCap:1",
		operationKind = "PendingRewardClaim",
		userId = uid,
		source = "UI",
		expectedSessionId = "S7G",
		expectedRevision = adapter:Peek(uid).operations.saveRevision,
		expectedGeneration = 1,
		now = 8504,
		immutableOutcome = { rewardId = "PR_CapTest_1" },
	}, coord)
	check("39_pre_earned_pending_claim_succeeds_at_full_cap", claimAtFullCap.status == "Committed" and adapter:Peek(uid).profile.shards == 35)
end

-- [40] Task E: Partial claim respecting storageCaps + canonical array collectionIds + idempotent retry
do
	local adapter = createMemoryAdapter()
	local coord = DurableSettlement.CreateCoordinator()
	local uid = 7008
	local rec = makeV8Record(uid, "S7H", 1)
	rec.kingdom.resources.Wood = 80
	adapter:Seed(uid, rec)

	local grantRes = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Storage:Grant:1",
		operationKind = "DurableReward",
		userId = uid,
		source = "Event",
		expectedSessionId = "S7H",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = 8600,
		immutableOutcome = {
			pendingReward = {
				rewardId = "PR_Storage_1",
				category = "ShardOrCollection",
				items = {
					resources = { Wood = 50 },
					collectionIds = { "GoldArcher" },
				},
			},
		},
	}, coord)
	check("40_storage_pending_granted", grantRes.status == "Committed")

	-- Claim with storageCaps.Wood = 100 (player has 80 -> only 20 Wood fits, plus GoldArcher delivered; 30 Wood stays remaining!)
	local claimCapReq = {
		operationId = "Storage:Claim:1",
		operationKind = "PendingRewardClaim",
		userId = uid,
		source = "UI",
		expectedSessionId = "S7H",
		expectedRevision = grantRes.newRevision,
		expectedGeneration = 1,
		now = 8601,
		storageCaps = { Wood = 100 },
		immutableOutcome = { rewardId = "PR_Storage_1" },
	}
	local cCap = DurableSettlement.ClaimPendingReward(adapter, claimCapReq, coord)
	check("40_storage_cap_clamps_partial_delivery", cCap.status == "Committed" and cCap.appliedSummary.deliveryState == "PartiallyDelivered")
	local mid = adapter:Peek(uid)
	check("40_storage_cap_exact_amounts_and_collection", mid.kingdom.resources.Wood == 100 and mid.profile.collection.GoldArcher.stage == 1 and mid.kingdom.pendingRewards.normal[1].remaining.resources.Wood == 30 and mid.kingdom.pendingRewards.normal[1].partialDelivery.claimCount == 1)
	local midValid, midErrs = SchemaV8.ValidateRecord(mid)
	check("40_partial_claimed_record_valid_v8", midValid == true, midErrs[1] and midErrs[1].detail)

	-- Attempting another claim while storage is STILL full (100/100) -> StorageCapFullNothingDeliverable, zero mutation!
	local cFull = DurableSettlement.ClaimPendingReward(adapter, {
		operationId = "Storage:Claim:FullBlocked",
		operationKind = "PendingRewardClaim",
		userId = uid,
		source = "UI",
		expectedSessionId = "S7H",
		expectedRevision = cCap.newRevision,
		expectedGeneration = 1,
		now = 8602,
		storageCaps = { Wood = 100 },
		immutableOutcome = { rewardId = "PR_Storage_1" },
	}, coord)
	check("40_full_storage_rejects_zero_delivery", cFull.status == "DefinitiveFailure" and string.find(tostring(cFull.reason), "StorageCapFullNothingDeliverable", 1, true) ~= nil)
end

-- [41] Task C: RAM reconciliation gate keeps Unknown locked when applyRamSync fails or is omitted
do
	local adapter = createMemoryAdapter()
	local coord = DurableSettlement.CreateCoordinator()
	local uid = 7009
	adapter:Seed(uid, makeV8Record(uid, "S7I", 1))

	adapter.failNextPostWriteError = "OpaquePostWriteError"
	local rUnk = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "RamGate:Op:1",
		operationKind = "DurableReward",
		userId = uid,
		source = "Boss",
		expectedSessionId = "S7I",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = 8700,
		immutableOutcome = { resources = { Gold = 123 } },
	}, coord)
	check("41_enters_unknown", rUnk.status == "Unknown" and coord:IsUnknownBlocked(uid) == true)

	-- 1) Reconcile WITHOUT applyRamSync -> reads authoritative record, but KEEPS Unknown LOCKED!
	local rNoSync = DurableSettlement.ReconcileOperation(adapter, {
		userId = uid,
		operationId = "RamGate:Op:1",
		operationKind = "DurableReward",
	}, coord)
	check("41_reconcile_without_ram_sync_keeps_unknown_locked", rNoSync.reconciledRead == true and rNoSync.awaitingRamSync == true and rNoSync.ramSynced == false and coord:IsUnknownBlocked(uid) == true)

	-- 2) Reconcile with FAILING applyRamSync -> KEEPS Unknown LOCKED!
	local rFailSync = DurableSettlement.ReconcileOperation(adapter, {
		userId = uid,
		operationId = "RamGate:Op:1",
		operationKind = "DurableReward",
		applyRamSync = function()
			return false, "SimulatedRamApplyError"
		end,
	}, coord)
	check("41_failing_ram_sync_keeps_unknown_locked", rFailSync.status == "Unknown" and rFailSync.ramSynced == false and coord:IsUnknownBlocked(uid) == true)

	-- Conflicting mutation STILL blocked while Unknown gate is locked!
	local stillBlocked = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "RamGate:Op:2",
		operationKind = "DurableReward",
		userId = uid,
		source = "Boss",
		expectedSessionId = "S7I",
		expectedRevision = 2,
		expectedGeneration = 1,
		now = 8701,
		immutableOutcome = { resources = { Gold = 1 } },
	}, coord)
	check("41_conflicting_mutation_blocked_until_ram_synced", stillBlocked.status == "Unknown")

	-- 3) R3.4-A3: CompleteRamReconciliation requires valid single-use proofToken from ReconcileOperation!
	local rFreshProof = DurableSettlement.ReconcileOperation(adapter, {
		userId = uid,
		operationId = "RamGate:Op:1",
		operationKind = "DurableReward",
	}, coord)
	check("41_complete_ram_without_proof_rejected", coord:CompleteRamReconciliation(uid, "RamGate:Op:1", true, nil) == false and coord:IsUnknownBlocked(uid) == true)
	check("41_r34f02_complete_ram_without_expectedContext_rejected", coord:CompleteRamReconciliation(uid, "RamGate:Op:1", true, rFreshProof.proofToken, nil) == false and coord:IsUnknownBlocked(uid) == true)
	check("41_complete_ram_with_valid_proof_and_context_unlocks", type(rFreshProof.proofToken) == "string" and coord:CompleteRamReconciliation(uid, "RamGate:Op:1", true, rFreshProof.proofToken, { sessionId = "S7I", generation = 1, revision = rFreshProof.newRevision }) == true and coord:IsUnknownBlocked(uid) == false)
end

-- [42] R3.4-A1: ClaimPendingReward receipt MUST NOT starve an already-reserved pendingIntent, AND claim opId cannot collide with pendingIntent
do
	local adapter = createMemoryAdapter()
	local coord = DurableSettlement.CreateCoordinator()
	local uid = 7010
	local rec = makeV8Record(uid, "S7J", 1)
	rec.operations.receiptRetention.rewardReceiptCap = 2
	adapter:Seed(uid, rec)

	-- 1/2 grant receipt + creates a pending reward
	local rGrant = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "A1:Grant:1",
		operationKind = "DurableReward",
		userId = uid,
		source = "Event",
		expectedSessionId = "S7J",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = 8800,
		immutableOutcome = {
			pendingReward = { rewardId = "PR_A1_1", category = "ShardOrCollection", items = { shards = 10 } },
		},
	}, coord)
	check("42_a1_grant_committed", rGrant.status == "Committed")

	-- Slot 2/2 reserved by CommitIntent
	local rInt = DurableSettlement.CommitIntent(adapter, {
		operationId = "A1:Intent:2",
		targetKind = "DurableReward",
		userId = uid,
		source = "Boss",
		expectedSessionId = "S7J",
		expectedRevision = rGrant.newRevision,
		expectedGeneration = 1,
		now = 8801,
		immutableOutcome = { shards = 30 },
	}, coord)
	check("42_a1_intent_reserved_slot2", rInt.status == "Committed")

	-- Claim with SAME operationId as pendingIntent -> IntentOperationIdCollision!
	local claimCollide = DurableSettlement.ClaimPendingReward(adapter, {
		operationId = "A1:Intent:2",
		operationKind = "PendingRewardClaim",
		userId = uid,
		source = "UI",
		expectedSessionId = "S7J",
		expectedRevision = rInt.newRevision,
		expectedGeneration = 1,
		now = 8802,
		immutableOutcome = { rewardId = "PR_A1_1" },
	}, coord)
	check("42_a1_claim_intent_id_collision_rejected", claimCollide.status == "DefinitiveFailure" and string.find(tostring(claimCollide.reason), "IntentOperationIdCollision", 1, true) ~= nil)

	-- Valid ClaimPendingReward writes a claim receipt (total map entries in rewardReceipts becomes 2 == cap!)
	local rClaim = DurableSettlement.ClaimPendingReward(adapter, {
		operationId = "A1:Claim:1",
		operationKind = "PendingRewardClaim",
		userId = uid,
		source = "UI",
		expectedSessionId = "S7J",
		expectedRevision = rInt.newRevision,
		expectedGeneration = 1,
		now = 8803,
		immutableOutcome = { rewardId = "PR_A1_1" },
	}, coord)
	check("42_a1_claim_committed", rClaim.status == "Committed")

	-- Previously reserved intent MUST STILL settle cleanly!
	local recov = DurableSettlement.RecoverPendingIntents(adapter, uid, { sessionId = "S7J", expectedGeneration = 1, now = 8804 }, coord)
	check("42_a1_reserved_intent_not_starved_by_claim", #recov.recovered == 1 and adapter:Peek(uid).profile.shards == 40)

	-- New direct grant after 2 grant receipts (2/2) MUST still be blocked!
	local extraGrant = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "A1:ExtraGrant:3",
		operationKind = "DurableReward",
		userId = uid,
		source = "Mob",
		expectedSessionId = "S7J",
		expectedRevision = adapter:Peek(uid).operations.saveRevision,
		expectedGeneration = 1,
		now = 8805,
		immutableOutcome = { shards = 5 },
	}, coord)
	check("42_a1_new_grant_still_capped", extraGrant.status == "DefinitiveFailure" and string.find(tostring(extraGrant.reason), "ReceiptLedgerCapReached", 1, true) ~= nil)
end

-- [43] R3.4-A2: Unknown SavePlayer reconciliation MUST NOT return false Committed when another op bumps revision!
do
	local adapter = createMemoryAdapter()
	local coord = DurableSettlement.CreateCoordinator()
	local uid = 7011
	adapter:Seed(uid, makeV8Record(uid, "S7K", 1))

	-- SavePlayer fails pre-write with uncertain error -> Unknown (did NOT write!)
	adapter.failNextPreWrite = "NetworkDrop"
	local saveUnk = DurableSettlement.CoordinateSaveSnapshot(adapter, {
		operationId = "Save:FailedOp:1",
		operationKind = "SavePlayer",
		userId = uid,
		source = "Autosave",
		expectedSessionId = "S7K",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = 8900,
		kingdomPatch = { keepLevel = 2 },
	}, coord)
	check("43_a2_save_enters_unknown", saveUnk.status == "Unknown")

	-- Simulate another operation advancing saveRevision 1 -> 2 WITHOUT writing Save:FailedOp:1!
	local rec = adapter:Peek(uid)
	rec.operations.saveRevision = 2
	rec.operations.lastSaveOperationId = "Save:OtherServer:99"
	adapter:Seed(uid, rec)

	local recIndet = DurableSettlement.ReconcileOperation(adapter, {
		userId = uid,
		operationId = "Save:FailedOp:1",
		operationKind = "SavePlayer",
		minExpectedRevision = 1,
		expectedPostCommitRevision = 2, -- old buggy field MUST be ignored!
		applyRamSync = okRamSync,
	}, coord)
	check("43_a2_unrelated_rev_bump_stays_unknown", recIndet.status == "Unknown" and string.find(tostring(recIndet.reason), "SaveOutcomeIndeterminate", 1, true) ~= nil and coord:IsUnknownBlocked(uid) == true)

	-- When rev has NOT moved (rev == minExpectedRevision), ReconcileOperation proves NotCommitted!
	rec.operations.saveRevision = 1
	rec.operations.lastSaveOperationId = nil
	adapter:Seed(uid, rec)
	local recNotCommitted = DurableSettlement.ReconcileOperation(adapter, {
		userId = uid,
		operationId = "Save:FailedOp:1",
		operationKind = "SavePlayer",
		minExpectedRevision = 1,
		applyRamSync = okRamSync,
	}, coord)
	check("43_a2_unchanged_rev_proves_not_committed", recNotCommitted.status == "NotCommitted" and coord:IsUnknownBlocked(uid) == false)
end

-- [44] R3.4-A3: CompleteRamReconciliation rejects unverified calls, mismatched context, and replayed proof tokens!
do
	local adapter = createMemoryAdapter()
	local coord = DurableSettlement.CreateCoordinator()
	local uid = 7012
	adapter:Seed(uid, makeV8Record(uid, "S7L", 1))

	coord:SetUnknownState(uid, "OpA3:1", "DurableReward", "Sim")
	-- Without ReconcileOperation, CompleteRamReconciliation MUST fail!
	check("44_a3_unlock_without_reconcile_rejected", coord:CompleteRamReconciliation(uid, "OpA3:1", true, "proof_7012_1") == false and coord:IsUnknownBlocked(uid) == true)

	-- ReconcileOperation without operationKind MUST fail!
	local missingKind = DurableSettlement.ReconcileOperation(adapter, { userId = uid, operationId = "OpA3:1" }, coord)
	check("44_a3_reconcile_requires_operation_kind", missingKind.status == "DefinitiveFailure")

	-- Valid reconcile produces single-use proofToken
	local recRes = DurableSettlement.ReconcileOperation(adapter, {
		userId = uid,
		operationId = "OpA3:1",
		operationKind = "DurableReward",
	}, coord)
	local tok = recRes.proofToken
	check("44_a3_wrong_context_rejected", coord:CompleteRamReconciliation(uid, "OpA3:1", true, tok, { sessionId = "WRONG_SESS" }) == false and coord:IsUnknownBlocked(uid) == true)
	check("44_a3_valid_context_unlocks", coord:CompleteRamReconciliation(uid, "OpA3:1", true, tok, { sessionId = "S7L", generation = 1, revision = 1 }) == true and coord:IsUnknownBlocked(uid) == false)

	-- Replaying old consumed proofToken on a new Unknown state MUST fail!
	coord:SetUnknownState(uid, "OpA3:1", "DurableReward", "Sim2")
	check("44_a3_replayed_proof_token_rejected", coord:CompleteRamReconciliation(uid, "OpA3:1", true, tok) == false and coord:IsUnknownBlocked(uid) == true)
end

print(string.format("DURABLE_SETTLEMENT_TESTS: %d passed, %d failed", passed, failed))
if failed > 0 then
	process.exit(1)
end
