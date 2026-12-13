-- tests/offline/session_fence_rejoin_tests.luau
-- R3.4: Offline regression tests for Cross-Server Session Fencing (180s lock), 5-Minute Rejoin
-- Reservation Contract (300s local reserve, M11/A29), Isolated Runtime Integration Harness,
-- and Studio-only R3StudioVerifySuite execution (with Studio mock).
-- NOTE: In-memory adapter tests verify contracts offline; they are NOT a live Roblox DataStore guarantee.
-- Usage: lune run tests/offline/session_fence_rejoin_tests.luau

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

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
	Vector3 = roblox.Vector3,
	Color3 = roblox.Color3,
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
	task = { wait = function() end },
	game = {
		GetService = function(_self: any, name: string)
			if name == "RunService" then
				return {
					IsStudio = function()
						return true
					end,
				}
			end
			return {}
		end,
	},
}

local function loadModule(path: string): any
	local src = fs.readFile(path)
	local fn = luau.load(src, { debugName = path, environment = baseEnv })
	return fn()
end

local ContentCatalog = loadModule("src/ReplicatedStorage/Shared/ContentCatalog.luau")
local RecipeCatalog = loadModule("src/ReplicatedStorage/Shared/RecipeCatalog.luau")
local configEnv = deepCopy(baseEnv)
configEnv.script = {
	Parent = {
		ContentCatalog = ContentCatalog,
		WaitForChild = function(_self: any, name: string)
			if name == "ContentCatalog" then
				return ContentCatalog
			end
			return nil
		end,
	},
}
configEnv.require = function(mod: any)
	return mod
end
local Config = luau.load(fs.readFile("src/ReplicatedStorage/Shared/Config.luau"), { debugName = "Config.luau", environment = configEnv })()
local SchemaV8 = loadModule("src/ServerScriptService/Services/Persistence/SchemaV8.luau")
local SchemaV8Migration = loadModule("src/ServerScriptService/Services/Persistence/SchemaV8Migration.luau")
local DurableSettlement = loadModule("src/ServerScriptService/Services/Persistence/DurableSettlement.luau")
local SessionFenceRejoin = loadModule("src/ServerScriptService/Services/Persistence/SessionFenceRejoin.luau")
local ProfileSanitizer = loadModule("src/ServerScriptService/Services/Persistence/ProfileSanitizer.luau")
local SchemaMigrations = loadModule("src/ServerScriptService/Services/Persistence/SchemaMigrations.luau")
local SessionLockStore = loadModule("src/ServerScriptService/Services/Persistence/SessionLockStore.luau")
local R3StudioVerifySuite = loadModule("src/ServerScriptService/Services/R3StudioVerifySuite.luau")

local function createMemoryAdapter()
	local store: { [string]: any } = {}
	local adapter = {
		store = store,
		updateCalls = 0,
		retryTransformOnce = false,
		failNextPostWriteError = nil :: any?,
	}
	function adapter:Seed(userId: number, record: any)
		store["player_" .. tostring(userId)] = deepCopy(record)
	end
	function adapter:Peek(userId: number): any
		return deepCopy(store["player_" .. tostring(userId)])
	end
	function adapter:GetAsync(key: string): any
		return deepCopy(store[key])
	end
	function adapter:UpdateAsync(key: string, transformFn: (any) -> any?): any
		adapter.updateCalls += 1
		if adapter.retryTransformOnce then
			adapter.retryTransformOnce = false
			local _retryDiscard = transformFn(deepCopy(store[key]))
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

