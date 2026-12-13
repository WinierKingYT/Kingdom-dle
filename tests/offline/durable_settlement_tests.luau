-- tests/offline/durable_settlement_tests.luau
-- R3.3-J: Offline DurableSettlement, MutationCoordinator, receipt ledger, pending-reward claim,
-- crash/timeout/reconciliation, concurrency, multi-player partial settlement, and v7 future-schema guard tests.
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
-- In-Memory DataStore Adapter with Fault Injection & CAS Retry Simulation
-- ============================================================================

local function createMemoryAdapter()
	local store: { [string]: any } = {}
	local adapter = {
		store = store,
		updateCalls = 0,
		getCalls = 0,
		failNextPreWrite = nil :: string?,
		failNextPostWriteTimeout = nil :: string?,
		failNextReadTimeout = nil :: string?,
		retryTransformOnce = false,
		onBeforeUpdate = nil :: ((string) -> ())?,
	}

	function adapter:Seed(userId: number, record: any)
		store[DurableSettlement.GetPlayerKey(userId)] = deepCopy(record)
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
		return deepCopy(store[key])
	end

	function adapter:UpdateAsync(key: string, transformFn: (any) -> any?): any
		adapter.updateCalls += 1
		if adapter.onBeforeUpdate then
			adapter.onBeforeUpdate(key)
		end
		if adapter.failNextPreWrite then
			local err = adapter.failNextPreWrite
			adapter.failNextPreWrite = nil
			error(err)
		end

		if adapter.retryTransformOnce then
			adapter.retryTransformOnce = false
			-- Simulate DataStore CAS retry: invoke transform once on current snapshot, discard, then invoke again
			local _firstAttempt = transformFn(deepCopy(store[key]))
		end

		local result = transformFn(deepCopy(store[key]))
		if result ~= nil then
			store[key] = deepCopy(result)
		end

		if adapter.failNextPostWriteTimeout then
			local err = adapter.failNextPostWriteTimeout
			adapter.failNextPostWriteTimeout = nil
			error(err)
		end

		return if result ~= nil then deepCopy(result) else nil
	end

	return adapter
end

