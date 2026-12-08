-- tests/offline/combat_unit_tests.luau
-- Standalone Lune Luau unit test suite for Combat sub-modules (AttackResolver, GuardManager, TowerCombat, SoldierCombat, EnemyAI).
-- Loads REAL production modules under src/ServerScriptService/Services/Combat/*.luau via @lune/luau + @lune/roblox.
-- Usage: lune run tests/offline/combat_unit_tests.luau

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Color3 = roblox.Color3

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

local function loadModule(path: string, customEnv: { [string]: any }?)
	local src = fs.readFile(path)
	local bytecode = luau.compile(src)
	local env: { [string]: any } = {
		Vector3 = Vector3,
		CFrame = CFrame,
		Color3 = Color3,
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
		unpack = table.unpack,
		os = os,
		print = print,
	}
	if customEnv then
		for k, v in pairs(customEnv) do
			env[k] = v
		end
	end
	local fn = luau.load(bytecode, { debugName = path, environment = env })
	return fn()
end

-- =====================================================================
-- 1. AttackResolver tests
-- =====================================================================
local AttackResolver = loadModule("src/ServerScriptService/Services/Combat/AttackResolver.luau", { game = nil })

check("AR.IsValidPositiveNumber.pos", AttackResolver.IsValidPositiveNumber(10) == true)
check("AR.IsValidPositiveNumber.float", AttackResolver.IsValidPositiveNumber(0.001) == true)
check("AR.IsValidPositiveNumber.zero", AttackResolver.IsValidPositiveNumber(0) == false)
check("AR.IsValidPositiveNumber.neg", AttackResolver.IsValidPositiveNumber(-5) == false)
check("AR.IsValidPositiveNumber.nan", AttackResolver.IsValidPositiveNumber(0 / 0) == false)
check("AR.IsValidPositiveNumber.inf", AttackResolver.IsValidPositiveNumber(math.huge) == false)
check("AR.IsValidPositiveNumber.ninf", AttackResolver.IsValidPositiveNumber(-math.huge) == false)
check("AR.IsValidPositiveNumber.nil", AttackResolver.IsValidPositiveNumber(nil) == false)
check("AR.IsValidPositiveNumber.str", AttackResolver.IsValidPositiveNumber("5") == false)

do
	local center = Vector3.new(0, 0, 0)
	local candidates = {
		Primary = { id = "Primary", alive = true, spawnGen = 1, pos = Vector3.new(0, 0, 0) },
		MobB = { id = "MobB", alive = true, spawnGen = 1, pos = Vector3.new(5, 0, 0) },
		MobA = { id = "MobA", alive = true, spawnGen = 2, pos = Vector3.new(5.00005, 0, 0) }, -- tie within 1e-4 -> MobA < MobB
		MobNear = { id = "MobNear", alive = true, spawnGen = 1, pos = Vector3.new(2, 0, 0) },
		MobDead = { id = "MobDead", alive = false, spawnGen = 1, pos = Vector3.new(1, 0, 0) },
		MobSafe = { id = "MobSafe", alive = true, spawnGen = 1, pos = Vector3.new(1.5, 0, 0), inSafe = true },
		MobBlocked = { id = "MobBlocked", alive = true, spawnGen = 1, pos = Vector3.new(3, 0, 0), blocked = true },
		MobFar = { id = "MobFar", alive = true, spawnGen = 1, pos = Vector3.new(12, 0, 0) },
	}
	local selected = AttackResolver.SelectAreaSecondaryTargets("Primary", center, nil, candidates, 10, 4, true, {
		isInsideAnyPlot = function(pos)
			return (pos - Vector3.new(1.5, 0, 0)).Magnitude < 0.01
		end,
		hasRangedLineOfSight = function(_from, to)
			return (to - Vector3.new(3, 0, 0)).Magnitude > 0.01
		end,
	})
	check("AR.Select.count", #selected == 3, "got " .. tostring(#selected))
	check("AR.Select.order1_near", selected[1] and selected[1].id == "MobNear")
	check("AR.Select.order2_tieA", selected[2] and selected[2].id == "MobA")
	check("AR.Select.order3_tieB", selected[3] and selected[3].id == "MobB")

	local selectedWithSafe = AttackResolver.SelectAreaSecondaryTargets("Primary", center, nil, candidates, 10, 4, false, {
		isInsideAnyPlot = function(pos)
			return (pos - Vector3.new(1.5, 0, 0)).Magnitude < 0.01
		end,
		hasRangedLineOfSight = function() return true end,
	})
	check("AR.Select.includeSafeWhenFlagFalse", selectedWithSafe[1] and selectedWithSafe[1].id == "MobSafe")

	local emptyCap1 = AttackResolver.SelectAreaSecondaryTargets("Primary", center, nil, candidates, 10, 1, true, {
		isInsideAnyPlot = function() return false end,
		hasRangedLineOfSight = function() return true end,
	})
	check("AR.Select.cap1Empty", #emptyCap1 == 0)
end

do
	local mobs = {
		P = { id = "P", alive = true, spawnGen = 3, hp = 20, pos = Vector3.new(0, 0, 0) },
		S1 = { id = "S1", alive = true, spawnGen = 1, hp = 5, pos = Vector3.new(2, 0, 0) },
		S2 = { id = "S2", alive = true, spawnGen = 2, hp = 50, pos = Vector3.new(4, 0, 0) },
		S3 = { id = "S3", alive = true, spawnGen = 1, hp = 50, pos = Vector3.new(6, 0, 0) },
	}
	local hits: { { id: string, dmg: number } } = {}
	local sessionOk = true
	local deps = {
		mobs = mobs,
		isOwnerSessionValid = function() return sessionOk end,
		isInsideAnyPlot = function(pos) return pos.X < -10 end,
		hasRangedLineOfSight = function() return true end,
		damageMob = function(_player, mobId, amount)
			local m = mobs[mobId]
			if not m or not m.alive then return false, "dead", false end
			m.hp -= amount
			table.insert(hits, { id = mobId, dmg = amount })
			local killed = false
			if m.hp <= 0 then
				m.alive = false
				killed = true
			end
			-- Simulate S2 respawning mid-splash when P dies -> S2 spawnGen drifts from 2 to 3!
			if mobId == "P" then
				mobs.S2.spawnGen = 3
			end
			return true, nil, killed
		end,
	}

	-- Reject invalid session
	sessionOk = false
	local okSess, errSess = AttackResolver.ApplyAreaDamage(deps, { UserId = 1 } :: any, "P", 3, 25, 10, 3, 0.5, nil)
	check("AR.AoE.rejectSession", okSess == false and errSess ~= nil)
	sessionOk = true

	-- Reject wrong spawnGen
	local okGen, errGen = AttackResolver.ApplyAreaDamage(deps, { UserId = 1 } :: any, "P", 2, 25, 10, 3, 0.5, nil)
	check("AR.AoE.rejectWrongGen", okGen == false and errGen ~= nil)

	-- Valid AoE: primary=25 (kills P), secondaryMult=0.5 -> secDmg=math.round(12.5)=13 (kills S1), S2 skipped due to spawnGen drift, cap=3 means S3 not in top 2 secondaries
	local okAoe, errAoe, info = AttackResolver.ApplyAreaDamage(deps, { UserId = 1 } :: any, "P", 3, 25, 10, 3, 0.5, nil)
	check("AR.AoE.ok", okAoe == true and errAoe == nil and info ~= nil)
	check("AR.AoE.targetsHit", info ~= nil and info.targetsHit == 2, "expected 2 got " .. tostring(info and info.targetsHit))
	check("AR.AoE.kills", info ~= nil and info.kills == 2)
	check("AR.AoE.primaryKilled", info ~= nil and info.primaryKilled == true)
	check("AR.AoE.totalDamage", info ~= nil and info.totalDamage == (25 + 13), "got " .. tostring(info and info.totalDamage))
	check("AR.AoE.S2SkippedOnGenDrift", mobs.S2.hp == 50)
	check("AR.AoE.S3UntouchedByCap", mobs.S3.hp == 50)

	-- Reject dead primary
	local okDead = AttackResolver.ApplyAreaDamage(deps, { UserId = 1 } :: any, "P", 3, 25, 10, 3, 0.5, nil)
	check("AR.AoE.rejectDeadPrimary", okDead == false)
end

-- =====================================================================
-- 2. GuardManager tests
-- =====================================================================
local GuardManager = loadModule("src/ServerScriptService/Services/Combat/GuardManager.luau", {})

do
	local state = {
		playerSoldiers = {
			[101] = {
				{ id = "Sol_1", hp = 100, pos = Vector3.new(50, 0, 50), homePos = Vector3.new(0, 0, 0), state = "Idle", autoEnabled = true, assignedGuardCampId = nil, assignedTerritoryId = nil },
				{ id = "Sol_2", hp = 100, pos = Vector3.new(95, 0, 50), homePos = Vector3.new(0, 0, 0), state = "Idle", autoEnabled = true, assignedGuardCampId = nil, assignedTerritoryId = "T_North" },
				{ id = "Sol_3", hp = 100, pos = Vector3.new(52, 0, 50), homePos = Vector3.new(0, 0, 0), state = "Guarding", autoEnabled = true, assignedGuardCampId = nil, assignedTerritoryId = "T_North" },
				{ id = "Sol_Safe", hp = 100, pos = Vector3.new(-50, 0, 0), homePos = Vector3.new(0, 0, 0), state = "Idle", autoEnabled = true, assignedGuardCampId = nil, assignedTerritoryId = "T_North" },
			},
		},
		mobs = {
			M_Far = { id = "M_Far", alive = true, pos = Vector3.new(80, 0, 50) },
			M_Near = { id = "M_Near", alive = true, pos = Vector3.new(55, 0, 50) },
			M_Safe = { id = "M_Safe", alive = true, pos = Vector3.new(-50, 0, 0) },
		},
		perf = { targetScans = 0 },
	}
	local mockCamps = {
		Camp_1 = { id = "Camp_1", ownerUserId = 101, definitionId = "WoodCamp", pendingPlacement = false, worldPos = Vector3.new(40, 0, 40), dropoffPos = Vector3.new(40, 0, 40) },
	}
	local ctx = {
		shared = {
			Config = {
				CAMP_GUARD = { MAX_GUARDS = 2, GUARD_RADIUS = 20, MAX_CHASE_DISTANCE = 30 },
				TERRITORY_RULES = { GUARD_RADIUS = 20 },
			},
			UnitCommands = {
				Type = { Return = "Return", Stop = "Stop" },
				Source = { Auto = "Auto", Manual = "Manual" },
			},
		},
		services = {
			BuildingService = { GetCamp = function(id) return mockCamps[id] end },
			ModifierService = {
				GetCampGuardCapacity = function() return 2 end,
				GetCampGuardRadius = function() return 20 end,
			},
			NavigationService = {
				WorldToNav = function() return 0, 0 end,
				IsWalkableNav = function() return false end,
				NavToWorld = function() return Vector3.new(40, 0, 40) end,
				FindNearestWalkable = function(p) return p end,
			},
			ResourceService = {
				IsInsideAnyPlot = function(pos) return pos.X < -10 end,
			},
		},
		state = state,
		helpers = {
			assignSoldierPath = function() return true end,
			isOwnerSessionValid = function() return true end,
		},
	}

	-- F03 physical presence check: Sol_3 is inside radius 10 of (50,0,50) and outside safe plot; Sol_2 is 45 studs away; Sol_Safe is inside safe plot
	local countPhysical = GuardManager.GetAssignedTerritoryGuardCount(ctx, 101, "T_North", Vector3.new(50, 0, 50), 10)
	check("GM.F03.physicalCountOnlySol3", countPhysical == 1, "got " .. tostring(countPhysical))

	local countAllAssigned = GuardManager.GetAssignedTerritoryGuardCount(ctx, 101, "T_North", nil, nil)
	check("GM.F03.totalAssignedCount", countAllAssigned == 3, "got " .. tostring(countAllAssigned))

	-- FindGuardThreatAtPos picks M_Near and increments perf.targetScans
	local threat = GuardManager.FindGuardThreatAtPos(ctx, Vector3.new(50, 0, 50), 15, nil, nil)
	check("GM.FindThreat.picksNear", threat ~= nil and threat.id == "M_Near")
	check("GM.FindThreat.incrementsPerf", state.perf.targetScans == 1)

	-- Mutual exclusion: Sol_3 is assigned to T_North -> cannot assign to Camp_1
	local okMut1 = GuardManager.AssignSoldierToCamp(ctx, { UserId = 101 } :: any, "Sol_3", "Camp_1", false)
	check("GM.MutualExclusion.territoryBlocksCamp", okMut1 == false)

	-- Assign Sol_1 to Camp_1 -> succeeds -> then territory assignment on Sol_1 must fail
	local okCamp = GuardManager.AssignSoldierToCamp(ctx, { UserId = 101 } :: any, "Sol_1", "Camp_1", false)
	check("GM.AssignCamp.ok", okCamp == true and state.playerSoldiers[101][1].assignedGuardCampId == "Camp_1")

	local okMut2 = GuardManager.AssignSoldierToTerritory(ctx, { UserId = 101 } :: any, "Sol_1", "T_North", Vector3.new(50, 0, 50), 20)
	check("GM.MutualExclusion.campBlocksTerritory", okMut2 == false)

	-- Unassign from camp -> PickUnassignedSoldierForTerritory should now find Sol_1
	local okUn = GuardManager.UnassignSoldierFromCamp(ctx, { UserId = 101 } :: any, "Sol_1")
	check("GM.UnassignCamp.ok", okUn == true and state.playerSoldiers[101][1].assignedGuardCampId == nil)

	local picked = GuardManager.PickUnassignedSoldierForTerritory(ctx, { UserId = 101 } :: any)
	check("GM.PickUnassigned.findsSol1", picked == "Sol_1")

	-- ClearTerritoryGuardsForPlayer clears all T_North guards
	GuardManager.ClearTerritoryGuardsForPlayer(ctx, 101, "T_North")
	check("GM.ClearTerritory.zeroLeft", GuardManager.GetAssignedTerritoryGuardCount(ctx, 101, "T_North", nil, nil) == 0)
end

-- =====================================================================
-- 3. TowerCombat tests
-- =====================================================================
local mockGame = {
	GetService = function(_self, name)
		if name == "Players" then
			return { GetPlayerByUserId = function(_s, uid) return { UserId = uid } end }
		elseif name == "RunService" then
			return { IsStudio = function() return true end }
		end
		return {}
	end,
}

local TowerCombat = loadModule("src/ServerScriptService/Services/Combat/TowerCombat.luau", { game = mockGame })

do
	local damageCalls = 0
	local aoeCalls = 0
	local shotCalls = 0
	local sessionValid = true
	local state = {
		mobs = {
			Slime_1 = { id = "Slime_1", alive = true, spawnGen = 1, pos = Vector3.new(10, 0, 0), model = nil },
		},
		towerCooldowns = { Tower_1 = 0, Tower_2 = 0 },
		towerTargets = {},
		callbacks = {
			onTowerShot = function() shotCalls += 1 end,
		},
		perf = { targetScans = 0 },
	}
	local activeDefenses = {
		{ id = "Tower_1", ownerUserId = 1, definitionId = "ArcherTower", buildingVariantId = nil, worldPos = Vector3.new(0, 0, 0), model = nil },
		{ id = "Tower_2", ownerUserId = 1, definitionId = "MageTower", buildingVariantId = nil, worldPos = Vector3.new(0, 0, 0), model = nil },
	}
	local ctx = {
		services = {
			BuildingService = {
				GetAllActiveDefenses = function() return activeDefenses end,
				GetPlayerDefenses = function() return activeDefenses end,
			},
			ModifierService = {
				GetTowerEffectiveStats = function(_owner, defId)
					if defId == "MageTower" then
						return { range = 30, damage = 15, attackInterval = 2.0, splashRadius = 8, maxTargets = 3, secondaryDamageMultiplier = 0.5 }
					end
					return { range = 30, damage = 10, attackInterval = 1.0, splashRadius = 0, maxTargets = 1, secondaryDamageMultiplier = 0 }
				end,
			},
			ResourceService = { IsInsideAnyPlot = function() return false end },
		},
		state = state,
		attackResolver = { HasRangedLineOfSight = function() return true end },
		helpers = {
			isOwnerSessionValid = function() return sessionValid end,
			damageMob = function() damageCalls += 1; return true, nil, false end,
			applyAreaDamage = function() aoeCalls += 1; return true, nil, { primaryKilled = false } end,
		},
	}

	-- Invalid session: zero shots
	sessionValid = false
	TowerCombat.StepTowers(ctx, 0.1)
	check("TC.InvalidSession.zeroShots", damageCalls == 0 and aoeCalls == 0 and shotCalls == 0)

	-- Valid session: Tower_1 fires single, Tower_2 fires AoE, both set cooldowns & call onTowerShot
	sessionValid = true
	TowerCombat.StepTowers(ctx, 0.1)
	check("TC.Step.singleAndAoeDispatched", damageCalls == 1 and aoeCalls == 1 and shotCalls == 2)
	check("TC.Step.cooldownSet", state.towerCooldowns.Tower_1 == 1.0 and state.towerCooldowns.Tower_2 == 2.0)

	-- Second tick while on cooldown: zero shots
	TowerCombat.StepTowers(ctx, 0.2)
	check("TC.Step.cooldownBlocksFire", damageCalls == 1 and aoeCalls == 1)

	-- ClearTowerState / ClearPlayerTowers clean authoritative state
	TowerCombat.ClearTowerState(ctx, "Tower_1")
	check("TC.ClearTowerState", state.towerCooldowns.Tower_1 == nil and state.towerTargets.Tower_1 == nil)
	TowerCombat.ClearPlayerTowers(ctx, { UserId = 1 } :: any)
	check("TC.ClearPlayerTowers", state.towerCooldowns.Tower_2 == nil and state.towerTargets.Tower_2 == nil)
end

-- =====================================================================
-- 4. SoldierCombat pure / F02-F07 / G9.3-C / G8.2 tests
-- =====================================================================
local SoldierCombat = loadModule("src/ServerScriptService/Services/Combat/SoldierCombat.luau", { game = mockGame })

check("SC.ParseWB.valid", SoldierCombat.ParseWorldBossTargetId("WorldBoss:Titan_1") == "Titan_1")
check("SC.ParseWB.emptyId", SoldierCombat.ParseWorldBossTargetId("WorldBoss:") == nil)
check("SC.ParseWB.nonWB", SoldierCombat.ParseWorldBossTargetId("Slime_1") == nil)
check("SC.ParseWB.nil", SoldierCombat.ParseWorldBossTargetId(nil) == nil)

-- F02/F07 single attackTimer test on WorldBoss combat step
do
	local bossHits = 0
	local destroyed = false
	local mockModel = {
		PivotTo = function() end,
		Destroy = function() destroyed = true end,
	}
	local state = {
		playerSoldiers = {
			[7] = {
				{
					id = "Sol_WB",
					persistentId = "P_WB",
					unitType = "Infantry",
					soldierVariantId = "Infantry_Standard",
					hp = 100,
					maxHp = 100,
					damage = 20,
					range = 6,
					moveSpeed = 12,
					attackInterval = 1.5,
					splashRadius = 0,
					maxTargets = 1,
					secondaryDamageMultiplier = 0,
					state = "Fighting",
					targetId = "WorldBoss:Boss_1",
					targetGen = 1,
					attackTimer = 0,
					repathTimer = 0,
					unreachableRetryTimer = 0,
					guardScanTimer = 0,
					pos = Vector3.new(20, 0, 0),
					homePos = Vector3.new(0, 0, 0),
					model = mockModel,
					activeOrder = "Attack",
					orderSource = "Manual",
					autoEnabled = false,
				},
			},
		},
		mobs = {},
		campHpByUser = { [7] = 100 },
		campConqueredByUser = { [7] = false },
		campAttackTimerByUser = { [7] = 2 },
		frozenUsers = {},
		dismissSoldierDedupRings = {},
		callbacks = {
			civRunIdProvider = function() return "civ_A" end,
			worldBossCombatHooks = {
				getAliveBoss = function(bid)
					if bid == "Boss_1" then
						return { id = "Boss_1", pos = Vector3.new(22, 0, 0), spawnGen = 1, model = nil }
					end
					return nil
				end,
				damageBoss = function(_p, _bid, _gen, _dmg, _pos)
					bossHits += 1
					return true, nil, {}
				end,
			},
		},
		perf = { targetScans = 0 },
	}
	local ctx = {
		shared = {
			Config = {
				ENEMY_CAMP = { POSITION = Vector3.new(200, 0, 0), MAX_HP = 100, ATTACK_INTERVAL = 2, DAMAGE = 5, REWARD = { Wood = 0, Stone = 0, Food = 0 } },
				CAMP_GUARD = { REPATH_INTERVAL = 0.5, REPATH_MOVE_THRESHOLD = 3, UNREACHABLE_RETRY_INTERVAL = 1 },
				SOLDIER_TYPES = { Infantry = { id = "Infantry", armorColor = Color3.fromRGB(100, 100, 100) } },
			},
			UnitCommands = { Type = { Stop = "Stop" }, Source = { Manual = "Manual", Auto = "Auto" } },
		},
		services = {
			BuildingService = { GetCamp = function() return nil end },
			EconomyService = { IsLocked = function() return false end, AddResources = function() end },
			RNGService = { HasContent = function() return true end, AddShards = function() end },
			ResourceService = { IsInsideAnyPlot = function() return false end },
			ModifierService = {
				GetSoldierEffectiveStats = function(_p, _ut, _vid, opts)
					check("SC.DuelSnapshot.excludeTerritoryFlag", opts ~= nil and opts.excludeTerritoryBonuses == true)
					return { maxHp = 100, damage = 20, moveSpeed = 12, range = 6, attackInterval = 1.5, splashRadius = 0, maxTargets = 1, secondaryDamageMultiplier = 0 }
				end,
			},
		},
		state = state,
		attackResolver = AttackResolver,
		guardManager = GuardManager,
		helpers = {
			isOwnerSessionValid = function() return true end,
			damageMob = function() return false, nil, false end,
			applyAreaDamage = function() return false, nil, nil end,
		},
	}

	local dirty = {}
	-- First step: attackTimer=0 -> fires once, resets attackTimer to 1.5
	SoldierCombat.StepAllSoldiers(ctx, 0.1, dirty)
	check("SC.F02F07.firstHitFires", bossHits == 1)
	check("SC.F02F07.attackTimerReset", state.playerSoldiers[7][1].attackTimer == 1.5)

	-- Next step with dt=0.5 -> attackTimer=1.0 > 0 -> MUST NOT double-fire
	SoldierCombat.StepAllSoldiers(ctx, 0.5, dirty)
	check("SC.F02F07.noDoubleFireDuringCooldown", bossHits == 1)

	-- G8.2 Duel snapshot excludes territory bonuses and rejects duplicates
	local okDup = SoldierCombat.GetValidatedDuelSoldierSnapshot(ctx, { UserId = 7 } :: any, { "Sol_WB", "Sol_WB" }, 8)
	check("SC.DuelSnapshot.rejectDuplicate", okDup == false)
	local okSnap, errSnap, snaps = SoldierCombat.GetValidatedDuelSoldierSnapshot(ctx, { UserId = 7 } :: any, { "Sol_WB" }, 8)
	check("SC.DuelSnapshot.valid", okSnap == true and errSnap == nil and snaps ~= nil and #snaps == 1)

	-- G9.3-C DismissSoldier: rejects Fighting state, rejects stale civId, succeeds on Idle, rejects duplicate requestId
	local okFight = SoldierCombat.DismissSoldier(ctx, { UserId = 7 } :: any, "Sol_WB", "req_1", "civ_A")
	check("SC.Dismiss.rejectActiveCombat", okFight == false)

	state.playerSoldiers[7][1].state = "Idle"
	local okStaleCiv = SoldierCombat.DismissSoldier(ctx, { UserId = 7 } :: any, "Sol_WB", "req_1", "civ_OLD")
	check("SC.Dismiss.rejectStaleCiv", okStaleCiv == false)

	local okDis, errDis, disRes = SoldierCombat.DismissSoldier(ctx, { UserId = 7 } :: any, "Sol_WB", "req_1", "civ_A")
	check("SC.Dismiss.okIdle", okDis == true and errDis == nil and disRes ~= nil and disRes.refund == 0 and destroyed == true and #state.playerSoldiers[7] == 0)

	local okReplay, _, replayInfo = SoldierCombat.DismissSoldier(ctx, { UserId = 7 } :: any, "Sol_WB", "req_1", "civ_A")
	check("SC.Dismiss.rejectDuplicateRequest", okReplay == false and replayInfo ~= nil and replayInfo.duplicate == true)
end

-- =====================================================================
-- 5. EnemyAI tests
-- =====================================================================
local EnemyAI = loadModule("src/ServerScriptService/Services/Combat/EnemyAI.luau", { game = mockGame })

do
	local resourcesAdded = 0
	local shardsAdded = 0
	local killCbCount = 0
	local stateCbCount = 0
	local state = {
		mobs = {
			M1 = {
				id = "M1",
				defId = "Slime",
				name = "Slime",
				hp = 20,
				maxHp = 20,
				pos = Vector3.new(30, 0, 0),
				spawnPos = Vector3.new(30, 0, 0),
				alive = true,
				spawnGen = 1,
				respawnTime = 10,
				respawnTimer = 0,
				reward = { Wood = 5, Stone = 0, Food = 0, Shards = 2 },
				hpLabel = { Text = "" },
				model = { PivotTo = function() end, Destroy = function() end },
				currentTargetKind = "Soldier",
				currentTargetUserId = 42,
				currentTargetUnitId = "Sol_1",
				currentTargetCampId = nil,
				leashRange = 40,
			},
			M_Safe = {
				id = "M_Safe",
				defId = "Slime",
				name = "SafeSlime",
				hp = 20,
				maxHp = 20,
				pos = Vector3.new(-50, 0, 0),
				spawnPos = Vector3.new(-50, 0, 0),
				alive = true,
				spawnGen = 1,
				respawnTime = 10,
				respawnTimer = 0,
				reward = { Wood = 5, Stone = 0, Food = 0, Shards = 0 },
				hpLabel = { Text = "" },
				model = { PivotTo = function() end, Destroy = function() end },
			},
		},
		playerSoldiers = {},
		campThreatScanTimer = 0,
		callbacks = {
			onMobKilled = function() killCbCount += 1 end,
			onStateChanged = function() stateCbCount += 1 end,
		},
		perf = { targetScans = 0 },
	}
	local camp = { id = "C1", ownerUserId = 42, worldPos = Vector3.new(32, 0, 0), threatState = "Safe", recoverTimer = 0 }
	local ctx = {
		shared = {
			Config = {
				ENEMIES = { Slime = { id = "Slime" } },
				CAMP_THREAT = { SCAN_INTERVAL = 0.5, ATTACK_RADIUS = 14, THREAT_RADIUS = 26, RECOVER_DURATION = 1.0 },
			},
		},
		services = {
			BuildingService = { GetAllActiveCamps = function() return { camp } end },
			EconomyService = { AddResources = function(_p, w) resourcesAdded += w end },
			RNGService = { AddShards = function(_p, s) shardsAdded += s end },
			ResourceService = { IsInsideAnyPlot = function(pos) return pos.X < -10 end },
		},
		state = state,
		attackResolver = AttackResolver,
		helpers = { isOwnerSessionValid = function() return true end },
	}

	-- FindNearestAliveMob skips M_Safe and finds M1
	local nearId, nearDist = EnemyAI.FindNearestAliveMob(ctx, Vector3.new(25, 0, 0), 20)
	check("EA.FindNearest.picksM1", nearId == "M1" and nearDist == 5)

	-- StepCampThreats marks camp UnderAttack when M1 is 2 studs away
	local dirty = {}
	EnemyAI.StepCampThreats(ctx, 0.1, dirty)
	check("EA.CampThreat.underAttack", camp.threatState == "UnderAttack" and dirty[42] ~= nil)

	-- ClearPlayerTargets wipes aggro targeting userId 42
	EnemyAI.ClearPlayerTargets(ctx, 42)
	check("EA.ClearPlayerTargets", state.mobs.M1.currentTargetUserId == nil and state.mobs.M1.currentTargetKind == nil)

	-- Safe-plot mob damage rejected
	local okSafe = EnemyAI.DamageMob(ctx, { UserId = 42 } :: any, "M_Safe", 10, nil)
	check("EA.DamageMob.rejectSafePlot", okSafe == false)

	-- Atomic kill transition: first lethal hit grants reward once; second hit rejected
	local okHit, _, killed = EnemyAI.DamageMob(ctx, { UserId = 42 } :: any, "M1", 25, { kind = "King", userId = 42, pos = Vector3.new(28, 0, 0) })
	check("EA.DamageMob.atomicKill", okHit == true and killed == true and state.mobs.M1.alive == false and resourcesAdded == 5 and shardsAdded == 2 and killCbCount == 1 and stateCbCount == 1)

	local okDouble = EnemyAI.DamageMob(ctx, { UserId = 42 } :: any, "M1", 25, nil)
	check("EA.DamageMob.rejectSecondKill", okDouble == false and resourcesAdded == 5 and killCbCount == 1)

	-- StepCampThreats transitions UnderAttack -> Recovering -> Safe after M1 dies
	EnemyAI.StepCampThreats(ctx, 0.5, dirty)
	check("EA.CampThreat.recovering", camp.threatState == "Recovering")
	EnemyAI.StepCampThreats(ctx, 0.5, dirty)
	check("EA.CampThreat.recoveredSafe", camp.threatState == "Safe")
end

print(string.format("LUNE_COMBAT_UNIT_TESTS: passed=%d failed=%d", passed, failed))
if failed > 0 then
	process.exit(1)
end
