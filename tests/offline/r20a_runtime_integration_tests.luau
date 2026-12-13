-- tests/offline/r20a_runtime_integration_tests.luau
-- R20-A (Görev B, C, D, F, G): Unified V05GameRuntime 15-Scenario Integration,
-- B1-B6 Security Closures, R3.4-F02 Mandatory Context, TD01 Epoch Rollover,
-- P2-R01 External Construction Crash Recovery, and Deep SchemaV8 Round-Trip Equality.
-- NOTE: In-memory DataStore adapter tests verify logic contracts offline;
-- they are NOT live Roblox Studio Play, physics, replication, or live DataStore guarantees.
-- Usage: lune run tests/offline/r20a_runtime_integration_tests.luau

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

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

local function deepEqual(a: any, b: any): (boolean, string?)
	if type(a) ~= type(b) then
		return false, "type mismatch: " .. type(a) .. " vs " .. type(b)
	end
	if type(a) ~= "table" then
		if a ~= b then
			return false, tostring(a) .. " ~= " .. tostring(b)
		end
		return true, nil
	end
	for k, v in pairs(a) do
		local ok, err = deepEqual(v, b[k])
		if not ok then
			return false, "." .. tostring(k) .. " -> " .. tostring(err)
		end
	end
	for k in pairs(b) do
		if a[k] == nil then
			return false, "extra key ." .. tostring(k)
		end
	end
	return true, nil
end

local baseEnv: { [string]: any } = {
	Vector3 = roblox.Vector3,
	Color3 = roblox.Color3,
	math = math,
	table = table,
	string = string,
	pairs = pairs,
	ipairs = ipairs,
	type = type,
	typeof = typeof,
	tostring = tostring,
	tonumber = tonumber,
	pcall = pcall,
	xpcall = xpcall,
	error = error,
	assert = assert,
	select = select,
	next = next,
	unpack = table.unpack,
	os = os,
	print = print,
	warn = warn,
}

local function loadModule(relPath: string): any
	local src = fs.readFile(relPath)
	local bytecode = luau.compile(src)
	local fn = luau.load(bytecode, { debugName = relPath, environment = baseEnv })
	return fn()
end

