-- tests/offline/r5_economy_offline_tests.luau
-- R5 (A09–A13 + Task G1/G2/G3 + Task H Deterministic Economy Simulation + Task I):
-- Offline contract, security & balance-reachability tests loading real production modules:
--   - EconomyConfigV05, EconomyLedgerService, EconomyV05PanelHelper
--   - DurableSettlement (R5 Task D storage-cap overflow & Shard claim cap)
--   - KingdomMergeService (R5 Task G1/G2/G3 security fixes)
--   - ProgressionConfigV05, ProgressionResolver, SchemaV8
-- NOTE: In-memory DataStore adapter tests verify contracts offline; they are NOT a live Roblox DataStore guarantee.
-- Usage: lune run tests/offline/r5_economy_offline_tests.luau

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
}

local function loadModule(path: string): any
	local src = fs.readFile(path)
	local fn = luau.load(src, { debugName = path, environment = baseEnv })
	return fn()
end

-- Load real production modules
local EconomyConfigV05 = loadModule("src/ReplicatedStorage/Shared/EconomyConfigV05.luau")
local EconomyLedgerService = loadModule("src/ServerScriptService/Services/Economy/EconomyLedgerService.luau")
local EconomyV05PanelHelper = loadModule("src/StarterPlayer/StarterPlayerScripts/HUD/EconomyV05PanelHelper.luau")
local ProgressionConfigV05 = loadModule("src/ReplicatedStorage/Shared/ProgressionConfigV05.luau")
local ProgressionResolver = loadModule("src/ServerScriptService/Services/Progression/ProgressionResolver.luau")
local KingdomMergeService = loadModule("src/ServerScriptService/Services/Progression/KingdomMergeService.luau")
local SchemaV8 = loadModule("src/ServerScriptService/Services/Persistence/SchemaV8.luau")
local DurableSettlement = loadModule("src/ServerScriptService/Services/Persistence/DurableSettlement.luau")

local deps = {
	EconomyConfigV05 = EconomyConfigV05,
	EconomyLedgerService = EconomyLedgerService,
	ProgressionConfigV05 = ProgressionConfigV05,
	ProgressionResolver = ProgressionResolver,
	DurableSettlement = DurableSettlement,
}

local function createAdapter(initial: { [string]: any }?)
	local store: { [string]: any } = deepCopy(initial or {})
	local adapter: any = {
		failNextUpdate = false,
		failAfterWrite = false,
		updateCalls = 0,
	}
	function adapter:GetAsync(key: string)
		return deepCopy(store[key])
	end
	function adapter:UpdateAsync(key: string, transform: (any) -> any?)
		adapter.updateCalls += 1
		if adapter.failNextUpdate then
			adapter.failNextUpdate = false
			error("InjectedPreWriteTimeout")
		end
		local res = transform(deepCopy(store[key]))
		if res ~= nil then
			store[key] = deepCopy(res)
		end
		if adapter.failAfterWrite then
			adapter.failAfterWrite = false
			error("InjectedPostWriteTimeout")
		end
		return deepCopy(store[key])
	end
	function adapter:Peek(key: string)
		return deepCopy(store[key])
	end
	return adapter
end

local function makeV8Player(userId: number, sessionId: string, now: number): any
	local rec = SchemaV8.CreateDefaultRecord({ kingdomId = "K_" .. tostring(userId) })
	rec.profile.mergeCount = 0
	rec.profile.shards = 100
	rec.profile.legacyEntitlements = { ironAccessFromAge3 = false }
	rec.kingdom.generation = 1
	rec.kingdom.keepLevel = 1
	rec.kingdom.resources = { Wood = 200, Stone = 200, Food = 200, Gold = 200, Iron = 0 }
	rec.kingdom.buildings = {
		{ buildingId = "Keep_1", definitionId = "Keep", level = 1, localX = 0, localZ = 0 },
	}
	rec.kingdom.skillTree = {}
	rec.kingdom.activeBuffs = {
		{ buffId = "DoubleGather", remainingOnlineSeconds = 600 },
	}
	rec.kingdom.lastAccountedAt = now - 3600
	rec.kingdom.offlineSnapshot = {
		villageRatesPerMin = { Wood = 16, Stone = 14, Food = 18, Gold = 12, Iron = 8 },
		externalCampRatesPerMin = { Wood = 50, Gold = 40 },
		kingAuraMult = 1.25,
		citadelBonusMult = 1.15,
	}
	rec.operations.saveRevision = 5
	rec.operations.sessionFence = {
		sessionId = sessionId,
		serverWorldRunId = "srv_r5",
		sessionLockExpiresAt = now + 180,
	}
	return rec
end

-- ============================================================================
-- 1. Provisional Config Guardrails & A09 (6 Resources, IronOre Blocked, Atomic Spend & Exchange)
-- ============================================================================
check("U04_U06_provisional_true", EconomyConfigV05.PROVISIONAL_UNAPPROVED == true)
check("U04_U06_prod_disabled", EconomyConfigV05.ENABLED_IN_PRODUCTION == false)

