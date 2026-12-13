-- ServerScriptService/Services/Persistence/SessionFenceRejoin.luau
-- R3.4: Isolated Cross-Server Session Fence (180s DataStore lock), 5-Minute Rejoin Reservation
-- Contract (300s local server-only reserve — NEVER grants DataStore write authority, M11 / A29),
-- and Isolated Runtime Integration Harness connecting SchemaV8, SchemaV8Migration, DurableSettlement,
-- MutationCoordinator, and SessionFenceRejoin.
-- Pure standalone module: zero require() calls, zero DataStoreService/MarketplaceService bindings,
-- zero global cross-player lock, and NEVER imported by active Schema v7 production services.

local SessionFenceRejoin = {}

SessionFenceRejoin.TARGET_SCHEMA_VERSION = 8
SessionFenceRejoin.ACTIVE_RUNTIME_SCHEMA_VERSION = 7
SessionFenceRejoin.V8_RUNTIME_ACTIVATED = false
SessionFenceRejoin.SESSION_LOCK_TTL_SECONDS = 180 -- Authoritative DataStore write lock TTL
SessionFenceRejoin.REJOIN_RESERVE_TTL_SECONDS = 300 -- 5-minute same-server external reserve (zero write authority)

export type SessionHandle = {
	userId: number,
	sessionId: string,
	serverWorldRunId: string,
	kingdomId: string?,
	saveRevision: number,
	generation: number,
	fenceGeneration: number,
	lockExpiresAt: number,
	active: boolean,
}

export type RejoinReserve = {
	userId: number,
	serverWorldRunId: string,
	originSessionId: string,
	kingdomId: string?,
	generation: number,
	reservedAt: number,
	expiresAt: number,
	status: string, -- "Reserved" | "Reattached" | "Expired" | "Invalidated"
	hasWriteAuthority: boolean, -- ALWAYS false
	reattachedOnce: boolean,
	attachedSessionId: string?,
	externalEntities: any,
}

-- ============================================================================
-- Internal pure helpers
-- ============================================================================

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and math.abs(v) ~= math.huge
end

local function isPosInt(v: any): boolean
	return isFiniteNumber(v) and v >= 1 and math.floor(v) == v
end

local function isNonNegNum(v: any): boolean
	return isFiniteNumber(v) and v >= 0
end

local function deepCopy(val: any, seen: { [any]: any }?): any
	if type(val) ~= "table" then
		return val
	end
	local visited = seen or {}
	if visited[val] ~= nil then
		return visited[val]
	end
	local out = {}
	visited[val] = out
	for k, v in pairs(val) do
		out[deepCopy(k, visited)] = deepCopy(v, visited)
	end
	return out
end

local function getPlayerKey(userId: number): string
	return "player_" .. tostring(userId)
end

local function resolveNow(params: { now: number?, clockFn: (() -> number)? }): number?
	if type(params.clockFn) == "function" then
		local t = params.clockFn()
		if isNonNegNum(t) then
			return t
		end
	end
	if isNonNegNum(params.now) then
		return params.now
	end
	return nil
end

-- ============================================================================
-- Task B: Cross-Server Session Fence (180s Authoritative Write Lock)
-- ============================================================================

