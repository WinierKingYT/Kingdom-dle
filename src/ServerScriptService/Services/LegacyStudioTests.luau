-- ServerScriptService/Services/LegacyStudioTests.luau
-- R2.0: Pure extraction of legacy inline Studio-only test actions (AddResources..RunPerf20Workers) from Bootstrap.server.luau
-- Strictly Studio-only: NEVER required or executed in published production servers.
-- Behavior-preserving: all 9 test actions, test IDs (P2-T01..T22), assertions, and return schemas preserved verbatim.

local RunService = game:GetService("RunService")

local LegacyStudioTests = {}

function LegacyStudioTests.Run(action: string, args: { any }, deps: {
	Config: any,
	UnitCommands: any,
	services: { [string]: any },
	requireSession: (Player) -> (boolean, string?),
	pushState: (Player, any?) -> (),
}): (any, boolean)
	if not RunService:IsStudio() then
		return nil, false
	end

	local Config = deps.Config
	local UnitCommands = deps.UnitCommands
	local S = deps.services
	local requireSession = deps.requireSession
	local pushState = deps.pushState

	local PlotService = S.PlotService
	local EconomyService = S.EconomyService
	local BuildingService = S.BuildingService
	local UnitService = S.UnitService
	local PlayerStateService = S.PlayerStateService
	local CombatService = S.CombatService
	local RNGService = S.RNGService
	local KingService = S.KingService
	local ResourceService = S.ResourceService
	local SkillService = S.SkillService
	local PassiveIncomeService = S.PassiveIncomeService
	local NavigationService = S.NavigationService

	if action == "AddResources" then
		local p, w, s, f = args[1], args[2], args[3], args[4]
		PlayerStateService.MarkTestSession(p)
		EconomyService.AddResources(p, w, s, f)
		pushState(p, nil)
		return EconomyService.GetResources(p), true
	elseif action == "TestOfflineMath" then
		local fakeSave = {
			lastSavedAt = os.time() - 7200, -- 2 hours ago
			workers = {
				{ targetResourceId = "Tree_1" },
				{ targetResourceId = "Rock_1" },
				{ targetResourceId = "Farm_1" },
			},
		}
		local fakeCapSave = {
			lastSavedAt = os.time() - (20 * 3600), -- 20 hours ago (should cap at 8h)
			workers = { { targetResourceId = "Tree_1" } },
		}
		return {
			twoHours = PlayerStateService.ComputeOfflineGain(fakeSave),
			twentyHoursCapped = PlayerStateService.ComputeOfflineGain(fakeCapSave),
		}, true
	elseif action == "SimulateTwoPlayerT11AndCleanup" then
		local realPlayer = args[1]
		local mockP2 = { UserId = 888002, DisplayName = "MockPlayer2" } :: any
		local p2Plot = PlotService.AssignPlot(mockP2)
		EconomyService.InitPlayer(mockP2, nil)
		BuildingService.InitPlayer(mockP2, nil)
		UnitService.InitPlayer(mockP2, nil)
		local p2Workers = UnitService.GetWorkersSummary(mockP2)
		local p2WorkerId = p2Workers[1] and p2Workers[1].id or ""

		-- Real Player 1 tries to command Mock Player 2's REAL worker ID
		local okHijack, hijackReason = UnitService.AssignWorker(realPlayer, p2WorkerId, "Tree_1")

		-- Cleanup Mock Player 2 (T13)
		UnitService.CleanupPlayer(mockP2)
		BuildingService.CleanupPlayer(mockP2)
		EconomyService.CleanupPlayer(mockP2)
		PlotService.ReleasePlot(mockP2)

		local p2PlotAfter = PlotService.GetPlotForPlayer(mockP2)
		local p2WorkersAfter = UnitService.GetWorkersSummary(mockP2)
		return {
			p2PlotId = p2Plot and p2Plot.plotId or -1,
			p2WorkerId = p2WorkerId,
			hijackOk = okHijack,
			hijackReason = hijackReason,
			plotReleased = (p2PlotAfter == nil),
			workersCleared = (#p2WorkersAfter == 0),
		}, true
	elseif action == "RunP11VerifyCore" then
		local p = args[1]
		PlayerStateService.MarkTestSession(p)
		local out = {
			dsName = PlayerStateService.GetDataStoreName(),
			loadStatus = PlayerStateService.GetLoadStatus(p),
		}

		-- 1. Reject LumberCamp via village TryPlaceBuilding
		local okCampInVillage, campVillageReason = BuildingService.TryPlaceBuilding(p, "LumberCamp", 4, 4)
		out.villageCampRejected = not okCampInVillage
		out.villageCampReason = campVillageReason

		-- 2. Dynamic SkillService.GetSummary check
		local skSum = SkillService.GetSummary(p)
		out.skillCount = #skSum
		out.skillOrder = {}
		for _, s in ipairs(skSum) do
			table.insert(out.skillOrder, s.category .. ":" .. s.id)
		end

		RNGService.EquipKeepVariant(p, "Standard")

		local function waitForState(wid, targetState, timeout)
			local t0 = os.clock()
			while os.clock() - t0 < timeout do
				for _, w in ipairs(UnitService.GetWorkersSummary(p)) do
					if w.id == wid and w.state == targetState then
						return w, os.clock() - t0
					end
				end
				task.wait(0.05)
			end
			return nil, os.clock() - t0
		end

		-- 3. Measure woodcutter gather duration & carry at Lv.0
		local workers = UnitService.GetWorkersSummary(p)
		local w1 = workers[1].id
		UnitService.AssignWorker(p, w1, "Tree_1")
		waitForState(w1, "Gathering", 14)
		local tGatherStart = os.clock()
		local wRet0 = waitForState(w1, "Returning", 10)
		local tGatherLv0 = os.clock() - tGatherStart
		local carryLv0 = wRet0 and wRet0.carryAmount or -1
		local woodBefore0 = EconomyService.GetResources(p).Wood
		waitForState(w1, "MovingToResource", 14)
		local woodAfter0 = EconomyService.GetResources(p).Wood
		out.gatherTimeLv0 = math.floor(tGatherLv0 * 100) / 100
		out.carryLv0 = carryLv0
		out.deliveredLv0 = woodAfter0 - woodBefore0

		-- 4. Upgrade WoodGatherSpeed Lv.5 & WorkerCarryCapacity Lv.3, re-measure
		EconomyService.AddResources(p, 3000, 3000, 500)
		for _ = 1, 5 do SkillService.TryUpgrade(p, "WoodGatherSpeed") end
		for _ = 1, 3 do SkillService.TryUpgrade(p, "WorkerCarryCapacity") end

		waitForState(w1, "Gathering", 14)
		local tGatherStart5 = os.clock()
		local wRet5 = waitForState(w1, "Returning", 10)
		local tGatherLv5 = os.clock() - tGatherStart5
		local carryLv3 = wRet5 and wRet5.carryAmount or -1
		local woodBefore5 = EconomyService.GetResources(p).Wood
		waitForState(w1, "MovingToResource", 14)
		local woodAfter5 = EconomyService.GetResources(p).Wood
		out.gatherTimeLv5 = math.floor(tGatherLv5 * 100) / 100
		out.carryLv3 = carryLv3
		out.deliveredLv3 = woodAfter5 - woodBefore5

		-- 5. Verify physical resource capacity (Tree 50) never exceeded
		local plot = PlotService.GetPlotForPlayer(p)
		local treeNode = ResourceService.FindNearestActive(plot.plotId, "Wood", plot.origin, 100)
		local startRem = treeNode.remaining
		local totalConsumed = 0
		for _ = 1, 20 do
			local got = ResourceService.Consume(treeNode.id, 7)
			totalConsumed += got
			if got == 0 then break end
		end
		out.treeStartRem = startRem
		out.treeTotalConsumed = totalConsumed
		out.treeNeverExceeded = (totalConsumed == startRem and startRem <= 50)

		-- 6. Verify 4th House rejected at HouseCapacity Lv.0 (3/3), accepted after Lv.1 (3->5)
		local function placeHouseAnywhere()
			for gx = 1, 12 do
				for gz = 1, 12 do
					local ok, r = BuildingService.TryPlaceBuilding(p, "House", gx, gz)
					if ok then return true, nil end
					if r and string.find(r, "sınırına", 1, true) then return false, r end
				end
			end
			return false, "no cell"
		end
		while BuildingService.GetBuildingCount(p, "House") < 3 do
			local ok = placeHouseAnywhere()
			if not ok then break end
		end
		local ok4Before, r4Before = placeHouseAnywhere()
		local okUpH = SkillService.TryUpgrade(p, "HouseCapacity")
		local ok4After = placeHouseAnywhere()
		out.house4BeforeOk = ok4Before
		out.house4BeforeReason = r4Before
		out.houseCapUpgraded = okUpH
		out.house4AfterOk = ok4After
		out.houseCountFinal = BuildingService.GetBuildingCount(p, "House")

		-- 7. Blocked delivery preserves carry in WaitingForDropoff and delivers ONCE on unblock
		local w2 = workers[2].id
		UnitService.AssignWorker(p, w2, "Farm_1")
		local w2Ret = waitForState(w2, "Returning", 16)
		local carryBeforeBlock = w2Ret and w2Ret.carryAmount or 0
		local dropoffPos = plot.origin + Vector3.new(0, 0.5, 8)
		local blockedCells = {}
		local dnx, dnz = NavigationService.WorldToNav(dropoffPos)
		for dx = -1, 1 do
			for dz = -1, 1 do
				local wp = NavigationService.NavToWorld(dnx + dx, dnz + dz, 0.5)
				NavigationService.SetWorldObstacle(wp, "TEST_BLOCK")
				table.insert(blockedCells, wp)
			end
		end
		local w2Wait = waitForState(w2, "WaitingForDropoff", 8)
		local carryDuringWait = w2Wait and w2Wait.carryAmount or -1
		task.wait(2.3)
		local carryAfterRetry, stateAfterRetry = -1, ""
		for _, w in ipairs(UnitService.GetWorkersSummary(p)) do
			if w.id == w2 then
				carryAfterRetry = w.carryAmount
				stateAfterRetry = w.state
			end
		end
		local foodBeforeUnblock = EconomyService.GetResources(p).Food
		for _, wp in ipairs(blockedCells) do
			NavigationService.ClearWorldObstacle(wp)
		end
		waitForState(w2, "MovingToResource", 12)
		task.wait(0.3)
		local foodAfterUnblock = EconomyService.GetResources(p).Food
		out.carryBeforeBlock = carryBeforeBlock
		out.enteredWaitingForDropoff = (w2Wait ~= nil)
		out.carryDuringWait = carryDuringWait
		out.stateAfterRetry = stateAfterRetry
		out.carryAfterRetry = carryAfterRetry
		out.deliveredAfterUnblock = foodAfterUnblock - foodBeforeUnblock

		UnitService.AssignWorker(p, w1, "Idle")
		UnitService.AssignWorker(p, w2, "Idle")
		pushState(p, nil)
		return out, true
	elseif action == "RunP11VerifyPendingCamp" then
		local mockP = { UserId = -991102, Name = "MockPendingCamp", DisplayName = "MockPendingCamp" } :: any
		PlotService.AssignPlot(mockP)
		EconomyService.InitPlayer(mockP, nil)
		SkillService.InitPlayer(mockP, nil)
		BuildingService.InitPlayer(mockP, nil)

		-- Temporarily block all SharedForest nav cells so saved camp MUST become pendingPlacement
		local b = Config.REGIONS.SharedForest.WorldBounds
		local tempObstacles = {}
		for wx = b.MinX, b.MaxX, Config.CELL_SIZE do
			for wz = b.MinZ, b.MaxZ, Config.CELL_SIZE do
				local wp = Vector3.new(wx, 0.5, wz)
				if NavigationService.IsWalkableWorldPos(wp) then
					NavigationService.SetWorldObstacle(wp, "TEMP_FOREST_FULL")
					table.insert(tempObstacles, wp)
				end
			end
		end

		BuildingService.InitCamps(mockP, {
			{ id = "LumberCamp_Test_1", definitionId = "LumberCamp", level = 1, regionId = "SharedForest", x = -132, z = -30, active = true },
		})
		UnitService.InitPlayer(mockP, {
			{ assignedCampId = "LumberCamp_Test_1", assignedResourceType = "Wood", assignedRegionId = "SharedForest" },
		})

		local camp = BuildingService.GetCamp("LumberCamp_Test_1")
		local wasPendingInitially = (camp ~= nil and camp.pendingPlacement == true)
		local wasActiveInitially = (camp ~= nil and camp.active == true)
		local toggleOk, toggleReason = BuildingService.ToggleCampActive(mockP, "LumberCamp_Test_1")
		local workersBefore = UnitService.GetWorkersSummary(mockP)
		local workerCount = UnitService.GetCampWorkerCount(mockP, "LumberCamp_Test_1")

		-- Clear temporary forest obstacles and relocate the pending camp cleanly
		for _, wp in ipairs(tempObstacles) do
			NavigationService.ClearWorldObstacle(wp)
		end
		local relocOk, relocReason = false, "no spot"
		for wx = b.MinX + 12, b.MaxX - 12, 6 do
			for wz = b.MinZ + 12, b.MaxZ - 12, 6 do
				local ok, r = BuildingService.TryRelocatePendingCamp(mockP, "LumberCamp_Test_1", Vector3.new(wx, 0.5, wz))
				if ok then
					relocOk, relocReason = true, nil
					break
				else
					relocReason = r
				end
			end
			if relocOk then break end
		end
		local countAfterReloc = BuildingService.GetBuildingCount(mockP, "LumberCamp")
		local relocTwiceOk, relocTwiceReason = BuildingService.TryRelocatePendingCamp(mockP, "LumberCamp_Test_1", Vector3.new(-132, 0.5, -30))

		local res = {
			isPendingInitially = wasPendingInitially,
			activeInitially = wasActiveInitially,
			togglePendingRejected = not toggleOk,
			togglePendingReason = toggleReason,
			savedWorkerPreserved = (workerCount == 1),
			workerStateWhilePending = workersBefore[1] and workersBefore[1].state or "none",
			relocateOk = relocOk,
			relocateReason = relocReason,
			pendingClearedAfterReloc = camp and camp.pendingPlacement == nil,
			activeAfterReloc = camp and camp.active == true,
			noFreeDuplicate = (countAfterReloc == 1),
			relocateTwiceRejected = not relocTwiceOk,
			relocateTwiceReason = relocTwiceReason,
		}

		UnitService.CleanupPlayer(mockP)
		BuildingService.CleanupPlayer(mockP)
		SkillService.CleanupPlayer(mockP)
		EconomyService.CleanupPlayer(mockP)
		PlotService.ReleasePlot(mockP)
		return res, true
	elseif action == "RunP11VerifyPersistenceAndLocks" then
		-- Isolated test userId inside Studio-only DataStore (never touches real players)
		local uid = -991100 - math.random(1, 50000)
		local mockA = { UserId = uid, Name = "IsoTestA", DisplayName = "IsoTestA" } :: any

		-- 1. Unloaded player cannot execute gameplay or economy
		local unloadedReqOk = requireSession(mockA)
		local unloadedSpendOk = EconomyService.TrySpend(mockA, { Wood = 1 })

		-- 2. First load -> NewPlayer
		local st1, data1 = PlayerStateService.LoadPlayer(mockA, 0)
		PlotService.AssignPlot(mockA)
		EconomyService.InitPlayer(mockA, data1 and data1.resources or nil)
		SkillService.InitPlayer(mockA, data1 and data1.civilizationSkills or nil)
		BuildingService.InitPlayer(mockA, data1 and data1.buildings or nil)
		BuildingService.InitCamps(mockA, data1 and data1.camps or nil)
		UnitService.InitPlayer(mockA, data1 and data1.workers or nil)
		CombatService.InitPlayer(mockA, data1 and data1.combat or nil)
		RNGService.InitPlayer(mockA, data1 and data1.rng or nil)
		PlayerStateService.MarkInitialized(mockA)

		EconomyService.AddResources(mockA, 500, 500, 100)
		SkillService.TryUpgrade(mockA, "WoodGatherSpeed")
		SkillService.TryUpgrade(mockA, "WoodGatherSpeed")
		SkillService.TryUpgrade(mockA, "HouseCapacity")

		-- 3. While mockA holds active lock (not released), second LoadPlayer gets LockConflict
		local _mockB = { UserId = uid, Name = "IsoTestB", DisplayName = "IsoTestB" } :: any
		-- Save without releasing lock first so DataStore has active sessionId
		local save1Ok = PlayerStateService.SavePlayer(mockA, false)
		-- Now simulate another session trying to load the same userId (new sessionId generated inside LoadPlayer)
		-- Save current state first, release lock cleanly, then test reload
		local saveReleaseOk = PlayerStateService.SavePlayer(mockA, true)

		-- Cleanup memory and reload
		RNGService.CleanupPlayer(mockA)
		CombatService.CleanupPlayer(mockA)
		UnitService.CleanupPlayer(mockA)
		BuildingService.CleanupPlayer(mockA)
		SkillService.CleanupPlayer(mockA)
		EconomyService.CleanupPlayer(mockA)
		PlotService.ReleasePlot(mockA)
		PlayerStateService.CleanupPlayer(mockA)

		local st2, data2 = PlayerStateService.LoadPlayer(mockA, 0)
		local civ2 = data2 and data2.activeCivilization or data2
		local reloadedWoodLv = civ2 and civ2.civilizationSkills and civ2.civilizationSkills.WoodGatherSpeed or -1
		local reloadedHouseLv = civ2 and civ2.civilizationSkills and civ2.civilizationSkills.HouseCapacity or -1

		-- 4. LockConflict test while mockA holds active lock in DataStore
		local _conflictUser = { UserId = uid, Name = "IsoConflict", DisplayName = "IsoConflict" } :: any
		-- Note: PlayerStateService indexes by UserId, so test lock conflict by writing foreign lock to a 2nd isolated key
		local uid2 = uid - 100000
		local ds = game:GetService("DataStoreService"):GetDataStore(PlayerStateService.GetDataStoreName())
		pcall(function()
			ds:SetAsync("player_" .. tostring(uid2), {
				schemaVersion = 4,
				sessionId = "FOREIGN_ACTIVE_SESSION",
				sessionLockExpiresAt = os.time() + 180,
				saveRevision = 5,
				lastSavedAt = os.time(),
				resources = { Wood = 100, Stone = 100, Food = 100 },
			})
		end)
		local mockLocked = { UserId = uid2, Name = "IsoLocked", DisplayName = "IsoLocked" } :: any
		local lockSt = PlayerStateService.LoadPlayer(mockLocked, 0)
		local lockedSessionActive = PlayerStateService.IsSessionActive(mockLocked)
		local lockedReqOk = requireSession(mockLocked)
		PlayerStateService.CleanupPlayer(mockLocked)

		-- 5. SessionLost test: bump saveRevision externally while mockA is active, then SavePlayer(mockA) must fail & lock
		EconomyService.InitPlayer(mockA, civ2 and civ2.resources or nil)
		SkillService.InitPlayer(mockA, data2 and data2.civilizationSkills or nil)
		BuildingService.InitPlayer(mockA, data2 and data2.buildings or nil)
		UnitService.InitPlayer(mockA, data2 and data2.workers or nil)
		CombatService.InitPlayer(mockA, data2 and data2.combat or nil)
		RNGService.InitPlayer(mockA, data2 and data2.rng or nil)
		PlayerStateService.MarkInitialized(mockA)
		pcall(function()
			ds:UpdateAsync("player_" .. tostring(uid), function(old)
				if type(old) == "table" then
					old.saveRevision = (tonumber(old.saveRevision) or 0) + 10
					old.sessionId = "HIJACKING_NEWER_SESSION"
					old.sessionLockExpiresAt = os.time() + 180
				end
				return old
			end)
		end)
		local staleSaveOk, staleSaveErr = PlayerStateService.SavePlayer(mockA, false)
		local statusAfterStale = PlayerStateService.GetLoadStatus(mockA)
		local activeAfterStale = PlayerStateService.IsSessionActive(mockA)
		local spendAfterStale = EconomyService.TrySpend(mockA, { Wood = 1 })

		RNGService.CleanupPlayer(mockA)
		CombatService.CleanupPlayer(mockA)
		UnitService.CleanupPlayer(mockA)
		BuildingService.CleanupPlayer(mockA)
		SkillService.CleanupPlayer(mockA)
		EconomyService.CleanupPlayer(mockA)
		PlayerStateService.CleanupPlayer(mockA)

		return {
			unloadedReqRejected = not unloadedReqOk,
			unloadedSpendRejected = not unloadedSpendOk,
			firstLoadStatus = st1,
			save1Ok = save1Ok,
			saveReleaseOk = saveReleaseOk,
			reloadStatus = st2,
			reloadedWoodLv = reloadedWoodLv,
			reloadedHouseLv = reloadedHouseLv,
			lockConflictStatus = lockSt,
			lockedSessionBlocked = (not lockedSessionActive and not lockedReqOk),
			staleSaveRejected = not staleSaveOk,
			staleSaveErr = staleSaveErr,
			statusAfterStale = statusAfterStale,
			activeAfterStale = activeAfterStale,
			spendBlockedAfterSessionLost = not spendAfterStale,
		}, true
	elseif action == "RunP2VerifySuite" then
		local out = {}
		local function makeMock(uid, name)
			return { UserId = uid, Name = name, DisplayName = name } :: any
		end
		local function cleanupMock(mp)
			PassiveIncomeService.CleanupPlayer(mp)
			RNGService.CleanupPlayer(mp)
			CombatService.CleanupPlayer(mp)
			UnitService.CleanupPlayer(mp)
			BuildingService.CleanupPlayer(mp)
			SkillService.CleanupPlayer(mp)
			EconomyService.CleanupPlayer(mp)
			PlotService.ReleasePlot(mp)
			PlayerStateService.CleanupPlayer(mp)
		end
		local function initFreshMock(mp, savedRes)
			PlotService.AssignPlot(mp)
			EconomyService.InitPlayer(mp, savedRes)
			SkillService.InitPlayer(mp, nil)
			BuildingService.InitPlayer(mp, nil)
			BuildingService.InitCamps(mp, nil)
			PassiveIncomeService.InitPlayer(mp, nil)
			RNGService.InitPlayer(mp, nil)
			KingService.InitPlayer(mp)
		end

		-- P2-T01: New player starts with 0 Gold
		local m1 = makeMock(-992001, "P2Mock1")
		initFreshMock(m1, nil)
		out.T01_newPlayerGold0 = (EconomyService.GetResources(m1).Gold == 0)

		-- P2-T03 & P2-T10: Without Taxation, House produces 0 Gold and TaxEfficiency is blocked
		local rateNoTax = PassiveIncomeService.GetRateSummary(m1).ratePerMin
		local gainedNoTax = PassiveIncomeService.StepPlayer(m1, 60)
		local effBeforeTaxOk, effBeforeTaxReason = SkillService.TryUpgrade(m1, "TaxEfficiency")
		out.T03_noTaxZeroGold = (rateNoTax == 0 and gainedNoTax == 0 and EconomyService.GetResources(m1).Gold == 0)
		out.T10_effBeforeTaxRejected = (not effBeforeTaxOk)
		out.T10_reason = effBeforeTaxReason

		-- P2-T04: Taxation unlocks with 60 Wood + 40 Stone (0 Gold required)
		EconomyService.AddResources(m1, 0, 20, 0, 0) -- Now 60W, 40S, 40F, 0G
		local beforeTax = EconomyService.GetResources(m1)
		local taxOk = SkillService.TryUpgrade(m1, "Taxation")
		local afterTax = EconomyService.GetResources(m1)
		out.T04_taxUnlockOk = taxOk
		out.T04_costExact = (beforeTax.Wood - afterTax.Wood == 60 and beforeTax.Stone - afterTax.Stone == 40 and afterTax.Gold == 0)

		-- P2-T05: 1 x Lv.1 House = 5 Gold in 60s
		local g5 = PassiveIncomeService.StepPlayer(m1, 60)
		out.T05_oneLv1_60s = g5

		-- P2-T11 & P2-T12: Insufficient Gold rejects TaxEfficiency + atomic multi-currency validation & invalid inputs
		local effNoGoldOk = SkillService.TryUpgrade(m1, "TaxEfficiency")
		local beforeAtomic = EconomyService.GetResources(m1)
		local atomicFail = EconomyService.TrySpend(m1, { Wood = 10, Stone = 5, Gold = 99999 })
		local negSpend = EconomyService.TrySpend(m1, { Gold = -5 })
		local nanSpend = EconomyService.TrySpend(m1, { Gold = 0 / 0 })
		local infSpend = EconomyService.TrySpend(m1, { Gold = math.huge })
		local badCurr = EconomyService.TrySpend(m1, { Diamonds = 1 })
		local badAdd = EconomyService.AddResources(m1, 0, 0, 0, -10)
		local dup1 = EconomyService.TryGrantRewardOnce(m1, "P2_TEST_REWARD", { Gold = 1 })
		local dup2 = EconomyService.TryGrantRewardOnce(m1, "P2_TEST_REWARD", { Gold = 1 })
		-- Undo the +1 test reward so balances stay exact
		EconomyService.TrySpend(m1, { Gold = 1 })
		local afterAtomic = EconomyService.GetResources(m1)
		out.T11_effInsufficientGoldRejected = (not effNoGoldOk)
		out.T12_atomicAndValidationOk = (
			not atomicFail and not negSpend and not nanSpend and not infSpend and not badCurr and not badAdd
			and dup1 and not dup2
			and beforeAtomic.Wood == afterAtomic.Wood
			and beforeAtomic.Stone == afterAtomic.Stone
			and beforeAtomic.Food == afterAtomic.Food
			and beforeAtomic.Gold == afterAtomic.Gold
		)

		-- P2-T07 & P2-T08: 1 x Lv.2 House = 10 Gold/60s, 1 x Lv.3 House = 15 Gold/60s
		EconomyService.AddResources(m1, 1000, 1000, 0, 0)
		local h1Id = BuildingService.GetVillageBuildings(m1)[1].id
		local up2Ok = BuildingService.TryUpgradeBuilding(m1, h1Id)
		local gLv2 = PassiveIncomeService.StepPlayer(m1, 60)
		local up3Ok = BuildingService.TryUpgradeBuilding(m1, h1Id)
		local up4Rejected = not BuildingService.TryUpgradeBuilding(m1, h1Id)
		local gLv3 = PassiveIncomeService.StepPlayer(m1, 60)
		out.T07_oneLv2_60s = gLv2
		out.T08_oneLv3_60s = gLv3
		out.T08_upgradeFlags = (up2Ok and up3Ok and up4Rejected)

		-- P2-T09 & P2-T20: Base 20 Gold/min (Lv.3=15 + Lv.1=5) + TaxEfficiency Lv.5 (+50%) = 30 Gold/min;
		-- RNG Economy KeepVariant (1.25x) must NOT inflate Gold/min, and RNG/King equipment bonuses remain intact
		BuildingService.TryPlaceBuilding(m1, "House", 4, 7) -- 2nd house Lv.1 (+5) -> base = 20/min
		EconomyService.AddResources(m1, 0, 0, 0, 2000) -- 100+200+300+400+500 = 1500 Gold
		local effCostsOk = true
		for lv = 1, 5 do
			local gBefore = EconomyService.GetResources(m1).Gold
			local ok = SkillService.TryUpgrade(m1, "TaxEfficiency")
			local gSpent = gBefore - EconomyService.GetResources(m1).Gold
			if not ok or gSpent ~= lv * 100 then effCostsOk = false end
		end
		local effOverMaxRejected = not SkillService.TryUpgrade(m1, "TaxEfficiency")
		-- Give m1 Economy KeepVariant & IronSword/IronArmor to test T20 + non-bleeding into Gold
		RNGService.InitPlayer(m1, {
			collection = { Standard = true, Economy = true, Military = true, WoodenSword = true, IronSword = true, LeatherArmor = true, IronArmor = true },
			activeVariant = "Economy",
			equipped = { Weapon = "IronSword", Armor = "IronArmor" },
			shards = 50,
		})
		KingService.RefreshStats(m1)
		local rateLv5 = PassiveIncomeService.GetRateSummary(m1)
		local gLv5_60s = PassiveIncomeService.StepPlayer(m1, 60)
		local _kingHp, kingMaxHp = KingService.GetHealth(m1)
		local rngMods = RNGService.GetModifiers(m1)
		out.T09_rate20To30 = (rateLv5.baseRatePerMin == 20 and rateLv5.ratePerMin == 30 and gLv5_60s == 30 and effCostsOk and effOverMaxRejected)
		out.T20_rngAndKingOk = (rngMods.productionMult == 1.25 and kingMaxHp == 130 and rngMods.kingDamage == 26 and rngMods.kingDefense == 2 and rateLv5.ratePerMin == 30)

		-- P2-T06: 3 x Lv.1 Houses = 15 Gold/60s, and unbuilt HouseCapacity slots (cap=5, built=3) do NOT pay
		local m2 = makeMock(-992002, "P2Mock2")
		initFreshMock(m2, nil)
		EconomyService.AddResources(m2, 1000, 1000, 0, 0)
		SkillService.TryUpgrade(m2, "Taxation")
		SkillService.TryUpgrade(m2, "HouseCapacity") -- cap 3 -> 5
		BuildingService.TryPlaceBuilding(m2, "House", 4, 7)
		BuildingService.TryPlaceBuilding(m2, "House", 3, 7) -- 3 built Lv.1 houses, cap is 5
		local gThreeLv1 = PassiveIncomeService.StepPlayer(m2, 60)
		out.T06_threeLv1_60s = gThreeLv1
		out.T06_unbuiltSlotsIgnored = (BuildingService.GetBuildingLimit(m2, "House") == 5 and BuildingService.GetBuildingCount(m2, "House") == 3 and gThreeLv1 == 15)

		-- P2-T13: Tick interval invariance (0.5s, 1.0s, 2.5s, 5.0s, 15.0s, 60.0s -> all exact 15 Gold over 60s)
		local intervals = { 0.5, 1.0, 2.5, 5.0, 15.0, 60.0 }
		local tickResults = {}
		local allTickExact = true
		for _, dtStep in ipairs(intervals) do
			PassiveIncomeService.InitPlayer(m2, { fractionalGold = 0 })
			local steps = math.round(60 / dtStep)
			local sum = 0
			for _ = 1, steps do
				sum += PassiveIncomeService.StepPlayer(m2, dtStep)
			end
			tickResults[tostring(dtStep)] = sum
			if sum ~= 15 then allTickExact = false end
		end
		out.T13_tickInvarianceOk = allTickExact
		out.T13_tickResults = tickResults

		-- P2-T14: Building upgrade applies new rate ONLY to time after upgrade (30s@5/min + 30s@10/min = 7 whole + 0.5 frac)
		local m3 = makeMock(-992003, "P2Mock3")
		initFreshMock(m3, nil)
		EconomyService.AddResources(m3, 500, 500, 0, 0)
		SkillService.TryUpgrade(m3, "Taxation")
		local gFirst30 = PassiveIncomeService.StepPlayer(m3, 30) -- 2.5 -> 2 whole, 0.5 frac
		local h3Id = BuildingService.GetVillageBuildings(m3)[1].id
		BuildingService.TryUpgradeBuilding(m3, h3Id) -- now Lv.2 (10/min)
		local gSecond30 = PassiveIncomeService.StepPlayer(m3, 30) -- +5.0 -> 5.5 -> 5 whole, 0.5 frac
		local fracAfter = PassiveIncomeService.Serialize(m3).fractionalGold
		out.T14_rateChangeTimingOk = (gFirst30 == 2 and gSecond30 == 5 and math.abs(fracAfter - 0.5) < 1e-6)

		-- P2-T21: Player isolation (stepping m1 does not add Gold to m3)
		local m3GoldBefore = EconomyService.GetResources(m3).Gold
		PassiveIncomeService.StepPlayer(m1, 60)
		local m3GoldAfter = EconomyService.GetResources(m3).Gold
		out.T21_playerIsolationOk = (m3GoldBefore == m3GoldAfter)

		-- P2-T16: On player leave (CleanupPlayer), online gold stops immediately
		PassiveIncomeService.CleanupPlayer(m3)
		local gAfterLeave = PassiveIncomeService.StepPlayer(m3, 60)
		out.T16_stopsOnLeaveOk = (not PassiveIncomeService.IsActive(m3) and gAfterLeave == 0)

		-- P2-T22: Unloaded player cannot run economy or gameplay remotes
		local mUnloaded = makeMock(-992099, "P2Unloaded")
		out.T22_unloadedBlockedOk = (
			not requireSession(mUnloaded)
			and not EconomyService.TrySpend(mUnloaded, { Wood = 1 })
			and not EconomyService.AddGold(mUnloaded, 10)
		)

		-- Cleanup m1, m2, m3 before DataStore tests
		KingService.CleanupPlayer(m1)
		KingService.CleanupPlayer(m2)
		KingService.CleanupPlayer(m3)
		cleanupMock(m1)
		cleanupMock(m2)
		cleanupMock(m3)

		-- P2-T02, P2-T17, P2-T18: Real isolated Studio DataStore legacy migration (v4 without Gold) + reload persistence + no duplicate income
		local ds = game:GetService("DataStoreService"):GetDataStore(PlayerStateService.GetDataStoreName())
		local legUid = -992500 - math.random(1, 30000)
		pcall(function()
			ds:SetAsync("player_" .. tostring(legUid), {
				schemaVersion = 4,
				lastSavedAt = os.time() - 3600, -- 1 hour ago
				age = 2,
				resources = { Wood = 123, Stone = 45, Food = 67 }, -- NO Gold field!
				buildings = { { definitionId = "House", gx = 5, gz = 7, level = 2 } },
				civilizationSkills = { WoodGatherSpeed = 2 },
				workers = { { assignedResourceType = "Food" } },
				rng = { collection = { Standard = true, Economy = true, WoodenSword = true, LeatherArmor = true }, activeVariant = "Economy", equipped = { Weapon = "WoodenSword", Armor = "LeatherArmor" }, shards = 75 },
			})
		end)
		local mLeg = makeMock(legUid, "P2Legacy")
		local stLeg, dLeg, offLeg = PlayerStateService.LoadPlayer(mLeg, 0)
		local legCiv = dLeg and dLeg.activeCivilization or nil
		local legProf = dLeg and dLeg.persistentProfile or nil
		PlotService.AssignPlot(mLeg)
		EconomyService.InitPlayer(mLeg, legCiv and legCiv.resources or nil)
		SkillService.InitPlayer(mLeg, legCiv and legCiv.civilizationSkills or nil)
		BuildingService.InitPlayer(mLeg, legCiv and legCiv.buildings or nil)
		PassiveIncomeService.InitPlayer(mLeg, legCiv and legCiv.passiveIncome or nil)
		RNGService.InitPlayer(mLeg, legProf and legProf.rng or nil)
		UnitService.InitPlayer(mLeg, legCiv and legCiv.workers or nil)
		CombatService.InitPlayer(mLeg, legCiv and legCiv.combat or nil)
		PlayerStateService.MarkInitialized(mLeg)
		local legRes = EconomyService.GetResources(mLeg)
		out.T02_legacyLoadOk = (
			stLeg == "Loaded"
			and legRes.Gold == 0
			and legRes.Wood == 123 and legRes.Stone == 45 and legRes.Food == 67
			and SkillService.GetLevel(mLeg, "WoodGatherSpeed") == 2
			and RNGService.GetSummary(mLeg).shards == 75
			and PlayerStateService.GetAge(mLeg) == 2
			and (offLeg and offLeg.Gold == nil) -- No offline Gold
		)

		-- Now unlock Taxation, earn 250 Gold, buy TaxEfficiency Lv.1 (100 Gold -> 150 left), save & reload!
		SkillService.TryUpgrade(mLeg, "Taxation")
		EconomyService.AddGold(mLeg, 250)
		SkillService.TryUpgrade(mLeg, "TaxEfficiency") -- spends 100 Gold -> 150 Gold
		local saveOk = PlayerStateService.SavePlayer(mLeg, true)
		cleanupMock(mLeg)

		task.wait(0.2)
		local stRel, dRel = PlayerStateService.LoadPlayer(mLeg, 0)
		local relCiv = dRel and dRel.activeCivilization or nil
		PlotService.AssignPlot(mLeg)
		EconomyService.InitPlayer(mLeg, relCiv and relCiv.resources or nil)
		SkillService.InitPlayer(mLeg, relCiv and relCiv.civilizationSkills or nil)
		BuildingService.InitPlayer(mLeg, relCiv and relCiv.buildings or nil)
		PassiveIncomeService.InitPlayer(mLeg, relCiv and relCiv.passiveIncome or nil)
		PlayerStateService.MarkInitialized(mLeg)
		local relRes = EconomyService.GetResources(mLeg)
		-- Immediately check no duplicate passive gold granted on rejoin
		out.T17_persistGoldAndSkillsOk = (
			saveOk and stRel == "Loaded"
			and relRes.Gold == 150
			and SkillService.GetLevel(mLeg, "Taxation") == 1
			and SkillService.GetLevel(mLeg, "TaxEfficiency") == 1
		)
		out.T18_noDuplicateOnRejoinOk = (relRes.Gold == 150)

		PlayerStateService.SavePlayer(mLeg, true)
		cleanupMock(mLeg)
		return out, true
	elseif action == "RunP2Real60sMeasure" then
		local p = args[1]
		PlayerStateService.MarkTestSession(p)
		-- Stop all workers/combat/input so ONLY passive Gold loop runs while player is AFK (P2-T15)
		for _, w in ipairs(UnitService.GetWorkersSummary(p)) do
			UnitService.AssignWorker(p, w.id, "Idle")
		end
		-- Ensure Taxation is unlocked on real player
		if SkillService.GetLevel(p, "Taxation") < 1 then
			EconomyService.AddResources(p, 100, 100, 0, 0)
			SkillService.TryUpgrade(p, "Taxation")
		end
		-- Reset fractional remainder cleanly to 0 for an exact 60s window measurement
		PassiveIncomeService.InitPlayer(p, { fractionalGold = 0 })
		local rateSnap = PassiveIncomeService.GetRateSummary(p)
		local startGold = EconomyService.GetResources(p).Gold
		local t0 = os.clock()
		-- Wait real 60.5 seconds (yielding smoothly each second) so centralized loop ticks 60 real times
		while (os.clock() - t0) < 60.2 do
			task.wait(0.5)
		end
		local elapsed = os.clock() - t0
		local endGold = EconomyService.GetResources(p).Gold
		pushState(p, nil)
		return {
			elapsedSec = math.floor(elapsed * 100) / 100,
			expectedRatePerMin = rateSnap.ratePerMin,
			baseRatePerMin = rateSnap.baseRatePerMin,
			bonusPct = rateSnap.bonusPct,
			startGold = startGold,
			endGold = endGold,
			goldDelta = endGold - startGold,
			exactMatch = ((endGold - startGold) == math.floor(rateSnap.ratePerMin)),
		}, true
	elseif action == "RunPerf20Workers" then
		local p = args[1]
		PlayerStateService.MarkTestSession(p)
		EconomyService.AddResources(p, 5000, 5000, 2000, 0)
		-- Ensure enough HouseCapacity & Houses for 20 workers
		for _ = 1, 3 do SkillService.TryUpgrade(p, "HouseCapacity") end
		for gx = 1, 12 do
			for gz = 1, 12 do
				if BuildingService.GetPopulationCapacity(p) >= 20 then break end
				BuildingService.TryPlaceBuilding(p, "House", gx, gz)
			end
			if BuildingService.GetPopulationCapacity(p) >= 20 then break end
		end
		-- Recruit up to 20 workers
		while UnitService.GetPopulationUsed(p) < 20 do
			local ok = UnitService.RecruitWorker(p)
			if not ok then break end
		end
		-- Wait for 5s recruit timer to finish spawning all 20 workers
		local wt = 0
		while #UnitService.GetWorkersSummary(p) < 20 and wt < 8 do
			task.wait(0.2)
			wt += 0.2
		end
		local wList = UnitService.GetWorkersSummary(p)
		-- Assign all 20 workers across Wood, Stone, Food (including SharedForest & SharedQuarry)
		for i, w in ipairs(wList) do
			local mod = i % 3
			if mod == 1 then
				UnitService.IssueCommand(p, w.id, UnitCommands.Type.Gather, { resourceType = "Wood", regionId = "SharedForest" }, UnitCommands.Source.Auto)
			elseif mod == 2 then
				UnitService.IssueCommand(p, w.id, UnitCommands.Type.Gather, { resourceType = "Stone", regionId = "SharedQuarry" }, UnitCommands.Source.Auto)
			else
				UnitService.IssueCommand(p, w.id, UnitCommands.Type.Gather, { resourceType = "Food" }, UnitCommands.Source.Auto)
			end
		end
		-- Measure Heartbeat frame times over 5 seconds with 20 active pathfinding/moving workers
		local samples = {}
		local conn = RunService.Heartbeat:Connect(function(dt)
			table.insert(samples, dt * 1000)
		end)
		task.wait(5.0)
		conn:Disconnect()
		table.sort(samples)
		local sum = 0
		for _, ms in ipairs(samples) do sum += ms end
		local avgMs = if #samples > 0 then sum / #samples else 0
		local p95Ms = if #samples > 0 then samples[math.max(1, math.floor(#samples * 0.95))] else 0
		local maxMs = if #samples > 0 then samples[#samples] else 0
		-- Stop all 20 workers cleanly
		for _, w in ipairs(UnitService.GetWorkersSummary(p)) do
			UnitService.AssignWorker(p, w.id, "Idle")
		end
		return {
			activeWorkers = #wList,
			sampleFrames = #samples,
			avgFrameMs = math.floor(avgMs * 100) / 100,
			p95FrameMs = math.floor(p95Ms * 100) / 100,
			maxFrameMs = math.floor(maxMs * 100) / 100,
		}, true
	end

	return nil, false
end

return LegacyStudioTests