do
	local now = 10000
	local rec = makeV8Player(501, "sess_501", now)

	-- Shard stored ONLY in profile.shards, NOT in kingdom.resources
	check("A09_shard_isolated_in_profile", EconomyLedgerService.GetBalance(rec, "Shard") == 100 and rec.kingdom.resources.Shard == nil)
	check("A09_ironore_forbidden", not EconomyLedgerService.IsValidResource("IronOre"))

	-- Iron blocked at M0 without legacy entitlement; allowed with legacy Age 3 entitlement OR M1
	local okIronM0 = EconomyLedgerService.CanAccessResource(rec, "Iron", deps)
	check("A09_iron_blocked_M0", okIronM0 == false)
	rec.profile.legacyEntitlements.ironAccessFromAge3 = true
	check("A09_iron_allowed_legacy_age3", EconomyLedgerService.CanAccessResource(rec, "Iron", deps) == true)
	rec.profile.legacyEntitlements.ironAccessFromAge3 = false
	rec.profile.mergeCount = 1
	check("A09_iron_allowed_M1", EconomyLedgerService.CanAccessResource(rec, "Iron", deps) == true)
	rec.profile.mergeCount = 0

	-- Invalid amounts & forbidden IronOre rejected
	local okNaN = EconomyLedgerService.TrySpend(rec, { Wood = 0 / 0 }, EconomyConfigV05)
	local okInf = EconomyLedgerService.TrySpend(rec, { Wood = math.huge }, EconomyConfigV05)
	local okNeg = EconomyLedgerService.TrySpend(rec, { Wood = -10 }, EconomyConfigV05)
	local okOre = EconomyLedgerService.TrySpend(rec, { IronOre = 5 }, EconomyConfigV05)
	local okUnk = EconomyLedgerService.TrySpend(rec, { Crystal = 1 }, EconomyConfigV05)
	check("A09_invalid_amounts_and_ironore_rejected", not okNaN and not okInf and not okNeg and not okOre and not okUnk)

	-- Atomic multi-resource spend failure leaves ALL balances completely untouched!
	local okPartialFail, failErr = EconomyLedgerService.TrySpend(rec, { Wood = 100, Stone = 100, Gold = 9999 }, EconomyConfigV05)
	check("A09_atomic_multi_spend_fail_zero_deduction",
		not okPartialFail
		and string.find(tostring(failErr), "InsufficientResource") ~= nil
		and rec.kingdom.resources.Wood == 200
		and rec.kingdom.resources.Stone == 200
		and rec.kingdom.resources.Gold == 200
	)

	-- Valid multi-resource spend (normal + Shard) succeeds atomically & RAM dedup prevents double charge
	local dedup = {}
	local okSpend1, _, isDup1 = EconomyLedgerService.TrySpend(rec, { Wood = 50, Shard = 25 }, EconomyConfigV05, { operationId = "sp_1", ramDedupSet = dedup })
	local okSpend2, _, isDup2 = EconomyLedgerService.TrySpend(rec, { Wood = 50, Shard = 25 }, EconomyConfigV05, { operationId = "sp_1", ramDedupSet = dedup })
	check("A09_atomic_spend_and_dedup", okSpend1 and not isDup1 and okSpend2 and isDup2 and rec.kingdom.resources.Wood == 150 and rec.profile.shards == 75)

	-- Durable R17 Atomic Exchange (CommitAtomicExchange)
	local adapter = createAdapter({ ["player_501"] = rec })
	local coord = DurableSettlement.CreateCoordinator()
	local badEpoch = EconomyLedgerService.CommitAtomicExchange(adapter, {
		operationId = "ex_bad_epoch",
		userId = 501,
		expectedSessionId = "sess_501",
		expectedRevision = 5,
		expectedGeneration = 1,
		now = now,
		priceEpoch = 11,
		expectedPriceEpoch = 10,
		giveCost = { Wood = 50 },
		receiveGrant = { Gold = 40 },
	}, deps, coord)
	check("A09_R17_exchange_epoch_mismatch_rejected", badEpoch.status == "DefinitiveFailure" and string.find(tostring(badEpoch.reason), "PriceEpochChanged") ~= nil)

	local okEx = EconomyLedgerService.CommitAtomicExchange(adapter, {
		operationId = "ex_1",
		userId = 501,
		expectedSessionId = "sess_501",
		expectedRevision = 5,
		expectedGeneration = 1,
		now = now,
		priceEpoch = 10,
		expectedPriceEpoch = 10,
		giveCost = { Wood = 50 },
		receiveGrant = { Gold = 40 },
	}, deps, coord)
	local dupEx = EconomyLedgerService.CommitAtomicExchange(adapter, {
		operationId = "ex_1",
		userId = 501,
		expectedSessionId = "sess_501",
		expectedRevision = 5,
		expectedGeneration = 1,
		now = now + 1,
		priceEpoch = 10,
		expectedPriceEpoch = 10,
		giveCost = { Wood = 50 },
		receiveGrant = { Gold = 40 },
	}, deps, coord)
	local afterEx = adapter:Peek("player_501")
	check("A09_R17_exchange_atomic_and_idempotent",
		okEx.status == "Committed"
		and dupEx.status == "Committed" and dupEx.isDuplicate == true
		and afterEx.kingdom.resources.Wood == 100
		and afterEx.kingdom.resources.Gold == 240
	)