function SessionFenceRejoin.ValidateSessionAuthority(record: any, session: SessionHandle?, now: number): (boolean, string?)
	if type(session) ~= "table" or session.active ~= true then
		return false, "SessionInactive: yerel oturum aktif değil"
	end
	if not isNonNegNum(now) then
		return false, "InvalidServerClock: güvenilir sunucu saati gerekli"
	end
	if type(record) ~= "table" or record.schemaVersion ~= SessionFenceRejoin.TARGET_SCHEMA_VERSION then
		return false, "InvalidSchemaVersion: Schema v8 kaydı gerekli"
	end
	if type(record.operations) ~= "table" or type(record.operations.sessionFence) ~= "table" or type(record.kingdom) ~= "table" then
		return false, "CorruptV8Record: sessionFence veya kingdom eksik"
	end

	local op = record.operations
	local fence = op.sessionFence

	if type(fence.sessionId) ~= "string" or fence.sessionId == "" or fence.sessionId ~= session.sessionId then
		return false, "StaleServerSession: oturum sahipliği başka sunucuda veya serbest bırakılmış"
	end
	if fence.serverWorldRunId ~= session.serverWorldRunId then
		return false, "ServerWorldRunIdMismatch: oturum farklı sunucu örneğine ait"
	end
	if (tonumber(fence.fenceGeneration) or 0) ~= session.fenceGeneration then
		return false, "FenceGenerationMismatch: eski oturum çiti geçersiz"
	end
	if not isFiniteNumber(fence.sessionLockExpiresAt) or fence.sessionLockExpiresAt <= 0 or now > fence.sessionLockExpiresAt then
		return false, "SessionLockExpired: 180sn oturum kilidi süresi dolmuş"
	end
	if (tonumber(op.saveRevision) or 0) ~= session.saveRevision then
		return false, "RevisionMismatch: yetkili saveRevision ilerlemiş"
	end
	if (tonumber(record.kingdom.generation) or 0) ~= session.generation then
		return false, "StaleGenerationCallback: kingdom generation değişmiş"
	end

	return true, nil
end