-- ============================================================================
-- 1. Cross-Server Concurrent Session Fence, 180s Lock Takeover & CAS Retry (Task B)
-- ============================================================================
do
	local adapter = createMemoryAdapter()
	local t = 1000
	local clockFn = function()
		return t
	end
	local uid = 8001
	local uidPeer = 8002

	local hA = SessionFenceRejoin.CreateIsolatedRuntimeHarness({
		adapter = adapter,
		DurableSettlement = DurableSettlement,
		SchemaV8 = SchemaV8,
		SchemaV8Migration = SchemaV8Migration,
		serverWorldRunId = "World_ServerA",
		clockFn = clockFn,
	})
	local hB = SessionFenceRejoin.CreateIsolatedRuntimeHarness({
		adapter = adapter,
		DurableSettlement = DurableSettlement,
		SchemaV8 = SchemaV8,
		SchemaV8Migration = SchemaV8Migration,
		serverWorldRunId = "World_ServerB",
		clockFn = clockFn,
	})

	-- ServerA acquires session (with CAS retry simulated -> fence re-evaluated cleanly!)
	adapter.retryTransformOnce = true
	local loadA = hA:LoadAndMigratePlayer(uid, "SessA_1")
	check("B01_serverA_acquires_with_cas_retry", loadA.status == "Committed" and loadA.session.lockExpiresAt == 1180 and loadA.session.fenceGeneration == 1)

	-- Concurrent ServerB login at t=1050 (< 1180) MUST be rejected!
	t = 1050
	local loadBBlocked = hB:LoadAndMigratePlayer(uid, "SessB_Concurrent")
	check("B02_concurrent_serverB_rejected", loadBBlocked.status == "DefinitiveFailure" and string.find(tostring(loadBBlocked.reason), "SessionLockedByAnotherServer", 1, true) ~= nil)

	-- ServerA saves progress cleanly
	local saveA = hA:Autosave(uid, "SaveA_1", { keepLevel = 3 })
	check("B03_serverA_autosave_ok", saveA.status == "Committed" and adapter:Peek(uid).kingdom.keepLevel == 3)

	-- At t=1231 (> 180s after t=1050 Autosave lock renewal -> 1230), ServerB takes over cleanly
	t = 1231
	local loadBTakeover = hB:LoadAndMigratePlayer(uid, "SessB_Takeover")
	check("B04_serverB_takeover_after_180s_ok", loadBTakeover.status == "Committed" and loadBTakeover.session.fenceGeneration == 2 and loadBTakeover.session.serverWorldRunId == "World_ServerB")

	-- Stale ServerA attempts autosave & durable reward -> BOTH rejected, ServerB data untouched!
	local staleAutosaveA = hA:Autosave(uid, "SaveA_Stale", { keepLevel = 1 })
	local staleRewardA = hA:SettleReward(uid, {
		operationId = "Reward:StaleA:1",
		operationKind = "DurableReward",
		source = "Mob",
		immutableOutcome = { resources = { Gold = 999 } },
	})
	check("B05_stale_serverA_autosave_rejected", staleAutosaveA.status == "DefinitiveFailure" and adapter:Peek(uid).kingdom.keepLevel == 3)
	check("B06_stale_serverA_reward_rejected", staleRewardA.status == "DefinitiveFailure" and adapter:Peek(uid).kingdom.resources.Gold == 0)

	-- SessionLost on uid in ServerB blocks uid mutations WITHOUT affecting uidPeer!
	local loadPeer = hB:LoadAndMigratePlayer(uidPeer, "SessB_Peer")
	check("B07_peer_player_loaded", loadPeer.status == "Committed")
	hB:HandleSessionLost(uid)
	local afterLostB = hB:Autosave(uid, "SaveB_AfterLost", { keepLevel = 4 })
	local peerAutosave = hB:Autosave(uidPeer, "SaveB_Peer", { keepLevel = 2 })
	check("B08_session_lost_isolates_single_player", afterLostB.status == "DefinitiveFailure" and peerAutosave.status == "Committed" and adapter:Peek(uidPeer).kingdom.keepLevel == 2)
end