end

-- ============================================================================
-- 2. A10: Per-Resource Storage Cap (incl. Gold & Shard), Overflow & Pending Claim
-- ============================================================================
do
	local now = 12000
	local rec = makeV8Player(502, "sess_502", now)
	-- Lv.1 caps: Wood/Stone/Food = 800, Gold = 4000, Iron = 400, Shard = 550
	local caps = EconomyLedgerService.GetAllCapacities(rec, deps)
	check("A10_all_6_resources_have_caps",
		caps.Wood == 800 and caps.Stone == 800 and caps.Food == 800
		and caps.Gold == 4000 and caps.Iron == 400 and caps.Shard == 550
	)

	-- Normal production overflow is LOST (zero pending rewards created, zero DS writes!)
	rec.kingdom.resources.Wood = 750
	local prodRes = EconomyLedgerService.GrantProduction(rec, "Wood", 120, deps)
	check("A10_normal_prod_overflow_lost_no_pending",
		prodRes.ok == true
		and prodRes.accepted == 50
		and prodRes.overflowLost == 70
		and rec.kingdom.resources.Wood == 800
		and #rec.kingdom.pendingRewards.normal == 0
	)
	-- Shard rejected in normal production
	local shardProd = EconomyLedgerService.GrantProduction(rec, "Shard", 10, deps)
	check("A10_shard_rejected_in_normal_prod", shardProd.ok == false)

	-- U04 capacity reduction policy: high balance (> cap) is NOT clipped; new normal gain = 0; spending allowed!
	rec.kingdom.resources.Wood = 1200 -- exceeds cap 800
	local overProd = EconomyLedgerService.GrantProduction(rec, "Wood", 50, deps)
	check("A10_cap_reduction_preserves_high_bal_blocks_new_gain", overProd.accepted == 0 and overProd.overflowLost == 50 and rec.kingdom.resources.Wood == 1200)
	local okSpendOver = EconomyLedgerService.TrySpend(rec, { Wood = 100 }, EconomyConfigV05)
	check("A10_cap_reduction_allows_spending", okSpendOver == true and rec.kingdom.resources.Wood == 1100)

	-- Special reward splits direct + overflow atomically into pendingRewards (incl. Gold & Shard!)
	rec.kingdom.resources.Wood = 700 -- 100 free
	rec.kingdom.resources.Gold = 3900 -- 100 free
	rec.profile.shards = 500 -- 50 free (cap 550)
	local adapter = createAdapter({ ["player_502"] = rec })
	local coord = DurableSettlement.CreateCoordinator()

	local rewRes = EconomyLedgerService.GrantReward(adapter, {
		operationId = "boss_rew_1",
		userId = 502,
		source = "WorldBoss",
		expectedSessionId = "sess_502",
		expectedRevision = 5,
		expectedGeneration = 1,
		now = now,
		rewardId = "rew_boss_overflow_1",
		immutableOutcome = {
			resources = { Wood = 250, Gold = 300 },
			shards = 120,
		},
	}, deps, coord)
	check("A10_special_reward_atomic_split_committed", rewRes.status == "Committed" and rewRes.isDuplicate == false)
	local afterRew = adapter:Peek("player_502")
	check("A10_direct_portion_filled_to_cap",
		afterRew.kingdom.resources.Wood == 800
		and afterRew.kingdom.resources.Gold == 4000
		and afterRew.profile.shards == 550
	)
	check("A10_overflow_placed_in_pending_mixed_SplitOnMerge",
		#afterRew.kingdom.pendingRewards.normal == 1
		and afterRew.kingdom.pendingRewards.normal[1].rewardId == "rew_boss_overflow_1"
		and afterRew.kingdom.pendingRewards.normal[1].mergePolicy == "SplitOnMerge"
		and afterRew.kingdom.pendingRewards.normal[1].remaining.resources.Wood == 150
		and afterRew.kingdom.pendingRewards.normal[1].remaining.resources.Gold == 200
		and afterRew.kingdom.pendingRewards.normal[1].remaining.shards == 70
	)

	-- Shard capacity CANNOT be bypassed on ClaimPending! (currently at 550/550 Shard -> explicit claim rejected!)
	local bypassShard = EconomyLedgerService.ClaimPending(adapter, {
		operationId = "claim_shard_bypass",
		userId = 502,
		expectedSessionId = "sess_502",
		expectedRevision = 6,
		expectedGeneration = 1,
		now = now + 5,
		rewardId = "rew_boss_overflow_1",
		deliverItems = { shards = 20 },
		clampToStorageCap = false,
	}, deps, coord)
	check("A10_shard_cap_cannot_be_bypassed_on_claim", bypassShard.status == "DefinitiveFailure" and string.find(tostring(bypassShard.reason), "StorageCapExceeded: Shard") ~= nil)

	-- Spend 30 Shards & 100 Wood via atomic spend -> partial claim delivers EXACTLY 30 Shards & 100 Wood!
	local spRes = EconomyLedgerService.CommitAtomicSpend(adapter, {
		operationId = "spend_make_room",
		userId = 502,
		expectedSessionId = "sess_502",
		expectedRevision = 6,
		expectedGeneration = 1,
		now = now + 6,
		cost = { Wood = 100, Shard = 30 },
	}, deps, coord)
	check("A10_atomic_spend_before_claim", spRes.status == "Committed")

	local partialClaim = EconomyLedgerService.ClaimPending(adapter, {
		operationId = "claim_partial_1",
		userId = 502,
		expectedSessionId = "sess_502",
		expectedRevision = 7,
		expectedGeneration = 1,
		now = now + 7,
		rewardId = "rew_boss_overflow_1",
		clampToStorageCap = true,
	}, deps, coord)
	local dupClaim = EconomyLedgerService.ClaimPending(adapter, {
		operationId = "claim_partial_1",
		userId = 502,
		expectedSessionId = "sess_502",
		expectedRevision = 8,
		expectedGeneration = 1,
		now = now + 8,
		rewardId = "rew_boss_overflow_1",
		clampToStorageCap = true,
	}, deps, coord)
	local afterClaim = adapter:Peek("player_502")
	check("A10_partial_claim_clamped_to_real_cap_and_idempotent",
		partialClaim.status == "Committed"
		and dupClaim.status == "Committed" and dupClaim.isDuplicate == true
		and afterClaim.kingdom.resources.Wood == 800
		and afterClaim.profile.shards == 550
		and afterClaim.kingdom.pendingRewards.normal[1].remaining.resources.Wood == 50
		and afterClaim.kingdom.pendingRewards.normal[1].remaining.shards == 40
	)

	-- 50 normal quota enforcement (no eviction) + ProtectedMigrationCompensation exempt + PaidEntitlement separate channel
	local fullRec = adapter:Peek("player_502")
	for i = 2, 50 do
		table.insert(fullRec.kingdom.pendingRewards.normal, {
			rewardId = "fill_norm_" .. tostring(i),
			source = "Quest",
			category = "NormalResource",
			protected = false,
			mergePolicy = "ResetOnMerge",
			items = { resources = { Wood = 10 } },
			remaining = { resources = { Wood = 10 } },
			deliveryState = "Unclaimed",
			createdAt = now,
		})
	end
	local adapterFull = createAdapter({ ["player_502"] = fullRec })
	local coordFull = DurableSettlement.CreateCoordinator()
	local q51 = EconomyLedgerService.GrantReward(adapterFull, {
		operationId = "rew_51_blocked",
		userId = 502,
		source = "Quest",
		expectedSessionId = "sess_502",
		expectedRevision = 8,
		expectedGeneration = 1,
		now = now + 10,
		rewardId = "rew_51",
		immutableOutcome = { resources = { Wood = 50 } },
	}, deps, coordFull)
	check("A10_50_quota_full_blocks_new_normal_no_eviction", q51.status == "DefinitiveFailure" and string.find(tostring(q51.reason), "PendingRewardQuotaFull") ~= nil and #adapterFull:Peek("player_502").kingdom.pendingRewards.normal == 50)

	local migComp = EconomyLedgerService.GrantReward(adapterFull, {
		operationId = "rew_mig_exempt",
		userId = 502,
		source = "Migration",
		expectedSessionId = "sess_502",
		expectedRevision = 8,
		expectedGeneration = 1,
		now = now + 11,
		rewardId = "rew_mig_1",
		category = "ProtectedMigrationCompensation",
		immutableOutcome = { resources = { Wood = 50 } },
	}, deps, coordFull)
	check("A10_migration_comp_exempt_from_50_quota", migComp.status == "Committed")

	local paidRew = EconomyLedgerService.GrantReward(adapterFull, {
		operationId = "rew_paid_sep",
		userId = 502,
		source = "DevProduct",
		expectedSessionId = "sess_502",
		expectedRevision = 9,
		expectedGeneration = 1,
		now = now + 12,
		rewardId = "rew_paid_1",
		category = "PaidEntitlement",
		immutableOutcome = { shards = 50 },
	}, deps, coordFull)
	check("A10_paid_entitlement_separate_channel", paidRew.status == "Committed" and #adapterFull:Peek("player_502").kingdom.pendingRewards.paid == 1)
end

-- ============================================================================
-- 3. A11 & A12: Offline Production (4h/50% -> 8h/75%), Duplicate Guard, Food Penalty & Bonus Filters
-- ============================================================================
do
	local now = 50000
	local rec = makeV8Player(503, "sess_503", now)
	rec.kingdom.lastAccountedAt = now - (10 * 3600) -- 10h elapsed -> capped at 4h base!
	rec.kingdom.resources = { Wood = 0, Stone = 0, Food = 50, Gold = 0, Iron = 0 }

	-- Base 4h / 50% offline: Wood = 16/min * 240min * 0.5 = 1920 -> capped at 800 (overflowLost = 1120)
	-- Gold = 12/min * 240min * 0.5 = 1440 (cap 4000 -> accepted 1440)
	-- Iron locked at M0 -> 0; ExternalCamp, TimedPotion, KingAura, Citadel EXCLUDED!
	local offBase = EconomyLedgerService.ComputeOfflineProduction(rec, now, deps)
	check("A11_base_4h_cap_50pct_eff", offBase.elapsedSeconds == 14400 and offBase.efficiency == 0.50)
	check("A11_wood_capped_overflow_lost", offBase.accepted.Wood == 800 and offBase.overflowLost.Wood == 1120)
	check("A11_gold_included_iron_locked_shard_excluded", offBase.accepted.Gold == 1440 and offBase.accepted.Iron == 0 and offBase.accepted.Shard == nil)
	check("A12_excluded_sources_recorded", #offBase.excludedSources == 4)

	-- Skill Tree: 8h cap & 75% efficiency + verified Economic Game Pass (1.5x) + Iron unlocked at M1
	rec.profile.mergeCount = 1
	rec.kingdom.keepLevel = 10
	rec.kingdom.skillTree = { OfflineCap = 4, OfflineEfficiency = 5 }
	local offMax = EconomyLedgerService.ComputeOfflineProduction(rec, now, deps, {
		verifiedGamePasses = { EconomicProductionPass = true },
		gamePassEconomyMult = 1.5,
	})
	check("A11_skill_8h_cap_75pct_eff", offMax.elapsedSeconds == 28800 and offMax.efficiency == 0.75 and offMax.appliedGamePassMult == 1.5)
	check("A11_iron_produced_at_M1", offMax.accepted.Iron > 0)

	-- Atomic CommitOfflineProduction: updates lastAccountedAt, leaves activeBuffs.remainingOnlineSeconds untouched, NEVER double-grants!
	local adapter = createAdapter({ ["player_503"] = rec })
	local coord = DurableSettlement.CreateCoordinator()
	local c1 = EconomyLedgerService.CommitOfflineProduction(adapter, {
		operationId = "off_commit_1",
		userId = 503,
		expectedSessionId = "sess_503",
		expectedRevision = 5,
		expectedGeneration = 1,
		now = now,
	}, deps, coord)
	-- Rejoin / retry with NEW operationId at same timestamp -> zero gain!
	local c2 = EconomyLedgerService.CommitOfflineProduction(adapter, {
		operationId = "off_commit_rejoin_dup",
		userId = 503,
		expectedSessionId = "sess_503",
		expectedRevision = 6,
		expectedGeneration = 1,
		now = now,
	}, deps, coord)
	local afterOff = adapter:Peek("player_503")
	check("A11_offline_commit_no_double_reward",
		c1.status == "Committed" and c1.isDuplicate == false
		and c2.status == "Committed" and c2.isDuplicate == true and c2.offlineResult.accepted.Gold == 0
		and afterOff.kingdom.lastAccountedAt == now
	)
	check("A12_timed_potion_remaining_online_seconds_untouched", afterOff.kingdom.activeBuffs[1].remainingOnlineSeconds == 600)

	-- Task F / A12: Food penalty (0.75 non-Food, 1.00 Food exempt, no double-apply, no army upkeep)
	check("A12_food_zero_slows_non_food_075", EconomyLedgerService.EvaluateFoodWorkSpeed(0, "Wood", EconomyConfigV05, false) == 0.75)
	check("A12_food_zero_exempt_for_food", EconomyLedgerService.EvaluateFoodWorkSpeed(0, "Food", EconomyConfigV05, false) == 1.00)
	check("A12_food_penalty_no_double_apply", EconomyLedgerService.EvaluateFoodWorkSpeed(0, "Wood", EconomyConfigV05, true) == 1.00)
	check("A12_food_positive_normal_100", EconomyLedgerService.EvaluateFoodWorkSpeed(1, "Wood", EconomyConfigV05, false) == 1.00)
	check("A12_no_army_food_upkeep", EconomyConfigV05.FOOD.ARMY_FOOD_UPKEEP_ENABLED == false)

	-- Offline starting at Food == 0 with Food rate == 0 -> entire non-Food offline gain multiplied by 0.75
	local starvRec = makeV8Player(504, "sess_504", now)
	starvRec.kingdom.lastAccountedAt = now - 3600 -- 1h
	starvRec.kingdom.resources = { Wood = 0, Stone = 0, Food = 0, Gold = 0, Iron = 0 }
	starvRec.kingdom.offlineSnapshot.villageRatesPerMin = { Wood = 20, Stone = 0, Food = 0, Gold = 0, Iron = 0 }
	local starvOff = EconomyLedgerService.ComputeOfflineProduction(starvRec, now, deps)
	-- 20/min * 60min * 0.50 * 0.75 = 450 Wood
	check("A12_offline_food_zero_075_applied", starvOff.foodThresholdSeconds == 3600 and starvOff.accepted.Wood == 450)
end

-- ============================================================================
-- 4. Task G (G1, G2, G3): R4 Keep Receipt Safety, Merge Post-Commit Rebuild Lock, R6 Gate
-- ============================================================================
do
	local now = 60000
	local rec = makeV8Player(505, "sess_505", now)
	rec.kingdom.keepLevel = 4
	rec.kingdom.buildings[1].level = 4
	rec.kingdom.resources = { Wood = 1000, Stone = 1000, Food = 1000, Gold = 1000, Iron = 0 }
	-- Seed a duel receipt and pendingIntent to test G1 cross-ledger & intent collision!
	rec.operations.duelReceipts["op_duel_collision"] = { operationId = "op_duel_collision", kind = "DuelResult" }
	rec.operations.pendingIntents["op_intent_collision"] = { operationId = "op_intent_collision", operationKind = "DurableReward" }
	local adapter = createAdapter({ ["player_505"] = rec })
	local coord = DurableSettlement.CreateCoordinator()

	-- G1: Cross-ledger collision & pendingIntent collision rejected!
	local colDuel = KingdomMergeService.StartKeepUpgrade(adapter, {
		operationId = "op_duel_collision",
		userId = 505,
		expectedSessionId = "sess_505",
		expectedRevision = 5,
		expectedGeneration = 1,
		now = now,
	}, deps, coord)
	local colIntent = KingdomMergeService.StartKeepUpgrade(adapter, {
		operationId = "op_intent_collision",
		userId = 505,
		expectedSessionId = "sess_505",
		expectedRevision = 5,
		expectedGeneration = 1,
		now = now,
	}, deps, coord)
	check("G1_keep_cross_ledger_collision_rejected", colDuel.status == "DefinitiveFailure" and string.find(tostring(colDuel.reason), "OperationIdLedgerCollision") ~= nil)
	check("G1_keep_pending_intent_collision_rejected", colIntent.status == "DefinitiveFailure" and string.find(tostring(colIntent.reason), "IntentOperationIdCollision") ~= nil)

	-- G1: Valid StartKeepUpgrade via shared EconomyLedgerService + content mismatch rejection on same opId!
	local startOk = KingdomMergeService.StartKeepUpgrade(adapter, {
		operationId = "keep_g1_start",
		targetLevel = 5,
		userId = 505,
		expectedSessionId = "sess_505",
		expectedRevision = 5,
		expectedGeneration = 1,
		now = now,
	}, deps, coord)
	check("G1_keep_start_ok", startOk.status == "Committed" and startOk.job ~= nil)

	local mismatchKind = KingdomMergeService.CompleteKeepUpgradeJob(adapter, {
		operationId = "keep_g1_start", -- reusing Start opId for Complete!
		jobId = startOk.job.jobId,
		userId = 505,
		expectedSessionId = "sess_505",
		expectedRevision = 6,
		expectedGeneration = 1,
		now = now + 10,
	}, deps, coord)
	check("G1_keep_kind_mismatch_rejected", mismatchKind.status == "DefinitiveFailure" and string.find(tostring(mismatchKind.reason), "OperationContentMismatch") ~= nil)

	local mismatchTarget = KingdomMergeService.StartKeepUpgrade(adapter, {
		operationId = "keep_g1_start",
		targetLevel = 6, -- different targetLevel on same opId!
		userId = 505,
		expectedSessionId = "sess_505",
		expectedRevision = 5,
		expectedGeneration = 1,
		now = now + 1,
	}, deps, coord)
	check("G1_keep_content_mismatch_rejected", mismatchTarget.status == "DefinitiveFailure" and string.find(tostring(mismatchTarget.reason), "OperationContentMismatch") ~= nil)

	local validDup = KingdomMergeService.StartKeepUpgrade(adapter, {
		operationId = "keep_g1_start",
		targetLevel = 5,
		userId = 505,
		expectedSessionId = "sess_505",
		expectedRevision = 5,
		expectedGeneration = 1,
		now = now + 2,
	}, deps, coord)
	check("G1_keep_valid_dup_returns_authoritative_record", validDup.status == "Committed" and validDup.isDuplicate == true and type(validDup.authoritativeRecord) == "table")

	-- G3: Production-flagged CompleteKeepUpgradeJob without R6 verification is REJECTED!
	local prodCfgClone = deepCopy(ProgressionConfigV05)
	prodCfgClone.ENABLED_IN_PRODUCTION = true
	local g3Blocked = KingdomMergeService.CompleteKeepUpgradeJob(adapter, {
		operationId = "keep_g3_prod_blocked",
		jobId = startOk.job.jobId,
		userId = 505,
		expectedSessionId = "sess_505",
		expectedRevision = 6,
		expectedGeneration = 1,
		now = now + 20,
	}, { ProgressionResolver = ProgressionResolver, ProgressionConfigV05 = prodCfgClone }, coord)
	check("G3_prod_keep_complete_without_R6_rejected", g3Blocked.status == "DefinitiveFailure" and string.find(tostring(g3Blocked.reason), "R6ConstructionVerificationRequired") ~= nil)

	-- G2: Merge post-commit rebuild failure does NOT roll back DataStore, does NOT call RecordSyncedState, AND blocks conflicting mutations!
	local mRec = makeV8Player(506, "sess_506", now)
	mRec.kingdom.keepLevel = 5
	mRec.kingdom.resources.Gold = 12000
	local mAdapter = createAdapter({ ["player_506"] = mRec })
	local mCoord = DurableSettlement.CreateCoordinator()
	local mRes = KingdomMergeService.CommitPersistentMerge(mAdapter, {
		operationId = "merge_g2_rebuild_fail",
		userId = 506,
		expectedSessionId = "sess_506",
		expectedRevision = 5,
		expectedGeneration = 1,
		now = now,
		confirmed = true,
		onPostCommitRebuild = function()
			return false, "SimulatedRebuildCrash"
		end,
	}, deps, mCoord)
	local syncedRev, syncedGen = mCoord:GetLastSyncedState(506)
	check("G2_merge_rebuild_fail_locks_mutations_no_synced_state_no_rollback",
		mRes.status == "Committed"
		and mRes.rebuildFailed == true
		and mRes.mutationsBlockedUntilRebuild == true
		and mAdapter:Peek("player_506").profile.mergeCount == 1
		and mCoord:IsUnknownBlocked(506) == true
		and syncedRev == nil and syncedGen == nil
	)
end

-- ============================================================================
-- 5. Task H & A13: Deterministic Economy Simulation (8 Required Scenarios, Zero Softlock Proof)
-- ============================================================================
do
	local simLines = {}
	local function makeSimState(mergeCount: number, keepLevel: number, storageLv: number)
		local r = SchemaV8.CreateDefaultRecord({ kingdomId = "SIM" })
		r.profile.mergeCount = mergeCount
		r.kingdom.keepLevel = keepLevel
		r.kingdom.buildings = { { buildingId = "Keep_1", definitionId = "Keep", level = keepLevel } }
		if storageLv > 0 then
			for _, bId in ipairs({ "WoodStorage", "StoneStorage", "FoodStorage", "GoldVault", "IronVault" }) do
				table.insert(r.kingdom.buildings, { buildingId = bId .. "_1", definitionId = bId, level = storageLv })
			end
		end
		return r
	end

	-- S1 & S3: New Merge 0 player -> first Keep upgrade (Lv.1 -> Lv.2) & Lv.5 cap reachability
	local s0 = makeSimState(0, 1, 0)
	local capsM0Lv1 = EconomyLedgerService.GetAllCapacities(s0, deps)
	local keepLv2Cost = ProgressionConfigV05.KEEP_LEVELS[2].cost
	local canReachKeep2 = capsM0Lv1.Wood >= keepLv2Cost.Wood and capsM0Lv1.Stone >= keepLv2Cost.Stone and capsM0Lv1.Food >= keepLv2Cost.Food and capsM0Lv1.Gold >= keepLv2Cost.Gold
	local baseRates = EconomyConfigV05.SIMULATION_BASE_RATES_PER_MIN
	local minToKeep2 = math.max(
		keepLv2Cost.Wood / baseRates.Wood,
		keepLv2Cost.Stone / baseRates.Stone,
		keepLv2Cost.Food / baseRates.Food,
		keepLv2Cost.Gold / baseRates.Gold
	)
	check("A13_S1_S3_first_keep_upgrade_within_cap", canReachKeep2)
	table.insert(simLines, string.format("  [S1/S3] M0 Lv.1->2: cost=%dW/%dS/%dF/%dG vs cap=%dW/%dG | est=%.1f min", keepLv2Cost.Wood, keepLv2Cost.Stone, keepLv2Cost.Food, keepLv2Cost.Gold, capsM0Lv1.Wood, capsM0Lv1.Gold, minToKeep2))

	-- S2: Post-Merge recovery from 0 resources + 2 workers (1 Food, 1 Wood -> Food > 0 in <1 min -> 1.00x speed)
	local recoveryRec = makeSimState(1, 5, 5)
	recoveryRec.kingdom.resources = { Wood = 0, Stone = 0, Food = 0, Gold = 0, Iron = 0 }
	local gFood = EconomyLedgerService.GrantProduction(recoveryRec, "Food", baseRates.Food, deps)
	local speedAfter1Min = EconomyLedgerService.EvaluateFoodWorkSpeed(recoveryRec.kingdom.resources.Food, "Wood", EconomyConfigV05, false)
	local gWood = EconomyLedgerService.GrantProduction(recoveryRec, "Wood", baseRates.Wood * speedAfter1Min, deps)
	check("A13_S2_zero_resource_post_merge_recovers", gFood.accepted == 18 and speedAfter1Min == 1.00 and gWood.accepted == 16)
	table.insert(simLines, string.format("  [S2] Post-Merge 0-res + 2 workers: after 1m Food=%d, Wood=%d, speed=%.2fx", recoveryRec.kingdom.resources.Food, recoveryRec.kingdom.resources.Wood, speedAfter1Min))

	-- S4 & S5: Merge 1/2/3 Gold fee vs accessible Gold cap & ALL Keep Lv.2..20 + Storage Lv.1..20 costs <= accessible cap!
	local zeroSoftlockAllTiers = true
	for m = 0, 2 do
		local reqKeep = ProgressionConfigV05.MERGE_TIERS[m + 1].requiredKeepLevel
		local feeGold = ProgressionConfigV05.MERGE_TIERS[m + 1].mergeCostGold
		local st = makeSimState(m, reqKeep, reqKeep)
		local c = EconomyLedgerService.GetAllCapacities(st, deps)
		if c.Gold < feeGold then
			zeroSoftlockAllTiers = false
		end
		table.insert(simLines, string.format("  [S4/S5] Merge %d->%d (Keep Lv.%d + Vault Lv.%d): GoldFee=%d <= GoldCap=%d (OK=%s)", m, m + 1, reqKeep, reqKeep, feeGold, c.Gold, tostring(c.Gold >= feeGold)))
	end
	for lv = 2, 20 do
		local mTier = if lv <= 5 then 0 elseif lv <= 10 then 1 elseif lv <= 15 then 2 else 3
		local stPrev = makeSimState(mTier, lv - 1, lv - 1)
		local cPrev = EconomyLedgerService.GetAllCapacities(stPrev, deps)
		local kCost = ProgressionConfigV05.KEEP_LEVELS[lv].cost
		local sCost = EconomyConfigV05.GetStorageUpgradeCost(lv)
		for resId, amt in pairs(kCost) do
			if amt > (cPrev[resId] or 0) then
				zeroSoftlockAllTiers = false
			end
		end
		for resId, amt in pairs(sCost) do
			if amt > (cPrev[resId] or 0) then
				zeroSoftlockAllTiers = false
			end
		end
	end
	check("A13_S4_S5_zero_softlock_all_keep_storage_merge_tiers", zeroSoftlockAllTiers)

	-- S6 & S7: Storage fill / overflow loss & 4h / 8h offline gains
	local sOff = makeSimState(0, 5, 5)
	sOff.kingdom.lastAccountedAt = 100000 - (8 * 3600)
	sOff.kingdom.resources = { Wood = 0, Stone = 0, Food = 100, Gold = 0, Iron = 0 }
	sOff.kingdom.offlineSnapshot = { villageRatesPerMin = deepCopy(baseRates) }
	local r4h = EconomyLedgerService.ComputeOfflineProduction(sOff, 100000, deps)
	sOff.kingdom.skillTree = { OfflineCap = 4, OfflineEfficiency = 5 }
	local r8h = EconomyLedgerService.ComputeOfflineProduction(sOff, 100000, deps)
	check("A13_S6_S7_offline_4h_vs_8h_monotonic", r8h.accepted.Gold > r4h.accepted.Gold and r4h.accepted.Wood <= EconomyLedgerService.GetCapacity(sOff, "Wood", deps))
	table.insert(simLines, string.format("  [S6/S7] Keep Lv.5 Offline 4h(50%%): +%dW/+%dG (lost %dW) | 8h(75%%): +%dW/+%dG (lost %dW)", r4h.accepted.Wood, r4h.accepted.Gold, r4h.overflowLost.Wood, r8h.accepted.Wood, r8h.accepted.Gold, r8h.overflowLost.Wood))

	-- S8: Shard capacity vs Shard upgrade costs (no softlock) & 50-quota caps pending alternative storage
	local shardCapM0 = EconomyLedgerService.GetCapacity(makeSimState(0, 5, 5), "Shard", deps)
	local shardCapM3 = EconomyLedgerService.GetCapacity(makeSimState(3, 20, 20), "Shard", deps)
	check("A13_S8_shard_costs_within_accessible_cap",
		shardCapM0 >= EconomyConfigV05.SIMULATION_SHARD_COSTS.stage4
		and shardCapM3 >= EconomyConfigV05.SIMULATION_SHARD_COSTS.stage4
		and DurableSettlement.PENDING_REWARD_QUOTA_NORMAL == 50
	)
	table.insert(simLines, string.format("  [S8] ShardCap M0(Lv5)=%d, M3(Lv20)=%d >= Stage4Cost(%d) | NormalPendingQuota=50", shardCapM0, shardCapM3, EconomyConfigV05.SIMULATION_SHARD_COSTS.stage4))

	print("R5_ECONOMY_SIMULATION_SUMMARY (PROVISIONAL U01/U04/U06):")
	for _, line in ipairs(simLines) do
		print(line)
	end
end

-- ============================================================================
-- 6. Task I: Minimum Economy HUD Snapshot & EconomyV05PanelHelper
-- ============================================================================
do
	local now = 70000
	local rec = makeV8Player(507, "sess_507", now)
	rec.kingdom.resources.Food = 0
	local snap = EconomyLedgerService.BuildEconomyHudSnapshot(rec, {
		ratesPerMin = { Wood = 16, Stone = 14, Food = 0, Gold = 12, Iron = 0 },
		lastOverflowLost = { Wood = 25 },
		lastOfflineResult = { elapsedSeconds = 3600, efficiency = 0.50, accepted = { Wood = 400, Gold = 300 } },
	}, deps)
	check("TaskI_snapshot_has_6_resources", #snap.resources == 6 and snap.foodStatus.isStarving == true and snap.pendingRewards.normalQuotaCap == 50)
	local rowWood = EconomyV05PanelHelper.FormatResourceRow(snap.resources[1])
	local pendStr = EconomyV05PanelHelper.FormatPendingSummary(snap)
	local foodStr = EconomyV05PanelHelper.FormatFoodBanner(snap)
	local offStr = EconomyV05PanelHelper.FormatOfflineSummary(snap.offlineSummary)
	check("TaskI_helper_formats_all_sections",
		string.find(rowWood, "Wood:") ~= nil
		and string.find(rowWood, "-25") ~= nil
		and string.find(pendStr, "0/50") ~= nil
		and string.find(foodStr, "0.75x") ~= nil
		and string.find(offStr, "+400 Wood") ~= nil
	)
end

print(string.format("r5_economy_offline_tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	process.exit(1)
end