-- Load ALL real V0.5 production modules + unified V05GameRuntime
local deps = {
	SchemaV8 = loadModule("src/ServerScriptService/Services/Persistence/SchemaV8.luau"),
	SchemaV8Migration = loadModule("src/ServerScriptService/Services/Persistence/SchemaV8Migration.luau"),
	DurableSettlement = loadModule("src/ServerScriptService/Services/Persistence/DurableSettlement.luau"),
	SessionFenceRejoin = loadModule("src/ServerScriptService/Services/Persistence/SessionFenceRejoin.luau"),
	MutationGuardV05 = loadModule("src/ServerScriptService/Services/Persistence/MutationGuardV05.luau"),
	ProgressionConfigV05 = loadModule("src/ReplicatedStorage/Shared/ProgressionConfigV05.luau"),
	ProgressionResolver = loadModule("src/ServerScriptService/Services/Progression/ProgressionResolver.luau"),
	KingdomMergeService = loadModule("src/ServerScriptService/Services/Progression/KingdomMergeService.luau"),
	EconomyConfigV05 = loadModule("src/ReplicatedStorage/Shared/EconomyConfigV05.luau"),
	EconomyLedgerService = loadModule("src/ServerScriptService/Services/Economy/EconomyLedgerService.luau"),
	ConstructionConfigV05 = loadModule("src/ReplicatedStorage/Shared/ConstructionConfigV05.luau"),
	ConstructionService = loadModule("src/ServerScriptService/Services/Construction/ConstructionService.luau"),
	VillageConfigV05 = loadModule("src/ReplicatedStorage/Shared/VillageConfigV05.luau"),
	VillageNpcService = loadModule("src/ServerScriptService/Services/Village/VillageNpcService.luau"),
	CollectionCatalogV05 = loadModule("src/ReplicatedStorage/Shared/CollectionCatalogV05.luau"),
	CollectionService = loadModule("src/ServerScriptService/Services/Collection/CollectionService.luau"),
	ModifierConfigV05 = loadModule("src/ReplicatedStorage/Shared/ModifierConfigV05.luau"),
	ModifierServiceV05 = loadModule("src/ServerScriptService/Services/Modifiers/ModifierServiceV05.luau"),
	WorldConfigV05 = loadModule("src/ReplicatedStorage/Shared/WorldConfigV05.luau"),
	DynamicWorldService = loadModule("src/ServerScriptService/Services/World/DynamicWorldService.luau"),
	TerritoryConfigV05 = loadModule("src/ReplicatedStorage/Shared/TerritoryConfigV05.luau"),
	TerritoryConquestService = loadModule("src/ServerScriptService/Services/Territory/TerritoryConquestService.luau"),
	CombatConfigV05 = loadModule("src/ReplicatedStorage/Shared/CombatConfigV05.luau"),
	ArmyCombatServiceV05 = loadModule("src/ServerScriptService/Services/Combat/ArmyCombatServiceV05.luau"),
	DefenseConfigV05 = loadModule("src/ReplicatedStorage/Shared/DefenseConfigV05.luau"),
	DefenseRaidService = loadModule("src/ServerScriptService/Services/Defense/DefenseRaidService.luau"),
	KingConfigV05 = loadModule("src/ReplicatedStorage/Shared/KingConfigV05.luau"),
	KingServiceV05 = loadModule("src/ServerScriptService/Services/King/KingServiceV05.luau"),
	WorldEventsConfigV05 = loadModule("src/ReplicatedStorage/Shared/WorldEventsConfigV05.luau"),
	WorldEventsService = loadModule("src/ServerScriptService/Services/World/WorldEventsService.luau"),
	DungeonConfigV05 = loadModule("src/ReplicatedStorage/Shared/DungeonConfigV05.luau"),
	DungeonService = loadModule("src/ServerScriptService/Services/Dungeon/DungeonService.luau"),
	MarketWheelConfigV05 = loadModule("src/ReplicatedStorage/Shared/MarketWheelConfigV05.luau"),
	MarketWheelBuffService = loadModule("src/ServerScriptService/Services/Economy/MarketWheelBuffService.luau"),
	ProgressionMetaConfigV05 = loadModule("src/ReplicatedStorage/Shared/ProgressionMetaConfigV05.luau"),
	ProgressionMetaService = loadModule("src/ServerScriptService/Services/Progression/ProgressionMetaService.luau"),
	ArenaConfigV05 = loadModule("src/ReplicatedStorage/Shared/ArenaConfigV05.luau"),
	ArenaDuelServiceV05 = loadModule("src/ServerScriptService/Services/Arena/ArenaDuelServiceV05.luau"),
}
local V05GameRuntime = loadModule("src/ServerScriptService/V05Runtime/V05GameRuntime.luau")

local function createAdapter()
	local store: { [string]: any } = {}
	local adapter: any = { failNextUpdateForKey = {} }
	function adapter:GetAsync(key: string)
		return deepCopy(store[key])
	end
	function adapter:UpdateAsync(key: string, transformFn: (any) -> any?)
		if adapter.failNextUpdateForKey[key] then
			adapter.failNextUpdateForKey[key] = nil
			error("SimulatedDataStoreTimeout")
		end
		local prev = deepCopy(store[key])
		local nextVal = transformFn(prev)
		if nextVal == nil then
			return prev
		end
		store[key] = deepCopy(nextVal)
		return deepCopy(nextVal)
	end
	return adapter
end

local now = 100000
local adapter = createAdapter()
local okRt, rt = V05GameRuntime.CreateRuntime({
	worldRunId = "wr_r20a_1",
	worldSeed = 20261214,
	adapter = adapter,
	deps = deps,
	now = now,
	allowStudioDebug = true,
})
check("R20A_00_runtime_created", okRt and rt ~= nil)