-- ============================================================================
-- 2. 5-Minute (300s) Rejoin Contract (M11 / A29) — Same Server vs Expired vs Cross-Server (Task C)
-- ============================================================================
do
	local adapter = createMemoryAdapter()
	local t = 5000
	local clockFn = function()
		return t
	end
	local uid = 8010

	local hA = SessionFenceRejoin.CreateIsolatedRuntimeHarness({
		adapter = adapter,
		DurableSettlement = DurableSettlement,
		SchemaV8 = SchemaV8,
		serverWorldRunId = "World_Same",
		clockFn = clockFn,
	})
	local hB = SessionFenceRejoin.CreateIsolatedRuntimeHarness({
		adapter = adapter,
		DurableSettlement = DurableSettlement,
		SchemaV8 = SchemaV8,
		serverWorldRunId = "World_Other",
		clockFn = clockFn,
	})

	hA:LoadAndMigratePlayer(uid, "S_Init")
	local exitRes = hA:ExitSave(uid, "Exit_Init", { keepLevel = 4 }, { externalCamps = { "Camp_North" }, squads = { "Sq1" } })
	check("C01_exit_save_creates_300s_reserve", exitRes.status == "Committed")
	local reserve = hA:GetRejoinRegistry():GetReserve(uid)
	check("C02_reserve_has_zero_write_authority", reserve ~= nil and reserve.expiresAt == 5300 and reserve.hasWriteAuthority == false and hA:GetRejoinRegistry():CanMutatePersistentData(reserve) == false)

	-- Rejoin SAME server at t=5299 (299s <= 300s) -> reattaches ONCE after new session authority verified!
	t = 5299
	local fastRejoin = hA:LoadAndMigratePlayer(uid, "S_RejoinFast")
	check("C03_same_server_299s_reattaches", fastRejoin.status == "Committed" and fastRejoin.rejoinResult.reattached == true and fastRejoin.rejoinResult.oldCallbacksInvalidated == true and fastRejoin.rejoinResult.externalEntities.externalCamps[1] == "Camp_North")

	-- Second reattach attempt cannot duplicate external entities (reserve consumed)
	local dupReattach = hA:GetRejoinRegistry():TryReattachOnRejoin(uid, fastRejoin.session, hA:GetRamState(uid), t)
	check("C04_duplicate_reattach_blocked", dupReattach.reattached == false and dupReattach.reason == "NoReserveFound")

	-- Exit again at t=5310, return at t=5611 (301s > 300s) -> reserve expired, persistent kingdom preserved!
	t = 5310
	hA:ExitSave(uid, "Exit_2", { keepLevel = 4 }, { externalCamps = { "Camp_North" } })
	t = 5611
	local lateRejoin = hA:LoadAndMigratePlayer(uid, "S_RejoinLate")
	check("C05_same_server_301s_reserve_expired", lateRejoin.status == "Committed" and lateRejoin.rejoinResult.reattached == false and lateRejoin.rejoinResult.reason == "ReserveExpired" and hA:GetRamState(uid).kingdom.keepLevel == 4)

	-- Exit on ServerA at t=5700, join DIFFERENT server (ServerB) at t=5720 -> persistent kingdom preserved & ServerA reserve invalidated!
	t = 5700
	hA:ExitSave(uid, "Exit_3", { keepLevel = 5 }, { externalCamps = { "Camp_East" } })
	t = 5720
	local crossJoin = hB:LoadAndMigratePlayer(uid, "SB_CrossJoin")
	check("C06_cross_server_preserves_persistent_kingdom", crossJoin.status == "Committed" and hB:GetRamState(uid).kingdom.keepLevel == 5)

	-- If old ServerA tries to reattach its local reserve against ServerB's authoritative record -> CrossServerTakeoverInvalidated!
	local oldServerCheck = hA:GetRejoinRegistry():TryReattachOnRejoin(uid, crossJoin.session, hB:GetRamState(uid), t)
	check("C07_cross_server_invalidates_old_reserve", oldServerCheck.reattached == false and oldServerCheck.reason == "CrossServerTakeoverInvalidated" and hA:GetRejoinRegistry():GetReserve(uid) == nil)
end