-- Single atomic UpdateAsync session acquisition (supports fresh v8 creation or optional migrationHook in isolated harness).
-- Re-evaluates all lock & expiry checks cleanly if Roblox DataStore retries the transform callback (CAS contention).
function SessionFenceRejoin.AcquireSession(
	adapter: any,
	params: {
		userId: number,
		sessionId: string,
		serverWorldRunId: string,
		now: number?,
		clockFn: (() -> number)?,
		createDefaultRecord: ((number) -> any)?,
		migrationHook: ((any) -> (boolean, any?, string?))?,
	},
	coordinator: any?
): {
	status: string,
	reason: string?,
	session: SessionHandle?,
	authoritativeRecord: any?,
	migratedFromVersion: number?,
	lockOwnerServerWorldRunId: string?,
	lockRemainingSeconds: number?,
}
	if type(adapter) ~= "table" or type(adapter.UpdateAsync) ~= "function" then
		return { status = "DefinitiveFailure", reason = "InvalidAdapter: UpdateAsync gerekli" }
	end
	if type(params) ~= "table" or not isPosInt(params.userId) then
		return { status = "DefinitiveFailure", reason = "InvalidUserId" }
	end
	if type(params.sessionId) ~= "string" or params.sessionId == "" then
		return { status = "DefinitiveFailure", reason = "InvalidSessionId" }
	end
	if type(params.serverWorldRunId) ~= "string" or params.serverWorldRunId == "" then
		return { status = "DefinitiveFailure", reason = "InvalidServerWorldRunId" }
	end
	local now = resolveNow(params)
	if not now then
		return { status = "DefinitiveFailure", reason = "InvalidServerClock: güvenilir sunucu saati gerekli" }
	end

	local function execute()
		local key = getPlayerKey(params.userId)
		local abortReason: string? = nil
		local lockOwner: string? = nil
		local lockRem: number? = nil
		local migratedFrom: number? = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				-- Re-initialize attempt metadata on EVERY CAS retry!
				abortReason = nil
				lockOwner = nil
				lockRem = nil
				migratedFrom = nil

				local working: any
				if oldData == nil then
					if type(params.createDefaultRecord) ~= "function" then
						abortReason = "MissingRecord: yeni kayıt fabrikası sağlanmadı"
						return nil
					end
					working = deepCopy(params.createDefaultRecord(params.userId))
				elseif type(oldData) ~= "table" then
					abortReason = "CorruptRecord: kayıt tablo değil"
					return nil
				elseif oldData.schemaVersion == SessionFenceRejoin.TARGET_SCHEMA_VERSION then
					working = deepCopy(oldData)
				elseif isFiniteNumber(oldData.schemaVersion) and oldData.schemaVersion < SessionFenceRejoin.TARGET_SCHEMA_VERSION then
					if type(params.migrationHook) ~= "function" then
						abortReason = "LegacySchemaRequiresMigration: v" .. tostring(oldData.schemaVersion) .. " kaydı migrasyon gerektirir"
						return nil
					end
					local migOk, migRec, migErr = params.migrationHook(deepCopy(oldData))
					if not migOk or type(migRec) ~= "table" then
						abortReason = "MigrationFailed: " .. tostring(migErr)
						return nil
					end
					migratedFrom = oldData.schemaVersion
					working = migRec
				else
					abortReason = "UnsupportedFutureSchema: v" .. tostring(oldData.schemaVersion)
					return nil
				end

				if type(working.operations) ~= "table" or type(working.operations.sessionFence) ~= "table" or type(working.kingdom) ~= "table" then
					abortReason = "CorruptV8Record: zorunlu operations.sessionFence/kingdom eksik"
					return nil
				end

				local op = working.operations
				local fence = op.sessionFence
				local curExp = tonumber(fence.sessionLockExpiresAt) or 0
				if type(fence.sessionId) == "string" and fence.sessionId ~= "" and fence.sessionId ~= params.sessionId and now < curExp then
					abortReason = "SessionLockedByAnotherServer: oyuncu kilidi aktif başka bir oturumda"
					lockOwner = fence.serverWorldRunId
					lockRem = curExp - now
					return nil
				end

				local nextFenceGen = (tonumber(fence.fenceGeneration) or 0) + 1
				local nextRev = (tonumber(op.saveRevision) or 0) + 1
				local nextExp = now + SessionFenceRejoin.SESSION_LOCK_TTL_SECONDS

				fence.sessionId = params.sessionId
				fence.serverWorldRunId = params.serverWorldRunId
				fence.sessionLockExpiresAt = nextExp
				fence.fenceGeneration = nextFenceGen
				op.saveRevision = nextRev

				return working
			end)
		end)

		if abortReason ~= nil then
			return {
				status = "DefinitiveFailure",
				reason = abortReason,
				lockOwnerServerWorldRunId = lockOwner,
				lockRemainingSeconds = lockRem,
			}
		end
		if not ok or type(updated) ~= "table" then
			return {
				status = "Unknown",
				reason = "AcquireSessionFailed: " .. tostring(updated),
			}
		end

		local fence = updated.operations.sessionFence
		local handle: SessionHandle = {
			userId = params.userId,
			sessionId = fence.sessionId,
			serverWorldRunId = fence.serverWorldRunId,
			kingdomId = updated.kingdom.kingdomId,
			saveRevision = updated.operations.saveRevision,
			generation = updated.kingdom.generation,
			fenceGeneration = fence.fenceGeneration,
			lockExpiresAt = fence.sessionLockExpiresAt,
			active = true,
		}
		if coordinator and type(coordinator.RecordSyncedState) == "function" then
			coordinator:RecordSyncedState(params.userId, handle.saveRevision, handle.generation)
		end

		return {
			status = "Committed",
			reason = nil,
			session = handle,
			authoritativeRecord = deepCopy(updated),
			migratedFromVersion = migratedFrom,
		}
	end

	if coordinator then
		return coordinator:Run(params.userId, "SavePlayer", "Acquire:" .. params.sessionId, execute)
	end
	return execute()
end

function SessionFenceRejoin.RenewSessionLock(adapter: any, session: SessionHandle, now: number, coordinator: any?): {
	status: string,
	reason: string?,
	session: SessionHandle?,
}
	if type(session) ~= "table" or session.active ~= true then
		return { status = "DefinitiveFailure", reason = "SessionInactive" }
	end
	if not isNonNegNum(now) then
		return { status = "DefinitiveFailure", reason = "InvalidServerClock" }
	end

	local function execute()
		local key = getPlayerKey(session.userId)
		local abortReason: string? = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				local okAuth, authErr = SessionFenceRejoin.ValidateSessionAuthority(oldData, session, now)
				if not okAuth then
					abortReason = authErr
					return nil
				end
				local rec = deepCopy(oldData)
				rec.operations.sessionFence.sessionLockExpiresAt = now + SessionFenceRejoin.SESSION_LOCK_TTL_SECONDS
				rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
				return rec
			end)
		end)

		if abortReason ~= nil then
			return { status = "DefinitiveFailure", reason = abortReason }
		end
		if not ok or type(updated) ~= "table" then
			return { status = "Unknown", reason = "RenewSessionLockFailed: " .. tostring(updated) }
		end

		session.saveRevision = updated.operations.saveRevision
		session.lockExpiresAt = updated.operations.sessionFence.sessionLockExpiresAt
		if coordinator and type(coordinator.RecordSyncedState) == "function" then
			coordinator:RecordSyncedState(session.userId, session.saveRevision, session.generation)
		end
		return { status = "Committed", session = session }
	end

	if coordinator then
		return coordinator:Run(session.userId, "SavePlayer", "Renew:" .. session.sessionId, execute)
	end
	return execute()