local function makeV8Record(userId: number, sessionId: string?, rev: number?): any
	local rec = SchemaV8.CreateDefaultRecord({
		kingdomId = "K_" .. tostring(userId),
		starterCollection = { StandardInfantry = true, StandardArcher = true },
	})
	rec.operations.sessionFence.sessionId = sessionId or ("S_" .. tostring(userId))
	rec.operations.sessionFence.sessionLockExpiresAt = 9999999999
	rec.operations.saveRevision = rev or 1
	return rec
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

	-- [2] Pre-write crash / definitive error -> zero mutation, zero receipt
	adapter.failNextPreWrite = "ValidationReject: simulated pre-write error"
	local res2 = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Reward:PreFail:2",
		operationKind = "DurableReward",
		userId = uid,
		source = "Encounter:Floor2",
		expectedSessionId = "S1",
		expectedRevision = 2,
		createdAt = 1010,
		immutableOutcome = { resources = { Gold = 500 }, shards = 50 },
	}, coord)
	check("02_prewrite_definitive_failure", res2.status == "DefinitiveFailure")
	local afterFail = adapter:Peek(uid)
	check("02_prewrite_zero_mutation", afterFail.kingdom.resources.Gold == 250 and afterFail.profile.shards == 15 and afterFail.operations.rewardReceipts["Reward:PreFail:2"] == nil)

	-- [3] Post-write timeout -> Unknown, blocks new mutations until reconciled, reconciles to Committed without double grant
	adapter.failNextPostWriteTimeout = "PostWriteTimeout: simulated RPC timeout after write"
	local req3 = {
		operationId = "Reward:PostTimeout:3",
		operationKind = "DurableReward",
		userId = uid,
		source = "Encounter:Floor2",
		expectedSessionId = "S1",
		expectedRevision = 2,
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
		createdAt = 1025,
		immutableOutcome = { resources = { Wood = 10 } },
	}, coord)
	check("03_conflicting_mutation_blocked_by_unknown", blockedAttempt.status == "Unknown")

	local fp3 = DurableSettlement.ComputeOutcomeFingerprint("DurableReward", req3.immutableOutcome)
	local rec3 = DurableSettlement.ReconcileOperation(adapter, {
		userId = uid,
		operationId = "Reward:PostTimeout:3",
		expectedFingerprint = fp3,
	}, coord)
	check("03_reconcile_confirms_committed", rec3.status == "Committed" and rec3.wasAlreadyCommitted == true and rec3.newRevision == 3)
	check("03_unknown_cleared_after_reconcile", coord:IsUnknownBlocked(uid) == false)
	check("03_no_double_grant_on_post_timeout", adapter:Peek(uid).kingdom.resources.Gold == 550 and adapter:Peek(uid).profile.shards == 35)

	-- [4] Unknown when write actually did NOT persist -> Reconcile returns NotCommitted, clears Unknown, same operationId retry succeeds
	adapter.failNextPreWrite = "NetworkTimeout: connection dropped before write"
	local req4 = {
		operationId = "Reward:NotWrittenTimeout:4",
		operationKind = "DurableReward",
		userId = uid,
		source = "WorldBoss:B1",
		expectedSessionId = "S1",
		expectedRevision = 3,
		createdAt = 1030,
		immutableOutcome = { resources = { Iron = 40 }, shards = 5 },
	}
	local res4 = DurableSettlement.CommitDurableReward(adapter, req4, coord)
	check("04_network_timeout_returns_unknown", res4.status == "Unknown")
	local rec4 = DurableSettlement.ReconcileOperation(adapter, { userId = uid, operationId = req4.operationId }, coord)
	check("04_reconcile_reports_not_committed", rec4.status == "NotCommitted" and rec4.wasAlreadyCommitted == false)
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
		createdAt = 1050,
		immutableOutcome = { resources = { Food = 120 }, shards = 8 },
	}, coord)
	check("06_intent_persisted", intentRes.status == "Committed" and adapter:Peek(uid).operations.pendingIntents["Reward:IntentRecover:6"] ~= nil)

	-- Simulate server restart -> new coordinator, recover pending intents
	local newCoord = DurableSettlement.CreateCoordinator()
	local recov = DurableSettlement.RecoverPendingIntents(adapter, uid, { sessionId = "S1", expectedGeneration = 1 }, newCoord)
	check("06_intent_recovered", #recov.recovered == 1 and recov.recovered[1] == "Reward:IntentRecover:6")
	local afterRecov = adapter:Peek(uid)
	check("06_intent_applied_and_cleared", afterRecov.kingdom.resources.Food == 120 and afterRecov.profile.shards == 58 and afterRecov.operations.pendingIntents["Reward:IntentRecover:6"] == nil and afterRecov.operations.rewardReceipts["Reward:IntentRecover:6"] ~= nil)
end

-- ============================================================================
-- 7..11: Dedup, Content Mismatch, 32+ Duel Isolation, Cap Blocking, Safe Compaction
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
		createdAt = 2110,
		epoch = 2,
		immutableOutcome = { resources = { Wood = 99 } },
	}, coord)
	check("10_cap_blocks_instead_of_evicting", capBlocked.status == "DefinitiveFailure" and string.find(tostring(capBlocked.reason), "ReceiptLedgerCapReached", 1, true) ~= nil)
	check("10_oldest_receipt_not_evicted", adapter:Peek(uid).operations.rewardReceipts["Reward:Dedup:1"] ~= nil)

	-- [11] Safe epoch compaction archives epoch 1, frees cap, AND rejects replay of epoch 1!
	local compactRes = DurableSettlement.CompactReceipts(adapter, {
		operationId = "Compact:Reward:E1",
		operationKind = "CompactReceipts",
		userId = uid,
		source = "Maintenance",
		ledger = "reward",
		archiveUpToEpoch = 1,
		expectedSessionId = "S2",
		expectedRevision = curRev,
		createdAt = 2200,
	}, coord)
	check("11_epoch_compaction_succeeded", compactRes.status == "Committed" and compactRes.appliedSummary.removedCount == 3)
	curRev = compactRes.newRevision
	local archivedReplay = deepCopy(baseRewardReq)
	archivedReplay.expectedRevision = curRev
	local rArchived = DurableSettlement.CommitDurableReward(adapter, archivedReplay, coord)
	check("11_archived_epoch_replay_rejected", rArchived.status == "DefinitiveFailure" and string.find(tostring(rArchived.reason), "ArchivedEpochOperationRejected", 1, true) ~= nil)
	local epoch2Commit = DurableSettlement.CommitDurableReward(adapter, {
		operationId = "Reward:Epoch2:4",
		operationKind = "DurableReward",
		userId = uid,
		source = "Encounter:F2",
		expectedSessionId = "S2",
		expectedRevision = curRev,
		createdAt = 2210,
		epoch = 2,
		immutableOutcome = { resources = { Wood = 50 } },
	}, coord)
	check("11_new_epoch_commits_after_compaction", epoch2Commit.status == "Committed" and adapter:Peek(uid).kingdom.resources.Wood == 70)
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

	-- [12] Different players NEVER block each other; per-player lock only locks uidA
	local bRanDuringA = false
	local reentrantBlocked = false
	coord:Run(uidA, "SavePlayer", "OpA", function()
		-- Inside uidA's lock, uidB can run freely!
		local bRes = DurableSettlement.CommitDurableReward(adapter, {
			operationId = "Reward:PlayerB:1",
			operationKind = "DurableReward",
			userId = uidB,
			source = "Encounter:F1",
			expectedSessionId = "SB",
			expectedRevision = 1,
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
		createdAt = 3011,
		kingdomPatch = { resources = { Wood = 0, Stone = 0, Food = 0, Gold = 0, Iron = 0 } },
	}, coord)
	check("13_stale_autosave_rejected", staleAutosave.status == "DefinitiveFailure" and string.find(tostring(staleAutosave.reason), "RevisionMismatch", 1, true) ~= nil)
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
	-- Seed 50 normal pending rewards to hit exact U05 quota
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
		createdAt = 4110,
		immutableOutcome = {
			rewardId = "PR_MigComp_1",
			deliverItems = { resources = { Iron = 20 } },
		},
	}
	local c1 = DurableSettlement.ClaimPendingReward(adapter, claim1Req, coord)
	check("20_partial_claim_committed", c1.status == "Committed" and c1.appliedSummary.deliveryState == "PartiallyDelivered")
	check("20_partial_claim_applied_iron_20", adapter:Peek(uid).kingdom.resources.Iron == 20)

	-- Retry same partial claim operationId -> idempotent, Iron stays 20!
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

	-- [22] Merge pending reward policy (U03 #9): NormalResource reset, SplitOnMerge keeps shards, Paid & ShardOrCollection preserved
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
		createdAt = 4140,
	}, coord)
	check("22_merge_committed", mergeRes.status == "Committed" and mergeRes.appliedSummary.mergeCount == 1 and mergeRes.appliedSummary.generation == 2)
	local postMerge = adapter:Peek(uid)
	check("22_merge_reset_50_normal_and_split_mixed", #postMerge.kingdom.pendingRewards.normal == 1 and postMerge.kingdom.pendingRewards.normal[1].rewardId == "PR_Mixed_1")
	check("22_merge_split_dropped_resources_kept_shards", postMerge.kingdom.pendingRewards.normal[1].remaining.resources == nil and postMerge.kingdom.pendingRewards.normal[1].remaining.shards == 30)
	check("22_merge_preserved_paid_channel", #postMerge.kingdom.pendingRewards.paid == 1 and postMerge.kingdom.pendingRewards.paid[1].rewardId == "PR_Paid_1")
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
		createdAt = 5000,
	})
	local encRes = DurableSettlement.CommitDurableReward(adapter, encReq, coord)
	check("23_encounter_atomic_firstclear", encRes.status == "Committed" and adapter:Peek(p1).profile.dungeon.highestFloor == 5 and adapter:Peek(p1).profile.dungeon.firstClears.Dungeon_F5 == true)

	-- [24] WorldBoss multi-player partial settlement: P1 commits, P2 fails (wrong session), P3 Unknown (post-timeout)
	-- P1's committed reward is NEVER rolled back; P2 and P3 can be retried/reconciled independently!
	local wbReqs = {
		DurableSettlement.BuildWorldBossOutcome({
			bossSpawnId = "Boss_77",
			userId = p1,
			contributionRatio = 0.5,
			resources = { Gold = 1000 },
			shards = 30,
			expectedSessionId = "SP1",
			expectedRevision = 2,
			createdAt = 5010,
		}),
		DurableSettlement.BuildWorldBossOutcome({
			bossSpawnId = "Boss_77",
			userId = p2,
			contributionRatio = 0.3,
			resources = { Gold = 600 },
			shards = 18,
			expectedSessionId = "STALE_SESSION_P2", -- causes P2 DefinitiveFailure
			expectedRevision = 1,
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
			createdAt = 5010,
		}),
	}
	-- Trigger post-write timeout specifically when P3 updates
	adapter.onBeforeUpdate = function(key: string)
		if key == DurableSettlement.GetPlayerKey(p3) then
			adapter.failNextPostWriteTimeout = "PostWriteTimeout: P3"
		end
	end
	local wbReport = DurableSettlement.SettleMultiPlayerWorldBoss(adapter, "Boss_77", wbReqs, coord)
	adapter.onBeforeUpdate = nil

	check("24_worldboss_partial_success_reported", wbReport.allCommitted == false)
	check("24_worldboss_p1_committed_preserved", wbReport.committed[p1] ~= nil and adapter:Peek(p1).kingdom.resources.Gold == 1600)
	check("24_worldboss_p2_failed_isolated", wbReport.failed[p2] ~= nil and adapter:Peek(p2).kingdom.resources.Gold == 0)
	check("24_worldboss_p3_unknown_isolated", wbReport.unknown[p3] ~= nil)

	-- Independent retry for P2 with fixed session & reconcile for P3
	wbReqs[2].expectedSessionId = "SP2"
	local p2Retry = DurableSettlement.CommitDurableReward(adapter, wbReqs[2], coord)
	check("24_worldboss_p2_independent_retry_ok", p2Retry.status == "Committed" and adapter:Peek(p2).kingdom.resources.Gold == 600)
	local p3Rec = DurableSettlement.ReconcileOperation(adapter, { userId = p3, operationId = wbReqs[3].operationId }, coord)
	check("24_worldboss_p3_reconciled_committed", p3Rec.status == "Committed" and p3Rec.wasAlreadyCommitted == true and adapter:Peek(p3).kingdom.resources.Gold == 400)

	-- [25] ArmyDuel vs CollectionArena mode-scoped IDs + zero economic reward enforcement
	local badModePrefix = DurableSettlement.CommitArenaResult(adapter, {
		operationId = "ArmyDuel:WrongPrefix:4001",
		operationKind = "ArenaResult",
		userId = p1,
		source = "Arena",
		expectedSessionId = "SP1",
		expectedRevision = 3,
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

	-- [28] PurchaseReceipt offline core: dedicated ledger, PurchaseGranted, idempotent replay
	local pReq = {
		operationId = "RbxPurchase_998877",
		operationKind = "PurchaseReceipt",
		userId = uid,
		source = "DevProductOffline",
		expectedSessionId = "S5",
		expectedRevision = 1,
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

	-- [30] CompactReceipts refuses to compact purchaseReceipts
	local compactPurchase = DurableSettlement.CompactReceipts(adapter, {
		operationId = "Compact:Purchase:Forbidden",
		operationKind = "CompactReceipts",
		userId = uid,
		source = "Maintenance",
		ledger = "purchase",
		archiveUpToEpoch = 1,
		expectedSessionId = "S5",
		expectedRevision = pr1.newRevision,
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

	-- Also test ReleaseSessionLockOnly against a v8 record
	ctx.state.sessionIds[uid] = "OLD_V7_SESSION"
	local relOk, relErr = SessionLockStore.ReleaseSessionLockOnly(ctx, fakePlayer :: any)
	check("32_v7_release_lock_aborts_on_v8_record", relOk == false, tostring(relErr))
	check("32_v8_session_fence_untouched_by_v7_release", adapter:Peek(uid).operations.sessionFence.sessionId == "SV8_LIVE")
end

print(string.format("DURABLE_SETTLEMENT_TESTS: %d passed, %d failed", passed, failed))
if failed > 0 then
	process.exit(1)
end
