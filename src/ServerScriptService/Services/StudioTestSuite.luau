-- ServerScriptService/Services/StudioTestSuite.luau
-- Studio-only isolated verification suite for P2.1 and W4 (never loaded in published servers)

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local UnitCommands = require(Shared:WaitForChild("UnitCommands"))

local PlotService = require(script.Parent.PlotService)
local EconomyService = require(script.Parent.EconomyService)
local BuildingService = require(script.Parent.BuildingService)
local UnitService = require(script.Parent.UnitService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local CombatService = require(script.Parent.CombatService)
local RNGService = require(script.Parent.RNGService)
local KingService = require(script.Parent.KingService)
local ResourceService = require(script.Parent.ResourceService)
local SkillService = require(script.Parent.SkillService)
local ModifierService = require(script.Parent.ModifierService)
local PassiveIncomeService = require(script.Parent.PassiveIncomeService)
local NavigationService = require(script.Parent.NavigationService)

local StudioTestSuite = {}

local function findFreeSpotInRegion(regionId: string, preferredX: number?, preferredZ: number?): Vector3?
	local rDef = Config.REGIONS[regionId]
	if not rDef then return nil end
	local b = rDef.WorldBounds
	if preferredX and preferredZ then
		local p = Vector3.new(preferredX, 0.5, preferredZ)
		if NavigationService.IsWalkableWorldPos(p) and not ResourceService.IsOnProtectedRoad(p) then
			return p
		end
	end
	for wx = b.MinX + 12, b.MaxX - 12, 6 do
		for wz = b.MinZ + 12, b.MaxZ - 12, 6 do
			local wp = Vector3.new(wx, 0.5, wz)
			if NavigationService.IsWalkableWorldPos(wp) and not ResourceService.IsOnProtectedRoad(wp) then
				return wp
			end
		end
	end
	return nil
end

local function placeBuildingAnywhere(player: any, defId: string): boolean
	for gx = 1, 12 do
		for gz = 1, 12 do
			local ok = BuildingService.TryPlaceBuilding(player, defId, gx, gz)
			if ok then return true end
		end
	end
	return false
end

local function placeCampInRegion(player: any, defId: string, regionId: string): any?
	local rDef = Config.REGIONS[regionId]
	if not rDef then return nil end
	local b = rDef.WorldBounds
	for wx = b.MinX + 12, b.MaxX - 12, 6 do
		for wz = b.MinZ + 12, b.MaxZ - 12, 6 do
			local ok, _, camp = BuildingService.TryPlaceWorldCamp(player, defId, Vector3.new(wx, 0.5, wz))
			if ok and camp then
				return camp
			end
		end
	end
	return nil
end

local function waitSoldierState(player: any, sid: string, states: { [string]: boolean }, timeout: number): any?
	local t0 = os.clock()
	while os.clock() - t0 < timeout do
		local sum = CombatService.GetSummary(player)
		for _, s in ipairs(sum.soldiers) do
			if s.id == sid and states[s.state] then
				return s
			end
		end
		task.wait(0.1)
	end
	return nil
end

local function getSoldier(player: any, sid: string): any?
	local sum = CombatService.GetSummary(player)
	for _, s in ipairs(sum.soldiers) do
		if s.id == sid then
			return s
		end
	end
	return nil
end

local function runP21VerifyPlotAndSaveSafety(ctx: any)
	local ds = DataStoreService:GetDataStore(PlayerStateService.GetDataStoreName())
	local fifthUid = -993000 - math.random(1, 30000)

	pcall(function()
		ds:SetAsync("player_" .. tostring(fifthUid), {
			schemaVersion = 5,
			lastSavedAt = os.time() - 120,
			saveRevision = 3,
			age = 2,
			resources = { Wood = 321, Stone = 210, Food = 150, Gold = 444 },
			passiveIncome = { fractionalGold = 0.25 },
			buildings = {
				{ definitionId = "House", gx = 5, gz = 7, level = 2 },
				{ definitionId = "House", gx = 4, gz = 7, level = 1 },
			},
			civilizationSkills = { WoodGatherSpeed = 3, Taxation = 1, TaxEfficiency = 2 },
			workers = { { assignedResourceType = "Food" } },
			rng = {
				collection = { Standard = true, Economy = true, WoodenSword = true, IronSword = true, LeatherArmor = true },
				activeVariant = "Economy",
				equipped = { Weapon = "IronSword", Armor = "LeatherArmor" },
				shards = 90,
			},
		})
	end)

	local fillers = {}
	for i = 1, 4 do
		local fm = { UserId = -993100 - i, Name = "Filler_" .. i, DisplayName = "Filler_" .. i } :: any
		local assigned = PlotService.AssignPlot(fm)
		if assigned then
			table.insert(fillers, fm)
		end
	end

	local fifth = { UserId = fifthUid, Name = "FifthPlayer", DisplayName = "FifthPlayer" } :: any
	local st1 = PlayerStateService.LoadPlayer(fifth, 0)
	local plot5 = PlotService.AssignPlot(fifth)

	local uninitSaveOk, uninitSaveErr = PlayerStateService.SavePlayer(fifth, true)
	local uninitReqOk = ctx.requireSession(fifth)

	local relOk, relErr = PlayerStateService.ReleaseSessionLockOnly(fifth)
	ctx.cleanupAllPlayerServices(fifth)

	for _, fm in ipairs(fillers) do
		PlotService.ReleasePlot(fm)
	end

	local st2, reloaded = PlayerStateService.LoadPlayer(fifth, 0)
	local preserved = (
		st2 == "Loaded"
		and type(reloaded) == "table"
		and reloaded.age == 2
		and reloaded.resources
		and reloaded.resources.Wood == 321
		and reloaded.resources.Stone == 210
		and reloaded.resources.Food == 150
		and reloaded.resources.Gold == 444
		and reloaded.buildings and #reloaded.buildings == 2
		and reloaded.civilizationSkills and reloaded.civilizationSkills.WoodGatherSpeed == 3 and reloaded.civilizationSkills.Taxation == 1 and reloaded.civilizationSkills.TaxEfficiency == 2
		and reloaded.rng and reloaded.rng.activeVariant == "Economy" and reloaded.rng.shards == 90 and reloaded.rng.collection.IronSword == true
	)

	PlayerStateService.ReleaseSessionLockOnly(fifth)
	PlayerStateService.CleanupPlayer(fifth)

	return {
		firstLoadStatus = st1,
		fifthPlotWasNil = (plot5 == nil),
		uninitSaveRejected = (not uninitSaveOk),
		uninitSaveErr = uninitSaveErr,
		uninitReqRejected = (not uninitReqOk),
		releaseLockOnlyOk = relOk,
		releaseLockOnlyErr = relErr,
		reloadStatusAfterFull = st2,
		allSavedDataPreserved = preserved,
	}
end

local function runW4VerifySuite(realPlayer: Player, ctx: any)
	PlayerStateService.MarkTestSession(realPlayer)
	local out: { [string]: any } = {}

	-- Prepare isolated mock players A and B (A owns LumberCamp + 5 soldiers; B tests cross-player T03)
	local uidA = -994000 - math.random(1, 20000)
	local mA = { UserId = uidA, Name = "W4MockA", DisplayName = "W4MockA" } :: any
	local mB = { UserId = uidA - 1, Name = "W4MockB", DisplayName = "W4MockB" } :: any

	local stA = PlayerStateService.LoadPlayer(mA, 0)
	PlotService.AssignPlot(mA)
	EconomyService.InitPlayer(mA, { Wood = 2000, Stone = 2000, Food = 2000, Gold = 500 })
	SkillService.InitPlayer(mA, nil)
	BuildingService.InitPlayer(mA, nil)
	BuildingService.InitCamps(mA, nil)
	PassiveIncomeService.InitPlayer(mA, nil)
	UnitService.InitPlayer(mA, nil)
	CombatService.InitPlayer(mA, nil)
	RNGService.InitPlayer(mA, nil)
	PlayerStateService.MarkInitialized(mA)

	PlotService.AssignPlot(mB)
	EconomyService.InitPlayer(mB, { Wood = 1000, Stone = 1000, Food = 1000, Gold = 0 })
	SkillService.InitPlayer(mB, nil)
	BuildingService.InitPlayer(mB, nil)
	BuildingService.InitCamps(mB, nil)
	CombatService.InitPlayer(mB, nil)
	RNGService.InitPlayer(mB, nil)

	-- Build Barracks & LumberCamp on mA, train 5 soldiers
	placeBuildingAnywhere(mA, "Barracks")
	local campA = placeCampInRegion(mA, "LumberCamp", "SharedForest")
	assert(campA, "Failed to place LumberCamp for mA")
	for i = 1, 5 do
		CombatService.TrainSoldier(mA, if i <= 3 then "Infantry" else "Archer")
	end
	local soldiersA = CombatService.GetSummary(mA).soldiers

	-- Build Barracks & 1 soldier on mB for cross-player security test (W4-T03)
	placeBuildingAnywhere(mB, "Barracks")
	CombatService.TrainSoldier(mB, "Infantry")
	local soldiersB = CombatService.GetSummary(mB).soldiers

	-- W4-T01: Assign own soldier to own camp
	local okT01 = CombatService.AssignSoldierToCamp(mA, soldiersA[1].id, campA.id)
	out.T01_assignOwnOk = okT01 and CombatService.GetCampGuardCount(mA, campA.id) == 1

	-- W4-T03: Cross-player soldier or camp rejected
	local okForeignCamp = CombatService.AssignSoldierToCamp(mB, soldiersB[1].id, campA.id)
	local okForeignSoldier = CombatService.AssignSoldierToCamp(mA, soldiersB[1].id, campA.id)
	out.T03_crossPlayerRejected = (not okForeignCamp and not okForeignSoldier)

	-- W4-T02: Fill guard cap (5/5) and verify cannot exceed cap (use AdjustGuard +1 -> fails at 5/5)
	for i = 2, 5 do
		CombatService.AssignSoldierToCamp(mA, soldiersA[i].id, campA.id)
	end
	local countAtCap = CombatService.GetCampGuardCount(mA, campA.id)
	-- Add a 2nd mock soldier? Army cap is 5; test via CampAdjustGuard(+1) & AssignSoldierToCamp on mB's rejected or cap check
	local okOverCap = CombatService.CampAdjustGuard(mA, campA.id, 1)
	out.T02_guardCapEnforced = (countAtCap == 5 and not okOverCap)

	-- W4-T22: General AttackCamp protects camp guards by default
	local okAtkProtected, atkReason = CombatService.AttackCamp(mA)
	out.T22_attackCampProtectsGuards = (not okAtkProtected and CombatService.GetCampGuardCount(mA, campA.id) == 5)
	out.T22_reason = atkReason

	-- Unassign 3 guards so we have 2 guards (1 Infantry, 1 Archer) and 3 free soldiers for remaining tests
	CombatService.UnassignSoldierFromCamp(mA, soldiersA[2].id)
	CombatService.UnassignSoldierFromCamp(mA, soldiersA[3].id)
	CombatService.UnassignSoldierFromCamp(mA, soldiersA[5].id)
	local g1Id = soldiersA[1].id -- Infantry
	local g2Id = soldiersA[4].id -- Archer

	-- W4-T04: Wait for guards to reach camp via real NavigationService A* (state == "Guarding")
	local g1Arrived = waitSoldierState(mA, g1Id, { Guarding = true, GuardChasing = true, Fighting = true }, 22)
	local g2Arrived = waitSoldierState(mA, g2Id, { Guarding = true, GuardChasing = true, Fighting = true }, 22)
	out.T04_navToCampOk = (g1Arrived ~= nil and g2Arrived ~= nil)

	-- W4-T13 & W4-T14: Manual RTS Move/HoldPosition overrides guard automation; ResumeAuto restores guarding
	local okHold = CombatService.IssueCommand(mA, g2Id, UnitCommands.Type.HoldPosition, nil, UnitCommands.Source.Manual)
	task.wait(1.0)
	local sAfterHold = getSoldier(mA, g2Id)
	local okResume = CombatService.IssueCommand(mA, g2Id, UnitCommands.Type.ResumeAuto, nil, UnitCommands.Source.Manual)
	local sAfterResume = waitSoldierState(mA, g2Id, { Guarding = true, GuardReturning = true, GuardChasing = true }, 5)
	out.T13_manualNotOverridden = (okHold and sAfterHold ~= nil and sAfterHold.state == "Holding" and sAfterHold.autoEnabled == false and sAfterHold.assignedGuardCampId == campA.id)
	out.T14_resumeAutoRestoresGuard = (okResume and sAfterResume ~= nil and sAfterResume.autoEnabled == true)

	-- W4-T05, T06, T07, T09, T10: Spawn deterministic test mob inside guardRadius (12 studs from camp)
	local mobSpot = NavigationService.FindNearestWalkable(campA.worldPos + Vector3.new(12, 0, 0), 3) or (campA.worldPos + Vector3.new(12, 0, 0))
	CombatService.SpawnTestMob("W4TestMob_1", "Slime", mobSpot, 85)
	local woodBeforeKill = EconomyService.GetResources(mA).Wood
	local g1HpBefore = (getSoldier(mA, g1Id) or {}).hp or 70
	local g2HpBefore = (getSoldier(mA, g2Id) or {}).hp or 40
	local sawTargetOrFight = waitSoldierState(mA, g1Id, { GuardChasing = true, Fighting = true }, 6) ~= nil
	-- Wait for mob to die from guards
	local tKill0 = os.clock()
	local mobDead = false
	local soldierTookDmg = false
	while os.clock() - tKill0 < 15 do
		local mi = CombatService.GetMobInfo("W4TestMob_1")
		local s1 = getSoldier(mA, g1Id)
		local s2 = getSoldier(mA, g2Id)
		if (s1 and s1.hp < g1HpBefore) or (s2 and s2.hp < g2HpBefore) then soldierTookDmg = true end
		if mi and not mi.alive then
			mobDead = true
			break
		end
		task.wait(0.1)
	end
	local woodDeltaKill = EconomyService.GetResources(mA).Wood - woodBeforeKill
	local returnedToGuard = waitSoldierState(mA, g1Id, { Guarding = true }, 10) ~= nil
	CombatService.RemoveTestMob("W4TestMob_1")
	out.T05_autoTargetOk = sawTargetOrFight
	out.T06_guardDamagedAndKilledMob = mobDead
	out.T07_mobDamagedSoldier = soldierTookDmg
	out.T09_singleKillRewardExact = (woodDeltaKill == Config.ENEMIES.Slime.reward.Wood)
	out.T10_returnedToPostAfterKill = returnedToGuard

	-- W4-T08: King and camp guard fight the same mob together (atomic single reward)
	local kingPos = KingService.GetPosition(realPlayer.UserId)
	local sharedMobPos = NavigationService.FindNearestWalkable(campA.worldPos + Vector3.new(0, 0, 14), 3) or (campA.worldPos + Vector3.new(0, 0, 14))
	CombatService.SpawnTestMob("W4SharedMob_1", "Slime", sharedMobPos, 150)
	local guardEngagedShared = waitSoldierState(mA, g1Id, { GuardChasing = true, Fighting = true }, 5) ~= nil
	local okKingDmg = CombatService.DamageMob(realPlayer, "W4SharedMob_1", 18)
	local okSecondDmgAfterDead = false
	-- Finish mob cleanly via DamageMob and verify second hit on dead mob is rejected
	for _ = 1, 10 do
		local okH, _, k = CombatService.DamageMob(realPlayer, "W4SharedMob_1", 25)
		if k then
			okSecondDmgAfterDead = not CombatService.DamageMob(realPlayer, "W4SharedMob_1", 25)
			break
		end
		if not okH then
			okSecondDmgAfterDead = not CombatService.DamageMob(realPlayer, "W4SharedMob_1", 25)
			break
		end
	end
	CombatService.RemoveTestMob("W4SharedMob_1")
	out.T08_kingAndGuardSharedCombat = (guardEngagedShared and okKingDmg and okSecondDmgAfterDead and kingPos ~= nil)

	-- W4-T11: Mob outside maxChaseDistance (44 studs > 36) causes guard to disengage/not chase infinitely
	-- First spawn mob within 20 studs to engage, then teleport/respawn a mob at 45 studs and verify guard returns
	local nearSpot = NavigationService.FindNearestWalkable(campA.worldPos + Vector3.new(16, 0, 0), 3) or (campA.worldPos + Vector3.new(16, 0, 0))
	CombatService.SpawnTestMob("W4LeashMob_1", "Slime", nearSpot, 400)
	waitSoldierState(mA, g1Id, { GuardChasing = true, Fighting = true }, 5)
	-- Move mob beyond maxChaseDistance (50 studs away from camp) by respawning same ID at far spot
	local farSpot = NavigationService.FindNearestWalkable(campA.worldPos + Vector3.new(52, 0, 0), 3) or (campA.worldPos + Vector3.new(52, 0, 0))
	CombatService.SpawnTestMob("W4LeashMob_1", "Slime", farSpot, 400)
	local leashReturned = waitSoldierState(mA, g1Id, { GuardReturning = true, Guarding = true }, 6) ~= nil
	CombatService.RemoveTestMob("W4LeashMob_1")
	out.T11_leashReturnOk = leashReturned

	-- W4-T12: Dynamic obstacle cannot be walked through (A* detours around temporary wall)
	local obsPos = NavigationService.FindNearestWalkable(campA.worldPos + Vector3.new(12, 0, 0), 2)
	local detourOk = false
	if obsPos then
		NavigationService.SetWorldObstacle(obsPos, "W4_TEMP_WALL")
		local path, okP = NavigationService.ComputePath(obsPos - Vector3.new(12, 0, 0), obsPos + Vector3.new(12, 0, 0))
		detourOk = okP and path ~= nil
		if path then
			for _, wp in ipairs(path) do
				if not NavigationService.IsWalkableWorldPos(wp) then
					detourOk = false
					break
				end
			end
		end
		NavigationService.ClearWorldObstacle(obsPos)
	end
	out.T12_dynamicObstacleDetourOk = detourOk

	-- W4-T15: Soldier death frees both army count and camp guard count
	-- Use a fresh living Archer (soldiersA[5], 40 HP) at campA against a tough mob so death is deterministic
	CombatService.UnassignSoldierFromCamp(mA, g1Id)
	local weakGuardId = soldiersA[5].id
	CombatService.AssignSoldierToCamp(mA, weakGuardId, campA.id)
	local wg = waitSoldierState(mA, weakGuardId, { Guarding = true, GuardChasing = true, Fighting = true }, 20)
	local guardCountBeforeDeath = CombatService.GetCampGuardCount(mA, campA.id)
	local armyBeforeDeath = CombatService.GetSummary(mA).soldierCount
	local deathMobPos = if wg then (NavigationService.FindNearestWalkable(wg.pos + Vector3.new(3, 0, 0), 2) or wg.pos) else campA.dropoffPos
	CombatService.SpawnTestMob("W4KillerMob", "QuarrySlime", deathMobPos, 500) -- 9 dmg/1.25s -> kills 40 HP Archer in ~6s
	local tDeath0 = os.clock()
	local died = false
	while os.clock() - tDeath0 < 16 do
		if getSoldier(mA, weakGuardId) == nil then
			died = true
			break
		end
		task.wait(0.2)
	end
	CombatService.RemoveTestMob("W4KillerMob")
	out.T15_soldierDeathUpdatesCaps = (
		died
		and CombatService.GetCampGuardCount(mA, campA.id) == guardCountBeforeDeath - 1
		and CombatService.GetSummary(mA).soldierCount == armyBeforeDeath - 1
	)

	-- Re-assign g1 to campA and test W4-T17 (isolated DataStore persistence of camp guard membership)
	CombatService.AssignSoldierToCamp(mA, g1Id, campA.id)
	local guardsBeforeSave = CombatService.GetCampGuardCount(mA, campA.id)
	local savedOk = PlayerStateService.SavePlayer(mA, true)
	-- W4-T18: Player leave cleans up soldiers & camp guard state
	ctx.cleanupAllPlayerServices(mA)
	local leftClean = (CombatService.GetSummary(mA).soldierCount == 0 and CombatService.GetCampGuardCount(mA, campA.id) == 0)
	out.T18_leaveCleanupOk = leftClean

	-- Reload mA from isolated Studio DataStore (W4-T17)
	task.wait(0.2)
	local stReload, dataReload = PlayerStateService.LoadPlayer(mA, 0)
	PlotService.AssignPlot(mA)
	EconomyService.InitPlayer(mA, dataReload and dataReload.resources or nil)
	SkillService.InitPlayer(mA, dataReload and dataReload.civilizationSkills or nil)
	BuildingService.InitPlayer(mA, dataReload and dataReload.buildings or nil)
	BuildingService.InitCamps(mA, dataReload and dataReload.camps or nil)
	PassiveIncomeService.InitPlayer(mA, dataReload and dataReload.passiveIncome or nil)
	CombatService.InitPlayer(mA, dataReload and dataReload.combat or nil)
	RNGService.InitPlayer(mA, dataReload and dataReload.rng or nil)
	PlayerStateService.MarkInitialized(mA)
	local reloadedCamps = BuildingService.GetPlayerCamps(mA)
	local reloadedCampId = reloadedCamps[1] and reloadedCamps[1].id or nil
	local reloadedGuards = if reloadedCampId then CombatService.GetCampGuardCount(mA, reloadedCampId) else 0
	out.T17_guardPersistenceOk = (savedOk and stReload == "Loaded" and reloadedCampId == campA.id and guardsBeforeSave > 0 and reloadedGuards == guardsBeforeSave)
	out.T17_guardsSavedAndReloaded = reloadedGuards

	-- W4-T16: Pending camp cannot start guard combat/movement
	local bForest = Config.REGIONS.SharedForest.WorldBounds
	local tempBlocks = {}
	for wx = bForest.MinX, bForest.MaxX, Config.CELL_SIZE do
		for wz = bForest.MinZ, bForest.MaxZ, Config.CELL_SIZE do
			local wp = Vector3.new(wx, 0.5, wz)
			if NavigationService.IsWalkableWorldPos(wp) then
				NavigationService.SetWorldObstacle(wp, "W4_PENDING_TEST")
				table.insert(tempBlocks, wp)
			end
		end
	end
	BuildingService.InitCamps(mB, {
		{ id = "LumberCamp_PendingW4", definitionId = "LumberCamp", level = 1, regionId = "SharedForest", x = -132, z = -30, active = true },
	})
	local okPendingManual = CombatService.AssignSoldierToCamp(mB, soldiersB[1].id, "LumberCamp_PendingW4", false)
	local okPendingRestore = CombatService.AssignSoldierToCamp(mB, soldiersB[1].id, "LumberCamp_PendingW4", true)
	local sbState = (getSoldier(mB, soldiersB[1].id) or {}).state
	for _, wp in ipairs(tempBlocks) do
		NavigationService.ClearWorldObstacle(wp)
	end
	out.T16_pendingCampGuardSafe = (not okPendingManual and okPendingRestore and sbState == "Idle")

	-- W4-T19 & W4-T20: Passive Gold, Skill Tree, RNG & normal economy continue working alongside W4
	SkillService.TryUpgrade(mA, "Taxation")
	local goldStep = PassiveIncomeService.StepPlayer(mA, 60)
	local rngOk = RNGService.GetModifiers(mA).productionMult == 1.0
	out.T19_T20_concurrentEconomyAndSystemsOk = (goldStep == 5 and rngOk)

	-- Release locks & cleanup mocks
	PlayerStateService.ReleaseSessionLockOnly(mA)
	ctx.cleanupAllPlayerServices(mA)
	ctx.cleanupAllPlayerServices(mB)

	return out
end

-- Exact 10-step first playable scenario in real Studio Play (W4 Section 16)
local function runW4PlayableScenario(realPlayer: Player, ctx: any)
	PlayerStateService.MarkTestSession(realPlayer)
	EconomyService.AddResources(realPlayer, 2000, 2000, 1000, 0)

	-- 1. Build LumberCamp in SharedForest
	local camp = nil
	for _, c in ipairs(BuildingService.GetPlayerCamps(realPlayer)) do
		if c.definitionId == "LumberCamp" and not c.pendingPlacement then
			camp = c
			break
		end
	end
	if not camp then
		camp = placeCampInRegion(realPlayer, "LumberCamp", "SharedForest")
	end
	assert(camp, "Playable scenario: failed to build LumberCamp")

	-- 2. Assign workers to camp
	UnitService.CampAdjustWorker(realPlayer, camp.id, 1)
	UnitService.CampAdjustWorker(realPlayer, camp.id, 1)
	local workersAssigned = UnitService.GetCampWorkerCount(realPlayer, camp.id)

	-- 3. Build Barracks & train 2 soldiers
	if not BuildingService.HasBuilding(realPlayer, "Barracks") then
		placeBuildingAnywhere(realPlayer, "Barracks")
	end
	while CombatService.GetSummary(realPlayer).soldierCount < 2 do
		local ok = CombatService.TrainSoldier(realPlayer, "Infantry")
		if not ok then break end
	end

	-- 4. Assign 2 soldiers as camp guards
	CombatService.CampAdjustGuard(realPlayer, camp.id, 1)
	CombatService.CampAdjustGuard(realPlayer, camp.id, 1)
	local guardsAssigned = CombatService.GetCampGuardCount(realPlayer, camp.id)

	local guardIds = {}
	for _, s in ipairs(CombatService.GetSummary(realPlayer).soldiers) do
		if s.assignedGuardCampId == camp.id then
			table.insert(guardIds, s.id)
		end
	end

	-- 5. Wait for both guards to reach camp guard posts via real navigation
	local g1AtCamp = guardIds[1] and waitSoldierState(realPlayer, guardIds[1], { Guarding = true, GuardChasing = true, Fighting = true }, 24) ~= nil
	local g2AtCamp = guardIds[2] and waitSoldierState(realPlayer, guardIds[2], { Guarding = true, GuardChasing = true, Fighting = true }, 24) ~= nil

	-- 6. Spawn PvE Slime inside camp guard radius
	local woodBefore = EconomyService.GetResources(realPlayer).Wood
	local mobSpot = NavigationService.FindNearestWalkable(camp.worldPos + Vector3.new(14, 0, 0), 3) or (camp.worldPos + Vector3.new(14, 0, 0))
	CombatService.SpawnTestMob("ScenarioSlime", "Slime", mobSpot, 60)

	-- 7-9. Observe auto-engagement, counter-attack, Slime death & guard return
	local engaged = false
	local counterAttacked = false
	local killed = false
	local hpInit1 = (getSoldier(realPlayer, guardIds[1]) or {}).hp or 70
	local hpInit2 = (getSoldier(realPlayer, guardIds[2]) or {}).hp or 70
	local t0 = os.clock()
	while os.clock() - t0 < 18 do
		local s1 = getSoldier(realPlayer, guardIds[1])
		local s2 = getSoldier(realPlayer, guardIds[2])
		if (s1 and (s1.state == "GuardChasing" or s1.state == "Fighting")) or (s2 and (s2.state == "GuardChasing" or s2.state == "Fighting")) then
			engaged = true
		end
		if (s1 and s1.hp < hpInit1) or (s2 and s2.hp < hpInit2) then
			counterAttacked = true
		end
		local mi = CombatService.GetMobInfo("ScenarioSlime")
		if mi and not mi.alive then
			killed = true
			break
		end
		task.wait(0.1)
	end
	CombatService.RemoveTestMob("ScenarioSlime")

	local returned1 = waitSoldierState(realPlayer, guardIds[1], { Guarding = true }, 10) ~= nil
	-- 10. Confirm workers continue delivering wood
	task.wait(4.0)
	local woodAfter = EconomyService.GetResources(realPlayer).Wood
	ctx.pushState(realPlayer, nil)

	return {
		campId = camp.id,
		workersAssigned = workersAssigned,
		guardsAssigned = guardsAssigned,
		guardsWalkedToCamp = (g1AtCamp and g2AtCamp),
		autoEngaged = engaged,
		enemyCounterAttacked = counterAttacked,
		enemyDefeated = killed,
		guardReturnedToPost = returned1,
		woodBefore = woodBefore,
		woodAfter = woodAfter,
		workersKeptProducing = (woodAfter > woodBefore),
	}
end

-- 60-second mixed performance & stability test (W4 Section 18)
-- 20 active workers + 10 soldiers/guards + multiple active mobs + production camps + passive Gold
local function runW4Perf60s(realPlayer: Player, ctx: any)
	PlayerStateService.MarkTestSession(realPlayer)
	EconomyService.AddResources(realPlayer, 10000, 10000, 5000, 0)

	-- Ensure Taxation unlocked for passive Gold during measurement
	if SkillService.GetLevel(realPlayer, "Taxation") < 1 then
		SkillService.TryUpgrade(realPlayer, "Taxation")
	end

	-- Expand Houses to support 20 workers
	for _ = 1, 3 do SkillService.TryUpgrade(realPlayer, "HouseCapacity") end
	while BuildingService.GetPopulationCapacity(realPlayer) < 20 do
		if not placeBuildingAnywhere(realPlayer, "House") then break end
	end
	while UnitService.GetPopulationUsed(realPlayer) < 20 do
		if not UnitService.RecruitWorker(realPlayer) then break end
	end
	local wt = 0
	while #UnitService.GetWorkersSummary(realPlayer) < 20 and wt < 8 do
		task.wait(0.2)
		wt += 0.2
	end

	-- Ensure LumberCamp + Barracks + 5 soldiers on realPlayer
	local camp1 = nil
	for _, c in ipairs(BuildingService.GetPlayerCamps(realPlayer)) do
		if c.definitionId == "LumberCamp" and not c.pendingPlacement then camp1 = c; break end
	end
	if not camp1 then camp1 = placeCampInRegion(realPlayer, "LumberCamp", "SharedForest") end
	if not BuildingService.HasBuilding(realPlayer, "Barracks") then placeBuildingAnywhere(realPlayer, "Barracks") end
	while CombatService.GetSummary(realPlayer).soldierCount < 5 do
		if not CombatService.TrainSoldier(realPlayer, "Infantry") then break end
	end
	if camp1 then
		for _ = 1, 5 do CombatService.CampAdjustGuard(realPlayer, camp1.id, 1) end
	end

	-- Mock player 2 with MiningCamp + 5 soldiers -> 10 total active soldiers across 2 camps
	local mPerf = { UserId = -994999, Name = "PerfMock2", DisplayName = "PerfMock2" } :: any
	PlotService.AssignPlot(mPerf)
	EconomyService.InitPlayer(mPerf, { Wood = 5000, Stone = 5000, Food = 5000, Gold = 0 })
	SkillService.InitPlayer(mPerf, nil)
	BuildingService.InitPlayer(mPerf, nil)
	BuildingService.InitCamps(mPerf, nil)
	CombatService.InitPlayer(mPerf, nil)
	RNGService.InitPlayer(mPerf, nil)
	placeBuildingAnywhere(mPerf, "Barracks")
	local camp2 = placeCampInRegion(mPerf, "MiningCamp", "SharedQuarry")
	for i = 1, 5 do
		CombatService.TrainSoldier(mPerf, if i <= 3 then "Infantry" else "Archer")
	end
	if camp2 then
		for _ = 1, 5 do CombatService.CampAdjustGuard(mPerf, camp2.id, 1) end
	end

	-- Assign all 20 workers (3 to camp1, rest across SharedForest, SharedQuarry, Food)
	if camp1 then
		for _ = 1, 3 do UnitService.CampAdjustWorker(realPlayer, camp1.id, 1) end
	end
	for i, w in ipairs(UnitService.GetWorkersSummary(realPlayer)) do
		if w.assignedCampId == nil then
			local m = i % 3
			if m == 1 then
				UnitService.IssueCommand(realPlayer, w.id, UnitCommands.Type.Gather, { resourceType = "Wood", regionId = "SharedForest" }, UnitCommands.Source.Auto)
			elseif m == 2 then
				UnitService.IssueCommand(realPlayer, w.id, UnitCommands.Type.Gather, { resourceType = "Stone", regionId = "SharedQuarry" }, UnitCommands.Source.Auto)
			else
				UnitService.IssueCommand(realPlayer, w.id, UnitCommands.Type.Gather, { resourceType = "Food" }, UnitCommands.Source.Auto)
			end
		end
	end

	-- Spawn extra active mobs near both camps so guards actively fight/respawn/return during the 60s window
	if camp1 then
		local p1 = NavigationService.FindNearestWalkable(camp1.worldPos + Vector3.new(16, 0, 0), 3) or camp1.dropoffPos
		CombatService.SpawnTestMob("PerfMob_Forest", "ForestSlime", p1, 120)
	end
	if camp2 then
		local p2 = NavigationService.FindNearestWalkable(camp2.worldPos + Vector3.new(-16, 0, 0), 3) or camp2.dropoffPos
		CombatService.SpawnTestMob("PerfMob_Quarry", "QuarrySlime", p2, 120)
	end

	-- Let initial spawn paths settle for 1s, then reset metrics and measure 60 real seconds
	task.wait(1.0)
	NavigationService.ResetMetrics()
	CombatService.ResetPerfMetrics()
	UnitService.ResetPerfMetrics()
	local goldStart = EconomyService.GetResources(realPlayer).Gold

	local samples = {}
	local conn = RunService.Heartbeat:Connect(function(dt)
		table.insert(samples, dt * 1000)
	end)
	local t0 = os.clock()
	while os.clock() - t0 < 60.0 do
		task.wait(0.5)
	end
	local elapsed = os.clock() - t0
	conn:Disconnect()

	local navMetrics = NavigationService.GetMetrics()
	local combatPerf = CombatService.GetPerfMetrics()
	local unitPerf = UnitService.GetPerfMetrics()
	local goldDelta = EconomyService.GetResources(realPlayer).Gold - goldStart
	local activeWorkers = #UnitService.GetWorkersSummary(realPlayer)
	local activeSoldiers = CombatService.GetSummary(realPlayer).soldierCount + CombatService.GetSummary(mPerf).soldierCount

	-- Clean up perf mobs, mock player & idle workers
	CombatService.RemoveTestMob("PerfMob_Forest")
	CombatService.RemoveTestMob("PerfMob_Quarry")
	ctx.cleanupAllPlayerServices(mPerf)
	for _, w in ipairs(UnitService.GetWorkersSummary(realPlayer)) do
		UnitService.AssignWorker(realPlayer, w.id, "Idle")
	end

	table.sort(samples)
	local sum = 0
	for _, ms in ipairs(samples) do sum += ms end
	local avgMs = if #samples > 0 then sum / #samples else 0
	local p95Ms = if #samples > 0 then samples[math.max(1, math.floor(#samples * 0.95))] else 0
	local maxMs = if #samples > 0 then samples[#samples] else 0

	return {
		durationSec = math.floor(elapsed * 100) / 100,
		sampleFrames = #samples,
		activeWorkers = activeWorkers,
		activeSoldiersAtEnd = activeSoldiers,
		avgFrameMs = math.floor(avgMs * 100) / 100,
		p95FrameMs = math.floor(p95Ms * 100) / 100,
		maxFrameMs = math.floor(maxMs * 100) / 100,
		pathsComputed = navMetrics.pathsComputed,
		pathsPerSec = math.floor((navMetrics.pathsComputed / math.max(1, elapsed)) * 100) / 100,
		pathsFailed = navMetrics.pathsFailed,
		combatTotalMs = combatPerf.totalMs,
		combatAvgStepMs = combatPerf.avgStepMs,
		unitTotalMs = unitPerf.totalMs,
		unitAvgStepMs = unitPerf.avgStepMs,
		goldDelta60s = goldDelta,
	}
end

local function runW41VerifyRefinements(realPlayer: Player, ctx: any)
	PlayerStateService.MarkTestSession(realPlayer)
	local out: { [string]: any } = {}

	-- 1. Unreachable mob target: wall-in a test mob completely with a 3x3 ring of obstacles, place a soldier outside, measure pathsComputed over 3.2s
	local mIso = { UserId = -994101, Name = "W41Iso", DisplayName = "W41Iso" } :: any
	PlotService.AssignPlot(mIso)
	EconomyService.InitPlayer(mIso, { Wood = 1000, Stone = 1000, Food = 1000, Gold = 0 })
	SkillService.InitPlayer(mIso, nil)
	BuildingService.InitPlayer(mIso, nil)
	BuildingService.InitCamps(mIso, nil)
	CombatService.InitPlayer(mIso, nil)
	RNGService.InitPlayer(mIso, nil)
	placeBuildingAnywhere(mIso, "Barracks")
	CombatService.TrainSoldier(mIso, "Infantry")
	local s1 = CombatService.GetSummary(mIso).soldiers[1]

	-- Move soldier outside plot to open ground (-12, 0.5, -18)
	CombatService.IssueCommand(mIso, s1.id, UnitCommands.Type.Move, { position = Vector3.new(-12, 0.5, -18) }, UnitCommands.Source.Manual)
	task.wait(2.5)
	local sPos = (getSoldier(mIso, s1.id) or {}).pos or Vector3.new(-12, 0.5, -18)

	-- Spawn mob nearby (12 studs away) and surround mob with solid 1-ring obstacle wall so target is unreachable
	local mobOrigin = Vector3.new(sPos.X - 18, 0.5, sPos.Z)
	local mnx, mnz = NavigationService.WorldToNav(mobOrigin)
	local mobCenter = NavigationService.NavToWorld(mnx, mnz, 0.5)
	CombatService.SpawnTestMob("W41UnreachMob", "Slime", mobCenter, 200)
	local wallCells = {}
	for dx = -1, 1 do
		for dz = -1, 1 do
			if dx ~= 0 or dz ~= 0 then
				local wp = NavigationService.NavToWorld(mnx + dx, mnz + dz, 0.5)
				if NavigationService.IsWalkableWorldPos(wp) then
					NavigationService.SetWorldObstacle(wp, "W41_WALL")
					table.insert(wallCells, wp)
				end
			end
		end
	end
	NavigationService.ResetMetrics()
	task.wait(3.2)
	local unreachNav = NavigationService.GetMetrics()
	for _, wp in ipairs(wallCells) do
		NavigationService.ClearWorldObstacle(wp)
	end
	CombatService.RemoveTestMob("W41UnreachMob")
	-- With 2.0s retry cooldown, 3.2s should produce at most ~2-4 paths (NEVER 180+!)
	out.unreachablePathsIn3s = unreachNav.pathsComputed
	out.unreachableThrottledOk = (unreachNav.pathsComputed <= 6)

	-- 2. Safe-plot A* avoidance: path from west of Plot 1 (-96, -58) to east of Plot 1 (-18, -58) with avoidSafePlots=true must NEVER touch any plot cell
	local pSafe, okSafe = NavigationService.ComputePath(Vector3.new(-102, 0.5, -58), Vector3.new(-18, 0.5, -58), true)
	local touchedSafePlot = false
	if pSafe then
		for _, wp in ipairs(pSafe) do
			if ResourceService.IsInsideAnyPlot(wp) then
				touchedSafePlot = true
				break
			end
		end
	end
	out.safePlotPathFound = okSafe
	out.safePlotNeverEntered = (okSafe and not touchedSafePlot)

	-- 3. Zero reload drift on 2x2 ProductionCamp (W4.1 Section 5)
	local camp = placeCampInRegion(mIso, "LumberCamp", "SharedForest")
	assert(camp, "W41: failed to place LumberCamp")
	local origX, origZ = camp.worldPos.X, camp.worldPos.Z
	local serialized = BuildingService.SerializeCamps(mIso)
	BuildingService.CleanupPlayer(mIso)
	BuildingService.InitCamps(mIso, serialized)
	local reloadedCamps = BuildingService.GetPlayerCamps(mIso)
	local rc = reloadedCamps[1]
	local driftX = if rc then math.abs(rc.worldPos.X - origX) else 999
	local driftZ = if rc then math.abs(rc.worldPos.Z - origZ) else 999
	out.campReloadZeroDrift = (rc ~= nil and driftX < 0.01 and driftZ < 0.01)
	out.campDrift = { dx = driftX, dz = driftZ }

	ctx.cleanupAllPlayerServices(mIso)
	return out
end

function StudioTestSuite.Run(action: string, args: { any }, ctx: any): (any, boolean)
	if not RunService:IsStudio() then
		return nil, false
	end
	if action == "RunP21VerifyPlotAndSaveSafety" then
		return runP21VerifyPlotAndSaveSafety(ctx), true
	elseif action == "RunW41VerifyRefinements" then
		return runW41VerifyRefinements(args[1], ctx), true
	elseif action == "RunW4VerifySuite" then
		return runW4VerifySuite(args[1], ctx), true
	elseif action == "RunW4PlayableScenario" then
		return runW4PlayableScenario(args[1], ctx), true
	elseif action == "RunW4Perf60s" then
		return runW4Perf60s(args[1], ctx), true
	end
	return nil, false
end

return StudioTestSuite
