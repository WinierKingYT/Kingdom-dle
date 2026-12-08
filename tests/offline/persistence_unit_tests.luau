-- tests/offline/persistence_unit_tests.luau
-- Offline regression tests for PlayerStateService & Services/Persistence/* (ProfileSanitizer, SchemaMigrations, OfflineCalculator, SessionLockStore).
-- Loads REAL production modules in Lune Luau VM with a lightweight in-memory DataStore adapter.
-- IMPORTANT: In-memory DataStore tests verify local transaction logic/contracts ONLY and are NOT a substitute for real Roblox DataStore guarantees.
-- Usage: lune run tests/offline/persistence_unit_tests.luau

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
		out[k] = deepCopy(v)
	end
	return out
end

-- Load REAL Config.luau + ContentCatalog.luau
local function loadRealConfig()
	local baseEnv: { [string]: any } = {
		Vector3 = roblox.Vector3,
		Color3 = roblox.Color3,
		math = math,
		table = table,
		string = string,
		pairs = pairs,
		ipairs = ipairs,
		type = type,
		tonumber = tonumber,
		tostring = tostring,
		next = next,
		pcall = pcall,
		error = error,
	}
	local ccMod = luau.load(luau.compile(fs.readFile("src/ReplicatedStorage/Shared/ContentCatalog.luau")), {
		debugName = "ContentCatalog",
		environment = baseEnv,
	})()
	local cfgEnv = table.clone(baseEnv)
	cfgEnv.script = {
		Parent = {
			ContentCatalog = "CC",
			WaitForChild = function(_s, k) return if k == "ContentCatalog" then "CC" else nil end,
		},
	}
	cfgEnv.require = function(m) return if m == "CC" then ccMod else {} end
	return luau.load(luau.compile(fs.readFile("src/ReplicatedStorage/Shared/Config.luau")), {
		debugName = "Config",
		environment = cfgEnv,
	})()
end

local Config = loadRealConfig()

-- Lightweight in-memory DataStore adapter (supports CAS retry simulation & concurrency hooks)
local function createInMemoryDataStore()
	local store: { [string]: any } = {}
	local writeCount = 0
	local updateAsyncCalls = 0
	local simulateCasRetries = 0
	local beforeTransformHook: ((string, any) -> ())? = nil

	local ds = {}
	function ds:GetRaw(key: string): any
		return deepCopy(store[key])
	end
	function ds:SetRaw(key: string, val: any)
		store[key] = deepCopy(val)
	end
	function ds:GetWriteCount(): number
		return writeCount
	end
	function ds:GetUpdateAsyncCalls(): number
		return updateAsyncCalls
	end
	function ds:SetSimulateCasRetries(n: number)
		simulateCasRetries = n
	end
	function ds:SetBeforeTransformHook(fn: ((string, any) -> ())?)
		beforeTransformHook = fn
	end
	function ds:UpdateAsync(key: string, transform: (any) -> any?): any
		updateAsyncCalls += 1
		local attempts = 1 + simulateCasRetries
		local finalVal: any = nil
		for _ = 1, attempts do
			if beforeTransformHook then
				beforeTransformHook(key, store[key])
			end
			local current = deepCopy(store[key])
			local nextVal = transform(current)
			if nextVal == nil then
				return nil
			end
			finalVal = nextVal
		end
		store[key] = deepCopy(finalVal)
		writeCount += 1
		return deepCopy(store[key])
	end
	return ds
end

-- Harness loading REAL PlayerStateService.luau + REAL Persistence/*.luau modules
local function createPersistenceHarness(initialNow: number?)
	local nowRef = initialNow or 1700000000
	local guidSeq = 0
	local ds = createInMemoryDataStore()
	local lockedPlayers: { [number]: boolean } = {}
	local serializedState = {
		resources = { Wood = 100, Stone = 50, Food = 80, Gold = 25, IronOre = 0, Iron = 0 },
		workers = { { workerVariantId = "StandardWorker", assignedResourceType = "Food", targetResourceId = "Farm_1" } },
		rng = nil :: any,
	}

	local baseEnv: { [string]: any } = {
		math = math,
		table = table,
		string = string,
		pairs = pairs,
		ipairs = ipairs,
		type = type,
		typeof = typeof,
		tonumber = tonumber,
		tostring = tostring,
		next = next,
		pcall = pcall,
		error = error,
		assert = assert,
		select = select,
		warn = function() end,
		print = print,
		os = {
			time = function() return nowRef end,
			clock = os.clock,
		},
		task = {
			wait = function(_s) end,
		},
	}

	local function loadSub(path: string)
		local env = table.clone(baseEnv)
		return luau.load(luau.compile(fs.readFile(path)), { debugName = path, environment = env })()
	end

	local ProfileSanitizer = loadSub("src/ServerScriptService/Services/Persistence/ProfileSanitizer.luau")
	local SchemaMigrations = loadSub("src/ServerScriptService/Services/Persistence/SchemaMigrations.luau")
	local OfflineCalculator = loadSub("src/ServerScriptService/Services/Persistence/OfflineCalculator.luau")
	local SessionLockStore = loadSub("src/ServerScriptService/Services/Persistence/SessionLockStore.luau")

	local modMap: { [any]: any } = {}
	local function tok(name: string, impl: any)
		local t = { _name = name }
		modMap[t] = impl
		return t
	end

	local configTok = tok("Config", Config)
	local persistenceFolder = {
		ProfileSanitizer = tok("ProfileSanitizer", ProfileSanitizer),
		SchemaMigrations = tok("SchemaMigrations", SchemaMigrations),
		OfflineCalculator = tok("OfflineCalculator", OfflineCalculator),
		SessionLockStore = tok("SessionLockStore", SessionLockStore),
	}
	local servicesParent = {
		Persistence = persistenceFolder,
		EconomyService = tok("EconomyService", {
			GetResources = function() return serializedState.resources end,
			LockPlayer = function(p) lockedPlayers[p.UserId] = true end,
			IsLocked = function(p) return lockedPlayers[p.UserId] == true end,
			CanAfford = function() return true end,
			TrySpend = function() return true end,
		}),
		BuildingService = tok("BuildingService", {
			SerializeBuildings = function() return { { id = "House_1", definitionId = "House", level = 1 } } end,
			SerializeCamps = function() return {} end,
			SerializeDefenses = function() return {} end,
			GetHouseCount = function() return 1 end,
			GetBuildingCountAtMinLevel = function() return 0 end,
			GetPlacedCampCountByType = function() return 0 end,
		}),
		UnitService = tok("UnitService", {
			GetWorkersSummary = function() return serializedState.workers end,
		}),
		PlotService = tok("PlotService", {
			GetPlotForPlayer = function() return { plotId = 1 } end,
			ApplyKeepAgeVisual = function() end,
		}),
		RNGService = tok("RNGService", {
			Serialize = function() return serializedState.rng end,
		}),
		CombatService = tok("CombatService", {
			Serialize = function() return { campConquered = false, soldiers = {} } end,
		}),
		SkillService = tok("SkillService", {
			Serialize = function() return {} end,
			GetLevel = function() return 0 end,
		}),
		PassiveIncomeService = tok("PassiveIncomeService", {
			FlushNow = function() end,
			Serialize = function() return { fractionalGold = 0 } end,
		}),
		ProductionService = tok("ProductionService", {
			Serialize = function() return {} end,
		}),
	}

	local mockServices: { [string]: any } = {
		DataStoreService = {
			GetDataStore = function(_s, _name) return ds end,
		},
		HttpService = {
			GenerateGUID = function()
				guidSeq += 1
				return "GUID_" .. tostring(guidSeq)
			end,
		},
		ReplicatedStorage = {
			WaitForChild = function(_s, name)
				if name == "Shared" then
					return { WaitForChild = function(_s2, n2) return if n2 == "Config" then configTok else {} end }
				end
				return {}
			end,
		},
		RunService = { IsStudio = function() return true end },
	}

	local pssEnv = table.clone(baseEnv)
	pssEnv.game = { GetService = function(_s, name) return mockServices[name] or {} end }
	pssEnv.script = { Parent = servicesParent }
	pssEnv.require = function(m) return modMap[m] or {} end

	local PSS = luau.load(luau.compile(fs.readFile("src/ServerScriptService/Services/PlayerStateService.luau")), {
		debugName = "PlayerStateService",
		environment = pssEnv,
	})()

	return {
		PSS = PSS,
		ProfileSanitizer = ProfileSanitizer,
		SchemaMigrations = SchemaMigrations,
		OfflineCalculator = OfflineCalculator,
		SessionLockStore = SessionLockStore,
		ds = ds,
		lockedPlayers = lockedPlayers,
		serializedState = serializedState,
		setNow = function(t: number) nowRef = t end,
		getNow = function() return nowRef end,
		resetGuid = function(n: number) guidSeq = n end,
	}
end

-- =====================================================================
-- 1. Profile Sanitization & Schema v1..v7 Migration (Differential vs 3cbf812 baseline)
-- =====================================================================
do
	local h = createPersistenceHarness(1700000000)
	local PSS = h.PSS
	local PS = h.ProfileSanitizer

	check("PSS.SchemaVersionIs7", PSS.GetSchemaVersion() == 7)
	check("PSS.StudioDataStoreName", PSS.GetDataStoreName() == "IdleKingdoms_Studio_V1")
	check("PSS.ProdDataStoreName", h.SessionLockStore.GetDataStoreName(false) == "IdleKingdoms_V1")
	check("PSS.KeyFormat", h.SessionLockStore.GetKey(12345) == "player_12345")

	-- Default profile creation
	local defProf = PS.EnsureProfileDefaults({}, Config)
	check("PS.Default.basics", defProf.mergeCount == 0 and defProf.playerLevel == 1 and defProf.playerXP == 0 and defProf.highestTowerFloor == 0)
	check("PS.Default.duelAndArenaZero", defProf.duelStats.wins == 0 and defProf.arenaStats.arenaMatchesPlayed == 0)
	check("PS.Default.rngDefaults", defProf.rng.activeVariant == "Standard" and defProf.rng.activeKing == "VillageKing" and defProf.rng.collection.Standard == true and defProf.rng.collection.StandardMageTower == true)

	-- Corrupt & negative fields sanitized cleanly
	local dirtyProf = PS.EnsureProfileDefaults({
		mergeCount = -5,
		playerLevel = 999,
		playerXP = 500,
		duelStats = { wins = -3, losses = 0 / 0, draws = 2.9 },
		arenaStats = { arenaWins = 4, arenaLosses = 2, arenaDraws = 1, arenaMatchesPlayed = 5 }, -- matchesPlayed lifted to w+l+d = 7 (matches 3cbf812 golden!)
		encounterFirstClears = { BanditHideout = true, invalid = false, [""] = true },
		encounterCooldowns = { BanditHideout = 1700000060.9, bad = -10 },
		recentRewardIds = { "R1", "R2", "R1", "" },
		recentDuelIds = { "ArmyDuel:D1", "ArmyDuel:D1", "CollectionArena:A1" },
		rng = { collection = { RoyalKnight = true }, activeKing = "NonExistentKing", shards = -10 },
	}, Config)
	check("PS.Corrupt.mergeClamped", dirtyProf.mergeCount == 0)
	check("PS.Corrupt.maxLevelZeroXP", dirtyProf.playerLevel == 50 and dirtyProf.playerXP == 0)
	check("PS.Corrupt.duelStatsSanitized", dirtyProf.duelStats.wins == 0 and dirtyProf.duelStats.losses == 0 and dirtyProf.duelStats.draws == 2)
	check("PS.Corrupt.arenaMatchesPlayedGolden7", dirtyProf.arenaStats.arenaMatchesPlayed == 7)
	check("PS.Corrupt.firstClears", dirtyProf.encounterFirstClears.BanditHideout == true and dirtyProf.encounterFirstClears.invalid == nil)
	check("PS.Corrupt.cooldowns", dirtyProf.encounterCooldowns.BanditHideout == 1700000060 and dirtyProf.encounterCooldowns.bad == nil)
	check("PS.Corrupt.dedupRings", #dirtyProf.recentRewardIds == 2 and #dirtyProf.recentDuelIds == 2)
	check("PS.Corrupt.invalidKingFallback", dirtyProf.rng.activeKing == "VillageKing" and dirtyProf.rng.shards == 0 and dirtyProf.rng.collection.RoyalKnight == true)

	-- Bounded ring FIFO cap (32)
	local bigList = {}
	for i = 1, 40 do table.insert(bigList, "ID_" .. tostring(i)) end
	local cappedRew = PS.NormalizeRecentRewardIds(bigList)
	local cappedDuel = PS.NormalizeRecentDuelIds(bigList)
	check("PS.RingCap32", #cappedRew == 32 and cappedRew[1] == "ID_9" and cappedRew[32] == "ID_40" and #cappedDuel == 32 and cappedDuel[1] == "ID_9")

	-- Schema v1 -> v7 migration
	h.resetGuid(100)
	local v1Out, v1Err = PSS.MigrateSavePreview({
		schemaVersion = 1,
		age = 1,
		resources = { Wood = 40, Stone = 10, Food = 20 },
		buildings = { { id = "House_1" } },
		workers = { { assignedResourceType = "Food" } },
		lastSavedAt = 1700000000 - 120,
	})
	check("Mig.v1ToV7.ok", v1Err == nil and v1Out ~= nil and v1Out.schemaVersion == 7)
	check("Mig.v1ToV7.wrappedCiv", v1Out.activeCivilization ~= nil and v1Out.activeCivilization.resources.Wood == 40 and v1Out.activeCivilization.resources.Gold == 0 and v1Out.activeCivilization.resources.Iron == 0)
	check("Mig.v1ToV7.cleanedLegacyTopLevel", v1Out.resources == nil and v1Out.age == nil and v1Out.rng == nil and v1Out.combat == nil)
	check("Mig.v1ToV7.profileCreated", v1Out.persistentProfile ~= nil and v1Out.persistentProfile.rng.collection.WoodenSword == true and v1Out.persistentProfile.rng.collection.LeatherArmor == true)

	-- Schema v4 -> v7 & v6 -> v7 migrations
	local v4Out, v4Err = PSS.MigrateSavePreview({
		schemaVersion = 4,
		age = 2,
		resources = { Wood = 100, Stone = 50, Food = 50 },
		rng = { collection = { Standard = true, Economy = true }, activeVariant = "Economy", shards = 15 },
		lastSavedAt = 1700000000 - 600,
	})
	check("Mig.v4ToV7.preservesRng", v4Err == nil and v4Out.schemaVersion == 7 and v4Out.persistentProfile.rng.activeVariant == "Economy" and v4Out.persistentProfile.rng.shards == 15)

	local v6Out, v6Err = PSS.MigrateSavePreview({
		schemaVersion = 6,
		age = 2,
		resources = { Wood = 100, Stone = 50, Food = 50, Gold = 25 },
		defenses = { { id = "T1" } },
		lastSavedAt = 1700000000 - 60,
	})
	check("Mig.v6ToV7.preservesDefensesAndGold", v6Err == nil and v6Out.schemaVersion == 7 and #v6Out.activeCivilization.defenses == 1 and v6Out.activeCivilization.resources.Gold == 25)

	-- Future schema v99 rejected (differential exact string match vs 3cbf812 golden!)
	local v99Out, v99Err = PSS.MigrateSavePreview({ schemaVersion = 99 })
	check("Mig.v99.rejectedExact", v99Out == nil and v99Err == "Desteklenmeyen gelecek kayıt sürümü (v99 > v7)", tostring(v99Err))

	-- Corrupt non-table rejected
	local badOut, badErr = PSS.MigrateSavePreview("corrupt_string")
	check("Mig.corrupt.rejected", badOut == nil and badErr == "Geçersiz kayıt biçimi")

	-- Idempotence: migrate(migrate(v1)) == migrate(v1)
	local v1Again, v1AgainErr = PSS.MigrateSavePreview(v1Out)
	check("Mig.idempotentV7", v1AgainErr == nil and v1Again.schemaVersion == 7 and v1Again.activeCivilization.civilizationRunId == v1Out.activeCivilization.civilizationRunId)
end

-- =====================================================================
-- 2. Offline Production Calculator (Differential vs 3cbf812 golden baseline)
-- =====================================================================
do
	local h = createPersistenceHarness(1700000000)
	local PSS = h.PSS
	local now = h.getNow()

	-- Zero duration
	local gZero = PSS.ComputeOfflineGain({ activeCivilization = { lastSavedAt = now, workers = { { assignedResourceType = "Food" } } } })
	check("Off.zero", gZero.seconds == 0 and gZero.Food == 0 and gZero.Wood == 0 and gZero.Stone == 0)

	-- Under 15s threshold
	local gShort = PSS.ComputeOfflineGain({ activeCivilization = { lastSavedAt = now - 14, workers = { { assignedResourceType = "Food" } } } })
	check("Off.under15sZero", gShort.seconds == 0 and gShort.Food == 0)

	-- Normal 600s: Food=60, Wood=0, Stone=0 (ALLOW_DEPLETABLE=false filter; differential match vs 3cbf812!)
	local gNorm = PSS.ComputeOfflineGain({
		persistentProfile = { rng = { activeVariant = "Standard" } },
		activeCivilization = {
			civilizationRunId = "C1",
			lastSavedAt = now - 600,
			lastOfflineRewardedAt = 0,
			workers = {
				{ assignedResourceType = "Food" },
				{ assignedResourceType = "Wood" },
				{ assignedResourceType = "Stone" },
			},
		},
	})
	check("Off.normalAndDepletableFilterGolden", gNorm.seconds == 600 and gNorm.Food == 60 and gNorm.Wood == 0 and gNorm.Stone == 0)

	-- Max cap (28800s) + Economy Keep multiplier + targetResourceId fallback (Food=3600; differential match vs 3cbf812!)
	local gCap = PSS.ComputeOfflineGain({
		persistentProfile = { rng = { activeVariant = "Economy" } },
		activeCivilization = {
			civilizationRunId = "C1",
			lastSavedAt = now - 999999,
			lastOfflineRewardedAt = 0,
			workers = { { targetResourceId = "Farm_1" } },
		},
	})
	check("Off.economyCapGolden", gCap.seconds == 28800 and gCap.Food == 3600 and gCap.Wood == 0 and gCap.Stone == 0)

	-- Duplicate offline period prevented
	local gDup = PSS.ComputeOfflineGain({
		activeCivilization = {
			civilizationRunId = "C1",
			lastSavedAt = now - 600,
			lastOfflineRewardedAt = now - 600,
			lastOfflineCivRunId = "C1",
			workers = { { assignedResourceType = "Food" } },
		},
	})
	check("Off.dedupBlocked", gDup.seconds == 0 and gDup.Food == 0)

	-- Invalid / missing timestamp
	local gBadTs = PSS.ComputeOfflineGain({ activeCivilization = { lastSavedAt = "bad", workers = { { assignedResourceType = "Food" } } } })
	local gNoTs = PSS.ComputeOfflineGain({ activeCivilization = { workers = { { assignedResourceType = "Food" } } } })
	check("Off.invalidTimestampZero", gBadTs.seconds == 0 and gNoTs.seconds == 0)
end

-- =====================================================================
-- 3. Session Lock, Save, Round-Trip, CAS Retry, Faults, Reconciliation, Isolation (In-Memory Adapter)
-- =====================================================================
do
	local h = createPersistenceHarness(1700000000)
	local PSS = h.PSS
	local ds = h.ds
	local player = { UserId = 501, Name = "TestKnight" } :: any

	-- 3a. NewPlayer load + MarkInitialized + stats + SavePlayer (releaseLock=true) + clean LoadPlayer round-trip
	local st1 = PSS.LoadPlayer(player, 0)
	check("DS.NewPlayerLoad", st1 == "NewPlayer" and PSS.IsSessionActive(player) == true and PSS.GetSessionRevision(player) == 1)

	-- Save before MarkInitialized is blocked
	local okPreInit = PSS.SavePlayer(player, false)
	check("DS.SaveBlockedBeforeInit", okPreInit == false)

	PSS.MarkInitialized(player)
	check("DS.RecordDuelAndArena", PSS.RecordDuelResult(player, "D_1", "Win", "ArmyDuel") == true and PSS.RecordArenaResult(player, "A_1", "Loss") == true)
	check("DS.DuplicateDuelRejected", PSS.RecordDuelResult(player, "D_1", "Win", "ArmyDuel") == false and PSS.RecordArenaResult(player, "A_1", "Win") == false)
	check("DS.RewardRingIsolatedFromDuel", PSS.HasProcessedRewardId(player, "D_1") == false and PSS.RecordProcessedRewardId(player, "R_1") == true and PSS.HasProcessedRewardId(player, "R_1") == true)

	local saveListenerCalls = 0
	PSS.AddOnSaveSucceededListener(function() saveListenerCalls += 1 end)

	-- Simulate 10s of active play before exit save so savedAt > initial join timestamp
	h.setNow(1700000010)
	local okSave1, errSave1 = PSS.SavePlayer(player, true)
	check("DS.RoundTrip.saveOk", okSave1 == true and errSave1 == nil and saveListenerCalls == 1)
	check("DS.RoundTrip.sessionReleasedAfterExitSave", PSS.IsSessionActive(player) == false)

	-- Advance clock 600s and reload -> Loaded + atomic offline Food=60 stamped in DataStore!
	h.setNow(1700000610)
	local st2, loadedRec, offGain2 = PSS.LoadPlayer(player, 0)
	check("DS.RoundTrip.loadedOk", st2 == "Loaded" and loadedRec ~= nil and loadedRec.schemaVersion == 7)
	check("DS.RoundTrip.duelAndArenaPersisted", PSS.GetDuelStats(player).wins == 1 and PSS.GetArenaStats(player).arenaLosses == 1 and PSS.GetArenaStats(player).arenaMatchesPlayed == 1)
	check("DS.RoundTrip.rewardAndDuelRingsPersisted", PSS.HasProcessedRewardId(player, "R_1") == true and PSS.HasProcessedDuelId(player, "D_1", "ArmyDuel") == true and PSS.HasProcessedDuelId(player, "A_1", "CollectionArena") == true)
	check("DS.RoundTrip.offlineGainGrantedOnce", offGain2 ~= nil and offGain2.Food == 60)

	-- Release lock without saving and reload again immediately -> offline reward MUST NOT double-grant because LoadPlayer stamped lastOfflineRewardedAt atomically!
	local okRel = PSS.ReleaseSessionLockOnly(player)
	check("DS.ReleaseLockOnly.ok", okRel == true and PSS.IsSessionActive(player) == false)
	local st3, _, offGain3 = PSS.LoadPlayer(player, 0)
	check("DS.OfflineNoDoubleGrantAfterCrash", st3 == "Loaded" and offGain3 ~= nil and offGain3.Food == 0)

	-- 3b. Lock held by another live session -> LockConflict & stored record untouched
	local playerOther = { UserId = 502, Name = "LockedUser" } :: any
	ds:SetRaw("player_502", {
		schemaVersion = 7,
		sessionId = "OTHER_LIVE_SESSION",
		sessionLockExpiresAt = h.getNow() + 120,
		saveRevision = 5,
		persistentProfile = { mergeCount = 2 },
	})
	local writesBeforeLock = ds:GetWriteCount()
	local stLock = PSS.LoadPlayer(playerOther, 0)
	check("DS.LockConflict", stLock == "LockConflict" and PSS.IsSessionActive(playerOther) == false and ds:GetWriteCount() == writesBeforeLock)

	-- 3c. Future schema v99 on LoadPlayer -> LoadFailed & stored record untouched
	local playerFut = { UserId = 503, Name = "FutureUser" } :: any
	ds:SetRaw("player_503", { schemaVersion = 99, payload = "preserve_me" })
	local writesBeforeFut = ds:GetWriteCount()
	local stFut = PSS.LoadPlayer(playerFut, 0)
	check("DS.FutureSchemaUntouched", stFut == "LoadFailed" and ds:GetWriteCount() == writesBeforeFut and ds:GetRaw("player_503").schemaVersion == 99)

	-- 3d. UpdateAsync CAS retry simulation (callback invoked twice before commit)
	PSS.MarkInitialized(player)
	ds:SetSimulateCasRetries(1)
	local okCas = PSS.SavePlayer(player, false)
	ds:SetSimulateCasRetries(0)
	check("DS.CasRetrySaveOk", okCas == true)

	-- 3e. Stale session / revision mismatch -> SessionLost + EconomyService.LockPlayer + onSessionLost callback
	local sessionLostFired = false
	PSS.SetOnSessionLost(function(p) if p.UserId == 501 then sessionLostFired = true end end)
	local raw501 = ds:GetRaw("player_501")
	raw501.saveRevision = (raw501.saveRevision or 1) + 5
	raw501.sessionId = "STOLEN_SESSION"
	raw501.sessionLockExpiresAt = h.getNow() + 180
	ds:SetRaw("player_501", raw501)

	local okStale = PSS.SavePlayer(player, false)
	local statusAfterStale = PSS.GetLoadStatus(player)
	check("DS.StaleSessionLost", okStale == false and statusAfterStale == "SessionLost" and sessionLostFired == true and h.lockedPlayers[501] == true and PSS.IsSessionActive(player) == false)

	-- 3f. Fault injection: Pre-write SaveError & TransitionError -> Unknown + VerifyAuthoritativeRecord + SyncFromAuthoritativeRecord
	local pTr = { UserId = 504, Name = "TransUser" } :: any
	PSS.LoadPlayer(pTr, 0)
	PSS.MarkInitialized(pTr)
	PSS.SavePlayer(pTr, false)

	-- Pre-write SaveError
	PSS.SetStudioFaultInjector(function(phase) if phase == "SaveError" then return true, "sim_save_err" end return false, nil end)
	local okSaveErr, errSaveMsg = PSS.SavePlayer(pTr, false)
	check("DS.Fault.saveError", okSaveErr == false and errSaveMsg == "sim_save_err")

	-- Pre-write TransitionError -> Unknown
	PSS.SetStudioFaultInjector(function(phase) if phase == "TransitionError" then return true, "sim_tr_err" end return false, nil end)
	local newCiv = { worldRunId = "W2", civilizationRunId = "Civ_New1", age = 1, resources = { Wood = 0, Stone = 0, Food = 0, Gold = 0, IronOre = 0, Iron = 0 }, workers = {}, lastSavedAt = h.getNow() }
	local outPreErr = PSS.CommitCivilizationTransition(pTr, newCiv, "TR_PRE_1", "NewWorld", nil, nil, nil)
	check("DS.Fault.transitionPreWriteUnknown", outPreErr == "Unknown" and PSS.IsTransitionUnknown(pTr) == true)
	-- Save blocked while Unknown
	local okBlockedUnknown = PSS.SavePlayer(pTr, false)
	check("DS.UnknownBlocksSave", okBlockedUnknown == false)
	PSS.ClearTransitionUnknown(pTr)

	-- Post-write uncertain timeout (DataStore write succeeded, caller receives Unknown!) -> Verify + Sync recovers cleanly
	PSS.SetStudioFaultInjector(function(phase) if phase == "TransitionPostWriteTimeout" then return true, "sim_post_timeout" end return false, nil end)
	local revBeforePost = PSS.GetSessionRevision(pTr)
	local outPost = PSS.CommitCivilizationTransition(pTr, newCiv, "TR_POST_1", "Merge", { mergeDelta = 1, unlocks = { Cavalry = true } }, nil, 0)
	check("DS.Fault.postWriteUnknown", outPost == "Unknown" and PSS.IsTransitionUnknown(pTr) == true)
	PSS.SetStudioFaultInjector(nil)

	local writesBeforeVerify = ds:GetWriteCount()
	local okVer, authRec = PSS.VerifyAuthoritativeRecord(pTr)
	check("DS.VerifyReadOnlyNoWrite", okVer == true and authRec ~= nil and authRec.lastTransitionId == "TR_POST_1" and ds:GetWriteCount() == writesBeforeVerify)

	local okSync = PSS.SyncFromAuthoritativeRecord(pTr, authRec)
	check("DS.ReconcileSyncOk", okSync == true and PSS.IsTransitionUnknown(pTr) == false and PSS.GetSessionRevision(pTr) == revBeforePost + 1 and PSS.GetMergeCount(pTr) == 1)

	-- Duplicate transitionId rejected as DefinitiveFailure with isDuplicate=true
	local outDup, _, isDup = PSS.CommitCivilizationTransition(pTr, newCiv, "TR_POST_1", "NewWorld", nil, nil, nil)
	check("DS.DuplicateTransitionRejected", outDup == "DefinitiveFailure" and isDup == true)

	-- 3g. Concurrent transition during SavePlayer -> serialized cleanly (waits / blocked while saveInProgress)
	local pConc = { UserId = 505, Name = "ConcUser" } :: any
	PSS.LoadPlayer(pConc, 0)
	PSS.MarkInitialized(pConc)
	local nestedTransitionOutcome: string? = nil
	ds:SetBeforeTransformHook(function(k)
		if k == "player_505" and nestedTransitionOutcome == nil then
			-- Trigger concurrent CommitCivilizationTransition while SavePlayer holds saveInProgress[505]
			nestedTransitionOutcome = PSS.CommitCivilizationTransition(pConc, newCiv, "TR_CONC", "NewWorld", nil, nil, nil)
		end
	end)
	local okConcSave = PSS.SavePlayer(pConc, false)
	ds:SetBeforeTransformHook(nil)
	check("DS.ConcurrentTransitionBlockedDuringSave", okConcSave == true and nestedTransitionOutcome == "DefinitiveFailure")

	-- 3h. Test session isolation: MarkTestSession prevents overwriting DataStore while allowing lock-only release
	local pTest = { UserId = 506, Name = "TestIsoUser" } :: any
	PSS.LoadPlayer(pTest, 0)
	PSS.MarkInitialized(pTest)
	PSS.SavePlayer(pTest, false)
	local writesBeforeTestSave = ds:GetWriteCount()
	PSS.MarkTestSession(pTest)
	local okTestSave, errTestSave = PSS.SavePlayer(pTest, false)
	check("DS.TestSession.blocksSave", okTestSave == false and errTestSave == "Test oturumu kaydedilmez" and ds:GetWriteCount() == writesBeforeTestSave)
	local okTestExit = PSS.SavePlayer(pTest, true)
	check("DS.TestSession.exitReleasesLockOnly", okTestExit == false and PSS.IsSessionActive(pTest) == false and ds:GetRaw("player_506").sessionId == nil)

	-- =====================================================================
	-- 4. Explicit Known-Bug Tracking Fixture: R1-F01 (deferred to R3.0, NOT silently fixed in R2.3)
	-- =====================================================================
	local pBug = { UserId = 507, Name = "R1F01Tracker" } :: any
	PSS.LoadPlayer(pBug, 0)
	PSS.MarkInitialized(pBug)
	PSS.RecordDuelResult(pBug, "D_R1F01", "Win", "ArmyDuel")
	PSS.RecordArenaResult(pBug, "A_R1F01", "Win")
	PSS.SavePlayer(pBug, false)

	local bugCiv = { worldRunId = "W_Bug", civilizationRunId = "Civ_Bug2", age = 1, resources = { Wood = 0, Stone = 0, Food = 0, Gold = 0, IronOre = 0, Iron = 0 }, workers = {}, lastSavedAt = h.getNow() }
	local bugOutcome = PSS.CommitCivilizationTransition(pBug, bugCiv, "TR_R1F01", "NewWorld", nil, nil, nil)
	local dsProfAfterTr = ds:GetRaw("player_507").persistentProfile
	local ramDuelAfterTr = PSS.GetDuelStats(pBug)
	local ramArenaAfterTr = PSS.GetArenaStats(pBug)
	local r1f01StillPresentInRam = (dsProfAfterTr.duelStats.wins == 1 and dsProfAfterTr.arenaStats.arenaWins == 1)
		and (ramDuelAfterTr.wins == 0 and ramArenaAfterTr.arenaWins == 0 and PSS.HasProcessedDuelId(pBug, "D_R1F01", "ArmyDuel") == false)
	check("KNOWN_BUG_TRACKER.R1_F01_PreservedUntilR30", bugOutcome == "Committed" and r1f01StillPresentInRam == true)
	if r1f01StillPresentInRam then
		print("KNOWN_BUG_FIXTURE [R1-F01]: CONFIRMED UNFIXED (by design in R2.3; DataStore has duelStats.wins=1/arenaWins=1 while RAM projection omits duelStats/arenaStats/recentDuelIds — queued for R3.0)")
	end
end

print(string.format("LUNE_PERSISTENCE_UNIT_TESTS: passed=%d failed=%d", passed, failed))
if failed > 0 then
	process.exit(1)
end