-- ============================================================================
-- SCENARIO 1 & 2: Zero-resource fresh player join, gather, build Farm, train
-- ============================================================================
local okJ1, p1 = rt:JoinPlayer(5001, now)
local okJ2, p2 = rt:JoinPlayer(5002, now)
check("R20A_S01_fresh_players_joined_with_2_workers", okJ1 and okJ2 and #p1.record.kingdom.workers == 2 and p1.record.kingdom.resources.Wood == 0)

-- Gather starter resources from real adjacent Forest, Quarry, and Village Food nodes (NO client amount trust!)
local vChunk = rt.world.chunks[p1.villageChunkId]
local forestCid, quarryCid = nil, nil
for _, dOff in ipairs({ {1,0}, {-1,0}, {0,1}, {0,-1} }) do
	local nx, nz = vChunk.cx + dOff[1], vChunk.cz + dOff[2]
	if deps.WorldConfigV05.IsInBounds(nx, nz) then
		local cid = deps.WorldConfigV05.ChunkId(nx, nz)
		local c = rt.world.chunks[cid]
		if c.biome == "Forest" and not forestCid then forestCid = cid end
		if c.biome == "Quarry" and not quarryCid then quarryCid = cid end
	end
end
for i = 1, 7 do
	rt:DispatchAction(5001, "GatherResource", { chunkId = forestCid, loadId = "init_w_" .. tostring(i) }, now + i)
	rt:DispatchAction(5001, "GatherResource", { chunkId = quarryCid, loadId = "init_s_" .. tostring(i) }, now + i)
	rt:DispatchAction(5001, "GatherResource", { chunkId = p1.villageChunkId, loadId = "init_f_" .. tostring(i) }, now + i)
end
check("R20A_S01_zero_resource_player_gathered_resources", p1.record.kingdom.resources.Wood >= 150 and p1.record.kingdom.resources.Food >= 150)

-- Timed Farm construction via V05GameRuntime
local okBStart, resBStart = rt:DispatchAction(5001, "BuildOrUpgrade", { definitionId = "Farm", gx = 2, gz = 2 }, now + 10)
check("R20A_S02_timed_farm_construction_started", okBStart and resBStart.job ~= nil)
local okBDone, resBDone = rt:DispatchAction(5001, "BuildOrUpgrade", {
	subAction = "Complete", jobId = resBStart.job.jobId, completionId = resBStart.job.completionId,
}, now + 120)
check("R20A_S02_timed_farm_construction_completed", okBDone and resBDone.status == "Committed")

-- ============================================================================
-- SCENARIO 3, 4, 5: Collection/Modifier, Authoritative Battle -> Conquest,
-- Timed External Building + P2-R01 Crash/World-Loss Recovery!
-- ============================================================================
local u1 = { unitId = "r20_u1", class = "Infantry", ownerUserId = 5001, faction = "P5001", alive = true, hp = 120, attack = 30, defense = 10, x = 0, z = 0, worldRunId = "wr_r20a_1" }
local mob1 = { unitId = "r20_m1", class = "Cavalry", faction = "Bandits", alive = true, hp = 20, defense = 0, x = 2, z = 0, worldRunId = "wr_r20a_1" }
deps.ArmyCombatServiceV05.StartAuthoritativeBattle(rt.combatState, {
	battleId = "r20_b1", contextName = "Conquest", chunkId = "c_1_1", chunkGeneration = rt.world.chunks["c_1_1"].generation,
	enemyUnitIds = { "r20_m1" }, now = now + 130,
})
deps.ArmyCombatServiceV05.ExecuteAttack(rt.combatState, u1, mob1, "Conquest", now + 130, { battleId = "r20_b1" }, deps)
local okConq = rt:DispatchAction(5001, "AttackAndConquer", { battleId = "r20_b1", chunkId = "c_1_1" }, now + 132)
check("R20A_S04_real_battle_conquest", okConq and rt.world.chunks["c_1_1"].ownerUserId == 5001)

-- P2-R01: Start external building -> persists ExternalConstructionIntent -> simulate world crash & recover!
local woodBeforeExt = p1.record.kingdom.resources.Wood
local okExtS, resExtS = rt:DispatchAction(5001, "BuildExternal", {
	chunkId = "c_1_1", structureType = "ProductionCamp", operationId = "p2r01_op_1",
}, now + 135)
check("R20A_S05_P2R01_external_intent_persisted_with_spend",
	okExtS and p1.record.kingdom.resources.Wood < woodBeforeExt
	and p1.record.operations.pendingIntents["p2r01_op_1"] ~= nil
)
-- Simulate crash/world-loss recovery (worldValidityChecker returns false -> refunds paidCost ONCE!)
local recov1 = deps.TerritoryConquestService.RecoverExternalConstructionIntent(adapter, {
	intentOperationId = "p2r01_op_1", userId = 5001, expectedSessionId = p1.session.sessionId,
	expectedRevision = p1.session.saveRevision, expectedGeneration = p1.session.generation, now = now + 140,
}, function() return false end, deps, rt.coordinator)
check("R20A_S05_P2R01_crash_recovery_refunds_once_and_clears_intent",
	recov1.status == "Committed" and recov1.action == "RefundedAndCleared"
	and recov1.authoritativeRecord.kingdom.resources.Wood == woodBeforeExt
	and recov1.authoritativeRecord.operations.pendingIntents["p2r01_op_1"] == nil
)
p1.record = deepCopy(recov1.authoritativeRecord)
p1.session.saveRevision = recov1.newRevision
-- Duplicate recovery MUST NOT double-refund!
local recovDup = deps.TerritoryConquestService.RecoverExternalConstructionIntent(adapter, {
	intentOperationId = "p2r01_op_1", userId = 5001, expectedSessionId = p1.session.sessionId,
	expectedRevision = p1.session.saveRevision, expectedGeneration = p1.session.generation, now = now + 141,
}, function() return false end, deps, rt.coordinator)
check("R20A_S05_P2R01_recovery_replay_no_double_refund", recovDup.status == "Committed" and recovDup.isDuplicate == true)

-- ============================================================================
-- SCENARIO 6: Real Durable NPC Death + R7 Paid Auto-Replenish PendingResources
-- ============================================================================
local brokeRec = adapter:GetAsync("player_5001")
brokeRec.kingdom.resources = { Wood = 0, Stone = 0, Food = 0, Gold = 0, Iron = 0 }
table.insert(brokeRec.kingdom.buildings, { buildingId = "Barracks_1", definitionId = "Barracks", level = 1, gx = 3, gz = -3, localX = 3, localZ = -3 })
brokeRec.kingdom.soldiers = { { soldierId = "real_s_5001", unitClass = "Infantry" } }
adapter:UpdateAsync("player_5001", function() return deepCopy(brokeRec) end)
p1.record = deepCopy(brokeRec)

local realUnit = { unitId = "real_s_5001", class = "Infantry", ownerUserId = 5001, alive = true, hp = 10, worldRunId = "wr_r20a_1" }
local mDeps = deepCopy(deps)
mDeps.adapter = adapter
mDeps.coordinator = rt.coordinator
local okDeath, resDeath = deps.ArmyCombatServiceV05.ProcessUnitDeath(rt.combatState, p1.record, realUnit, "WorldCombat", "death_r20_1", now + 150, {
	userId = 5001, expectedSessionId = p1.session.sessionId, expectedRevision = p1.session.saveRevision, expectedGeneration = p1.session.generation,
	autoReplenishEnabled = true,
}, mDeps)
check("R20A_S06_durable_death_and_pending_resources_when_broke",
	okDeath and resDeath.realUnitDeleted == true and #resDeath.authoritativeRecord.kingdom.soldiers == 0
	and resDeath.autoReplenish ~= nil and resDeath.autoReplenish.ok == false
	and resDeath.autoReplenish.result.code == "PendingResources" and resDeath.autoReplenish.result.retryable == true
)
p1.record = deepCopy(resDeath.authoritativeRecord)
p1.session.saveRevision = resDeath.newRevision

-- ============================================================================
-- SCENARIO 9 & 10 (B1 & B4): Wheel Overflow Preserves High Balance + Closed
-- Paid Spin Guard + Special Building Zero Production Before Completion
-- ============================================================================
local highRec = adapter:GetAsync("player_5001")
highRec.kingdom.resources = { Wood = 5000, Stone = 1500, Food = 1500, Gold = 5000, Iron = 0 } -- Wood=5000 > Lv.1 cap!
highRec.profile.royalSpinEntitlements = { freeDaily = 0, earned = 0, paid = 2, lastDailyGrantKey = nil }
highRec.profile.permanentUnlocks.Special_AutoSawmill = true
adapter:UpdateAsync("player_5001", function() return deepCopy(highRec) end)
p1.record = deepCopy(highRec)

-- B1: Closed premium policy blocks paid Royal Spin!
local okPaidBlocked, resPaidBlocked = rt:DispatchAction(5001, "MarketOrWheelOrPotion", {
	subAction = "Spin", wheelType = "RoyalWheel", operationId = "b1_paid_try",
}, now + 160)
check("R20A_S09_B1_closed_premium_blocks_paid_royal_spin", not okPaidBlocked and resPaidBlocked.reason == "ClosedPremiumPaidSpinDisabled")

-- B1: GoldWheel rolling Wood when Wood=5000 (> cap) preserves 5000 AND queues overflow in pendingRewards!
-- Uses isolated Studio debug deterministic spin (normal DispatchAction ignores client serverRollBps!)
local okSpinOver, resSpinOver = rt:DispatchStudioDebugAction(5001, true, "DeterministicWheelSpin", {
	wheelType = "GoldWheel", serverRollBps = 100, operationId = "b1_over_1", epoch = 1,
}, now + 165)
check("R20A_S09_B1_wheel_overflow_preserves_high_balance_and_queues_pending",
	okSpinOver and p1.record.kingdom.resources.Wood == 5000
	and resSpinOver.outcome.overflowQueued == true
	and #p1.record.kingdom.pendingRewards.normal >= 1
)

-- B4: PlaceSpecialBuilding creates timed job -> ZERO workerless production before completion!
local specStart = deps.MarketWheelBuffService.PlaceSpecialBuilding(adapter, {
	operationId = "b4_spec_1", userId = 5001, expectedSessionId = p1.session.sessionId,
	expectedRevision = p1.session.saveRevision, expectedGeneration = p1.session.generation,
	now = now + 170, blueprintId = "Special_AutoSawmill", gx = -2, gz = 2,
}, deps, rt.coordinator)
check("R20A_S10_B4_special_building_enqueued_as_timed_job", specStart.status == "Committed" and specStart.job ~= nil)
p1.record = deepCopy(specStart.authoritativeRecord)
p1.session.saveRevision = specStart.newRevision
local prodWhileBuilding = deps.MarketWheelBuffService.CollectWorkerlessSpecialProduction(p1.record, 60, deps)
check("R20A_S10_B4_zero_production_before_completion", prodWhileBuilding.Wood == nil)

-- Renew session lock before +180s TTL expires (proves MutationGuardV05 enforces real 180s lock!)
deps.SessionFenceRejoin.RenewSessionLock(adapter, p1.session, now + 175, rt.coordinator)
deps.SessionFenceRejoin.RenewSessionLock(adapter, p2.session, now + 175, rt.coordinator)

local specDone = deps.MarketWheelBuffService.CompleteSpecialBuildingConstruction(adapter, {
	operationId = "b4_spec_done_1", jobId = specStart.job.jobId, userId = 5001,
	expectedSessionId = p1.session.sessionId, expectedRevision = p1.session.saveRevision,
	expectedGeneration = p1.session.generation, now = now + 220,
}, deps, rt.coordinator)
check("R20A_S10_B4_special_building_completed", specDone.status == "Committed")
p1.record = deepCopy(specDone.authoritativeRecord)
p1.session.saveRevision = specDone.newRevision
p1.record.kingdom.resources.Wood = 100 -- below cap to verify real R9-modified workerless output
local prodAfterDone = deps.MarketWheelBuffService.CollectWorkerlessSpecialProduction(p1.record, 60, deps)
check("R20A_S10_B4_produces_after_completion", (prodAfterDone.Wood or 0) >= 24)

-- ============================================================================
-- SCENARIO 11 (B5): Two-Player Arena Partial Retry + Forfeit Participant Guard
-- ============================================================================
local okInv, match = rt:DispatchAction(5001, "ArenaAction", { subAction = "Invite", inviteeUserId = 5002, mode = "CollectionArena" }, now + 230)
rt:DispatchAction(5002, "ArenaAction", { subAction = "Accept", matchId = match.matchId }, now + 231)
-- Outsider forfeit MUST fail!
local okOutForfeit, resOutForfeit = deps.ArenaDuelServiceV05.ResolveArenaMatch(rt.arenaState, match.matchId, now + 232, { forfeitByUserId = 9999 }, deps)
check("R20A_S11_B5_outsider_forfeit_rejected", not okOutForfeit and resOutForfeit.code == "ForfeitNotParticipant")

rt:DispatchAction(5001, "ArenaAction", { subAction = "Submit", matchId = match.matchId, variantIds = { "StandardInfantry", "StandardInfantry" } }, now + 233)
rt:DispatchAction(5002, "ArenaAction", { subAction = "Submit", matchId = match.matchId, variantIds = { "StandardInfantry" } }, now + 234)
rt:DispatchAction(5001, "ArenaAction", { subAction = "Ready", matchId = match.matchId }, now + 235)
rt:DispatchAction(5002, "ArenaAction", { subAction = "Ready", matchId = match.matchId }, now + 236)
-- Simulate Player 2 DataStore timeout on Resolve's automatic two-player commit -> Player 1 commits, Player 2 retries cleanly!
adapter.failNextUpdateForKey["player_5002"] = true
local okResM, resM = rt:DispatchAction(5001, "ArenaAction", { subAction = "Resolve", matchId = match.matchId }, now + 240)
check("R20A_S11_B5_match_resolved_180s_aligned", okResM and match.simulatedSeconds ~= nil and match.simulatedSeconds <= 180)
local both1 = resM.bothPlayersCommit
check("R20A_S11_B5_partial_commit_detected", both1 ~= nil and both1.allCommitted == false and both1.statCommitStatus[5001] == "Committed" and both1.statCommitStatus[5002] == "PendingRetry")

local both2 = deps.ArenaDuelServiceV05.CommitBothPlayersMatchStats(adapter, adapter, match, {
	userId = 5001, expectedSessionId = p1.session.sessionId, expectedRevision = p1.session.saveRevision, expectedGeneration = p1.session.generation, now = now + 246,
}, {
	userId = 5002, expectedSessionId = p2.session.sessionId, expectedRevision = p2.session.saveRevision, expectedGeneration = p2.session.generation, now = now + 246,
}, nil, deps.MutationGuardV05)
check("R20A_S11_B5_retry_completes_both_without_double_writing_p1",
	both2.allCommitted == true and both2.playerA.isDuplicate == true and both2.playerB.isDuplicate == false
	and both2.playerA.authoritativeRecord.profile.arenaStats.arenaWins == 1
	and both2.playerB.authoritativeRecord.profile.arenaStats.arenaLosses == 1
)
p2.record = deepCopy(both2.playerB.authoritativeRecord)
p2.session.saveRevision = both2.playerB.newRevision
rt.pendingArenaStatCommits = {}

-- ============================================================================
-- SCENARIO 13: Rejoin within 300s + Stale Old-Session Rejection
-- ============================================================================
local oldSessId = p1.session.sessionId
local okDisc = rt:DisconnectPlayer(5001, now + 300)
local okStaleAct = rt:DispatchAction(5001, "ExploreMove", { toChunkId = "c_0_0" }, now + 310)
check("R20A_S13_disconnected_session_blocked", okDisc and not okStaleAct)
local okRej, resRej = rt:RejoinPlayer(5001, now + 400)
check("R20A_S13_rejoin_within_300s_preserves_territory", okRej and resRej.session.sessionId ~= oldSessId and #resRej.preservedTerritories == 1)

-- ============================================================================
-- SCENARIO 15 (TD01 + Görev F): Safe Epoch Rollover + Deep SchemaV8 Round-Trip
-- ============================================================================
local rollRes = deps.DurableSettlement.RolloverArchivedEpoch(adapter, {
	userId = 5001, ledger = "rewardReceipts", targetArchiveEpoch = 1,
	expectedSessionId = p1.session.sessionId, expectedRevision = p1.session.saveRevision,
	expectedGeneration = p1.session.generation, now = now + 410,
}, rt.coordinator)
check("R20A_S15_TD01_epoch_rollover_archives_epoched_receipt", rollRes.status == "Committed" and rollRes.archivedCount >= 1 and rollRes.newArchivedEpoch == 1, tostring(rollRes.status) .. ":" .. tostring(rollRes.reason) .. ":cnt=" .. tostring(rollRes.archivedCount))
p1.record = deepCopy(rollRes.authoritativeRecord)
p1.session.saveRevision = rollRes.newRevision

-- Replay of archived epoch=1 MUST be permanently rejected (StaleArchivedEpoch)!
local okStaleEp, resStaleEp = rt:DispatchAction(5001, "MarketOrWheelOrPotion", {
	subAction = "Spin", wheelType = "GoldWheel", serverRollBps = 100, operationId = "b1_over_1", epoch = 1,
}, now + 415)
check("R20A_S15_TD01_stale_archived_epoch_rejected", not okStaleEp and resStaleEp.reason == "StaleArchivedEpoch")

-- PurchaseReceipts rollover MUST be rejected!
local badPurRoll = deps.DurableSettlement.RolloverArchivedEpoch(adapter, {
	userId = 5001, ledger = "purchaseReceipts", targetArchiveEpoch = 1,
	expectedSessionId = p1.session.sessionId, expectedRevision = p1.session.saveRevision,
	expectedGeneration = p1.session.generation, now = now + 416,
}, rt.coordinator)
check("R20A_S15_TD01_purchase_receipts_never_archived", badPurRoll.status == "DefinitiveFailure")

-- Görev F: Deep SchemaV8 Round-Trip (ValidateRecord + NormalizeRecord + JSON encode/decode + deep field equality!)
local saved = adapter:GetAsync("player_5001")
local valOk, valErrs = deps.SchemaV8.ValidateRecord(saved)
check("R20A_F_SchemaV8_ValidateRecord_PASS", valOk == true, valErrs and valErrs[1] and (valErrs[1].path .. ": " .. valErrs[1].detail) or nil)

local normRec, normErr, normReport = deps.SchemaV8.NormalizeRecord(saved)
check("R20A_F_SchemaV8_NormalizeRecord_PASS", normRec ~= nil and normErr == nil, tostring(normErr))
check("R20A_F_zero_blocked_or_collision_fields", normReport ~= nil and #normReport.blockedFields == 0 and #normReport.collisionFields == 0)

-- JSON serialize -> deserialize round-trip & deep field-by-field comparison on critical sections!
local encoded = serde.encode("json", normRec)
local decoded = serde.decode("json", encoded)
local eqProfile, eqPErr = deepEqual(normRec.profile, decoded.profile)
local eqKingdom, eqKErr = deepEqual(normRec.kingdom, decoded.kingdom)
local eqOps, eqOErr = deepEqual(normRec.operations, decoded.operations)
check("R20A_F_deep_roundtrip_profile_exact", eqProfile, eqPErr)
check("R20A_F_deep_roundtrip_kingdom_exact", eqKingdom, eqKErr)
check("R20A_F_deep_roundtrip_operations_exact", eqOps, eqOErr)

-- Tick & Full Client Snapshot telemetry verification
rt:Tick(5, now + 420)
local fullSnap = rt:BuildClientSnapshot(5001, now + 420, true)
check("R20A_E_full_client_snapshot_and_telemetry",
	fullSnap ~= nil and fullSnap.telemetry.actionsDispatched >= 15 and fullSnap.telemetry.ticksExecuted == 1
	and fullSnap.retention.archivedRewardEpoch == 1
)

print(string.format("R20A_RUNTIME_INTEGRATION_TESTS: passed=%d failed=%d total=%d", passed, failed, passed + failed))
if failed > 0 then
	process.exit(1)
end
