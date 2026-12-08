-- ServerScriptService/Services/Persistence/SessionLockStore.luau
-- R2.3-C: Atomic DataStore UpdateAsync session-lock, save, civilization transition, and authoritative verification/reconciliation layer.
-- Operates exclusively on ctx.state (owned by PlayerStateService); holds zero independent mutable player state.
-- Preserves exact Schema v7 UpdateAsync boundaries, fault injection phases, test session isolation, and known R1-F01 behavior (deferred to R3.0).
-- Never requires PlayerStateService; adds zero autosave loops or background tasks.

local SessionLockStore = {}

SessionLockStore.SESSION_LOCK_TTL = 180 -- 3 min crash-recovery lease

function SessionLockStore.GetDataStoreName(isStudio: boolean): string
	return if isStudio then "IdleKingdoms_Studio_V1" else "IdleKingdoms_V1"
end

function SessionLockStore.GetKey(userId: number): string
	return "player_" .. tostring(userId)
end

local function checkFault(ctx: any, phase: string, userId: number): (boolean, string?)
	if ctx.services.RunService:IsStudio() and ctx.state.callbacks.studioFaultInjector then
		return ctx.state.callbacks.studioFaultInjector(phase, userId)
	end
	return false, nil
end

local function isSessionActive(state: any, userId: number): boolean
	local st = state.loadStatus[userId]
	return (st == "Loaded" or st == "NewPlayer") and state.sessionIds[userId] ~= nil
end