end

function SessionFenceRejoin.ReleaseSession(adapter: any, session: SessionHandle, now: number, coordinator: any?): {
	status: string,
	reason: string?,
}
	if type(session) ~= "table" or session.active ~= true then
		return { status = "DefinitiveFailure", reason = "SessionInactive" }
	end
	if not isNonNegNum(now) then
		return { status = "DefinitiveFailure", reason = "InvalidServerClock" }
	end

	local function execute()
		local key = getPlayerKey(session.userId)
		local abortReason: string? = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				local okAuth, authErr = SessionFenceRejoin.ValidateSessionAuthority(oldData, session, now)
				if not okAuth then
					abortReason = authErr
					return nil
				end
				local rec = deepCopy(oldData)
				rec.operations.sessionFence.sessionId = nil
				rec.operations.sessionFence.sessionLockExpiresAt = 0
				rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
				return rec
			end)
		end)

		if abortReason ~= nil then
			return { status = "DefinitiveFailure", reason = abortReason }
		end
		if not ok or type(updated) ~= "table" then
			return { status = "Unknown", reason = "ReleaseSessionFailed: " .. tostring(updated) }
		end

		session.active = false
		session.saveRevision = updated.operations.saveRevision
		session.lockExpiresAt = 0
		return { status = "Committed" }
	end

	if coordinator then
		return coordinator:Run(session.userId, "SessionRelease", "Release:" .. session.sessionId, execute, { allowOnSessionLost = true })
	end
	return execute()
end

function SessionFenceRejoin.HandleSessionLost(userId: number, session: SessionHandle?, coordinator: any?, rejoinRegistry: any?)
	if type(session) == "table" and session.userId == userId then
		session.active = false
	end
	if coordinator and type(coordinator.OnSessionLost) == "function" then
		coordinator:OnSessionLost(userId)
	end
	if rejoinRegistry and type(rejoinRegistry.InvalidateReserve) == "function" then
		rejoinRegistry:InvalidateReserve(userId, "SessionLostInvalidated")
	end
end

-- ============================================================================
-- Task C: 5-Minute Rejoin Reservation Registry (M11 / A29 — Server-Local Only)
-- ============================================================================

