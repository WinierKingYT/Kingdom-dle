-- ServerScriptService/ServerModules/RemoteRouter.luau
-- R2.0: Pure extraction of all 61 server Remote handlers from Bootstrap.server.luau
-- Behavior-preserving: exact handler signatures, session/rate-limit/finite/safe-village/combat-context guards, and return shapes.

local RemoteRouter = {}

local lastCommandAt: { [number]: number } = {}

function RemoteRouter.ClearPlayer(userId: number)
	lastCommandAt[userId] = nil
end

function RemoteRouter.Bind(deps: {
	UnitCommands: any,
	remotes: { [string]: any },
	services: { [string]: any },
	guards: {
		requireSession: (Player) -> (boolean, string?),
		isFiniteNumber: (any) -> boolean,
		isFiniteVector3: (any) -> boolean,
		checkRemoteRateLimit: (Player, string, number) -> boolean,
	},
	stateBuilder: {
		BuildStatePayload: (Player, any?) -> any,
		BuildLeaderboardPayload: () -> any,
		BroadcastLeaderboard: () -> (),
	},
	lifecycle: {
		ensurePlayerInitStarted: (Player) -> (),
	},
})
	local UnitCommands = deps.UnitCommands
	local R = deps.remotes
	local S = deps.services

	local PlotService = S.PlotService
	local EconomyService = S.EconomyService
	local BuildingService = S.BuildingService
	local UnitService = S.UnitService
	local PlayerStateService = S.PlayerStateService
	local CombatService = S.CombatService
	local RNGService = S.RNGService
	local KingService = S.KingService
	local SkillService = S.SkillService
	local PassiveIncomeService = S.PassiveIncomeService
	local WorldSessionService = S.WorldSessionService
	local MergeService = S.MergeService
	local EncounterService = S.EncounterService
	local TradeService = S.TradeService
	local ProductionService = S.ProductionService
	local SocialService = S.SocialService
	local TerritoryService = S.TerritoryService
	local DuelService = S.DuelService
	local WorldBossService = S.WorldBossService

	local requireSession = deps.guards.requireSession
	local isFiniteNumber = deps.guards.isFiniteNumber
	local isFiniteVector3 = deps.guards.isFiniteVector3
	local checkRemoteRateLimit = deps.guards.checkRemoteRateLimit

	local buildStatePayload = deps.stateBuilder.BuildStatePayload
	local buildLeaderboardPayload = deps.stateBuilder.BuildLeaderboardPayload
	local broadcastLeaderboard = deps.stateBuilder.BroadcastLeaderboard

	local plotAssignedEvent = R.PlotAssigned :: RemoteEvent
	local stateUpdatedEvent = R.StateUpdated :: RemoteEvent

	R.RequestWorldSession.OnServerInvoke = function(player: Player, targetUserId: any?)
		-- Cross-player protection (W6-T19): never allow querying another player's session/world data
		if targetUserId ~= nil and targetUserId ~= player.UserId then
			return { ok = false, reason = "Başka oyuncunun dünya oturumu sorgulanamaz" }
		end
		local sOk, sErr = requireSession(player)
		if not sOk then
			return { ok = false, reason = sErr }
		end
		return { ok = true, worldSession = WorldSessionService.GetSummary(player) }
	end

	R.RequestNewWorld.OnServerInvoke = function(player: Player, transitionId: any, confirmed: any, targetUserId: any?)
		-- Cross-player protection (W6-T19): never allow resetting another player's civilization
		if targetUserId ~= nil and targetUserId ~= player.UserId then
			return { ok = false, reason = "Başka oyuncunun medeniyeti üzerinde işlem yapılamaz" }
		end
		local sOk, sErr = requireSession(player)
		if not sOk then
			return { ok = false, reason = sErr }
		end
		local ok, reason, info = WorldSessionService.RequestNewWorld(player, transitionId, confirmed, "NewWorld")
		local st = buildStatePayload(player, nil)
		if ok then
			local updatedPlot = PlotService.GetPlotForPlayer(player)
			if updatedPlot and typeof(player) == "Instance" and player:IsA("Player") then
				plotAssignedEvent:FireClient(player, updatedPlot)
			end
			if typeof(player) == "Instance" and player:IsA("Player") then
				stateUpdatedEvent:FireClient(player, st)
			end
			broadcastLeaderboard()
		end
		return { ok = ok, reason = reason, info = info, state = st }
	end

	R.RequestMergeSummary.OnServerInvoke = function(player: Player, targetUserId: any?)
		if targetUserId ~= nil and targetUserId ~= player.UserId then
			return { ok = false, reason = "Başka oyuncunun Merge durumu sorgulanamaz" }
		end
		local sOk, sErr = requireSession(player)
		if not sOk then
			return { ok = false, reason = sErr }
		end
		return { ok = true, merge = MergeService.GetSummary(player) }
	end

	R.RequestMerge.OnServerInvoke = function(player: Player, transitionId: any, confirmed: any, expectedSourceCivId: any?, targetUserId: any?)
		if targetUserId ~= nil and targetUserId ~= player.UserId then
			return { ok = false, reason = "Başka oyuncunun medeniyetinde Merge yapılamaz" }
		end
		local sOk, sErr = requireSession(player)
		if not sOk then
			return { ok = false, reason = sErr }
		end
		local ok, reason, info = MergeService.RequestMerge(player, transitionId, confirmed, expectedSourceCivId)
		local st = buildStatePayload(player, nil)
		if ok then
			local updatedPlot = PlotService.GetPlotForPlayer(player)
			if updatedPlot and typeof(player) == "Instance" and player:IsA("Player") then
				plotAssignedEvent:FireClient(player, updatedPlot)
			end
			if typeof(player) == "Instance" and player:IsA("Player") then
				stateUpdatedEvent:FireClient(player, st)
			end
			broadcastLeaderboard()
		end
		return { ok = ok, reason = reason, info = info, state = st }
	end

	R.RequestPlotInfo.OnServerInvoke = function(player: Player)
		deps.lifecycle.ensurePlayerInitStarted(player)
		local waited = 0
		while PlayerStateService.GetLoadStatus(player) == "Loading" and waited < 5 do
			task.wait(0.1)
			waited += 0.1
		end
		local myPlot = PlotService.GetPlotForPlayer(player)
		return {
			myPlot = myPlot,
			allPlots = PlotService.GetAllPlotsSummary(),
			sessionBlocked = not PlayerStateService.IsSessionActive(player),
		}
	end

	R.RequestState.OnServerInvoke = function(player: Player)
		return buildStatePayload(player, nil)
	end

	R.PlaceBuilding.OnServerInvoke = function(player: Player, definitionId: any, gx: any, gz: any, variantId: any?)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		if not isFiniteNumber(gx) or not isFiniteNumber(gz) then
			return { ok = false, reason = "Geçersiz ızgara koordinatı" }
		end
		PassiveIncomeService.FlushNow(player)
		local ok, reason = BuildingService.TryPlaceBuilding(player, definitionId, gx, gz, variantId)
		local state = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, state)
		end
		return { ok = ok, reason = reason, state = state }
	end

	R.AssignWorker.OnServerInvoke = function(player: Player, workerId: any, resourceId: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason = UnitService.AssignWorker(player, workerId, resourceId)
		local state = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, state)
		end
		return { ok = ok, reason = reason, state = state }
	end

	R.RecruitWorker.OnServerInvoke = function(player: Player, variantId: any?)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason = UnitService.RecruitWorker(player, variantId)
		local state = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, state)
		end
		return { ok = ok, reason = reason, state = state }
	end

	R.DismissWorker.OnServerInvoke = function(player: Player, workerId: any, requestId: any, expectedSourceCivId: any?)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		if not checkRemoteRateLimit(player, "DismissWorker", 0.15) then
			return { ok = false, reason = "Çok hızlı işçi terhis isteği" }
		end
		local ok, reason, info = UnitService.DismissWorker(player, workerId, requestId, expectedSourceCivId)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
			broadcastLeaderboard()
		end
		return { ok = ok, reason = reason, info = info, state = st }
	end

	R.DismissSoldier.OnServerInvoke = function(player: Player, soldierId: any, requestId: any, expectedSourceCivId: any?)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		if not checkRemoteRateLimit(player, "DismissSoldier", 0.15) then
			return { ok = false, reason = "Çok hızlı asker terhis isteği" }
		end
		local ok, reason, info = CombatService.DismissSoldier(player, soldierId, requestId, expectedSourceCivId)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
			broadcastLeaderboard()
		end
		return { ok = ok, reason = reason, info = info, state = st }
	end

	R.AdvanceAge.OnServerInvoke = function(player: Player, expectedCurrentAge: any?, expectedSourceCivId: any?)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason = PlayerStateService.TryAdvanceAge(player, expectedCurrentAge, expectedSourceCivId)
		local state = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, state)
		end
		return { ok = ok, reason = reason, state = state }
	end

	R.TrainSoldier.OnServerInvoke = function(player: Player, unitType: any, variantId: any?)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason = CombatService.TrainSoldier(player, unitType, variantId)
		local state = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, state)
			broadcastLeaderboard()
		end
		return { ok = ok, reason = reason, state = state }
	end

	R.AttackCamp.OnServerInvoke = function(player: Player)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason = CombatService.AttackCamp(player)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
			broadcastLeaderboard()
		end
		return { ok = ok, reason = reason, state = st }
	end

	R.UpgradeBuilding.OnServerInvoke = function(player: Player, buildingId: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		PassiveIncomeService.FlushNow(player)
		local ok, reason = BuildingService.TryUpgradeBuilding(player, buildingId)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
			broadcastLeaderboard()
		end
		return { ok = ok, reason = reason, state = st }
	end

	R.DemolishBuilding.OnServerInvoke = function(player: Player, targetId: any, confirmed: any, requestId: any, expectedSourceCivId: any?)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		if not checkRemoteRateLimit(player, "DemolishBuilding", 0.15) then
			return { ok = false, reason = "Çok hızlı yıkım isteği" }
		end
		local ok, reason, info = BuildingService.TryDemolishBuilding(player, targetId, confirmed, requestId, expectedSourceCivId)
		local st = buildStatePayload(player, nil)
		if ok then
			local updatedPlot = PlotService.GetPlotForPlayer(player)
			if updatedPlot and typeof(player) == "Instance" and player:IsA("Player") then
				plotAssignedEvent:FireClient(player, updatedPlot)
			end
			stateUpdatedEvent:FireClient(player, st)
			broadcastLeaderboard()
		end
		return { ok = ok, reason = reason, info = info, state = st }
	end

	R.MoveBuilding.OnServerInvoke = function(player: Player, buildingId: any, newGx: any, newGz: any, expectedSourceCivId: any?)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		if not checkRemoteRateLimit(player, "MoveBuilding", 0.15) then
			return { ok = false, reason = "Çok hızlı taşıma isteği" }
		end
		if not isFiniteNumber(newGx) or not isFiniteNumber(newGz) then
			return { ok = false, reason = "Geçersiz hedef ızgara koordinatı" }
		end
		local ok, reason, info = BuildingService.TryMoveBuilding(player, buildingId, newGx, newGz, expectedSourceCivId)
		local st = buildStatePayload(player, nil)
		if ok then
			local updatedPlot = PlotService.GetPlotForPlayer(player)
			if updatedPlot and typeof(player) == "Instance" and player:IsA("Player") then
				plotAssignedEvent:FireClient(player, updatedPlot)
			end
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, info = info, state = st }
	end

	R.RequestLeaderboard.OnServerInvoke = function(_player: Player)
		return buildLeaderboardPayload()
	end

	R.SimpleWorkerAdjust.OnServerInvoke = function(player: Player, resourceType: any, delta: any, regionId: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason = UnitService.SimpleAdjustResource(player, resourceType, delta, regionId)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
			broadcastLeaderboard()
		end
		return { ok = ok, reason = reason, state = st }
	end

	R.SimpleAutoBalance.OnServerInvoke = function(player: Player)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason = UnitService.SimpleAutoBalance(player)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
			broadcastLeaderboard()
		end
		return { ok = ok, reason = reason, state = st }
	end

	R.RollKeepVariant.OnServerInvoke = function(player: Player, requestId: any, expectedSourceCivId: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason, rollResult = RNGService.RollKeepVariant(player, requestId, expectedSourceCivId, true)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, roll = rollResult, state = st }
	end

	R.RollTable.OnServerInvoke = function(player: Player, tableId: any, requestId: any, expectedSourceCivId: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		if not checkRemoteRateLimit(player, "RollTable", 0.1) then
			return { ok = false, reason = "Çok hızlı RNG isteği" }
		end
		-- Never accept or forward any client-supplied RNG function, cost, or result (G5.2.1)
		local ok, reason, rollResult = RNGService.RollTable(player, tableId, requestId, expectedSourceCivId, nil, true)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, roll = rollResult, state = st }
	end

	R.EquipKeepVariant.OnServerInvoke = function(player: Player, variantId: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason = RNGService.EquipKeepVariant(player, variantId)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, state = st }
	end

	R.EquipKing.OnServerInvoke = function(player: Player, kingId: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		if not checkRemoteRateLimit(player, "EquipKing", 0.15) then
			return { ok = false, reason = "Çok hızlı kral değiştirme isteği" }
		end
		if EncounterService.HasActiveEncounter(player) or DuelService.HasActiveDuel(player) then
			return { ok = false, reason = "Aktif karşılaşma veya düello sırasında kral değiştirilemez" }
		end
		if not KingService.IsKingInSafeVillage(player) then
			return { ok = false, reason = "Kral yalnızca güvenli köy alanında değiştirilebilir" }
		end
		-- G5.1 Section 14 / G5-T14: Flush passive Gold at old rate BEFORE swapping King (e.g. MerchantKing)
		PassiveIncomeService.FlushNow(player)
		local ok, reason = RNGService.EquipKing(player, kingId)
		if ok then
			KingService.RefreshStats(player)
			CombatService.RefreshSoldierStats(player)
		end
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, state = st }
	end

	R.UnlockVariantWithShards.OnServerInvoke = function(player: Player, variantId: any, requestId: any, expectedSourceCivId: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason = RNGService.UnlockWithShards(player, variantId, requestId, expectedSourceCivId, true)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, state = st }
	end

	R.RollEquipment.OnServerInvoke = function(player: Player, requestId: any, expectedSourceCivId: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason, rollResult = RNGService.RollTable(player, "EquipmentBanner", requestId, expectedSourceCivId, nil, true)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, roll = rollResult, state = st }
	end

	R.EquipItem.OnServerInvoke = function(player: Player, slot: any, contentId: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		if not checkRemoteRateLimit(player, "EquipItem", 0.15) then
			return { ok = false, reason = "Çok hızlı ekipman değiştirme isteği" }
		end
		if type(slot) ~= "string" or type(contentId) ~= "string" or #contentId == 0 or #contentId > 64 then
			return { ok = false, reason = "Geçersiz ekipman parametresi" }
		end
		if EncounterService.HasActiveEncounter(player) or DuelService.HasActiveDuel(player) then
			return { ok = false, reason = "Aktif karşılaşma veya düello sırasında ekipman değiştirilemez" }
		end
		if not KingService.IsKingInSafeVillage(player) then
			return { ok = false, reason = "Ekipman yalnızca güvenli köy alanında değiştirilebilir" }
		end
		local ok, reason = RNGService.EquipItem(player, slot, contentId)
		if ok then
			KingService.RefreshStats(player)
		end
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, state = st }
	end

	R.KingMoveInput.OnServerEvent:Connect(function(player: Player, dirX: any, dirZ: any)
		-- G9.2-D F12: Full session/init/unknown/lock, finite-number & rate-limit validation on KingMoveInput
		local sOk = requireSession(player)
		if not sOk or EconomyService.IsLocked(player) then return end
		if not isFiniteNumber(dirX) or not isFiniteNumber(dirZ) then return end
		if not checkRemoteRateLimit(player, "KingMoveInput", 0.03) then return end
		KingService.SetMoveInput(player, dirX, dirZ)
	end)

	R.KingGather.OnServerInvoke = function(player: Player)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason, gained = KingService.TryGatherNearest(player)
		return { ok = ok, reason = reason, gained = gained, state = buildStatePayload(player, nil) }
	end

	R.KingAttack.OnServerInvoke = function(player: Player)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason, info = KingService.TryAttackNearest(player)
		return { ok = ok, reason = reason, info = info, state = buildStatePayload(player, nil) }
	end

	R.KingUseAbility.OnServerInvoke = function(player: Player, abilityId: any, dirX: any?, dirZ: any?)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		if (dirX ~= nil and not isFiniteNumber(dirX)) or (dirZ ~= nil and not isFiniteNumber(dirZ)) then
			return { ok = false, reason = "Geçersiz yön parametresi" }
		end
		local ok, reason, info = KingService.UseAbility(player, abilityId, dirX, dirZ)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, info = info, state = st }
	end

	R.StartEncounter.OnServerInvoke = function(player: Player, encounterId: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason, encSummary = EncounterService.StartEncounter(player, encounterId)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, encounter = encSummary, state = st }
	end

	R.AdvanceEncounterStage.OnServerInvoke = function(player: Player)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason, encSummary = EncounterService.AdvanceStage(player)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, encounter = encSummary, state = st }
	end

	R.LeaveEncounter.OnServerInvoke = function(player: Player)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason, encSummary = EncounterService.LeaveEncounter(player)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, encounter = encSummary, state = st }
	end

	R.RequestEncounterState.OnServerInvoke = function(player: Player)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		return { ok = true, encounter = EncounterService.GetSummary(player) }
	end

	R.ExecuteTrade.OnServerInvoke = function(player: Player, action: any, resourceId: any, bundleCount: any, requestId: any, expectedSourceCivId: any?)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		if not checkRemoteRateLimit(player, "ExecuteTrade", 0.1) then
			return { ok = false, reason = "Çok hızlı ticaret isteği" }
		end
		local ok, reason, info = TradeService.ExecuteTrade(player, action, resourceId, bundleCount, requestId, expectedSourceCivId, true)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, trade = info, state = st }
	end

	R.StartProductionJob.OnServerInvoke = function(player: Player, buildingId: any, recipeId: any?)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason, info = ProductionService.StartJob(player, buildingId, recipeId)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, production = info, state = st }
	end

	R.PauseProductionJob.OnServerInvoke = function(player: Player, buildingId: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason, info = ProductionService.PauseJob(player, buildingId)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, production = info, state = st }
	end

	R.ResumeProductionJob.OnServerInvoke = function(player: Player, buildingId: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason, info = ProductionService.ResumeJob(player, buildingId)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, production = info, state = st }
	end

	R.RequestSocialSummary.OnServerInvoke = function(player: Player, sortCategory: any?)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		return { ok = true, social = SocialService.GetSummary(player, sortCategory) }
	end

	R.SendDuelInvite.OnServerInvoke = function(player: Player, targetUserId: any, gameMode: any?)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason, inv = SocialService.SendDuelInvite(player, targetUserId, gameMode)
		local st = buildStatePayload(player, nil)
		return { ok = ok, reason = reason, invite = inv, state = st }
	end

	R.RespondDuelInvite.OnServerInvoke = function(player: Player, action: any, inviteId: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason, info = false, "Geçersiz davet işlemi", nil
		if action == "Accept" then
			ok, reason, info = SocialService.AcceptDuelInvite(player, inviteId)
		elseif action == "Decline" then
			ok, reason = SocialService.DeclineDuelInvite(player, inviteId)
		elseif action == "Cancel" then
			ok, reason = SocialService.CancelDuelInvite(player, inviteId)
		end
		local st = buildStatePayload(player, nil)
		return { ok = ok, reason = reason, info = info, state = st }
	end

	R.RequestTerritories.OnServerInvoke = function(player: Player)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		return { ok = true, territories = TerritoryService.GetSummary(player) }
	end

	R.SendSoldiersToTerritory.OnServerInvoke = function(player: Player, territoryId: any, soldierIds: any?)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason, count = TerritoryService.SendSoldiersToTerritory(player, territoryId, soldierIds)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, count = count, state = st }
	end

	R.AssignTerritoryGuard.OnServerInvoke = function(player: Player, territoryId: any, soldierId: any?)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason = TerritoryService.AssignGuardToTerritory(player, territoryId, soldierId)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, state = st }
	end

	R.RecallTerritoryGuards.OnServerInvoke = function(player: Player, territoryId: any, soldierId: any?)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason = TerritoryService.RecallGuardsFromTerritory(player, territoryId, soldierId)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, state = st }
	end

	R.SelectDuelArmy.OnServerInvoke = function(player: Player, duelRunId: any, soldierIds: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason, duelSummary = DuelService.SelectDuelArmy(player, duelRunId, soldierIds)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, duel = duelSummary, state = st }
	end

	R.ForfeitDuel.OnServerInvoke = function(player: Player, duelRunId: any?)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason = DuelService.ForfeitDuel(player, duelRunId)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, state = st }
	end

	R.IssueDuelCommand.OnServerInvoke = function(player: Player, duelRunId: any, unitId: any, commandType: any, payload: any?)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason = DuelService.IssueDuelUnitCommand(player, duelRunId, unitId, commandType, payload)
		return { ok = ok, reason = reason }
	end

	R.RequestWorldBoss.OnServerInvoke = function(player: Player)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		return { ok = true, worldBoss = WorldBossService.GetSummary(player) }
	end

	R.SendSoldiersToWorldBoss.OnServerInvoke = function(player: Player, bossId: any?, soldierIds: any?)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason, count = WorldBossService.SendSoldiersToBoss(player, bossId, soldierIds)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, count = count, state = st }
	end

	R.PlaceWorldCamp.OnServerInvoke = function(player: Player, definitionId: any, worldPos: any, variantId: any?)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		if not isFiniteVector3(worldPos) then
			return { ok = false, reason = "Geçersiz kamp konumu" }
		end
		local ok, reason, camp = BuildingService.TryPlaceWorldCamp(player, definitionId, worldPos, variantId)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, campId = camp and camp.id or nil, state = st }
	end

	R.RelocatePendingCamp.OnServerInvoke = function(player: Player, campId: any, worldPos: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		if not isFiniteVector3(worldPos) then
			return { ok = false, reason = "Geçersiz kamp konumu" }
		end
		local ok, reason, camp = BuildingService.TryRelocatePendingCamp(player, campId, worldPos)
		if ok and camp then
			UnitService.RefreshCampDropoff(player, camp.id, camp.dropoffPos)
			CombatService.RefreshCampGuards(player, camp.id)
		end
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, campId = camp and camp.id or nil, state = st }
	end

	R.PlaceDefenseStructure.OnServerInvoke = function(player: Player, definitionId: any, worldPos: any, variantId: any?)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		if not isFiniteVector3(worldPos) then
			return { ok = false, reason = "Geçersiz savunma konumu" }
		end
		local ok, reason, rec = BuildingService.TryPlaceDefenseStructure(player, definitionId, worldPos, variantId)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, defenseId = rec and rec.id or nil, state = st }
	end

	R.RelocatePendingDefense.OnServerInvoke = function(player: Player, defenseId: any, worldPos: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		if not isFiniteVector3(worldPos) then
			return { ok = false, reason = "Geçersiz savunma konumu" }
		end
		local ok, reason, rec = BuildingService.TryRelocatePendingDefense(player, defenseId, worldPos)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, defenseId = rec and rec.id or nil, state = st }
	end

	R.CampAdjustWorker.OnServerInvoke = function(player: Player, campId: any, delta: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason = UnitService.CampAdjustWorker(player, campId, delta)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, state = st }
	end

	R.CampAdjustGuard.OnServerInvoke = function(player: Player, campId: any, delta: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason = CombatService.CampAdjustGuard(player, campId, delta)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, state = st }
	end

	R.AssignGuardsToCamp.OnServerInvoke = function(player: Player, soldierIds: any, campId: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr, applied = 0 } end
		local ok, reason, applied = CombatService.AssignSoldiersToCamp(player, soldierIds, campId)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, applied = applied, state = st }
	end

	R.ToggleCampActive.OnServerInvoke = function(player: Player, campId: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		local ok, reason, active = BuildingService.ToggleCampActive(player, campId)
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, active = active, state = st }
	end

	R.UpgradeSkill.OnServerInvoke = function(player: Player, skillId: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr } end
		PassiveIncomeService.FlushNow(player)
		local ok, reason, newLevel = SkillService.TryUpgrade(player, skillId)
		if ok then
			-- M2.2 Section 16: Refresh living soldiers safely when Military skills (e.g. ArcheryDamage) upgrade — never heals or stacks!
			CombatService.RefreshSoldierStats(player)
		end
		local st = buildStatePayload(player, nil)
		if ok then
			stateUpdatedEvent:FireClient(player, st)
		end
		return { ok = ok, reason = reason, level = newLevel, state = st }
	end

	R.IssueUnitCommand.OnServerInvoke = function(player: Player, unitIds: any, commandType: any, payload: any)
		local sOk, sErr = requireSession(player)
		if not sOk then return { ok = false, reason = sErr, applied = 0 } end
		local now = os.clock()
		if lastCommandAt[player.UserId] and (now - lastCommandAt[player.UserId]) < 0.05 then
			return { ok = false, reason = "Çok hızlı komut", applied = 0 }
		end
		lastCommandAt[player.UserId] = now

		if type(unitIds) ~= "table" or not UnitCommands.isValid(commandType) then
			return { ok = false, reason = "Geçersiz emir parametresi", applied = 0 }
		end

		local applied = 0
		local lastErr: string? = nil
		local maxBatch = math.min(#unitIds, 40)
		for i = 1, maxBatch do
			local uid = unitIds[i]
			if type(uid) == "string" then
				local ok, reason
				if string.sub(uid, 1, 7) == "Worker_" then
					ok, reason = UnitService.IssueCommand(player, uid, commandType, payload, UnitCommands.Source.Manual)
				elseif string.sub(uid, 1, 8) == "Soldier_" then
					ok, reason = CombatService.IssueCommand(player, uid, commandType, payload, UnitCommands.Source.Manual)
				else
					ok, reason = false, "Bilinmeyen birim"
				end
				if ok then
					applied += 1
				else
					lastErr = reason
				end
			end
		end

		local st = buildStatePayload(player, nil)
		if applied > 0 then
			stateUpdatedEvent:FireClient(player, st)
			broadcastLeaderboard()
		end
		return { ok = applied > 0, applied = applied, reason = if applied > 0 then nil else (lastErr or "Emir uygulanamadı"), state = st }
	end
end

return RemoteRouter