function SessionLockStore.LoadPlayer(ctx: any, player: Player, maxRetries: number?): (string, any?, any?, string?)
	local state = ctx.state
	local Config = ctx.shared.Config
	local HttpService = ctx.services.HttpService
	local ProfileSanitizer = ctx.persistence.ProfileSanitizer
	local SchemaMigrations = ctx.persistence.SchemaMigrations
	local OfflineCalculator = ctx.persistence.OfflineCalculator
	local SCHEMA_VERSION = SchemaMigrations.SCHEMA_VERSION
	local SESSION_LOCK_TTL = SessionLockStore.SESSION_LOCK_TTL
	local getKey = SessionLockStore.GetKey

	local userId = player.UserId
	state.playerAges[userId] = 1
	state.loadStatus[userId] = "Loading"
	state.loadErrors[userId] = nil
	state.playerInitialized[userId] = nil
	state.testSeededUsers[userId] = nil
	state.persistentProfiles[userId] = nil
	state.activeCivMeta[userId] = nil
	state.lastTransitions[userId] = nil
	state.transitionUnknownUsers[userId] = nil
	state.civGenerations[userId] = (state.civGenerations[userId] or 0) + 1
	state.sessionIds[userId] = HttpService:GenerateGUID(false)

	local dataStore = state.dataStore
	if not dataStore then
		state.loadStatus[userId] = "LoadFailed"
		state.loadErrors[userId] = "DataStore erişilemiyor"
		return "LoadFailed", nil, nil, state.loadErrors[userId]
	end

	local mySession = state.sessionIds[userId]
	local retries = if type(maxRetries) == "number" then math.max(0, math.floor(maxRetries)) else 2
	local loadedData: any = nil
	local computedOfflineGain: any = nil
	local hadExisting = false
	local lockConflict = false
	local migrationErr: string? = nil
	local lastErr: string? = nil

	for attempt = 0, retries do
		loadedData = nil
		computedOfflineGain = nil
		hadExisting = false
		lockConflict = false
		migrationErr = nil
		local now = os.time()

		local faultHit, faultMsg = checkFault(ctx, "LoadError", userId)
		local ok, result
		if faultHit then
			ok, result = false, faultMsg or "Enjekte DataStore yükleme hatası"
		else
			ok, result = pcall(function()
				return dataStore:UpdateAsync(getKey(userId), function(oldData)
					if type(oldData) == "table" and oldData.sessionId and oldData.sessionId ~= mySession then
						if (tonumber(oldData.sessionLockExpiresAt) or 0) > now then
							lockConflict = true
							return nil -- Another live session owns this player's save
						end
					end

					local migFault, migFaultMsg = checkFault(ctx, "MigrationError", userId)
					if migFault then
						migrationErr = migFaultMsg or "Enjekte migration hatası"
						return nil -- Abort without touching stored record
					end

					local migrated, mErr = ctx.helpers.migrateSave(oldData)
					if mErr then
						migrationErr = mErr
						return nil -- Unsupported future schema or corrupt format: preserve existing record untouched
					end

					local nextRev = (type(migrated) == "table" and tonumber(migrated.saveRevision) or 0) + 1
					state.sessionRevisions[userId] = nextRev

					if type(migrated) == "table" and type(migrated.activeCivilization) == "table"
						and (migrated.activeCivilization.resources ~= nil or migrated.activeCivilization.buildings ~= nil or migrated.activeCivilization.age ~= nil)
					then
						hadExisting = true
						-- W6.3 Section 4: Compute & atomically stamp offline Food award inside UpdateAsync so a crash before autosave can NEVER double-grant
						local offGain = OfflineCalculator.ComputeOfflineGain(migrated, Config)
						computedOfflineGain = offGain
						if offGain.Wood > 0 or offGain.Stone > 0 or offGain.Food > 0 then
							local civ = migrated.activeCivilization
							civ.lastOfflineRewardedAt = tonumber(civ.lastSavedAt) or now
							civ.lastOfflineCivRunId = civ.civilizationRunId
						end
						loadedData = migrated
						migrated.sessionId = mySession
						migrated.sessionLockExpiresAt = now + SESSION_LOCK_TTL
						migrated.saveRevision = nextRev
						return migrated
					else
						hadExisting = false
						local freshProf = if type(migrated) == "table" and type(migrated.persistentProfile) == "table"
							then ProfileSanitizer.EnsureProfileDefaults(migrated.persistentProfile, Config)
							else ProfileSanitizer.EnsureProfileDefaults({}, Config)
						local freshRecord = {
							schemaVersion = SCHEMA_VERSION,
							sessionId = mySession,
							sessionLockExpiresAt = now + SESSION_LOCK_TTL,
							saveRevision = nextRev,
							lastSavedAt = now,
							lastTransitionId = if type(migrated) == "table" then migrated.lastTransitionId else nil,
							lastTransitionReason = if type(migrated) == "table" then migrated.lastTransitionReason else nil,
							recentTransitionIds = if type(migrated) == "table" then ProfileSanitizer.NormalizeRecentTransitionIds(migrated.recentTransitionIds, migrated.lastTransitionId) else {},
							persistentProfile = freshProf,
						}
						loadedData = freshRecord
						return freshRecord
					end
				end)
			end)
		end

		if ok and not lockConflict and not migrationErr and result ~= nil then
			if hadExisting and type(loadedData) == "table" then
				local prof = ProfileSanitizer.EnsureProfileDefaults(loadedData.persistentProfile, Config)
				local civ = loadedData.activeCivilization
				state.persistentProfiles[userId] = {
					mergeCount = prof.mergeCount,
					playerLevel = prof.playerLevel,
					playerXP = prof.playerXP,
					highestTowerFloor = prof.highestTowerFloor or 0,
					encounterFirstClears = ProfileSanitizer.SanitizeFirstClears(prof.encounterFirstClears),
					recentRewardIds = ProfileSanitizer.NormalizeRecentRewardIds(prof.recentRewardIds),
					recentDuelIds = ProfileSanitizer.NormalizeRecentDuelIds(prof.recentDuelIds),
					encounterCooldowns = ProfileSanitizer.SanitizeEncounterCooldowns(prof.encounterCooldowns),
					duelStats = ProfileSanitizer.SanitizeDuelStats(prof.duelStats),
					arenaStats = ProfileSanitizer.SanitizeArenaStats(prof.arenaStats),
					permanentUnlocks = ProfileSanitizer.DeepCopy(prof.permanentUnlocks),
				}
				local offlineGain = computedOfflineGain or { seconds = 0, Wood = 0, Stone = 0, Food = 0 }
				state.activeCivMeta[userId] = {
					worldRunId = civ.worldRunId,
					civilizationRunId = civ.civilizationRunId,
					plotId = tonumber(civ.plotId),
					worldBonuses = ProfileSanitizer.DeepCopy(civ.worldBonuses or {}),
					lastOfflineRewardedAt = tonumber(civ.lastOfflineRewardedAt) or 0,
					lastOfflineCivRunId = civ.lastOfflineCivRunId,
				}
				state.lastTransitions[userId] = {
					id = loadedData.lastTransitionId,
					reason = loadedData.lastTransitionReason,
					recentIds = ProfileSanitizer.NormalizeRecentTransitionIds(loadedData.recentTransitionIds, loadedData.lastTransitionId),
				}
				state.loadStatus[userId] = "Loaded"
				state.playerAges[userId] = math.clamp(tonumber(civ.age) or 1, 1, #Config.AGES)
				return "Loaded", loadedData, offlineGain, nil
			else
				local prof = if type(loadedData) == "table" and type(loadedData.persistentProfile) == "table"
					then ProfileSanitizer.EnsureProfileDefaults(loadedData.persistentProfile, Config)
					else ProfileSanitizer.EnsureProfileDefaults({}, Config)
				state.persistentProfiles[userId] = {
					mergeCount = prof.mergeCount,
					playerLevel = prof.playerLevel,
					playerXP = prof.playerXP,
					highestTowerFloor = prof.highestTowerFloor or 0,
					encounterFirstClears = ProfileSanitizer.SanitizeFirstClears(prof.encounterFirstClears),
					recentRewardIds = ProfileSanitizer.NormalizeRecentRewardIds(prof.recentRewardIds),
					recentDuelIds = ProfileSanitizer.NormalizeRecentDuelIds(prof.recentDuelIds),
					encounterCooldowns = ProfileSanitizer.SanitizeEncounterCooldowns(prof.encounterCooldowns),
					duelStats = ProfileSanitizer.SanitizeDuelStats(prof.duelStats),
					arenaStats = ProfileSanitizer.SanitizeArenaStats(prof.arenaStats),
					permanentUnlocks = ProfileSanitizer.DeepCopy(prof.permanentUnlocks),
				}
				local newCivId = "Civ_" .. HttpService:GenerateGUID(false)
				state.activeCivMeta[userId] = {
					worldRunId = state.serverWorldRunId,
					civilizationRunId = newCivId,
					plotId = nil,
					worldBonuses = {},
					lastOfflineRewardedAt = now,
					lastOfflineCivRunId = newCivId,
				}
				state.lastTransitions[userId] = {
					id = if type(loadedData) == "table" then loadedData.lastTransitionId else nil,
					reason = if type(loadedData) == "table" then loadedData.lastTransitionReason else nil,
					recentIds = if type(loadedData) == "table" then ProfileSanitizer.NormalizeRecentTransitionIds(loadedData.recentTransitionIds, loadedData.lastTransitionId) else {},
				}
				state.loadStatus[userId] = "NewPlayer"
				return "NewPlayer", nil, nil, nil
			end
		end

		if migrationErr then
			lastErr = migrationErr
			break -- Deterministic migration/schema error: do not retry
		end
		lastErr = if lockConflict then "Kayıt başka bir aktif oturum tarafından kilitli" else tostring(result or "Veri yükleme başarısız")
		if attempt < retries then
			task.wait(1.0)
		end
	end

	local finalStatus = if lockConflict then "LockConflict" else "LoadFailed"
	state.loadStatus[userId] = finalStatus
	state.loadErrors[userId] = lastErr
	state.sessionIds[userId] = nil
	warn("[IdleKingdoms] DataStore load/lock failed for", player.Name, finalStatus, lastErr)
	return finalStatus, nil, nil, lastErr
end

-- P2.1: Safely release ONLY the DataStore session lock without touching any saved progression data
function SessionLockStore.ReleaseSessionLockOnly(ctx: any, player: Player): (boolean, string?)
	local state = ctx.state
	local userId = player.UserId
	local dataStore = state.dataStore
	if not dataStore then
		return false, "DataStore erişilemiyor"
	end
	local mySession = state.sessionIds[userId]
	local myRev = state.sessionRevisions[userId]
	if not mySession or not myRev then
		return false, "Bırakılacak aktif oturum kilidi yok"
	end
	if state.saveInProgress[userId] then
		local waited = 0
		while state.saveInProgress[userId] and waited < 5 do
			task.wait(0.1)
			waited += 0.1
		end
		if state.saveInProgress[userId] then
			return false, "Devam eden kayıt zaman aşımına uğradı"
		end
	end

	state.saveInProgress[userId] = true
	local abortedByConflict = false
	local ok, result = pcall(function()
		return dataStore:UpdateAsync(SessionLockStore.GetKey(userId), function(oldData)
			if type(oldData) ~= "table" then
				return nil
			end
			local oldRev = tonumber(oldData.saveRevision) or 0
			if oldRev > myRev or oldData.sessionId ~= mySession then
				abortedByConflict = true
				return nil
			end
			oldData.sessionId = nil
			oldData.sessionLockExpiresAt = 0
			return oldData
		end)
	end)
	state.saveInProgress[userId] = nil

	if abortedByConflict then
		return false, "Oturum sahipliği uyuşmuyor; kilit bırakılmadı"
	end
	if not ok or result == nil then
		local errMsg = tostring(result or "Kilit bırakma UpdateAsync başarısız")
		warn("[IdleKingdoms] ReleaseSessionLockOnly failed for", player.Name, errMsg)
		return false, errMsg
	end
	-- Once lock is released, this session can never write snapshots again (W6 Section 14)
	state.sessionIds[userId] = nil
	return true, nil
end

function SessionLockStore.SavePlayer(ctx: any, player: Player, releaseLock: boolean?): (boolean, string?)
	local state = ctx.state
	local EconomyService = ctx.services.EconomyService
	local SCHEMA_VERSION = ctx.persistence.SchemaMigrations.SCHEMA_VERSION
	local SESSION_LOCK_TTL = SessionLockStore.SESSION_LOCK_TTL

	local userId = player.UserId
	local dataStore = state.dataStore
	if not dataStore then
		return false, "DataStore erişilemiyor"
	end
	if not isSessionActive(state, userId) then
		return false, "Aktif kayıt oturumu yok"
	end
	if not state.playerInitialized[userId] then
		return false, "Oyuncu servisleri başlatılmadığı için ilerleme kaydı engellendi"
	end
	if state.transitionUnknownUsers[userId] then
		return false, "Belirsiz geçiş durumu doğrulanmadan kayıt yapılamaz"
	end
	if state.testSeededUsers[userId] then
		if releaseLock then
			SessionLockStore.ReleaseSessionLockOnly(ctx, player)
		end
		return false, "Test oturumu kaydedilmez"
	end

	-- Serialize overlapping autosave vs exit save (P1.1)
	if state.saveInProgress[userId] then
		if not releaseLock then
			return false, "Kayıt işlemi zaten devam ediyor"
		end
		local waited = 0
		while state.saveInProgress[userId] and waited < 5 do
			task.wait(0.1)
			waited += 0.1
		end
		if state.saveInProgress[userId] then
			return false, "Önceki kayıt zaman aşımına uğradı"
		end
	end

	local timeoutFault, timeoutMsg = checkFault(ctx, "SaveTimeout", userId)
	if timeoutFault then
		return false, timeoutMsg or "Önceki kayıt zaman aşımına uğradı (simüle)"
	end

	if not isSessionActive(state, userId) then
		return false, "Oturum sahipliği kaybedildi"
	end

	state.saveInProgress[userId] = true

	local mySession = state.sessionIds[userId]
	local myRev = state.sessionRevisions[userId] or 1
	local now = os.time()
	local tr = state.lastTransitions[userId]
	local payload = {
		schemaVersion = SCHEMA_VERSION,
		sessionId = if releaseLock then nil else mySession,
		sessionLockExpiresAt = if releaseLock then 0 else (now + SESSION_LOCK_TTL),
		saveRevision = myRev,
		lastSavedAt = now,
		lastTransitionId = tr and tr.id or nil,
		lastTransitionReason = tr and tr.reason or nil,
		recentTransitionIds = tr and tr.recentIds or {},
		persistentProfile = ctx.helpers.buildPersistentProfilePayload(player),
		activeCivilization = ctx.helpers.buildActiveCivilizationPayload(player, now),
	}

	local abortedByConflict = false
	local saveFault, saveFaultMsg = checkFault(ctx, "SaveError", userId)
	local ok, result
	if saveFault then
		ok, result = false, saveFaultMsg or "Enjekte DataStore kayıt hatası"
	else
		ok, result = pcall(function()
			return dataStore:UpdateAsync(SessionLockStore.GetKey(userId), function(oldData)
				if type(oldData) == "table" then
					local oldRev = tonumber(oldData.saveRevision) or 0
					if oldRev > myRev then
						abortedByConflict = true
						return nil
					end
					if oldData.sessionId and oldData.sessionId ~= mySession and (tonumber(oldData.sessionLockExpiresAt) or 0) > now then
						abortedByConflict = true
						return nil
					end
					if oldData.sessionId == nil and releaseLock ~= true and oldRev == myRev then
						-- Lock already released by another path
						abortedByConflict = true
						return nil
					end
				end
				return payload
			end)
		end)
	end
	state.saveInProgress[userId] = nil

	if abortedByConflict then
		state.loadStatus[userId] = "SessionLost"
		state.loadErrors[userId] = "Oturum sahipliği kaybedildi"
		state.sessionIds[userId] = nil
		EconomyService.LockPlayer(player)
		warn("[IdleKingdoms] Session ownership lost during save for", player.Name)
		if state.callbacks.onSessionLost then
			state.callbacks.onSessionLost(player, state.loadErrors[userId])
		end
		return false, state.loadErrors[userId]
	end

	if not ok or result == nil then
		local errMsg = tostring(result or "UpdateAsync boş döndü")
		warn("[IdleKingdoms] DataStore save failed for", player.Name, errMsg)
		return false, errMsg
	end

	if releaseLock then
		state.sessionIds[userId] = nil
	end

	for _, cb in ipairs(state.callbacks.onSaveSucceededListeners) do
		pcall(cb, player)
	end

	return true, nil
end

-- W6.3 / M1: Single atomic UpdateAsync committing a civilization transition (NewWorld or Merge)
-- Returns outcome ("Committed" | "DefinitiveFailure" | "Unknown"), reason, isDuplicate
function SessionLockStore.CommitCivilizationTransition(
	ctx: any,
	player: Player,
	newCivPayload: any,
	transitionId: string,
	reason: string,
	profilePatch: { mergeDelta: number?, unlocks: { [string]: boolean }? }?,
	expectedSourceCivId: string?,
	expectedMergeCount: number?
): (string, string?, boolean?)
	local state = ctx.state
	local EconomyService = ctx.services.EconomyService
	local ProfileSanitizer = ctx.persistence.ProfileSanitizer
	local SCHEMA_VERSION = ctx.persistence.SchemaMigrations.SCHEMA_VERSION
	local SESSION_LOCK_TTL = SessionLockStore.SESSION_LOCK_TTL

	local userId = player.UserId
	local dataStore = state.dataStore
	if not dataStore then
		return "DefinitiveFailure", "DataStore erişilemiyor", false
	end
	if not isSessionActive(state, userId) or not state.playerInitialized[userId] then
		return "DefinitiveFailure", "Geçiş için aktif ve başlatılmış oturum gerekli", false
	end
	if state.transitionUnknownUsers[userId] then
		return "Unknown", "Önceki belirsiz geçiş doğrulanmadı", false
	end
	if type(transitionId) ~= "string" or transitionId == "" or #transitionId > 64 then
		return "DefinitiveFailure", "Geçersiz transitionId", false
	end
	if state.saveInProgress[userId] then
		local waited = 0
		while state.saveInProgress[userId] and waited < 5 do
			task.wait(0.1)
			waited += 0.1
		end
		if state.saveInProgress[userId] then
			return "DefinitiveFailure", "Kayıt işlemi zaman aşımına uğradı", false
		end
	end
	if not isSessionActive(state, userId) then
		return "DefinitiveFailure", "Oturum sahipliği kaybedildi", false
	end

	state.saveInProgress[userId] = true
	local mySession = state.sessionIds[userId]
	local myRev = state.sessionRevisions[userId] or 1
	local nextRev = myRev + 1
	local now = os.time()

	local profPayload = ctx.helpers.buildPersistentProfilePayload(player)
	if expectedMergeCount ~= nil and profPayload.mergeCount ~= expectedMergeCount then
		state.saveInProgress[userId] = nil
		return "DefinitiveFailure", "Beklenen Merge seviyesi uyuşmuyor", false
	end
	if reason == "Merge" and type(profilePatch) == "table" then
		if type(profilePatch.mergeDelta) == "number" and profilePatch.mergeDelta > 0 then
			profPayload.mergeCount += math.floor(profilePatch.mergeDelta)
		end
		if type(profilePatch.unlocks) == "table" then
			for k, v in pairs(profilePatch.unlocks) do
				if v then profPayload.permanentUnlocks[k] = true end
			end
		end
	end

	local curTr = state.lastTransitions[userId]
	local nextRecentIds = ProfileSanitizer.AppendRecentTransitionId(curTr and curTr.recentIds or nil, transitionId)
	local payload = {
		schemaVersion = SCHEMA_VERSION,
		sessionId = mySession,
		sessionLockExpiresAt = now + SESSION_LOCK_TTL,
		saveRevision = nextRev,
		lastSavedAt = now,
		lastTransitionId = transitionId,
		lastTransitionReason = reason,
		recentTransitionIds = nextRecentIds,
		persistentProfile = profPayload,
		activeCivilization = newCivPayload,
	}

	local abortedByConflict = false
	local duplicateTransition = false
	local mismatchReason: string? = nil
	local trFault, trFaultMsg = checkFault(ctx, "TransitionError", userId)
	local postTimeoutFault, postTimeoutMsg = checkFault(ctx, "TransitionPostWriteTimeout", userId)
	local ok, result
	if trFault then
		ok, result = false, trFaultMsg or "Enjekte geçiş DataStore hatası"
	else
		ok, result = pcall(function()
			return dataStore:UpdateAsync(SessionLockStore.GetKey(userId), function(oldData)
				if type(oldData) == "table" then
					local oldVer = tonumber(oldData.schemaVersion) or 1
					if oldVer > SCHEMA_VERSION then
						mismatchReason = "Desteklenmeyen gelecek kayıt sürümü"
						return nil
					end
					local oldRev = tonumber(oldData.saveRevision) or 0
					if oldRev ~= myRev then
						abortedByConflict = true
						return nil
					end
					if oldData.sessionId ~= mySession then
						abortedByConflict = true
						return nil
					end
					if oldData.lastTransitionId == transitionId then
						duplicateTransition = true
						return nil
					end
					if type(oldData.recentTransitionIds) == "table" then
						for _, oldTrId in ipairs(oldData.recentTransitionIds) do
							if oldTrId == transitionId then
								duplicateTransition = true
								return nil
							end
						end
					end
					local oldCiv = oldData.activeCivilization
					if expectedSourceCivId ~= nil and type(oldCiv) == "table" and oldCiv.civilizationRunId ~= nil and oldCiv.civilizationRunId ~= expectedSourceCivId then
						mismatchReason = "Kaynak medeniyet kimliği (CivilizationRunId) değişmiş; eski onay geçersiz"
						return nil
					end
					local oldProf = oldData.persistentProfile
					if expectedMergeCount ~= nil and type(oldProf) == "table" and tonumber(oldProf.mergeCount) ~= expectedMergeCount then
						mismatchReason = "Kalıcı Merge seviyesi değişmiş; eski onay geçersiz"
						return nil
					end
				end
				return payload
			end)
		end)
	end
	state.saveInProgress[userId] = nil

	if duplicateTransition then
		return "DefinitiveFailure", "Bu geçiş kimliği zaten işlendi", true
	end
	if mismatchReason then
		return "DefinitiveFailure", mismatchReason, false
	end
	if abortedByConflict then
		state.loadStatus[userId] = "SessionLost"
		state.loadErrors[userId] = "Oturum sahipliği kaybedildi"
		state.sessionIds[userId] = nil
		EconomyService.LockPlayer(player)
		if state.callbacks.onSessionLost then
			state.callbacks.onSessionLost(player, state.loadErrors[userId])
		end
		return "DefinitiveFailure", state.loadErrors[userId], false
	end

	-- Simulate a real post-write network timeout (DataStore write succeeded, caller received uncertain timeout — M1-T16)
	if ok and result ~= nil and postTimeoutFault then
		state.transitionUnknownUsers[userId] = true
		return "Unknown", postTimeoutMsg or "Yazma sonrası zaman aşımı (sonuç belirsiz)", false
	end

	if not ok or result == nil then
		if trFault then
			-- Pre-write fault or uncertain DataStore failure: mark Unknown so caller MUST verify authoritative record
			state.transitionUnknownUsers[userId] = true
			return "Unknown", tostring(result or "Geçiş sonucu belirsiz"), false
		end
		state.transitionUnknownUsers[userId] = true
		return "Unknown", tostring(result or "Geçiş kaydı belirsiz hata"), false
	end

	-- Commit definitively succeeded: synchronize in-memory revision, profile, activeCivMeta & civGeneration
	-- Note: Preserves exact v0.3/R1-F01 RAM projection verbatim (duelStats/arenaStats/recentDuelIds omission fixed in R3.0, NOT silently patched in R2.3)
	state.sessionRevisions[userId] = nextRev
	state.persistentProfiles[userId] = {
		mergeCount = profPayload.mergeCount,
		playerLevel = profPayload.playerLevel,
		playerXP = profPayload.playerXP or 0,
		highestTowerFloor = profPayload.highestTowerFloor or 0,
		encounterFirstClears = ProfileSanitizer.SanitizeFirstClears(profPayload.encounterFirstClears),
		recentRewardIds = ProfileSanitizer.NormalizeRecentRewardIds(profPayload.recentRewardIds),
		encounterCooldowns = ProfileSanitizer.SanitizeEncounterCooldowns(profPayload.encounterCooldowns),
		permanentUnlocks = ProfileSanitizer.DeepCopy(profPayload.permanentUnlocks),
	}
	state.activeCivMeta[userId] = {
		worldRunId = newCivPayload.worldRunId,
		civilizationRunId = newCivPayload.civilizationRunId,
		plotId = newCivPayload.plotId,
		worldBonuses = ProfileSanitizer.DeepCopy(newCivPayload.worldBonuses or {}),
		lastOfflineRewardedAt = newCivPayload.lastOfflineRewardedAt or now,
		lastOfflineCivRunId = newCivPayload.civilizationRunId,
	}
	state.lastTransitions[userId] = { id = transitionId, reason = reason, recentIds = nextRecentIds }
	state.playerAges[userId] = newCivPayload.age or 1
	state.civGenerations[userId] = (state.civGenerations[userId] or 0) + 1
	state.transitionUnknownUsers[userId] = nil
	return "Committed", nil, false
end

-- Cache-bypassing authoritative read via read-only UpdateAsync (returns nil -> zero write, bypasses GetAsync cache — W6.3 Section 2)
function SessionLockStore.VerifyAuthoritativeRecord(ctx: any, player: Player): (boolean, any?)
	local state = ctx.state
	local dataStore = state.dataStore
	if not dataStore then
		return false, nil
	end
	local verifyFault = checkFault(ctx, "VerifyError", player.UserId)
	if verifyFault then
		return false, nil
	end
	local captured: any = nil
	local ok = pcall(function()
		dataStore:UpdateAsync(SessionLockStore.GetKey(player.UserId), function(oldData)
			captured = ctx.persistence.ProfileSanitizer.DeepCopy(oldData)
			return nil -- Read-only probe: abort write
		end)
	end)
	if not ok then
		return false, nil
	end
	return true, captured
end

-- Synchronize in-memory PlayerStateService fields from an authoritative DataStore record after Unknown recovery
function SessionLockStore.SyncFromAuthoritativeRecord(ctx: any, player: Player, record: any): boolean
	if type(record) ~= "table" then
		return false
	end
	local state = ctx.state
	local Config = ctx.shared.Config
	local ProfileSanitizer = ctx.persistence.ProfileSanitizer
	local userId = player.UserId
	local prof = ProfileSanitizer.EnsureProfileDefaults(record.persistentProfile, Config)
	local civ = record.activeCivilization
	if type(civ) ~= "table" then
		return false
	end
	state.sessionRevisions[userId] = tonumber(record.saveRevision) or (state.sessionRevisions[userId] or 1)
	state.persistentProfiles[userId] = {
		mergeCount = prof.mergeCount,
		playerLevel = prof.playerLevel,
		playerXP = prof.playerXP or 0,
		highestTowerFloor = prof.highestTowerFloor or 0,
		encounterFirstClears = ProfileSanitizer.SanitizeFirstClears(prof.encounterFirstClears),
		recentRewardIds = ProfileSanitizer.NormalizeRecentRewardIds(prof.recentRewardIds),
		recentDuelIds = ProfileSanitizer.NormalizeRecentDuelIds(prof.recentDuelIds),
		encounterCooldowns = ProfileSanitizer.SanitizeEncounterCooldowns(prof.encounterCooldowns),
		duelStats = ProfileSanitizer.SanitizeDuelStats(prof.duelStats),
		arenaStats = ProfileSanitizer.SanitizeArenaStats(prof.arenaStats),
		permanentUnlocks = ProfileSanitizer.DeepCopy(prof.permanentUnlocks),
	}
	state.activeCivMeta[userId] = {
		worldRunId = civ.worldRunId,
		civilizationRunId = civ.civilizationRunId,
		plotId = tonumber(civ.plotId),
		worldBonuses = ProfileSanitizer.DeepCopy(civ.worldBonuses or {}),
		lastOfflineRewardedAt = tonumber(civ.lastOfflineRewardedAt) or 0,
		lastOfflineCivRunId = civ.lastOfflineCivRunId,
	}
	state.lastTransitions[userId] = {
		id = record.lastTransitionId,
		reason = record.lastTransitionReason,
		recentIds = ProfileSanitizer.NormalizeRecentTransitionIds(record.recentTransitionIds, record.lastTransitionId),
	}
	state.playerAges[userId] = math.clamp(tonumber(civ.age) or 1, 1, #Config.AGES)
	state.civGenerations[userId] = (state.civGenerations[userId] or 0) + 1
	state.transitionUnknownUsers[userId] = nil
	return true
end

return SessionLockStore
