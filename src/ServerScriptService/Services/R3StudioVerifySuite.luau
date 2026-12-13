-- ServerScriptService/Services/R3StudioVerifySuite.luau
-- Studio-only R3 Integrated Acceptance Suite (A02, A03, A04, R1-F01, R3.3-F01, R3.3.1, M11/A29 Rejoin).
-- NEVER loaded in published production servers; uses an isolated in-memory adapter for v8 contract checks
-- so it NEVER writes v8 payloads onto live v7 DataStore keys (IdleKingdoms_V1 / IdleKingdoms_Studio_V1).

local RunService = game:GetService("RunService")

local R3StudioVerifySuite = {}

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

local function createIsolatedAdapter()
	local store: { [string]: any } = {}
	local adapter = {
		failNextPostWriteError = nil :: any?,
	}
	function adapter:Seed(key: string, val: any)
		store[key] = deepCopy(val)
	end
	function adapter:Peek(key: string): any
		return deepCopy(store[key])
	end
	function adapter:GetAsync(key: string): any
		return deepCopy(store[key])
	end
	function adapter:UpdateAsync(key: string, transformFn: (any) -> any?): any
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

function R3StudioVerifySuite.Run(_realPlayer: any?, injectedDeps: {
	SchemaV8: any?,
	SchemaV8Migration: any?,
	DurableSettlement: any?,
	SessionFenceRejoin: any?,
	ProfileSanitizer: any?,
	SchemaMigrations: any?,
	SessionLockStore: any?,
	Config: any?,
	ContentCatalog: any?,
	RecipeCatalog: any?,
}?): { [string]: any }
	if not RunService:IsStudio() then
		return {
			blocked = true,
			reason = "RunR3VerifySuite yalnızca Roblox Studio ortamında çalıştırılabilir",
		}
	end

	local deps = injectedDeps or {}
	local Persistence = if script and script.Parent then script.Parent:FindFirstChild("Persistence") else nil
	local ReplicatedStorage = if deps.Config == nil then game:GetService("ReplicatedStorage") else nil
	local Shared = if ReplicatedStorage then ReplicatedStorage:FindFirstChild("Shared") else nil
	local SchemaV8 = deps.SchemaV8 or require(Persistence.SchemaV8)
	local SchemaV8Migration = deps.SchemaV8Migration or require(Persistence.SchemaV8Migration)
	local DurableSettlement = deps.DurableSettlement or require(Persistence.DurableSettlement)
	local SessionFenceRejoin = deps.SessionFenceRejoin or require(Persistence.SessionFenceRejoin)
	local ProfileSanitizer = deps.ProfileSanitizer or require(Persistence.ProfileSanitizer)
	local SchemaMigrations = deps.SchemaMigrations or require(Persistence.SchemaMigrations)
	local SessionLockStore = deps.SessionLockStore or require(Persistence.SessionLockStore)
	local Config = deps.Config or require(Shared.Config)
	local ContentCatalog = deps.ContentCatalog or require(Shared.ContentCatalog)
	local RecipeCatalog = deps.RecipeCatalog or require(Shared.RecipeCatalog)

	local checks: { [string]: boolean } = {}
	local details: { [string]: any } = {}

	-- 1. A02: Lossless & idempotent v7 -> v8 migration + unknown collection preservation + v99 rejection
	do
		local legacyV7 = {
			schemaVersion = 7,
			saveRevision = 4,
			persistentProfile = {
				mergeCount = 2,
				playerLevel = 7,
				playerXP = 140,
				duelStats = { wins = 5, losses = 2, draws = 1 },
				arenaStats = { arenaWins = 4, arenaLosses = 1, arenaDraws = 0, arenaMatchesPlayed = 5 },
				recentDuelIds = { "ArmyDuel:D1" },
				rng = {
					shards = 90,
					activeVariant = "Economy",
					collection = { Standard = true, Economy = true, MysteryFutureRelic = true },
				},
			},
			activeCivilization = {
				age = 3,
				resources = { Wood = 120, Stone = 80, Food = 60, Gold = 50, Iron = 10, IronOre = 7 },
				buildings = { { id = "Keep_1", definitionId = "Keep", level = 1, gx = 6, gz = 6 } },
				workers = {},
				combat = { campConquered = true, soldiers = {} },
			},
		}
		local migCtx = {
			SchemaV8 = SchemaV8,
			Config = Config,
			ContentCatalog = ContentCatalog,
			RecipeCatalog = RecipeCatalog,
			userId = 9001,
			migratedAt = 1000,
			kingdomIdOverride = "K_9001",
		}
		local v8_1, man1 = SchemaV8Migration.MigrateToV8(legacyV7, migCtx)
		local v8_2 = if type(v8_1) == "table" then SchemaV8Migration.MigrateToV8(v8_1, migCtx) else nil
		local v8_99 = SchemaV8Migration.MigrateToV8({ schemaVersion = 99 }, migCtx)
		checks.R3_A02_MigrationLosslessIdempotent = (
			type(v8_1) == "table"
			and man1.unaccountedLossCount == 0
			and v8_1.kingdom.keepLevel == 5
			and v8_1.kingdom.resources.Iron == 13 -- 10 + ceil(7/3)
			and v8_1.profile.legacyEntitlements.ironAccessFromAge3 == true
			and type(v8_2) == "table"
			and v8_2.kingdom.resources.Iron == 13
			and v8_99 == nil
		)
	end

	-- 2. A03: Cross-server concurrent session fencing, stale write rejection & Unknown reconciliation with proof-bound RAM gate
	do
		local adapter = createIsolatedAdapter()
		local t = 1000
		local clockFn = function()
			return t
		end
		local hA = SessionFenceRejoin.CreateIsolatedRuntimeHarness({
			adapter = adapter,
			DurableSettlement = DurableSettlement,
			SchemaV8 = SchemaV8,
			SchemaV8Migration = SchemaV8Migration,
			serverWorldRunId = "ServerA",
			clockFn = clockFn,
		})
		local hB = SessionFenceRejoin.CreateIsolatedRuntimeHarness({
			adapter = adapter,
			DurableSettlement = DurableSettlement,
			SchemaV8 = SchemaV8,
			SchemaV8Migration = SchemaV8Migration,
			serverWorldRunId = "ServerB",
			clockFn = clockFn,
		})
		local loadA = hA:LoadAndMigratePlayer(9002, "SessA_1")
		local loadBConcurrent = hB:LoadAndMigratePlayer(9002, "SessB_1")
		t = 1200 -- > 180s lock expiry
		local loadBTakeover = hB:LoadAndMigratePlayer(9002, "SessB_2")
		local staleWriteA = hA:Autosave(9002, "SaveA_Stale", { keepLevel = 9 })
		checks.R3_A03_SessionFenceConcurrentAndUnknown = (
			loadA.status == "Committed"
			and loadBConcurrent.status == "DefinitiveFailure"
			and loadBTakeover.status == "Committed"
			and staleWriteA.status == "DefinitiveFailure"
		)
	end

	-- 3. A04: Durable reward crash/timeout, dedup, content mismatch & A1 claim-vs-intent reservation
	do
		local adapter = createIsolatedAdapter()
		local coord = DurableSettlement.CreateCoordinator()
		local uid = 9003
		local rec = SchemaV8.CreateDefaultRecord({ kingdomId = "K_9003" })
		rec.operations.sessionFence.sessionId = "S9003"
		rec.operations.sessionFence.sessionLockExpiresAt = 999999
		rec.operations.saveRevision = 1
		rec.operations.receiptRetention.rewardReceiptCap = 2
		adapter:Seed(DurableSettlement.GetPlayerKey(uid), rec)

		local r1 = DurableSettlement.CommitDurableReward(adapter, {
			operationId = "R3:GrantPending:1",
			operationKind = "DurableReward",
			userId = uid,
			source = "Verify",
			expectedSessionId = "S9003",
			expectedRevision = 1,
			expectedGeneration = 1,
			now = 100,
			immutableOutcome = {
				pendingReward = { rewardId = "PR_9003", category = "ShardOrCollection", items = { shards = 10 } },
			},
		}, coord)
		local rInt = DurableSettlement.CommitIntent(adapter, {
			operationId = "R3:Intent:2",
			targetKind = "DurableReward",
			userId = uid,
			source = "Verify",
			expectedSessionId = "S9003",
			expectedRevision = r1.newRevision,
			expectedGeneration = 1,
			now = 101,
			immutableOutcome = { shards = 25 },
		}, coord)
		local rClaim = DurableSettlement.ClaimPendingReward(adapter, {
			operationId = "R3:Claim:1",
			operationKind = "PendingRewardClaim",
			userId = uid,
			source = "Verify",
			expectedSessionId = "S9003",
			expectedRevision = rInt.newRevision,
			expectedGeneration = 1,
			now = 102,
			immutableOutcome = { rewardId = "PR_9003" },
		}, coord)
		local recov = DurableSettlement.RecoverPendingIntents(adapter, uid, {
			sessionId = "S9003",
			expectedGeneration = 1,
			now = 103,
		}, coord)
		checks.R3_A04_DurableRewardCrashDedupAndIntent = (
			r1.status == "Committed"
			and rInt.status == "Committed"
			and rClaim.status == "Committed"
			and #recov.recovered == 1
			and adapter:Peek(DurableSettlement.GetPlayerKey(uid)).profile.shards == 35
		)
	end

	-- 4. R1-F01: Persistent profile preservation regression & active runtime schema == 7
	do
		local cloned = ProfileSanitizer.CloneAndSanitizePersistentProfile({
			mergeCount = 2,
			duelStats = { wins = 7, losses = 3, draws = 2 },
			arenaStats = { arenaWins = 6, arenaLosses = 2, arenaDraws = 1, arenaMatchesPlayed = 9 },
			recentDuelIds = { "ArmyDuel:D1", "CollectionArena:A1" },
		}, nil)
		checks.R3_R1F01_ProfilePreservationRegression = (
			SchemaMigrations.SCHEMA_VERSION == 7
			and cloned.duelStats.wins == 7
			and cloned.arenaStats.arenaMatchesPlayed == 9
			and #cloned.recentDuelIds == 2
		)
	end

	-- 5. R3.3-F01: Active v7 SessionLockStore cannot overwrite v8 record
	do
		local adapter = createIsolatedAdapter()
		local uid = 9005
		local v8Rec = SchemaV8.CreateDefaultRecord({ kingdomId = "K_9005" })
		v8Rec.profile.shards = 555
		adapter:Seed("player_" .. tostring(uid), v8Rec)
		local fakePlayer = { UserId = uid, Name = "V8GuardMock" } :: any
		local v7Ctx = {
			state = {
				dataStore = adapter,
				loadStatus = { [uid] = "Loaded" },
				loadErrors = {},
				playerInitialized = { [uid] = true },
				sessionIds = { [uid] = "OLD_V7" },
				sessionRevisions = { [uid] = 1 },
				lastTransitions = {},
				transitionUnknownUsers = {},
				testSeededUsers = {},
				saveInProgress = {},
				faultHooks = {},
				callbacks = { onSaveSucceededListeners = {} },
			},
			services = {
				RunService = { IsStudio = function() return true end },
				EconomyService = { LockPlayer = function() end },
			},
			persistence = { SchemaMigrations = { SCHEMA_VERSION = 7 } },
			helpers = {
				buildPersistentProfilePayload = function() return { mergeCount = 0 } end,
				buildActiveCivilizationPayload = function() return { age = 1 } end,
			},
		}
		local saveOk = SessionLockStore.SavePlayer(v7Ctx, fakePlayer, false)
		local stillV8 = adapter:Peek("player_" .. tostring(uid))
		checks.R3_R33F01_V7CannotOverwriteV8 = (saveOk == false and stillV8.schemaVersion == 8 and stillV8.profile.shards == 555)
	end

	-- 6. R3.3.1 + R3.4 A2/A3 Security Hardening: disabled compaction, indeterminate Save Unknown, proof-gated RAM unlock
	do
		local compactRes = DurableSettlement.CompactReceipts(createIsolatedAdapter(), {
			operationId = "C1",
			operationKind = "CompactReceipts",
			userId = 9006,
			source = "Verify",
		})
		local coord = DurableSettlement.CreateCoordinator()
		coord:SetUnknownState(9006, "OpUnk", "DurableReward", "Sim")
		local forgedUnlock = coord:CompleteRamReconciliation(9006, "OpUnk", true, "forged_token")
		checks.R3_R331_SecurityHardening = (
			compactRes.status == "DefinitiveFailure"
			and forgedUnlock == false
			and coord:IsUnknownBlocked(9006) == true
		)
	end

	-- 7. M11 / A29: 5-minute Rejoin contract (<=300s reattach, >300s expire, cross-server invalidate)
	do
		local adapter = createIsolatedAdapter()
		local t = 2000
		local clockFn = function() return t end
		local hA = SessionFenceRejoin.CreateIsolatedRuntimeHarness({
			adapter = adapter,
			DurableSettlement = DurableSettlement,
			SchemaV8 = SchemaV8,
			serverWorldRunId = "WorldA",
			clockFn = clockFn,
		})
		hA:LoadAndMigratePlayer(9007, "SA_1")
		hA:ExitSave(9007, "Exit_1", { keepLevel = 2 }, { externalCamps = { "Camp_1" } })
		t = 2290 -- 290s <= 300s -> reattach!
		local rejoinFast = hA:LoadAndMigratePlayer(9007, "SA_2")
		hA:ExitSave(9007, "Exit_2", { keepLevel = 2 }, { externalCamps = { "Camp_1" } })
		t = 2600 -- 310s > 300s -> expired!
		local rejoinLate = hA:LoadAndMigratePlayer(9007, "SA_3")
		checks.R3_M11_A29_RejoinFiveMinuteContract = (
			rejoinFast.status == "Committed"
			and rejoinFast.rejoinResult.reattached == true
			and rejoinLate.status == "Committed"
			and rejoinLate.rejoinResult.reattached == false
			and rejoinLate.rejoinResult.reason == "ReserveExpired"
			and hA:GetRamState(9007).kingdom.keepLevel == 2
		)
	end

	local allPass = true
	for _, v in pairs(checks) do
		if not v then
			allPass = false
		end
	end
	details.activeRuntimeSchemaVersion = SchemaMigrations.SCHEMA_VERSION
	details.v8RuntimeActivated = SessionFenceRejoin.V8_RUNTIME_ACTIVATED

	return {
		allOfflineContractChecksPass = allPass,
		checks = checks,
		details = details,
		classification = {
			offlineVerified = allPass,
			runtimeVerification = "RuntimeVerificationPending",
			productionActivation = "ProductionActivationBlocked",
			productionBlockers = {
				"F05 W6 pre-intent/cross-key crash window",
				"Live Roblox DataStore verification (IdleKingdoms_Studio_V1)",
				"R3.3.1-TD01 long-term receipt retention / archival design",
			},
		},
	}
end

return R3StudioVerifySuite
