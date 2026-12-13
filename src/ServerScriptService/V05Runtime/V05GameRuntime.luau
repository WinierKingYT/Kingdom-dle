--!strict
-- V05GameRuntime.luau
-- R20-A (Görev D & E): Single unified, isolated V0.5 server runtime composition
-- wiring ALL R3-R19 public APIs under one authoritative coordinator, world,
-- combat, territory, defense, dungeon, market/wheel, meta, and arena runtime.
-- Pure standalone module (0 require(), 0 direct DataStoreService/MarketplaceService
-- bindings). NEVER imported by active Schema v7 Bootstrap.server.luau!

local V05GameRuntime = {}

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

function V05GameRuntime.CreateRuntime(config: {
	worldRunId: string,
	worldSeed: number,
	adapter: any,
	deps: { [string]: any },
	now: number?,
}): (boolean, any)
	if type(config) ~= "table" or type(config.deps) ~= "table" or config.adapter == nil then
		return false, { code = "InvalidRuntimeConfig" }
	end
	local d = config.deps
	local coordinator = d.DurableSettlement.CreateCoordinator()
	local plotReg = d.VillageNpcService.CreateWorldPlotReservationRegistry()
	local okW, world = d.DynamicWorldService.CreateWorld(config.worldRunId, config.worldSeed or 202605, {
		WorldConfig = d.WorldConfigV05,
		plotReservationRegistry = plotReg,
	})
	if not okW then
		return false, world
	end

	local tState = d.TerritoryConquestService.CreateTerritoryState(world, d.TerritoryConfigV05)
	local cState = d.ArmyCombatServiceV05.CreateCombatState(config.worldRunId, d.CombatConfigV05)
	local defState = d.DefenseRaidService.CreateDefenseState(config.worldRunId, d.DefenseConfigV05)
	local citadel = d.WorldEventsService.CreateCitadelState(config.worldRunId, d.WorldEventsConfigV05)
	local wbState = d.WorldEventsService.CreateWorldBossState(config.worldRunId, d.WorldEventsConfigV05)
	local dngState = d.DungeonService.CreateDungeonRuntimeState(d.DungeonConfigV05)
	local arenaState = d.ArenaDuelServiceV05.CreateArenaState(d.ArenaConfigV05)
	local rankingAdapter = d.ProgressionMetaService.CreateRankingAdapter(d.ProgressionMetaConfigV05)
	local rejoinBridge = d.TerritoryConquestService.CreateRejoinBridge(world, tState, d.SessionFenceRejoin)

	local rt = {
		worldRunId = config.worldRunId,
		adapter = config.adapter,
		deps = d,
		coordinator = coordinator,
		world = world,
		territoryState = tState,
		combatState = cState,
		defenseState = defState,
		citadelState = citadel,
		worldBossState = wbState,
		dungeonState = dngState,
		arenaState = arenaState,
		rankingAdapter = rankingAdapter,
		rejoinBridge = rejoinBridge,
		players = {}, -- [userId] = { userId, session, record, kingState, online, joinedAt }
		telemetry = {
			actionsDispatched = 0,
			actionsSucceeded = 0,
			actionsRejected = 0,
			ticksExecuted = 0,
			joins = 0,
			disconnects = 0,
			rejoins = 0,
		},
		nextOpSeq = 1,
	}

	local function makeDepsWithRuntime(): { [string]: any }
		local merged = {}
		for k, v in pairs(d) do
			merged[k] = v
		end
		merged.adapter = rt.adapter
		merged.coordinator = rt.coordinator
		merged.world = rt.world
		merged.combatState = rt.combatState
		return merged
	end

	local function nextOpId(prefix: string, userId: number): string
		local seq = rt.nextOpSeq
		rt.nextOpSeq += 1
		return prefix .. "_" .. tostring(userId) .. "_" .. tostring(seq)
	end

	local function syncPlayerRecord(pEntry: any, newRecord: any)
		if type(newRecord) == "table" then
			pEntry.record = deepCopy(newRecord)
			if pEntry.session and type(newRecord.operations) == "table" then
				pEntry.session.saveRevision = newRecord.operations.saveRevision or pEntry.session.saveRevision
				if type(newRecord.kingdom) == "table" then
					pEntry.session.generation = newRecord.kingdom.generation or pEntry.session.generation
				end
			end
		end
	end

	-- ========================================================================
	-- LIFECYCLE: Join / Disconnect / Rejoin / Cleanup
	-- ========================================================================

	function rt:JoinPlayer(userId: number, now: number, opts: { sessionId: string? }?): (boolean, any)
		local sessId = (opts and opts.sessionId) or ("v05_sess_" .. tostring(userId) .. "_" .. tostring(now))
		local acq = d.SessionFenceRejoin.AcquireSession(rt.adapter, {
			userId = userId,
			sessionId = sessId,
			serverWorldRunId = rt.worldRunId,
			now = now,
			createDefaultRecord = function(uid: number)
				return d.SchemaV8.CreateDefaultRecord({ kingdomId = "K_" .. tostring(uid), serverWorldRunId = rt.worldRunId })
			end,
		}, rt.coordinator)
		if acq.status ~= "Committed" then
			return false, acq
		end

		local rec = acq.authoritativeRecord
		-- Ensure fresh starter player has minimum starter village buildings & 2 workers if empty
		if #(rec.kingdom.buildings or {}) == 0 then
			rec.kingdom.buildings = {
				{ buildingId = "Keep_1", definitionId = "Keep", level = rec.kingdom.keepLevel or 1, gx = 0, gz = 0, localX = 0, localZ = 0 },
			}
		end
		if #(rec.kingdom.workers or {}) == 0 then
			rec.kingdom.workers = {
				{ workerId = "w_" .. tostring(userId) .. "_1", alive = true, state = "Idle", generation = rec.kingdom.generation or 1 },
				{ workerId = "w_" .. tostring(userId) .. "_2", alive = true, state = "Idle", generation = rec.kingdom.generation or 1 },
			}
		end
		if type(rec.profile.collection) ~= "table" or next(rec.profile.collection) == nil then
			rec.profile.collection = {
				Race_Human = { stage = 1 },
				King_Starter = { stage = 1 },
				StandardWorker = { stage = 1 },
				StandardInfantry = { stage = 1 },
			}
			rec.profile.activeRaceId = "Race_Human"
			rec.profile.activeKingId = "King_Starter"
		end
		-- Persist bootstrap defaults into adapter if freshly initialized
		rt.adapter:UpdateAsync("player_" .. tostring(userId), function(oldData: any)
			if type(oldData) == "table" and #(oldData.kingdom.buildings or {}) == 0 then
				return deepCopy(rec)
			end
			return nil
		end)

		local okAlloc, allocRes = d.DynamicWorldService.AllocatePlayerVillage(rt.world, userId, now)
		if not okAlloc then
			return false, allocRes
		end

		local kingState = d.KingServiceV05.CreateKingRuntimeState(rec, userId, d)
		local pEntry = {
			userId = userId,
			session = acq.session,
			record = deepCopy(rec),
			kingState = kingState,
			villageChunkId = allocRes.villageChunkId,
			online = true,
			joinedAt = now,
		}
		rt.players[userId] = pEntry
		rt.telemetry.joins += 1

		-- P2-R01: Auto-recover any orphaned ExternalConstructionIntents from crashed previous worlds
		local intents = (rec.operations and rec.operations.pendingIntents) or {}
		local mDeps = makeDepsWithRuntime()
		for intentOpId, intent in pairs(intents) do
			if type(intent) == "table" and intent.kind == "ExternalConstructionIntent" then
				local recov = d.TerritoryConquestService.RecoverExternalConstructionIntent(rt.adapter, {
					intentOperationId = intentOpId,
					userId = userId,
					expectedSessionId = pEntry.session.sessionId,
					expectedRevision = pEntry.session.saveRevision,
					expectedGeneration = pEntry.session.generation,
					now = now,
				}, function(wId: string, cid: string, ownGen: number): boolean
					local info = rt.territoryState.chunkOwnership[cid]
					return wId == rt.worldRunId and info ~= nil and info.ownerUserId == userId and info.ownershipGeneration == ownGen
				end, mDeps, rt.coordinator)
				if recov.status == "Committed" and recov.authoritativeRecord then
					syncPlayerRecord(pEntry, recov.authoritativeRecord)
				end
			end
		end

		return true, pEntry
	end

	function rt:DisconnectPlayer(userId: number, now: number): (boolean, any)
		local pEntry = rt.players[userId]
		if not pEntry or not pEntry.online then
			return false, { code = "PlayerNotOnline" }
		end
		pEntry.online = false
		local okD, resD = rt.rejoinBridge.OnPlayerDisconnected(userId, pEntry.session, now)
		-- Release DataStore session lock cleanly so rejoin or another server can acquire
		d.SessionFenceRejoin.ReleaseSession(rt.adapter, pEntry.session, now, rt.coordinator)
		rt.telemetry.disconnects += 1
		return okD, resD
	end

	function rt:RejoinPlayer(userId: number, now: number, opts: { sessionId: string? }?): (boolean, any)
		local pEntry = rt.players[userId]
		local sessId = (opts and opts.sessionId) or ("v05_rejoin_" .. tostring(userId) .. "_" .. tostring(now))
		local acq = d.SessionFenceRejoin.AcquireSession(rt.adapter, {
			userId = userId,
			sessionId = sessId,
			serverWorldRunId = rt.worldRunId,
			now = now,
			createDefaultRecord = function(uid: number)
				return d.SchemaV8.CreateDefaultRecord({ kingdomId = "K_" .. tostring(uid), serverWorldRunId = rt.worldRunId })
			end,
		}, rt.coordinator)
		if acq.status ~= "Committed" then
			return false, acq
		end
		local okRej, rejRes = rt.rejoinBridge.OnPlayerRejoined(userId, acq.authoritativeRecord, acq.session, now)
		if not okRej then
			return false, rejRes
		end
		if pEntry then
			pEntry.session = acq.session
			pEntry.record = deepCopy(acq.authoritativeRecord)
			pEntry.online = true
		end
		rt.telemetry.rejoins += 1
		return true, { rejoined = true, session = acq.session, preservedTerritories = rejRes.preservedTerritories }
	end

	function rt:Tick(dtOnlineSeconds: number, now: number)
		rt.telemetry.ticksExecuted += 1
		local mDeps = makeDepsWithRuntime()
		d.DynamicWorldService.RespawnDepletedNodes(rt.world, now)
		rt.rejoinBridge.ExpireStaleRejoins(now)
		for _, pEntry in pairs(rt.players) do
			if pEntry.online and pEntry.record then
				d.MarketWheelBuffService.TickOnlineBuffs(pEntry.record, dtOnlineSeconds)
				d.MarketWheelBuffService.CollectWorkerlessSpecialProduction(pEntry.record, dtOnlineSeconds, mDeps)
				d.KingServiceV05.TryRespawnKing(pEntry.kingState, now)
			end
		end
	end

	-- ========================================================================
	-- UNIFIED 16-FLOW PROTOTYPE ACTION DISPATCHER (Görev E §7)
	-- ========================================================================

	function rt:DispatchAction(userId: number, actionName: string, payload: { [string]: any }?, now: number): (boolean, any)
		rt.telemetry.actionsDispatched += 1
		local pEntry = rt.players[userId]
		if not pEntry or not pEntry.online or not pEntry.session or pEntry.session.active ~= true then
			rt.telemetry.actionsRejected += 1
			return false, { code = "InactiveOrDisconnectedSession" }
		end
		local p = payload or {}
		local mDeps = makeDepsWithRuntime()
		local opId = p.operationId or nextOpId(actionName, userId)
		local baseFence = {
			operationId = opId,
			userId = userId,
			expectedSessionId = pEntry.session.sessionId,
			expectedRevision = pEntry.session.saveRevision,
			expectedGeneration = pEntry.session.generation,
			now = now,
		}

		local function finish(ok: boolean, res: any): (boolean, any)
			if ok then
				rt.telemetry.actionsSucceeded += 1
			else
				rt.telemetry.actionsRejected += 1
			end
			if type(res) == "table" and res.authoritativeRecord then
				syncPlayerRecord(pEntry, res.authoritativeRecord)
			end
			return ok, res
		end

		if actionName == "MoveKing" then
			local okA, resA = d.KingServiceV05.ExecuteKingAbility(pEntry.kingState, p.abilityId or "Dash", p.target or { x = p.x or 0, z = p.z or 0 }, p.contextName or "WorldCombat", now, { record = pEntry.record }, mDeps)
			return finish(okA, resA)

		elseif actionName == "GatherResource" then
			local resG = d.VillageNpcService.DeliverWorkerLoad(
				pEntry.record,
				p.workerId or pEntry.record.kingdom.workers[1].workerId,
				p.loadId or opId,
				p.resource or "Food",
				p.amount or 20,
				mDeps,
				{ maxCarryCapacity = p.maxCarryCapacity or 50 }
			)
			if resG.ok then
				-- Sync balance to adapter so subsequent atomic operations see gathered resources
				rt.adapter:UpdateAsync("player_" .. tostring(userId), function(oldData: any)
					if type(oldData) ~= "table" then return nil end
					local copy = deepCopy(oldData)
					copy.kingdom.resources = deepCopy(pEntry.record.kingdom.resources)
					return copy
				end)
			end
			return finish(resG.ok == true, resG)

		elseif actionName == "AssignWorker" then
			local okT, errT = d.VillageNpcService.ValidateAssignmentTemplate(pEntry.record, p.template, rt.worldRunId, mDeps)
			return finish(okT, { valid = okT, reason = errT })

		elseif actionName == "BuildOrUpgrade" then
			if p.subAction == "Complete" then
				local resC = d.ConstructionService.CompleteConstruction(rt.adapter, {
					operationId = opId, userId = userId, expectedSessionId = baseFence.expectedSessionId,
					expectedRevision = baseFence.expectedRevision, expectedGeneration = baseFence.expectedGeneration,
					now = now, jobId = p.jobId, completionId = p.completionId,
				}, mDeps, rt.coordinator)
				return finish(resC.status == "Committed", resC)
			else
				local resS = d.ConstructionService.StartConstruction(rt.adapter, {
					operationId = opId, userId = userId, expectedSessionId = baseFence.expectedSessionId,
					expectedRevision = baseFence.expectedRevision, expectedGeneration = baseFence.expectedGeneration,
					now = now, jobType = p.jobType or "NewBuilding", definitionId = p.definitionId or "Farm",
					buildingId = p.buildingId, targetLevel = p.targetLevel or 1, localX = p.gx or 2, localZ = p.gz or 2,
				}, mDeps, rt.coordinator)
				return finish(resS.status == "Committed", resS)
			end

		elseif actionName == "TrainNpc" then
			if p.subAction == "Complete" then
				local resC = d.VillageNpcService.CompleteTraining(rt.adapter, {
					operationId = opId, userId = userId, expectedSessionId = baseFence.expectedSessionId,
					expectedRevision = baseFence.expectedRevision, expectedGeneration = baseFence.expectedGeneration,
					now = now, jobId = p.jobId, completionId = p.completionId,
				}, mDeps, rt.coordinator)
				return finish(resC.status == "Committed", resC)
			else
				local resS = d.VillageNpcService.StartTraining(rt.adapter, {
					operationId = opId, userId = userId, expectedSessionId = baseFence.expectedSessionId,
					expectedRevision = baseFence.expectedRevision, expectedGeneration = baseFence.expectedGeneration,
					now = now, unitClass = p.unitClass or "Infantry", variantId = p.variantId, sourceBuildingId = p.sourceBuildingId,
				}, mDeps, rt.coordinator)
				return finish(resS.status == "Committed", resS)
			end

		elseif actionName == "UpgradeKeep" then
			if p.subAction == "Complete" then
				local resC = d.KingdomMergeService.CompleteKeepUpgradeJob(rt.adapter, {
					operationId = opId, userId = userId, expectedSessionId = baseFence.expectedSessionId,
					expectedRevision = baseFence.expectedRevision, expectedGeneration = baseFence.expectedGeneration,
					now = now, jobId = p.jobId,
				}, mDeps, rt.coordinator)
				return finish(resC.status == "Committed", resC)
			else
				local resS = d.KingdomMergeService.StartKeepUpgrade(rt.adapter, {
					operationId = opId, userId = userId, expectedSessionId = baseFence.expectedSessionId,
					expectedRevision = baseFence.expectedRevision, expectedGeneration = baseFence.expectedGeneration,
					now = now,
				}, mDeps, rt.coordinator)
				return finish(resS.status == "Committed", resS)
			end

		elseif actionName == "ExecuteMerge" then
			if d.DefenseRaidService.HasActiveRaidForPlayer(rt.defenseState, userId) or d.DungeonService.HasActiveDungeonRun(rt.dungeonState, userId) then
				return finish(false, { code = "ActiveRaidOrDungeonBlocksMerge" })
			end
			local resM = d.KingdomMergeService.CommitPersistentMerge(rt.adapter, {
				operationId = opId, userId = userId, expectedSessionId = baseFence.expectedSessionId,
				expectedRevision = baseFence.expectedRevision, expectedGeneration = baseFence.expectedGeneration,
				confirmed = p.confirmed == true, now = now,
			}, mDeps, rt.coordinator)
			return finish(resM.status == "Committed", resM)

		elseif actionName == "SwapRaceOrKing" then
			local fn = if p.kind == "King" then d.CollectionService.SelectActiveKing else d.CollectionService.SelectActiveRace
			local resS = fn(rt.adapter, {
				operationId = opId, userId = userId, expectedSessionId = baseFence.expectedSessionId,
				expectedRevision = baseFence.expectedRevision, expectedGeneration = baseFence.expectedGeneration,
				now = now, itemId = p.itemId, inSafeVillage = p.inSafeVillage ~= false,
			}, mDeps, rt.coordinator)
			return finish(resS.status == "Committed", resS)

		elseif actionName == "ExploreMove" then
			local okP, pathRes = d.DynamicWorldService.FindPathAStar(rt.world, p.fromChunkId or pEntry.villageChunkId, p.toChunkId or "c_0_0")
			if okP then
				d.DynamicWorldService.UpdatePlayerVision(rt.world, userId, { p.toChunkId or "c_0_0" }, 1)
			end
			return finish(okP, pathRes)

		elseif actionName == "AttackAndConquer" then
			local okC, resC = d.TerritoryConquestService.ResolveConquest(rt.world, rt.territoryState, pEntry.record, {
				battleId = p.battleId, chunkId = p.chunkId,
			}, now, mDeps)
			return finish(okC, resC)

		elseif actionName == "BuildExternal" then
			if p.subAction == "Complete" then
				local okC, resC = d.TerritoryConquestService.CompleteExternalConstruction(rt.world, rt.territoryState, p.jobId, now, {
					adapter = rt.adapter, userId = userId, expectedSessionId = baseFence.expectedSessionId,
					expectedRevision = baseFence.expectedRevision, expectedGeneration = baseFence.expectedGeneration,
				})
				return finish(okC, resC)
			else
				local okS, resS = d.TerritoryConquestService.StartExternalConstruction(rt.world, rt.territoryState, pEntry.record, {
					userId = userId, chunkId = p.chunkId, structureType = p.structureType, soldierClass = p.soldierClass,
					operationId = opId, expectedSessionId = baseFence.expectedSessionId,
					expectedRevision = baseFence.expectedRevision, expectedGeneration = baseFence.expectedGeneration,
				}, now, mDeps)
				return finish(okS, resS)
			end

		elseif actionName == "RaidAction" then
			if p.subAction == "Schedule" then
				local okR, resR = d.DefenseRaidService.ScheduleRaid(rt.defenseState, pEntry.record, {
					userId = userId, targetType = p.targetType or "MainVillage", targetChunkId = p.targetChunkId,
					isPlayerOnline = pEntry.online, wavePower = p.wavePower or 100, now = now,
				})
				return finish(okR, resR)
			elseif p.subAction == "Warn" then
				local okW, resW = d.DefenseRaidService.WarnRaid(rt.defenseState, pEntry.record, p.raidId, now)
				return finish(okW, resW)
			elseif p.subAction == "Start" then
				local okS, resS = d.DefenseRaidService.StartRaid(rt.defenseState, p.raidId, now)
				return finish(okS, resS)
			else
				local okRes, resR = d.DefenseRaidService.ResolveRaid(rt.defenseState, pEntry.record, p.raidId, p.outcome or { defendersWon = true }, now, mDeps)
				return finish(okRes, resR)
			end

		elseif actionName == "BossOrCitadelAction" then
			if p.subAction == "RollBoss" then
				local okB, resB = d.WorldEventsService.RollWorldBossSpawn(rt.worldBossState, rt.world, p.chunkId or "c_0_0", now, p.rngFn, mDeps)
				return finish(okB, resB)
			elseif p.subAction == "StartCitadel" then
				local okC, resC = d.WorldEventsService.StartCitadelContest(rt.citadelState, now)
				return finish(okC, resC)
			else
				local okF, resF = d.WorldEventsService.FinalizeCitadelContest(rt.citadelState, now)
				return finish(okF, resF)
			end

		elseif actionName == "DungeonAction" then
			if p.subAction == "Start" then
				local okD, resD = d.DungeonService.StartDungeonRun(rt.dungeonState, pEntry.record, { userId = userId, floor = p.floor or 1, now = now }, mDeps)
				return finish(okD, resD)
			elseif p.subAction == "Complete" then
				local resC = d.DungeonService.CompleteDungeonRun(rt.adapter, rt.dungeonState, {
					runId = p.runId, userId = userId, expectedSessionId = baseFence.expectedSessionId,
					expectedRevision = baseFence.expectedRevision, expectedGeneration = baseFence.expectedGeneration,
					weekId = p.weekId, now = now,
				}, mDeps, rt.coordinator)
				return finish(resC.status == "Committed", resC)
			else
				local resS = d.DungeonService.SweepDungeonFloor(rt.adapter, {
					operationId = opId, userId = userId, floor = p.floor or 1, dayKey = p.dayKey or "2026-12-14",
					expectedSessionId = baseFence.expectedSessionId, expectedRevision = baseFence.expectedRevision,
					expectedGeneration = baseFence.expectedGeneration, now = now,
				}, mDeps, rt.coordinator)
				return finish(resS.status == "Committed", resS)
			end

		elseif actionName == "MarketOrWheelOrPotion" then
			if p.subAction == "Trade" then
				local resT = d.MarketWheelBuffService.ExecuteMarketTrade(rt.adapter, {
					operationId = opId, userId = userId, expectedSessionId = baseFence.expectedSessionId,
					expectedRevision = baseFence.expectedRevision, expectedGeneration = baseFence.expectedGeneration,
					now = now, serverPriceEpoch = p.serverPriceEpoch, quotedPriceEpoch = p.quotedPriceEpoch,
					side = p.side, resource = p.resource, quantity = p.quantity, quotedUnitPrice = p.quotedUnitPrice,
				}, mDeps, rt.coordinator)
				return finish(resT.status == "Committed", resT)
			elseif p.subAction == "Spin" then
				local resW = d.MarketWheelBuffService.SpinWheel(rt.adapter, {
					operationId = opId, userId = userId, expectedSessionId = baseFence.expectedSessionId,
					expectedRevision = baseFence.expectedRevision, expectedGeneration = baseFence.expectedGeneration,
					now = now, wheelType = p.wheelType or "GoldWheel", serverRollBps = p.serverRollBps, epoch = p.epoch,
				}, mDeps, rt.coordinator)
				return finish(resW.status == "Committed", resW)
			else
				local resP = d.MarketWheelBuffService.UsePotion(rt.adapter, {
					operationId = opId, userId = userId, expectedSessionId = baseFence.expectedSessionId,
					expectedRevision = baseFence.expectedRevision, expectedGeneration = baseFence.expectedGeneration,
					now = now, buffId = p.buffId,
				}, mDeps, rt.coordinator)
				return finish(resP.status == "Committed", resP)
			end

		elseif actionName == "ArenaAction" then
			if p.subAction == "Invite" then
				local okI, resI = d.ArenaDuelServiceV05.CreateInvite(rt.arenaState, {
					inviterUserId = userId, inviteeUserId = p.inviteeUserId, mode = p.mode or "CollectionArena",
					isProduction = p.isProduction == true, now = now,
				})
				return finish(okI, resI)
			elseif p.subAction == "Accept" then
				local okA, resA = d.ArenaDuelServiceV05.AcceptInvite(rt.arenaState, p.matchId, userId, now)
				return finish(okA, resA)
			elseif p.subAction == "Submit" then
				local okS, resS = d.ArenaDuelServiceV05.SubmitLoadout(rt.arenaState, p.matchId, userId, pEntry.record, p, mDeps)
				return finish(okS, resS)
			elseif p.subAction == "Ready" then
				local okR, resR = d.ArenaDuelServiceV05.SetReady(rt.arenaState, p.matchId, userId, now)
				return finish(okR, resR)
			else
				local okRes, resM = d.ArenaDuelServiceV05.ResolveArenaMatch(rt.arenaState, p.matchId, now, p.opts, mDeps)
				return finish(okRes, resM)
			end
		end

		return finish(false, { code = "UnknownAction:" .. tostring(actionName) })
	end

	function rt:BuildClientSnapshot(userId: number, now: number): { [string]: any }?
		local pEntry = rt.players[userId]
		if not pEntry then
			return nil
		end
		local rec = pEntry.record
		return {
			worldRunId = rt.worldRunId,
			userId = userId,
			saveRevision = pEntry.session and pEntry.session.saveRevision or 0,
			world = d.DynamicWorldService.BuildWorldHudSnapshot(rt.world, userId),
			territory = d.TerritoryConquestService.BuildTerritoryHudSnapshot(rt.world, rt.territoryState, userId),
			army = d.ArmyCombatServiceV05.BuildArmyHudSnapshot(rt.combatState, userId),
			defense = d.DefenseRaidService.BuildDefenseHudSnapshot(rt.defenseState, rec, userId, now),
			king = d.KingServiceV05.BuildKingHudSnapshot(pEntry.kingState, rec, d),
			worldEvents = d.WorldEventsService.BuildWorldEventsHudSnapshot(rt.citadelState, rt.worldBossState),
			dungeon = d.DungeonService.BuildDungeonHudSnapshot(rt.dungeonState, rec, userId, "2026-12-14"),
			market = d.MarketWheelBuffService.BuildMarketWheelHudSnapshot(rec, math.floor(now / 3600), math.floor(now / 300), d.MarketWheelConfigV05),
			meta = d.ProgressionMetaService.BuildProgressionMetaHudSnapshot(rec),
			arena = d.ArenaDuelServiceV05.BuildArenaHudSnapshot(rt.arenaState, rec, userId),
			retention = d.DurableSettlement.EvaluateReceiptRetentionStatus(rec),
			telemetry = deepCopy(rt.telemetry),
		}
	end

	return true, rt
end

return V05GameRuntime
