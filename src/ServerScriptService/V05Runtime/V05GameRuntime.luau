--!strict
-- V05GameRuntime.luau
-- R20-A/B/C/D: Single unified, isolated V0.5 server runtime composition wiring
-- ALL R3-R19 public APIs with strict server authority:
--   * Node-based GatherResource (no client amount trust)
--   * Real AssignWorker mutation
--   * Step-gated ExploreMove vision (no distant fog reveal without movement)
--   * Zero client trust on RNG, seed, priceEpoch, dayKey/weekId, raid outcome, or inSafeVillage
--   * Preserved online buff decay & auto-production across UpdateAsync mutations
--   * JoinOrRejoinPlayer lifecycle + automatic 60s Session TTL renewal
--   * Restart-safe worldRunId-prefixed operationIds
--   * Automatic server timers (construction, training, external builds, raids, Arena stat retries)
--   * Sanitized client snapshots (no receipts, no hidden opponent loadouts) + dirty version throttling
--   * Isolated Studio-only debug gate (never exposed to normal DispatchAction)
-- Pure standalone module (0 require(), 0 direct DataStoreService/MarketplaceService bindings).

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

local function makeServerRng(seed: number): () -> number
	local s = math.floor(math.abs(seed)) % 2147483647
	if s == 0 then
		s = 987654321
	end
	return function(): number
		s = (s * 48271) % 2147483647
		return s / 2147483647
	end
end

local function computeUtcDayAndWeek(now: number): (string, string)
	local dayNum = math.floor((now or 0) / 86400)
	local weekNum = math.floor(dayNum / 7)
	return "D" .. tostring(dayNum), "W" .. tostring(weekNum)
end

local function areChunksAdjacentOrSame(a: any, b: any): boolean
	if not a or not b then
		return false
	end
	local dx = math.abs((a.cx or 0) - (b.cx or 0))
	local dz = math.abs((a.cz or 0) - (b.cz or 0))
	return (dx + dz) <= 1
end