-- ============================================================================
-- 3. End-to-End Isolated Runtime Harness: v7 Migration + Intent Recovery + Autosave Collision + Unknown Reconcile + Merge (Task D)
-- ============================================================================
do
	local adapter = createMemoryAdapter()
	local t = 9000
	local clockFn = function()
		return t
	end
	local uid = 8020

	-- Seed legacy Schema v7 record
	adapter:Seed(uid, {
		schemaVersion = 7,
		saveRevision = 2,
		persistentProfile = {
			mergeCount = 1,
			playerLevel = 5,
			playerXP = 50,
			duelStats = { wins = 3, losses = 1, draws = 0 },
			arenaStats = { arenaWins = 2, arenaLosses = 0, arenaDraws = 1, arenaMatchesPlayed = 3 },
			recentDuelIds = { "ArmyDuel:Old1" },
			rng = { shards = 40, activeVariant = "Standard", collection = { Standard = true } },
		},
		activeCivilization = {
			age = 2,
			resources = { Wood = 100, Stone = 50, Food = 50, Gold = 25, Iron = 0, IronOre = 0 },
			buildings = { { id = "Keep_1", definitionId = "Keep", level = 1, gx = 6, gz = 6 } },
			workers = {},
			combat = { campConquered = false, soldiers = {} },
		},
	})

	local harness = SessionFenceRejoin.CreateIsolatedRuntimeHarness({
		adapter = adapter,
		DurableSettlement = DurableSettlement,
		SchemaV8 = SchemaV8,
		SchemaV8Migration = SchemaV8Migration,
		Config = Config,
		ContentCatalog = ContentCatalog,
		RecipeCatalog = RecipeCatalog,
		serverWorldRunId = "World_E2E",
		clockFn = clockFn,
	})

	local loaded = harness:LoadAndMigratePlayer(uid, "E2E_S1")
	check("D01_v7_migrated_on_isolated_load", loaded.status == "Committed" and loaded.migratedFromVersion == 7 and harness:GetRamState(uid).kingdom.keepLevel == 3 and harness:GetRamState(uid).profile.shards == 40)

	-- Persist durable intent, then simulate crash & reload -> RecoverPendingIntents settles it before autosave!
	local intRes = DurableSettlement.CommitIntent(adapter, {
		operationId = "E2E:BossIntent:1",
		targetKind = "DurableReward",
		userId = uid,
		source = "WorldBoss",
		expectedSessionId = loaded.session.sessionId,
		expectedRevision = loaded.session.saveRevision,
		expectedGeneration = loaded.session.generation,
		now = t,
		immutableOutcome = { resources = { Gold = 200 }, shards = 15 },
	}, harness:GetCoordinator())
	check("D02_intent_persisted_before_crash", intRes.status == "Committed")

	-- Simulate stale autosave trying to use pre-intent revision -> rejected!
	local staleAuto = DurableSettlement.CoordinateSaveSnapshot(adapter, {
		operationId = "E2E:StaleAuto:1",
		operationKind = "SavePlayer",
		userId = uid,
		source = "Autosave",
		expectedSessionId = loaded.session.sessionId,
		expectedRevision = loaded.session.saveRevision, -- stale! intent bumped revision
		expectedGeneration = loaded.session.generation,
		now = t,
		kingdomPatch = { keepLevel = 99 },
	}, harness:GetCoordinator())
	check("D03_recovery_vs_stale_autosave_protected", staleAuto.status == "DefinitiveFailure" and staleAuto.conflict == true)

	-- Simulate restart after lock expiry -> reload recovers intent automatically & syncs RAM!
	t = 9200
	local harness2 = SessionFenceRejoin.CreateIsolatedRuntimeHarness({
		adapter = adapter,
		DurableSettlement = DurableSettlement,
		SchemaV8 = SchemaV8,
		SchemaV8Migration = SchemaV8Migration,
		Config = Config,
		ContentCatalog = ContentCatalog,
		RecipeCatalog = RecipeCatalog,
		serverWorldRunId = "World_E2E",
		clockFn = clockFn,
	})
	local reloaded = harness2:LoadAndMigratePlayer(uid, "E2E_S2")
	check("D04_reload_recovers_intent_and_syncs_ram", reloaded.status == "Committed" and #reloaded.recoveredIntents == 1 and harness2:GetRamState(uid).profile.shards == 55 and harness2:GetRamState(uid).kingdom.resources.Gold == 225)

	-- Simulate post-write error on DurableReward -> Unknown -> ReconcileAndSyncRam unlocks & syncs RAM -> Merge succeeds!
	adapter.failNextPostWriteError = "OpaquePostWriteFailure"
	local unkRew = harness2:SettleReward(uid, {
		operationId = "E2E:UnkReward:1",
		operationKind = "DurableReward",
		source = "Dungeon",
		immutableOutcome = { shards = 10 },
	})
	check("D05_reward_enters_unknown", unkRew.status == "Unknown")
	local recSync = harness2:ReconcileAndSyncRam(uid, "E2E:UnkReward:1", "DurableReward", nil)
	check("D06_reconcile_syncs_ram_and_unlocks", recSync.status == "Committed" and recSync.ramSynced == true and harness2:GetRamState(uid).profile.shards == 65)

	local mergeRes = harness2:RunMerge(uid, "E2E:Merge:1")
	check("D07_merge_succeeds_preserves_shards_and_bumps_gen", mergeRes.status == "Committed" and harness2:GetRamState(uid).profile.mergeCount == 2 and harness2:GetRamState(uid).profile.shards == 65 and harness2:GetRamState(uid).kingdom.generation == 2)
end

-- ============================================================================
-- 4. Studio-Only R3StudioVerifySuite Execution Check (Task E)
-- ============================================================================
do
	local suiteRes = R3StudioVerifySuite.Run(nil, {
		SchemaV8 = SchemaV8,
		SchemaV8Migration = SchemaV8Migration,
		DurableSettlement = DurableSettlement,
		SessionFenceRejoin = SessionFenceRejoin,
		ProfileSanitizer = ProfileSanitizer,
		SchemaMigrations = SchemaMigrations,
		SessionLockStore = SessionLockStore,
		Config = Config,
		ContentCatalog = ContentCatalog,
		RecipeCatalog = RecipeCatalog,
	})
	check("E01_r3_verify_suite_all_7_checks_pass", suiteRes.allOfflineContractChecksPass == true)
	check("E02_r3_verify_suite_classifications_honest", suiteRes.classification.offlineVerified == true and suiteRes.classification.runtimeVerification == "RuntimeVerificationPending" and suiteRes.classification.productionActivation == "ProductionActivationBlocked")
	check("E03_r3_verify_suite_active_schema_remains_v7", suiteRes.details.activeRuntimeSchemaVersion == 7 and suiteRes.details.v8RuntimeActivated == false)
end

print(string.format("SESSION_FENCE_REJOIN_TESTS: %d passed, %d failed", passed, failed))
if failed > 0 then
	process.exit(1)
end