function SessionFenceRejoin.CreateRejoinRegistry(serverWorldRunId: string)
	local registry = {}
	local reserves: { [number]: RejoinReserve } = {}

	function registry:GetServerWorldRunId(): string
		return serverWorldRunId
	end

	-- Rejoin reservation NEVER grants persistent DataStore write authority!
	function registry:CanMutatePersistentData(_reserve: any): boolean
		return false
	end

	function registry:GetReserve(userId: number): RejoinReserve?
		local r = reserves[userId]
		return if r ~= nil then deepCopy(r) else nil
	end

	function registry:CreateReserve(userId: number, session: SessionHandle, externalSnapshot: any, now: number): (boolean, RejoinReserve?, string?)
		if not isPosInt(userId) or type(session) ~= "table" or session.userId ~= userId then
			return false, nil, "InvalidSessionForReserve"
		end
		if session.serverWorldRunId ~= serverWorldRunId then
			return false, nil, "CrossServerReserveForbidden"
		end
		if not isNonNegNum(now) then
			return false, nil, "InvalidServerClock"
		end

		local entry: RejoinReserve = {
			userId = userId,
			serverWorldRunId = serverWorldRunId,
			originSessionId = session.sessionId,
			kingdomId = session.kingdomId,
			generation = session.generation,
			reservedAt = now,
			expiresAt = now + SessionFenceRejoin.REJOIN_RESERVE_TTL_SECONDS,
			status = "Reserved",
			hasWriteAuthority = false,
			reattachedOnce = false,
			attachedSessionId = nil,
			externalEntities = deepCopy(externalSnapshot or {}),
		}
		reserves[userId] = entry
		return true, deepCopy(entry), nil
	end

	function registry:InvalidateReserve(userId: number, reason: string?): boolean
		local entry = reserves[userId]
		if not entry then
			return false
		end
		entry.status = reason or "Invalidated"
		reserves[userId] = nil
		return true
	end

	function registry:PurgeExpiredReserves(now: number): { number }
		local expired: { number } = {}
		if not isNonNegNum(now) then
			return expired
		end
		for userId, entry in pairs(reserves) do
			if now > entry.expiresAt then
				entry.status = "Expired"
				reserves[userId] = nil
				table.insert(expired, userId)
			end
		end
		table.sort(expired)
		return expired
	end

	-- Verifies current authoritative session BEFORE reattaching external entities.
	-- Guarantees: <=300s same server reattaches ONCE with old callbacks invalidated;
	-- >300s expires cleanly preserving persistent kingdom; cross-server takeover invalidates reserve.
	function registry:TryReattachOnRejoin(
		userId: number,
		newSession: SessionHandle,
		authoritativeRecord: any,
		now: number
	): {
		reattached: boolean,
		reason: string?,
		externalEntities: any?,
		oldCallbacksInvalidated: boolean,
		persistentKingdomPreserved: boolean,
	}
		local entry = reserves[userId]
		if not entry then
			return {
				reattached = false,
				reason = "NoReserveFound",
				externalEntities = nil,
				oldCallbacksInvalidated = true,
				persistentKingdomPreserved = true,
			}
		end

		-- Check cross-server takeover FIRST (even if called with another server's authoritative record)
		local authServerId = type(authoritativeRecord) == "table"
			and type(authoritativeRecord.operations) == "table"
			and type(authoritativeRecord.operations.sessionFence) == "table"
			and authoritativeRecord.operations.sessionFence.serverWorldRunId
			or nil
		if authServerId ~= nil and authServerId ~= serverWorldRunId then
			entry.status = "Invalidated"
			reserves[userId] = nil
			return {
				reattached = false,
				reason = "CrossServerTakeoverInvalidated",
				externalEntities = nil,
				oldCallbacksInvalidated = true,
				persistentKingdomPreserved = true,
			}
		end

		-- Require authoritative session verification before reattaching!
		local okAuth, authErr = SessionFenceRejoin.ValidateSessionAuthority(authoritativeRecord, newSession, now)
		if not okAuth then
			return {
				reattached = false,
				reason = "RejoinSessionNotAuthoritative: " .. tostring(authErr),
				externalEntities = nil,
				oldCallbacksInvalidated = true,
				persistentKingdomPreserved = true,
			}
		end

		-- Check 300s expiry
		if now > entry.expiresAt then
			entry.status = "Expired"
			reserves[userId] = nil
			return {
				reattached = false,
				reason = "ReserveExpired",
				externalEntities = nil,
				oldCallbacksInvalidated = true,
				persistentKingdomPreserved = true,
			}
		end

		-- Check generation parity (Merge elsewhere invalidates external reserve)
		local curGen = tonumber(authoritativeRecord.kingdom.generation) or 0
		if curGen ~= entry.generation then
			entry.status = "Invalidated"
			reserves[userId] = nil
			return {
				reattached = false,
				reason = "GenerationChangedInvalidated",
				externalEntities = nil,
				oldCallbacksInvalidated = true,
				persistentKingdomPreserved = true,
			}
		end

		-- Prevent duplicate reattach or stale origin session reuse
		if entry.reattachedOnce or newSession.sessionId == entry.originSessionId then
			return {
				reattached = false,
				reason = if entry.reattachedOnce then "AlreadyReattached" else "OriginSessionCannotReattach",
				externalEntities = nil,
				oldCallbacksInvalidated = true,
				persistentKingdomPreserved = true,
			}
		end

		entry.reattachedOnce = true
		entry.status = "Reattached"
		entry.attachedSessionId = newSession.sessionId
		local snapshot = deepCopy(entry.externalEntities)
		reserves[userId] = nil -- Single-use reattach prevents duplicate entity/NPC spawning

		return {
			reattached = true,
			reason = nil,
			externalEntities = snapshot,
			oldCallbacksInvalidated = true,
			persistentKingdomPreserved = true,
		}
	end

	return registry
end

-- ============================================================================
-- Task D: Isolated Runtime Integration Harness (v8 Offline / Studio Verify Only)
-- ============================================================================

function SessionFenceRejoin.CreateIsolatedRuntimeHarness(deps: {
	adapter: any,
	DurableSettlement: any,
	SchemaV8: any,
	SchemaV8Migration: any?,
	Config: any?,
	ContentCatalog: any?,
	RecipeCatalog: any?,
	serverWorldRunId: string,
	clockFn: () -> number,
})
	local adapter = deps.adapter
	local DS = deps.DurableSettlement
	local SchemaV8 = deps.SchemaV8
	local Mig = deps.SchemaV8Migration
	local Config = deps.Config
	local ContentCatalog = deps.ContentCatalog
	local RecipeCatalog = deps.RecipeCatalog
	local serverWorldRunId = deps.serverWorldRunId
	local clockFn = deps.clockFn

	local coordinator = DS.CreateCoordinator()
	local rejoinRegistry = SessionFenceRejoin.CreateRejoinRegistry(serverWorldRunId)
	local sessions: { [number]: SessionHandle } = {}
	local ramRecords: { [number]: any } = {}
	local sessionSeq = 0

	local harness = {
		ACTIVE_RUNTIME_SCHEMA_VERSION = SessionFenceRejoin.ACTIVE_RUNTIME_SCHEMA_VERSION,
		V8_RUNTIME_ACTIVATED = false,
	}

	function harness:GetCoordinator()
		return coordinator
	end

	function harness:GetRejoinRegistry()
		return rejoinRegistry
	end

	function harness:GetSession(userId: number): SessionHandle?
		return sessions[userId]
	end

	function harness:GetRamState(userId: number): any?
		return if ramRecords[userId] ~= nil then deepCopy(ramRecords[userId]) else nil
	end

	local function syncRamFromCommitted(userId: number, authRecord: any)
		if type(authRecord) ~= "table" then
			return
		end
		ramRecords[userId] = deepCopy(authRecord)
		local sess = sessions[userId]
		if sess then
			sess.saveRevision = authRecord.operations.saveRevision
			sess.generation = authRecord.kingdom.generation
			if type(authRecord.operations.sessionFence) == "table" then
				sess.lockExpiresAt = authRecord.operations.sessionFence.sessionLockExpiresAt
			end
		end
	end

	function harness:LoadAndMigratePlayer(userId: number, customSessionId: string?): {
		status: string,
		reason: string?,
		session: SessionHandle?,
		migratedFromVersion: number?,
		recoveredIntents: { string }?,
		rejoinResult: any?,
	}
		sessionSeq += 1
		local sid = customSessionId or string.format("%s_S%d_U%d", serverWorldRunId, sessionSeq, userId)
		local now = clockFn()

		local acq = SessionFenceRejoin.AcquireSession(adapter, {
			userId = userId,
			sessionId = sid,
			serverWorldRunId = serverWorldRunId,
			now = now,
			createDefaultRecord = function(uid: number)
				return SchemaV8.CreateDefaultRecord({ kingdomId = "K_" .. tostring(uid) })
			end,
			migrationHook = if Mig ~= nil and Config ~= nil and ContentCatalog ~= nil and RecipeCatalog ~= nil
				then function(rawLegacy: any)
					local v8Rec, _manifest, migErr = Mig.MigrateToV8(rawLegacy, {
						SchemaV8 = SchemaV8,
						Config = Config,
						ContentCatalog = ContentCatalog,
						RecipeCatalog = RecipeCatalog,
						userId = userId,
						migratedAt = now,
						kingdomIdOverride = "K_" .. tostring(userId),
					})
					if type(v8Rec) == "table" then
						return true, v8Rec, nil
					end
					return false, nil, tostring(migErr or "MigrationRejected")
				end
				else nil,
		}, coordinator)

		if acq.status ~= "Committed" or not acq.session then
			return { status = acq.status, reason = acq.reason }
		end

		sessions[userId] = acq.session
		ramRecords[userId] = deepCopy(acq.authoritativeRecord)

		-- Recover any persisted pendingIntents before normal gameplay resumes (R3.4-F01 fail-closed guard!)
		local recov = DS.RecoverPendingIntents(adapter, userId, {
			sessionId = acq.session.sessionId,
			expectedGeneration = acq.session.generation,
			now = now,
		}, coordinator)

		if recov.haltedOnUnknown then
			return {
				status = "Unknown",
				reason = "IntentRecoveryHaltedOnUnknown: bekleyen intent kurtarması belirsiz sonuçla durdu",
				session = acq.session,
				migratedFromVersion = acq.migratedFromVersion,
				recoveredIntents = recov.recovered,
			}
		end
		if #recov.failed > 0 then
			return {
				status = "DefinitiveFailure",
				reason = "IntentRecoveryFailed: " .. tostring(recov.failed[1].reason),
				session = acq.session,
				migratedFromVersion = acq.migratedFromVersion,
				recoveredIntents = recov.recovered,
			}
		end

		if #recov.recovered > 0 then
			-- Re-read authoritative state via cache-bypassing probe to keep RAM exact
			local okSync, syncedRec = pcall(function()
				local captured: any = nil
				adapter:UpdateAsync(getPlayerKey(userId), function(oldData: any)
					captured = deepCopy(oldData)
					return nil
				end)
				return captured
			end)
			if not okSync or type(syncedRec) ~= "table" then
				coordinator:SetUnknownState(userId, "LoadRamSync:" .. sid, "SavePlayer", "PostRecoveryRamSyncFailed")
				return {
					status = "Unknown",
					reason = "PostRecoveryRamSyncFailed: yetkili kayıt RAM ile senkronize edilemedi",
					session = acq.session,
					migratedFromVersion = acq.migratedFromVersion,
					recoveredIntents = recov.recovered,
				}
			end
			syncRamFromCommitted(userId, syncedRec)
		end

		-- Attempt same-server 5-min rejoin reattach AFTER authoritative session is verified
		local rejoinRes = rejoinRegistry:TryReattachOnRejoin(userId, acq.session, ramRecords[userId], now)

		return {
			status = "Committed",
			session = acq.session,
			migratedFromVersion = acq.migratedFromVersion,
			recoveredIntents = recov.recovered,
			rejoinResult = rejoinRes,
		}
	end

	function harness:SettleReward(userId: number, outcomeReq: { [string]: any }): any
		local sess = sessions[userId]
		if not sess or not sess.active then
			return { status = "DefinitiveFailure", reason = "SessionInactive" }
		end
		local req = deepCopy(outcomeReq)
		req.userId = userId
		req.expectedSessionId = sess.sessionId
		req.expectedRevision = sess.saveRevision
		req.expectedGeneration = sess.generation
		req.now = clockFn()

		local res = DS.CommitDurableReward(adapter, req, coordinator)
		if res.status == "Committed" and res.authoritativeRecord then
			syncRamFromCommitted(userId, res.authoritativeRecord)
		end
		return res
	end

	function harness:SettleDuelOrArena(userId: number, outcomeReq: { [string]: any }): any
		local sess = sessions[userId]
		if not sess or not sess.active then
			return { status = "DefinitiveFailure", reason = "SessionInactive" }
		end
		local req = deepCopy(outcomeReq)
		req.userId = userId
		req.expectedSessionId = sess.sessionId
		req.expectedRevision = sess.saveRevision
		req.expectedGeneration = sess.generation
		req.now = clockFn()

		local res = if req.operationKind == DS.OPERATION_KINDS.ArenaResult
			then DS.CommitArenaResult(adapter, req, coordinator)
			else DS.CommitDuelResult(adapter, req, coordinator)
		if res.status == "Committed" and res.authoritativeRecord then
			syncRamFromCommitted(userId, res.authoritativeRecord)
		end
		return res
	end

	function harness:Autosave(userId: number, saveOpId: string, kingdomPatch: { [string]: any }): any
		local sess = sessions[userId]
		if not sess or not sess.active then
			return { status = "DefinitiveFailure", reason = "SessionInactive" }
		end
		local now = clockFn()
		local res = DS.CoordinateSaveSnapshot(adapter, {
			operationId = saveOpId,
			operationKind = DS.OPERATION_KINDS.SavePlayer,
			userId = userId,
			source = "Autosave",
			expectedSessionId = sess.sessionId,
			expectedRevision = sess.saveRevision,
			expectedGeneration = sess.generation,
			now = now,
			nextLockExpiresAt = now + SessionFenceRejoin.SESSION_LOCK_TTL_SECONDS,
			kingdomPatch = kingdomPatch,
		}, coordinator)
		if res.status == "Committed" and res.authoritativeRecord then
			syncRamFromCommitted(userId, res.authoritativeRecord)
		end
		return res
	end

	function harness:ExitSave(userId: number, saveOpId: string, kingdomPatch: { [string]: any }, externalSnapshot: any?): any
		local sess = sessions[userId]
		if not sess or not sess.active then
			return { status = "DefinitiveFailure", reason = "SessionInactive" }
		end
		local now = clockFn()
		local res = DS.CoordinateSaveSnapshot(adapter, {
			operationId = saveOpId,
			operationKind = DS.OPERATION_KINDS.ExitSave,
			isExitSave = true,
			releaseLock = true,
			userId = userId,
			source = "ExitSave",
			expectedSessionId = sess.sessionId,
			expectedRevision = sess.saveRevision,
			expectedGeneration = sess.generation,
			now = now,
			kingdomPatch = kingdomPatch,
		}, coordinator)
		if res.status == "Committed" and res.authoritativeRecord then
			syncRamFromCommitted(userId, res.authoritativeRecord)
			rejoinRegistry:CreateReserve(userId, sess, externalSnapshot or {}, now)
			sess.active = false
			coordinator:OnPlayerDisconnect(userId)
		end
		return res
	end

	function harness:RunMerge(userId: number, mergeOpId: string): any
		local sess = sessions[userId]
		if not sess or not sess.active then
			return { status = "DefinitiveFailure", reason = "SessionInactive" }
		end
		local res = DS.CoordinateMergeTransition(adapter, {
			operationId = mergeOpId,
			operationKind = DS.OPERATION_KINDS.Merge,
			userId = userId,
			source = "MergeService",
			expectedSessionId = sess.sessionId,
			expectedRevision = sess.saveRevision,
			expectedGeneration = sess.generation,
			now = clockFn(),
		}, coordinator)
		if res.status == "Committed" and res.authoritativeRecord then
			syncRamFromCommitted(userId, res.authoritativeRecord)
		end
		return res
	end

	function harness:ReconcileAndSyncRam(userId: number, opId: string, opKind: string, expectedFingerprint: string?): any
		local sess = sessions[userId]
		return DS.ReconcileOperation(adapter, {
			userId = userId,
			operationId = opId,
			operationKind = opKind,
			expectedFingerprint = expectedFingerprint,
			minExpectedRevision = if sess then sess.saveRevision else nil,
			applyRamSync = function(authRec: any, _resolvedStatus: string): boolean
				syncRamFromCommitted(userId, authRec)
				return true
			end,
		}, coordinator)
	end

	function harness:HandleSessionLost(userId: number)
		SessionFenceRejoin.HandleSessionLost(userId, sessions[userId], coordinator, rejoinRegistry)
	end

	return harness
end

return SessionFenceRejoin