function V05GameRuntime.CreateRuntime(config: {
	worldRunId: string,
	worldSeed: number,
	adapter: any,
	deps: { [string]: any },
	now: number?,
	allowStudioDebug: boolean?,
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

	local serverRng = makeServerRng((config.worldSeed or 202605) * 37 + (config.now or 1))

	local rt = {
		worldRunId = config.worldRunId,
		allowStudioDebug = config.allowStudioDebug == true,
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
		players = {}, -- [userId] = playerEntry
		pendingArenaStatCommits = {}, -- { { match, userA, userB } }
		telemetry = {
			actionsDispatched = 0,
			actionsSucceeded = 0,
			actionsRejected = 0,
			ticksExecuted = 0,
			snapshotsBuilt = 0,
			snapshotsSkippedClean = 0,
			autoCompletedJobs = 0,
			sessionRenewals = 0,
			joins = 0,
			disconnects = 0,
			rejoins = 0,
		},
		nextOpSeq = 1,
	}

	local function nextServerRollBps(): number
		return math.floor(serverRng() * 10000) % 10000
	end

	-- Restart-safe operationId: prefixed by unique server worldRunId!
	local function nextOpId(prefix: string, userId: number): string
		local seq = rt.nextOpSeq
		rt.nextOpSeq += 1
		return rt.worldRunId .. ":" .. prefix .. ":" .. tostring(userId) .. ":" .. tostring(seq)
	end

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

	local function markDirty(pEntry: any)
		pEntry.snapshotVersion = (pEntry.snapshotVersion or 0) + 1
	end

	-- Preserves online-ticked buff decay & unpersisted production deltas when syncing after UpdateAsync!
	local function syncPlayerRecord(pEntry: any, newRecord: any)
		if type(newRecord) ~= "table" then
			return
		end
		local prevBuffs: { [string]: number } = {}
		if pEntry.record and pEntry.record.kingdom and type(pEntry.record.kingdom.activeBuffs) == "table" then
			for _, ab in ipairs(pEntry.record.kingdom.activeBuffs) do
				if type(ab) == "table" and type(ab.buffId) == "string" then
					prevBuffs[ab.buffId] = tonumber(ab.remainingOnlineSeconds) or 0
				end
			end
		end

		pEntry.record = deepCopy(newRecord)
		if pEntry.record.kingdom and type(pEntry.record.kingdom.activeBuffs) == "table" then
			for _, ab in ipairs(pEntry.record.kingdom.activeBuffs) do
				if type(ab) == "table" and prevBuffs[ab.buffId] ~= nil then
					-- Preserve elapsed online decay if UpdateAsync snapshot had slightly older remaining time
					if prevBuffs[ab.buffId] < (tonumber(ab.remainingOnlineSeconds) or 0) and (tonumber(ab.remainingOnlineSeconds) or 0) <= 600 then
						ab.remainingOnlineSeconds = prevBuffs[ab.buffId]
					end
				end
			end
		end

		if pEntry.session and type(newRecord.operations) == "table" then
			pEntry.session.saveRevision = newRecord.operations.saveRevision or pEntry.session.saveRevision
			if type(newRecord.kingdom) == "table" then
				pEntry.session.generation = newRecord.kingdom.generation or pEntry.session.generation
			end
		end
		markDirty(pEntry)
	end

	-- Flush unpersisted online production & buff decay to adapter before atomic mutations
	local function flushTransientState(pEntry: any)
		if not pEntry or not pEntry.record or not pEntry.dirtyTransient then
			return
		end
		local uid = pEntry.userId
		local resSnap = deepCopy(pEntry.record.kingdom.resources)
		local buffsSnap = deepCopy(pEntry.record.kingdom.activeBuffs)
		local okUpd = pcall(function()
			rt.adapter:UpdateAsync("player_" .. tostring(uid), function(oldData: any)
				if type(oldData) ~= "table" then return nil end
				local copy = deepCopy(oldData)
				copy.kingdom.resources = resSnap
				copy.kingdom.activeBuffs = buffsSnap
				return copy
			end)
		end)
		if okUpd then
			pEntry.dirtyTransient = false
		end
	end

	-- ========================================================================
	-- LIFECYCLE: Join / Rejoin / JoinOrRejoin / Disconnect
	-- ========================================================================

	function rt:JoinPlayer(userId: number, now: number, opts: { sessionId: string? }?): (boolean, any)
		local sessId = (opts and opts.sessionId) or (rt.worldRunId .. ":sess:" .. tostring(userId) .. ":" .. tostring(now))
		local acq = d.SessionFenceRejoin.AcquireSession(rt.adapter, {
			userId = userId,
			sessionId = sessId,
			serverWorldRunId = rt.worldRunId,
			now = now,
			createDefaultRecord = function(uid: number)
				return d.SchemaV8.CreateDefaultRecord({ kingdomId = "K_" .. tostring(uid), serverWorldRunId = rt.worldRunId })
			end,
			migrationHook = function(rawRec: any)
				if type(rawRec) == "table" and rawRec.schemaVersion ~= nil and rawRec.schemaVersion < 8 and d.SchemaV8Migration then
					local v8Rec, _manifest, errMsg = d.SchemaV8Migration.MigrateToV8(rawRec, {
						SchemaV8 = d.SchemaV8,
						Config = d.Config,
						ContentCatalog = d.ContentCatalog,
						RecipeCatalog = d.RecipeCatalog,
						userId = userId,
						migratedAt = now,
					})
					if v8Rec ~= nil then
						return true, v8Rec, nil
					end
					return false, nil, errMsg or "MigrationRejected"
				end
				return true, rawRec, nil
			end,
		}, rt.coordinator)
		if acq.status ~= "Committed" then
			return false, acq
		end

		local rec = acq.authoritativeRecord
		local needsBootstrapSave = false
		if #(rec.kingdom.buildings or {}) == 0 then
			rec.kingdom.buildings = {
				{ buildingId = "Keep_1", definitionId = "Keep", level = rec.kingdom.keepLevel or 1, gx = 0, gz = 0, localX = 0, localZ = 0 },
			}
			needsBootstrapSave = true
		end
		if #(rec.kingdom.workers or {}) == 0 then
			rec.kingdom.workers = {
				{ workerId = "w_" .. tostring(userId) .. "_1", alive = true, state = "Idle", generation = rec.kingdom.generation or 1 },
				{ workerId = "w_" .. tostring(userId) .. "_2", alive = true, state = "Idle", generation = rec.kingdom.generation or 1 },
			}
			needsBootstrapSave = true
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
			needsBootstrapSave = true
		end
		if needsBootstrapSave then
			rt.adapter:UpdateAsync("player_" .. tostring(userId), function(oldData: any)
				if type(oldData) ~= "table" then return nil end
				local c = deepCopy(oldData)
				c.kingdom.buildings = deepCopy(rec.kingdom.buildings)
				c.kingdom.workers = deepCopy(rec.kingdom.workers)
				c.profile.collection = deepCopy(rec.profile.collection)
				c.profile.activeRaceId = rec.profile.activeRaceId
				c.profile.activeKingId = rec.profile.activeKingId
				return c
			end)
		end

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
			kingChunkId = allocRes.villageChunkId,
			online = true,
			joinedAt = now,
			lastSessionRenewAt = now,
			snapshotVersion = 1,
			lastSentSnapshotVersion = 0,
			dirtyTransient = false,
			deliveredLoadOrder = {}, -- Bounded RAM dedup ring
		}
		rt.players[userId] = pEntry
		rt.telemetry.joins += 1

		-- P2-R01: Auto-recover any orphaned ExternalConstructionIntents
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
		flushTransientState(pEntry)
		pEntry.online = false
		-- Release DataStore session lock BEFORE OnPlayerDisconnected revokes session.active = false!
		d.SessionFenceRejoin.ReleaseSession(rt.adapter, pEntry.session, now, rt.coordinator)
		local okD, resD = rt.rejoinBridge.OnPlayerDisconnected(userId, pEntry.session, now)
		rt.telemetry.disconnects += 1
		return okD, resD
	end

	function rt:RejoinPlayer(userId: number, now: number, opts: { sessionId: string? }?): (boolean, any)
		local pEntry = rt.players[userId]
		local sessId = (opts and opts.sessionId) or (rt.worldRunId .. ":rejoin:" .. tostring(userId) .. ":" .. tostring(now))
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
			pEntry.lastSessionRenewAt = now
			markDirty(pEntry)
		end
		rt.telemetry.rejoins += 1
		return true, { rejoined = true, session = acq.session, preservedTerritories = rejRes.preservedTerritories }
	end

	-- Unified PlayerAdded entry point: automatically chooses Rejoin if valid 300s reserve exists!
	function rt:JoinOrRejoinPlayer(userId: number, now: number, opts: { sessionId: string? }?): (boolean, any)
		local reserve = rt.territoryState.rejoinReservations[userId]
		if reserve ~= nil and now <= reserve.expiresAt then
			return rt:RejoinPlayer(userId, now, opts)
		end
		return rt:JoinPlayer(userId, now, opts)
	end

	-- ========================================================================
	-- AUTOMATIC SERVER TIMERS & SESSION TTL RENEWAL (Tick)
	-- ========================================================================

	local function runAutoTimersForPlayer(pEntry: any, now: number, mDeps: { [string]: any })
		local uid = pEntry.userId
		local rec = pEntry.record

		-- 1. Automatic 60s Session TTL renewal (prevents 180s lock expiry for active players)
		if (now - (pEntry.lastSessionRenewAt or 0)) >= 60 then
			local ren = d.SessionFenceRejoin.RenewSessionLock(rt.adapter, pEntry.session, now, rt.coordinator)
			if ren.status == "Committed" then
				pEntry.lastSessionRenewAt = now
				rt.telemetry.sessionRenewals += 1
			else
				pEntry.session.active = false
				return
			end
		end

		-- 2. Auto-complete finished constructionJobs (Buildings, Keep, Wall, Monument, SpecialBuilding)
		local jobsCopy = deepCopy((rec.kingdom and rec.kingdom.constructionJobs) or {})
		for _, job in ipairs(jobsCopy) do
			if job.status == "Building" then
				local elapsed = math.max(0, now - (job.lastProgressAt or job.startedAt or now))
				local done = (job.completesAt ~= nil and now >= job.completesAt) or (job.remainingWork ~= nil and elapsed >= job.remainingWork)
				if done then
					flushTransientState(pEntry)
					local opId = nextOpId("AutoComp", uid)
					local fence = {
						operationId = opId, userId = uid, expectedSessionId = pEntry.session.sessionId,
						expectedRevision = pEntry.session.saveRevision, expectedGeneration = pEntry.session.generation, now = now,
					}
					local res: any = nil
					if job.jobType == "WallUpgrade" then
						fence.jobId = job.jobId
						res = d.DefenseRaidService.CompleteWallUpgrade(rt.adapter, fence, mDeps, rt.coordinator)
					elseif job.jobType == "MonumentStage" then
						fence.jobId = job.jobId
						res = d.ProgressionMetaService.CompleteMonumentStage(rt.adapter, fence, rt.coordinator)
					elseif job.jobType == "SpecialBuildingBuild" then
						fence.jobId = job.jobId
						res = d.MarketWheelBuffService.CompleteSpecialBuildingConstruction(rt.adapter, fence, mDeps, rt.coordinator)
					elseif job.jobType == "KeepUpgrade" then
						fence.jobId = job.jobId
						res = d.KingdomMergeService.CompleteKeepUpgradeJob(rt.adapter, fence, mDeps, rt.coordinator)
					else
						fence.jobId = job.jobId
						fence.completionId = job.completionId
						res = d.ConstructionService.CompleteConstruction(rt.adapter, fence, mDeps, rt.coordinator)
					end
					if res and res.status == "Committed" and res.authoritativeRecord then
						syncPlayerRecord(pEntry, res.authoritativeRecord)
						rt.telemetry.autoCompletedJobs += 1
					end
				end
			end
		end

		-- 3. Auto-complete finished trainingJobs
		local tJobs = deepCopy((rec.kingdom and rec.kingdom.trainingJobs) or {})
		for _, tj in ipairs(tJobs) do
			if tj.status == "Training" and tj.completesAt ~= nil and now >= tj.completesAt then
				flushTransientState(pEntry)
				local res = d.VillageNpcService.CompleteTraining(rt.adapter, {
					operationId = nextOpId("AutoTrain", uid), userId = uid,
					expectedSessionId = pEntry.session.sessionId, expectedRevision = pEntry.session.saveRevision,
					expectedGeneration = pEntry.session.generation, now = now,
					jobId = tj.jobId, completionId = tj.completionId,
				}, mDeps, rt.coordinator)
				if res.status == "Committed" and res.authoritativeRecord then
					syncPlayerRecord(pEntry, res.authoritativeRecord)
					rt.telemetry.autoCompletedJobs += 1
				end
			end
		end

		-- 4. Auto-complete finished externalConstructionJobs
		for jobId, ej in pairs(rt.territoryState.externalConstructionJobs) do
			if ej.ownerUserId == uid and ej.status == "Building" and now >= (ej.completesAt or 0) then
				flushTransientState(pEntry)
				local okE, resE = d.TerritoryConquestService.CompleteExternalConstruction(rt.world, rt.territoryState, jobId, now, {
					adapter = rt.adapter, userId = uid, expectedSessionId = pEntry.session.sessionId,
					expectedRevision = pEntry.session.saveRevision, expectedGeneration = pEntry.session.generation,
				})
				if okE and resE.authoritativeRecord then
					syncPlayerRecord(pEntry, resE.authoritativeRecord)
					rt.telemetry.autoCompletedJobs += 1
				end
			end
		end

		-- 5. Auto-transition Raid Warning (30s) -> Active
		local activeRid = rt.defenseState.activeRaidByUserId[uid]
		if activeRid then
			local raid = rt.defenseState.raids[activeRid]
			if raid and raid.state == "Warning" and now >= (raid.activeAt or 0) then
				d.DefenseRaidService.StartRaid(rt.defenseState, activeRid, now)
				markDirty(pEntry)
			end
		end
	end

	function rt:Tick(dtOnlineSeconds: number, now: number)
		rt.telemetry.ticksExecuted += 1
		local mDeps = makeDepsWithRuntime()
		d.DynamicWorldService.RespawnDepletedNodes(rt.world, now)
		rt.rejoinBridge.ExpireStaleRejoins(now)

		-- Retry any pending two-player Arena stat commits
		local stillPending = {}
		for _, item in ipairs(rt.pendingArenaStatCommits) do
			local pA = rt.players[item.userA]
			local pB = rt.players[item.userB]
			if pA and pB and pA.session and pB.session then
				local resBoth = d.ArenaDuelServiceV05.CommitBothPlayersMatchStats(rt.adapter, rt.adapter, item.match, {
					userId = item.userA, expectedSessionId = pA.session.sessionId, expectedRevision = pA.session.saveRevision, expectedGeneration = pA.session.generation, now = now,
				}, {
					userId = item.userB, expectedSessionId = pB.session.sessionId, expectedRevision = pB.session.saveRevision, expectedGeneration = pB.session.generation, now = now,
				}, rt.coordinator, d.MutationGuardV05)
				if resBoth.playerA and resBoth.playerA.authoritativeRecord then syncPlayerRecord(pA, resBoth.playerA.authoritativeRecord) end
				if resBoth.playerB and resBoth.playerB.authoritativeRecord then syncPlayerRecord(pB, resBoth.playerB.authoritativeRecord) end
				if not resBoth.allCommitted then
					table.insert(stillPending, item)
				end
			end
		end
		rt.pendingArenaStatCommits = stillPending

		for _, pEntry in pairs(rt.players) do
			if pEntry.online and pEntry.record and pEntry.session and pEntry.session.active then
				local expBuffs = d.MarketWheelBuffService.TickOnlineBuffs(pEntry.record, dtOnlineSeconds)
				local specProd = d.MarketWheelBuffService.CollectWorkerlessSpecialProduction(pEntry.record, dtOnlineSeconds, mDeps)
				if expBuffs > 0 or next(specProd) ~= nil then
					pEntry.dirtyTransient = true
					markDirty(pEntry)
				end
				if d.KingServiceV05.TryRespawnKing(pEntry.kingState, now) then
					markDirty(pEntry)
				end
				runAutoTimersForPlayer(pEntry, now, mDeps)
			end
		end

		-- R20-B/C Multiplayer RAM bounding: prune old resolved raids/dungeons/arena matches (>600s)
		if rt.defenseState and type(rt.defenseState.raids) == "table" then
			for rId, r in pairs(rt.defenseState.raids) do
				if type(r) == "table" and (r.state == "Won" or r.state == "Lost" or r.state == "Cancelled") and (now - (r.resolvedAt or r.scheduledAt or now)) > 600 then
					rt.defenseState.raids[rId] = nil
				end
			end
		end
		if rt.dungeonState and type(rt.dungeonState.runs) == "table" then
			for runId, run in pairs(rt.dungeonState.runs) do
				if type(run) == "table" and (run.state == "Completed" or run.state == "Failed" or run.state == "Cancelled") and (now - (run.endedAt or run.startedAt or now)) > 600 then
					rt.dungeonState.runs[runId] = nil
				end
			end
		end
		if rt.arenaState and type(rt.arenaState.matches) == "table" then
			local pendingMatchIds: { [string]: boolean } = {}
			for _, item in ipairs(rt.pendingArenaStatCommits) do
				if item.match and item.match.matchId then
					pendingMatchIds[item.match.matchId] = true
				end
			end
			for mId, m in pairs(rt.arenaState.matches) do
				if type(m) == "table" and m.state == "Finalized" and not pendingMatchIds[mId] and (now - (m.resolvedAt or m.createdAt or now)) > 600 then
					rt.arenaState.matches[mId] = nil
				end
			end
		end
	end

	-- ========================================================================
	-- HARDENED PLAYER ACTION DISPATCHER (ZERO CLIENT AUTHORITY!)
	-- ========================================================================

	local function resolveServerRaidOutcome(pEntry: any, raid: any): { defendersWon: boolean, rewardShards: number }
		local gs = d.KingServiceV05.ComputeGearScore(pEntry.record, d)
		local defenseStrength = gs.armyPower + gs.defensePower + gs.kingPower
		local won = defenseStrength >= (raid.wavePower or 100)
		return { defendersWon = won, rewardShards = if won then 15 else 0 }
	end

	function rt:DispatchAction(userId: number, actionName: string, payload: { [string]: any }?, now: number): (boolean, any)
		rt.telemetry.actionsDispatched += 1
		local pEntry = rt.players[userId]
		if not pEntry or not pEntry.online or not pEntry.session or pEntry.session.active ~= true then
			rt.telemetry.actionsRejected += 1
			return false, { code = "InactiveOrDisconnectedSession" }
		end
		local p = payload or {}
		local mDeps = makeDepsWithRuntime()
		local dayKey, weekId = computeUtcDayAndWeek(now)
		local serverPriceEpoch = math.floor(now / (d.MarketWheelConfigV05.PRICE_EPOCH_SECONDS or 3600))
		local serverStockEpoch = math.floor(now / (d.MarketWheelConfigV05.STOCK_EPOCH_SECONDS or 300))

		-- Flush any online-ticked production/buff decay before atomic UpdateAsync mutations
		flushTransientState(pEntry)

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
				markDirty(pEntry)
			else
				rt.telemetry.actionsRejected += 1
			end
			if type(res) == "table" and res.authoritativeRecord then
				syncPlayerRecord(pEntry, res.authoritativeRecord)
			end
			return ok, res
		end

		if actionName == "MoveKing" then
			local okA, resA = d.KingServiceV05.ExecuteKingAbility(pEntry.kingState, p.abilityId or "Dash", p.target or { x = p.x or 0, z = p.z or 0 }, "WorldCombat", now, { record = pEntry.record }, mDeps)
			return finish(okA, resA)

		elseif actionName == "GatherResource" then
			-- §3 Hardened: NEVER trust client amount! Harvest from real chunk node with ownership + carry cap!
			local targetChunkId = p.chunkId or pEntry.villageChunkId
			local chunk = d.DynamicWorldService.GetChunk(rt.world, targetChunkId)
			if not chunk or #(chunk.nodes or {}) == 0 then
				return finish(false, { code = "NoResourceNodeOnChunk" })
			end
			local node = nil
			if type(p.nodeId) == "string" then
				for _, n in ipairs(chunk.nodes) do
					if n.nodeId == p.nodeId then node = n; break end
				end
			else
				node = chunk.nodes[1]
			end
			if not node then
				return finish(false, { code = "NodeNotFound" })
			end
			local worker = pEntry.record.kingdom.workers[1]
			if type(p.workerId) == "string" then
				worker = nil
				for _, w in ipairs(pEntry.record.kingdom.workers or {}) do
					if w.workerId == p.workerId then worker = w; break end
				end
			end
			if not worker then
				return finish(false, { code = "WorkerNotOwnedOrMissing" })
			end

			local carryCap = (d.VillageConfigV05 and d.VillageConfigV05.BASE_WORKER_CARRY_CAPACITY) or 25
			local okH, harvRes = d.DynamicWorldService.HarvestResourceNode(rt.world, userId, targetChunkId, node.nodeId, carryCap, now, {
				expectedChunkGeneration = chunk.generation,
				ownershipChecker = function(c, uid)
					return d.TerritoryConquestService.CanHarvestChunkResource(rt.world, rt.territoryState, c.chunkId, uid)
				end,
			})
			if not okH then
				return finish(false, harvRes)
			end

			-- Bounded RAM dedup map per player (max 256 loadIds)
			pEntry.record._deliveredLoadIds = pEntry.record._deliveredLoadIds or {}
			local loadId = p.loadId or nextOpId("Load", userId)
			local resG = d.VillageNpcService.DeliverWorkerLoad(
				pEntry.record, worker.workerId, loadId, harvRes.resourceType, harvRes.harvested, mDeps,
				{
					maxCarryCapacity = carryCap,
					worldContext = {
						worldRunId = rt.worldRunId, expectedWorldRunId = rt.worldRunId,
						chunkGeneration = chunk.generation, expectedChunkGeneration = chunk.generation,
						territoryOwnerUserId = chunk.ownerUserId, playerUserId = userId,
					},
				}
			)
			if resG.ok and not resG.isDuplicate then
				table.insert(pEntry.deliveredLoadOrder, loadId)
				if #pEntry.deliveredLoadOrder > 256 then
					local oldest = table.remove(pEntry.deliveredLoadOrder, 1)
					if oldest then pEntry.record._deliveredLoadIds[oldest] = nil end
				end
				pEntry.dirtyTransient = true
			end
			return finish(resG.ok == true, resG)

		elseif actionName == "AssignWorker" then
			-- §3 Hardened: Validate AND mutate worker assignment template + worker state!
			local tpl = p.template
			local okT, errT = d.VillageNpcService.ValidateAssignmentTemplate(pEntry.record, tpl, rt.worldRunId, mDeps)
			if not okT then
				return finish(false, { valid = false, reason = errT })
			end
			local worker = nil
			for _, w in ipairs(pEntry.record.kingdom.workers or {}) do
				if w.workerId == (p.workerId or (tpl and tpl.workerId)) then
					worker = w
					break
				end
			end
			if not worker then
				return finish(false, { code = "WorkerNotFound" })
			end
			pEntry.record.kingdom.assignmentTemplates = pEntry.record.kingdom.assignmentTemplates or {}
			local updated = false
			for i, existing in ipairs(pEntry.record.kingdom.assignmentTemplates) do
				if existing.templateId == tpl.templateId then
					pEntry.record.kingdom.assignmentTemplates[i] = deepCopy(tpl)
					updated = true
					break
				end
			end
			if not updated then
				table.insert(pEntry.record.kingdom.assignmentTemplates, deepCopy(tpl))
			end
			worker.assignedTemplateId = tpl.templateId
			worker.targetBuildingId = tpl.targetBuildingId
			worker.state = "Assigned"
			pEntry.dirtyTransient = true
			return finish(true, { assigned = true, workerId = worker.workerId, templateId = tpl.templateId })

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
			-- §3 Hardened: inSafeVillage computed strictly from server kingChunkId == villageChunkId!
			local inSafe = (pEntry.kingChunkId == pEntry.villageChunkId)
			local fn = if p.kind == "King" then d.CollectionService.SelectActiveKing else d.CollectionService.SelectActiveRace
			local resS = fn(rt.adapter, {
				operationId = opId, userId = userId, expectedSessionId = baseFence.expectedSessionId,
				expectedRevision = baseFence.expectedRevision, expectedGeneration = baseFence.expectedGeneration,
				now = now, itemId = p.itemId, inSafeVillage = inSafe,
			}, mDeps, rt.coordinator)
			return finish(resS.status == "Committed", resS)

		elseif actionName == "ExploreMove" then
			-- §3 Hardened: Step-gated physical movement — NEVER reveal distant chunks without stepping there!
			local targetId = p.toChunkId
			local curChunk = d.DynamicWorldService.GetChunk(rt.world, pEntry.kingChunkId)
			local targetChunk = d.DynamicWorldService.GetChunk(rt.world, targetId)
			if not curChunk or not targetChunk then
				return finish(false, { code = "InvalidChunkId" })
			end
			if not areChunksAdjacentOrSame(curChunk, targetChunk) then
				-- Compute A* path and move ONLY 1 adjacent step along it!
				local okP, pathRes = d.DynamicWorldService.FindPathAStar(rt.world, pEntry.kingChunkId, targetId)
				if not okP or #(pathRes.chunks or {}) < 2 then
					return finish(false, { code = "NoAdjacentStepAvailable" })
				end
				local nextStepId = pathRes.chunks[2]
				pEntry.kingChunkId = nextStepId
				d.DynamicWorldService.TouchChunkOccupancy(rt.world, nextStepId, now)
				d.DynamicWorldService.UpdatePlayerVision(rt.world, userId, { nextStepId }, 1)
				return finish(true, { movedToChunkId = nextStepId, targetChunkId = targetId, arrived = (nextStepId == targetId), remainingSteps = #pathRes.chunks - 2 })
			end
			pEntry.kingChunkId = targetId
			d.DynamicWorldService.TouchChunkOccupancy(rt.world, targetId, now)
			d.DynamicWorldService.UpdatePlayerVision(rt.world, userId, { targetId }, 1)
			return finish(true, { movedToChunkId = targetId, targetChunkId = targetId, arrived = true, remainingSteps = 0 })

		elseif actionName == "AttackAndConquer" then
			local okC, resC = d.TerritoryConquestService.ResolveConquest(rt.world, rt.territoryState, pEntry.record, {
				battleId = p.battleId, chunkId = p.chunkId,
			}, now, mDeps)
			return finish(okC, resC)

		elseif actionName == "ExpandPlot" then
			local resE = d.VillageNpcService.ExpandVillagePlot(rt.adapter, {
				operationId = opId, userId = userId, expectedSessionId = baseFence.expectedSessionId,
				expectedRevision = baseFence.expectedRevision, expectedGeneration = baseFence.expectedGeneration,
				now = now,
			}, mDeps, rt.coordinator)
			return finish(resE.status == "Committed", resE)

		elseif actionName == "ClaimPendingReward" then
			local targetRewardId = p.rewardId
			if type(targetRewardId) ~= "string" then
				local norm = (pEntry.record.operations and pEntry.record.operations.pendingRewards and pEntry.record.operations.pendingRewards.normal) or {}
				if norm[1] and norm[1].rewardId then
					targetRewardId = norm[1].rewardId
				end
			end
			if type(targetRewardId) ~= "string" then
				return finish(false, { code = "NoPendingRewardAvailable" })
			end
			local resCl = d.EconomyLedgerService.ClaimPendingReward(rt.adapter, {
				operationId = opId, userId = userId, expectedSessionId = baseFence.expectedSessionId,
				expectedRevision = baseFence.expectedRevision, expectedGeneration = baseFence.expectedGeneration,
				rewardId = targetRewardId, channel = p.channel or "normal", now = now,
			}, mDeps, rt.coordinator)
			return finish(resCl.status == "Committed", resCl)

		elseif actionName == "BuildExternal" then
			if p.subAction == "Complete" then
				local extJob = rt.territoryState.externalJobs and rt.territoryState.externalJobs[p.jobId]
				if extJob and extJob.userId ~= nil and extJob.userId ~= userId then
					return finish(false, { code = "ExternalJobNotOwnedByPlayer" })
				end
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
					isPlayerOnline = pEntry.online, wavePower = 100, now = now,
				})
				return finish(okR, resR)
			elseif p.subAction == "Warn" then
				local raid = rt.defenseState.raids[p.raidId]
				if not raid or raid.userId ~= userId then
					return finish(false, { code = "RaidNotOwnedByPlayer" })
				end
				local okW, resW = d.DefenseRaidService.WarnRaid(rt.defenseState, pEntry.record, p.raidId, now)
				return finish(okW, resW)
			elseif p.subAction == "Start" then
				local raid = rt.defenseState.raids[p.raidId]
				if not raid or raid.userId ~= userId then
					return finish(false, { code = "RaidNotOwnedByPlayer" })
				end
				local okS, resS = d.DefenseRaidService.StartRaid(rt.defenseState, p.raidId, now)
				return finish(okS, resS)
			else
				-- §3 Hardened: Raid outcome computed strictly on server (NEVER from client payload!)
				local raid = rt.defenseState.raids[p.raidId]
				if not raid or raid.userId ~= userId then
					return finish(false, { code = "RaidNotOwnedByPlayer" })
				end
				local srvOutcome = resolveServerRaidOutcome(pEntry, raid)
				local okRes, resR = d.DefenseRaidService.ResolveRaid(rt.defenseState, pEntry.record, p.raidId, srvOutcome, now, mDeps)
				return finish(okRes, resR)
			end

		elseif actionName == "BossOrCitadelAction" then
			if p.subAction == "RollBoss" then
				-- §3 Hardened: Server RNG only (never client rngFn!)
				local okB, resB = d.WorldEventsService.RollWorldBossSpawn(rt.worldBossState, rt.world, p.chunkId or "c_0_0", now, serverRng, mDeps)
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
				local run = rt.dungeonState and rt.dungeonState.runs and rt.dungeonState.runs[p.runId]
				if run and run.userId ~= userId then
					return finish(false, { code = "DungeonRunNotOwnedByPlayer" })
				end
				local resC = d.DungeonService.CompleteDungeonRun(rt.adapter, rt.dungeonState, {
					runId = p.runId, userId = userId, expectedSessionId = baseFence.expectedSessionId,
					expectedRevision = baseFence.expectedRevision, expectedGeneration = baseFence.expectedGeneration,
					weekId = weekId, now = now,
				}, mDeps, rt.coordinator)
				return finish(resC.status == "Committed", resC)
			else
				local resS = d.DungeonService.SweepDungeonFloor(rt.adapter, {
					operationId = opId, userId = userId, floor = p.floor or 1, dayKey = dayKey,
					expectedSessionId = baseFence.expectedSessionId, expectedRevision = baseFence.expectedRevision,
					expectedGeneration = baseFence.expectedGeneration, now = now,
				}, mDeps, rt.coordinator)
				return finish(resS.status == "Committed", resS)
			end

		elseif actionName == "MarketOrWheelOrPotion" then
			if p.subAction == "Trade" then
				-- §3 Hardened: serverPriceEpoch computed strictly on server!
				local resT = d.MarketWheelBuffService.ExecuteMarketTrade(rt.adapter, {
					operationId = opId, userId = userId, expectedSessionId = baseFence.expectedSessionId,
					expectedRevision = baseFence.expectedRevision, expectedGeneration = baseFence.expectedGeneration,
					now = now, serverPriceEpoch = serverPriceEpoch, quotedPriceEpoch = p.quotedPriceEpoch,
					side = p.side, resource = p.resource, quantity = p.quantity, quotedUnitPrice = p.quotedUnitPrice,
				}, mDeps, rt.coordinator)
				return finish(resT.status == "Committed", resT)
			elseif p.subAction == "ShopBuy" then
				local resB = d.MarketWheelBuffService.PurchaseRngShopItem(rt.adapter, {
					operationId = opId, userId = userId, expectedSessionId = baseFence.expectedSessionId,
					expectedRevision = baseFence.expectedRevision, expectedGeneration = baseFence.expectedGeneration,
					now = now, stockEpoch = serverStockEpoch, itemId = p.itemId,
				}, mDeps, rt.coordinator)
				return finish(resB.status == "Committed", resB)
			elseif p.subAction == "Spin" then
				-- §3 Hardened: serverRollBps generated strictly by server PRNG (NEVER from client payload!)
				local resW = d.MarketWheelBuffService.SpinWheel(rt.adapter, {
					operationId = opId, userId = userId, expectedSessionId = baseFence.expectedSessionId,
					expectedRevision = baseFence.expectedRevision, expectedGeneration = baseFence.expectedGeneration,
					now = now, wheelType = p.wheelType or "GoldWheel", serverRollBps = nextServerRollBps(), epoch = p.epoch,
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

		elseif actionName == "DailyReward" then
			local resD = d.ProgressionMetaService.ClaimDailyReward(rt.adapter, {
				operationId = opId, userId = userId, dayKey = dayKey,
				expectedSessionId = baseFence.expectedSessionId, expectedRevision = baseFence.expectedRevision,
				expectedGeneration = baseFence.expectedGeneration, now = now,
			}, mDeps, rt.coordinator)
			return finish(resD.status == "Committed", resD)

		elseif actionName == "ArenaAction" then
			if p.subAction == "Invite" then
				local okI, resI = d.ArenaDuelServiceV05.CreateInvite(rt.arenaState, {
					inviterUserId = userId, inviteeUserId = p.inviteeUserId, mode = p.mode or "CollectionArena",
					isProduction = false, now = now,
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
				local match = rt.arenaState.matches[p.matchId]
				if not match or (match.playerA ~= userId and match.playerB ~= userId) then
					return finish(false, { code = "NotMatchParticipant" })
				end
				local okRes, resM = d.ArenaDuelServiceV05.ResolveArenaMatch(rt.arenaState, p.matchId, now, p.opts, mDeps)
				-- §3 Hardened: Automatically run durable two-player stats commit!
				if okRes and resM.writesStats == true then
					local pA = rt.players[match.playerA]
					local pB = rt.players[match.playerB]
					if pA and pB and pA.session and pB.session then
						flushTransientState(pA)
						flushTransientState(pB)
						local both = d.ArenaDuelServiceV05.CommitBothPlayersMatchStats(rt.adapter, rt.adapter, match, {
							userId = match.playerA, expectedSessionId = pA.session.sessionId, expectedRevision = pA.session.saveRevision, expectedGeneration = pA.session.generation, now = now,
						}, {
							userId = match.playerB, expectedSessionId = pB.session.sessionId, expectedRevision = pB.session.saveRevision, expectedGeneration = pB.session.generation, now = now,
						}, rt.coordinator, d.MutationGuardV05)
						if both.playerA and both.playerA.authoritativeRecord then syncPlayerRecord(pA, both.playerA.authoritativeRecord) end
						if both.playerB and both.playerB.authoritativeRecord then syncPlayerRecord(pB, both.playerB.authoritativeRecord) end
						resM.bothPlayersCommit = both
						if not both.allCommitted then
							table.insert(rt.pendingArenaStatCommits, { match = match, userA = match.playerA, userB = match.playerB })
						end
					end
				end
				return finish(okRes, resM)
			end
		end

		return finish(false, { code = "UnknownAction:" .. tostring(actionName) })
	end

	-- §3 Hardened: Isolated Studio-only debug entry point (strictly rejected unless allowStudioDebug == true!)
	function rt:DispatchStudioDebugAction(userId: number, studioAuthorized: boolean, debugOp: string, payload: { [string]: any }?, now: number): (boolean, any)
		if rt.allowStudioDebug ~= true or studioAuthorized ~= true then
			return false, { code = "StudioDebugForbidden" }
		end
		local pEntry = rt.players[userId]
		if not pEntry or not pEntry.session then
			return false, { code = "PlayerNotOnline" }
		end
		local p = payload or {}
		local mDeps = makeDepsWithRuntime()
		if debugOp == "DeterministicWheelSpin" then
			flushTransientState(pEntry)
			local resW = d.MarketWheelBuffService.SpinWheel(rt.adapter, {
				operationId = p.operationId or nextOpId("DbgSpin", userId),
				userId = userId,
				expectedSessionId = pEntry.session.sessionId,
				expectedRevision = pEntry.session.saveRevision,
				expectedGeneration = pEntry.session.generation,
				now = now,
				wheelType = p.wheelType or "GoldWheel",
				serverRollBps = p.serverRollBps,
				epoch = p.epoch,
			}, mDeps, rt.coordinator)
			if resW.authoritativeRecord then syncPlayerRecord(pEntry, resW.authoritativeRecord) end
			return resW.status == "Committed", resW
		end
		return false, { code = "UnknownDebugOp" }
	end

	-- §3 & §12 Hardened: Sanitized client snapshot (ZERO internal receipts, ZERO hidden opponent loadouts!)
	-- Supports dirty-version throttling when force == false!
	function rt:BuildClientSnapshot(userId: number, now: number, force: boolean?): { [string]: any }?
		local pEntry = rt.players[userId]
		if not pEntry then
			return nil
		end
		if force ~= true and pEntry.lastSentSnapshotVersion == pEntry.snapshotVersion then
			rt.telemetry.snapshotsSkippedClean += 1
			return nil
		end
		pEntry.lastSentSnapshotVersion = pEntry.snapshotVersion
		rt.telemetry.snapshotsBuilt += 1

		local rec = pEntry.record
		local dayKey = computeUtcDayAndWeek(now)
		local priceEpoch = math.floor(now / (d.MarketWheelConfigV05.PRICE_EPOCH_SECONDS or 3600))
		local stockEpoch = math.floor(now / (d.MarketWheelConfigV05.STOCK_EPOCH_SECONDS or 300))

		local normPending = (rec.operations and rec.operations.pendingRewards and rec.operations.pendingRewards.normal) or {}
		local paidPending = (rec.operations and rec.operations.pendingRewards and rec.operations.pendingRewards.paid) or {}

		local mDeps = makeDepsWithRuntime()
		local progSnap = if d.KingdomMergeService and type(d.KingdomMergeService.BuildProgressionHudSnapshot) == "function"
			then d.KingdomMergeService.BuildProgressionHudSnapshot(rec, { now = now }, mDeps)
			else nil
		local econSnap = if d.EconomyLedgerService and type(d.EconomyLedgerService.BuildEconomyHudSnapshot) == "function"
			then d.EconomyLedgerService.BuildEconomyHudSnapshot(rec, {}, mDeps)
			else nil
		local consSnap = if d.ConstructionService and type(d.ConstructionService.BuildConstructionHudSnapshot) == "function"
			then d.ConstructionService.BuildConstructionHudSnapshot(rec, now, mDeps)
			else nil
		local villSnap = if d.VillageNpcService and type(d.VillageNpcService.BuildVillageHudSnapshot) == "function"
			then d.VillageNpcService.BuildVillageHudSnapshot(rec, now, mDeps)
			else nil
		local collSnap = if d.CollectionService and type(d.CollectionService.BuildCollectionHudSnapshot) == "function"
			then d.CollectionService.BuildCollectionHudSnapshot(rec, mDeps)
			else nil

		-- Explicitly sanitized public view model ONLY (never leaks operations receipts or opponent preparing loadout)
		return {
			worldRunId = rt.worldRunId,
			userId = userId,
			snapshotVersion = pEntry.snapshotVersion,
			saveRevision = (pEntry.session and pEntry.session.saveRevision) or 0,
			keepLevel = rec.kingdom.keepLevel or 1,
			mergeCount = rec.profile.mergeCount or 0,
			plotSize = rec.kingdom.plotSize or 12,
			pendingRewardCount = #normPending + #paidPending,
			resources = deepCopy(rec.kingdom.resources),
			shards = rec.profile.shards or 0,
			kingChunkId = pEntry.kingChunkId,
			villageChunkId = pEntry.villageChunkId,
			progression = progSnap,
			economy = econSnap,
			construction = consSnap,
			village = villSnap,
			collection = collSnap,
			world = d.DynamicWorldService.BuildWorldHudSnapshot(rt.world, userId),
			territory = d.TerritoryConquestService.BuildTerritoryHudSnapshot(rt.world, rt.territoryState, userId),
			army = d.ArmyCombatServiceV05.BuildArmyHudSnapshot(rt.combatState, userId),
			defense = d.DefenseRaidService.BuildDefenseHudSnapshot(rt.defenseState, rec, userId, now),
			king = d.KingServiceV05.BuildKingHudSnapshot(pEntry.kingState, rec, d),
			worldEvents = d.WorldEventsService.BuildWorldEventsHudSnapshot(rt.citadelState, rt.worldBossState),
			dungeon = d.DungeonService.BuildDungeonHudSnapshot(rt.dungeonState, rec, userId, dayKey),
			market = d.MarketWheelBuffService.BuildMarketWheelHudSnapshot(rec, priceEpoch, stockEpoch, d.MarketWheelConfigV05),
			meta = d.ProgressionMetaService.BuildProgressionMetaHudSnapshot(rec),
			arena = d.ArenaDuelServiceV05.BuildArenaHudSnapshot(rt.arenaState, rec, userId),
			retention = d.DurableSettlement.EvaluateReceiptRetentionStatus(rec),
			telemetry = deepCopy(rt.telemetry),
		}
	end

	return true, rt
end

return V05GameRuntime
