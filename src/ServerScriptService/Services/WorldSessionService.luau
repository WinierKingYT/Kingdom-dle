-- ServerScriptService/Services/WorldSessionService.luau
-- W6.3 / M1 Logical world identity (WorldRunId / CivilizationRunId), safe freeze/commit/Unknown recovery & Merge transition pipeline

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local EconomyService = require(script.Parent.EconomyService)
local BuildingService = require(script.Parent.BuildingService)
local UnitService = require(script.Parent.UnitService)
local PlotService = require(script.Parent.PlotService)
local RNGService = require(script.Parent.RNGService)
local CombatService = require(script.Parent.CombatService)
local SkillService = require(script.Parent.SkillService)
local PassiveIncomeService = require(script.Parent.PassiveIncomeService)
local ProductionService = require(script.Parent.ProductionService)
local KingService = require(script.Parent.KingService)
local PlayerStateService = require(script.Parent.PlayerStateService)

local WorldSessionService = {}

export type WorldAdapter = {
	name: string,
	-- Phase 1 (pre-commit): validate/prepare target world WITHOUT teleporting player yet (W6.3 Section 2)
	prepareTarget: ((player: Player, targetWorldRunId: string, transitionId: string) -> (boolean, string?))?,
	-- Backward-compatible alias for Studio test adapters
	prepareAndRoute: ((player: Player, targetWorldRunId: string, transitionId: string) -> (boolean, string?))?,
	-- Phase 2 (post-commit): optional cross-server handoff after authoritative commit succeeds
	handoffPlayer: ((player: Player, targetWorldRunId: string, transitionId: string) -> (boolean, string?))?,
}

local serverWorldRunId: string = "World_" .. HttpService:GenerateGUID(false)
local transitionInProgress: { [number]: boolean } = {}
local processedTransitions: { [number]: { [string]: boolean } } = {}
local studioLocalInitFaultUsers: { [number]: boolean } = {}
local activeEncounterChecker: ((Player) -> boolean)? = nil
local extraActiveActivityCheckers: { (Player) -> (boolean, string?) } = {}
local onCivilizationChangedListeners: { (Player) -> () } = {}

function WorldSessionService.SetActiveEncounterChecker(fn: ((Player) -> boolean)?)
	activeEncounterChecker = fn
end

-- G8.0+ Extensible hooks for Social, Territory, Duel & WorldBoss without circular requires
function WorldSessionService.AddActiveActivityChecker(fn: (Player) -> (boolean, string?))
	table.insert(extraActiveActivityCheckers, fn)
end

function WorldSessionService.AddOnCivilizationChangedListener(fn: (Player) -> ())
	table.insert(onCivilizationChangedListeners, fn)
end

-- Default local same-world adapter: refreshes player's civilization safely on current server while preserving shared WorldRunId
local studioLocalAdapter: WorldAdapter = {
	name = "StudioLocalAdapter",
	prepareTarget = function(_player: Player, _targetWorldRunId: string, _transitionId: string): (boolean, string?)
		return true, nil
	end,
	handoffPlayer = function(_player: Player, _targetWorldRunId: string, _transitionId: string): (boolean, string?)
		return true, nil
	end,
}

-- Modern Roblox ReservedServerId adapter (create.roblox.com/docs/projects/teleport-private-servers)
-- NOTE: prepareTarget never teleports before CommitCivilizationTransition; handoffPlayer runs ONLY post-commit.
-- Unverified in published cross-server environment; disabled in production until verified & approved.
local reservedServerAdapter: WorldAdapter = {
	name = "ReservedServerIdAdapter",
	prepareTarget = function(_player: Player, _targetWorldRunId: string, _transitionId: string): (boolean, string?)
		if RunService:IsStudio() then
			return true, nil
		end
		return true, nil
	end,
	handoffPlayer = function(player: Player, targetWorldRunId: string, _transitionId: string): (boolean, string?)
		if RunService:IsStudio() then
			return true, nil
		end
		if typeof(player) ~= "Instance" or not player:IsA("Player") then
			return false, "Geçersiz oyuncu örneği"
		end
		local opts = Instance.new("TeleportOptions")
		opts.ReservedServerId = targetWorldRunId
		local ok, err = pcall(function()
			TeleportService:TeleportAsync(game.PlaceId, { player }, opts)
		end)
		if not ok then
			return false, "Teleport başarısız: " .. tostring(err)
		end
		return true, nil
	end,
}

local activeAdapter: WorldAdapter = if RunService:IsStudio() then studioLocalAdapter else reservedServerAdapter

function WorldSessionService.GetServerWorldRunId(): string
	return serverWorldRunId
end

function WorldSessionService.GetAdapterName(): string
	return activeAdapter.name
end

function WorldSessionService.IsNewWorldAllowed(): boolean
	if RunService:IsStudio() then
		return true
	end
	return Config.WORLD_SESSION ~= nil and Config.WORLD_SESSION.ALLOW_NEW_WORLD_IN_PROD == true
end

function WorldSessionService.IsMergeAllowed(): boolean
	if RunService:IsStudio() then
		return true
	end
	return Config.WORLD_SESSION ~= nil and Config.WORLD_SESSION.ALLOW_MERGE_IN_PROD == true
end

function WorldSessionService.IsTransitionInProgress(player: Player): boolean
	return transitionInProgress[player.UserId] == true
end

function WorldSessionService.SetStudioAdapterForTest(adapter: WorldAdapter?)
	if not RunService:IsStudio() then
		return
	end
	activeAdapter = adapter or studioLocalAdapter
end

function WorldSessionService.SetStudioPostCommitInitFault(userId: number, enabled: boolean)
	if not RunService:IsStudio() then
		return
	end
	studioLocalInitFaultUsers[userId] = if enabled then true else nil
end

function WorldSessionService.GetSummary(player: Player)
	local meta = PlayerStateService.GetActiveCivilizationMeta(player)
	local prof = PlayerStateService.GetPersistentProfile(player)
	local status = "Active"
	if PlayerStateService.IsTransitionUnknown(player) then
		status = "Unknown"
	elseif transitionInProgress[player.UserId] then
		status = "Transitioning"
	end
	return {
		worldRunId = meta and meta.worldRunId or serverWorldRunId,
		civilizationRunId = meta and meta.civilizationRunId or nil,
		serverWorldRunId = serverWorldRunId,
		mapDefinitionId = Config.WORLD_SESSION and Config.WORLD_SESSION.MAP_DEFINITION_ID or "DefaultKingdoms",
		mapVersion = Config.WORLD_SESSION and Config.WORLD_SESSION.MAP_VERSION or 1,
		mergeCount = prof.mergeCount,
		playerLevel = prof.playerLevel,
		age = PlayerStateService.GetAge(player),
		status = status,
		allowNewWorld = WorldSessionService.IsNewWorldAllowed(),
		allowMerge = WorldSessionService.IsMergeAllowed(),
		adapterName = activeAdapter.name,
	}
end

-- Shared initial civilization payload matching BuildingService.InitPlayer & UnitService.InitPlayer 1:1 (W6.3 / M1-T38)
local function buildFreshCivilizationPayload(plotId: number?, targetWorldRunId: string, now: number)
	local newCivId = "Civ_" .. HttpService:GenerateGUID(false)
	local startWorkers = {}
	for _ = 1, (Config.WORKER.STARTING_COUNT or 2) do
		table.insert(startWorkers, { workerVariantId = "StandardWorker", assignedResourceType = nil })
	end
	return {
		worldRunId = targetWorldRunId,
		civilizationRunId = newCivId,
		plotId = plotId,
		age = 1,
		resources = (function()
			local res: { [string]: number } = {}
			for _, resId in ipairs(Config.CURRENCIES or { "Wood", "Stone", "Food", "Gold", "IronOre", "Iron" }) do
				local rDef = Config.RESOURCES and Config.RESOURCES[resId]
				res[resId] = if rDef and type(rDef.StartingAmount) == "number"
					then rDef.StartingAmount
					else (Config.STARTING_RESOURCES[resId] or 0)
			end
			return res
		end)(),
		passiveIncome = { fractionalGold = 0 },
		buildings = {
			{ definitionId = "House", buildingVariantId = "StandardHouse", gx = 5, gz = 7, level = 1 },
		},
		camps = {},
		defenses = {},
		civilizationSkills = {},
		productionJobs = {},
		workers = startWorkers,
		combat = { campConquered = false, soldiers = {} },
		worldBonuses = {},
		lastSavedAt = now,
		lastOfflineRewardedAt = now,
		lastOfflineCivRunId = newCivId,
	}
end

-- Freeze ONLY this player's progression loops (other players & shared world keep running — W6.3 Section 3 / G9.2-C F08)
local function freezePlayerGameplay(player: Player): any
	PassiveIncomeService.FlushNow(player)
	local savedPassiveSnap = PassiveIncomeService.Serialize(player)
	EconomyService.LockPlayer(player)
	PassiveIncomeService.CleanupPlayer(player)
	UnitService.SetPlayerFrozen(player, true)
	CombatService.SetPlayerFrozen(player, true)
	ProductionService.SetPlayerFrozen(player, true)
	KingService.SetPlayerFrozen(player, true)
	return savedPassiveSnap
end

local function unfreezePlayerGameplay(player: Player, savedPassiveSnap: any?)
	-- G9.2-C F08: NEVER unfreeze ANY system while session is inactive or TransitionUnknown
	if PlayerStateService.IsSessionActive(player) and not PlayerStateService.IsTransitionUnknown(player) then
		UnitService.SetPlayerFrozen(player, false)
		CombatService.SetPlayerFrozen(player, false)
		ProductionService.SetPlayerFrozen(player, false)
		KingService.SetPlayerFrozen(player, false)
		if savedPassiveSnap ~= nil then
			PassiveIncomeService.InitPlayer(player, savedPassiveSnap)
		end
		EconomyService.UnlockPlayer(player)
	end
end

local function resetLocalGameplayToNewCivilization(player: Player, newCiv: any, allowFault: boolean?)
	if allowFault and RunService:IsStudio() and studioLocalInitFaultUsers[player.UserId] then
		studioLocalInitFaultUsers[player.UserId] = nil
		error("Enjekte post-commit yerel başlatma hatası")
	end

	-- Reset ONLY temporary civilization services; NEVER wipe RNGService (PersistentProfile)
	for _, cb in ipairs(onCivilizationChangedListeners) do
		pcall(cb, player)
	end
	PassiveIncomeService.CleanupPlayer(player)
	ProductionService.CleanupPlayer(player)
	KingService.CleanupPlayer(player)
	SkillService.CleanupPlayer(player)
	CombatService.CleanupPlayer(player)
	UnitService.CleanupPlayer(player)
	BuildingService.CleanupPlayer(player)
	EconomyService.CleanupPlayer(player)

	local plot = PlotService.GetPlotForPlayer(player)
	if plot then
		PlotService.ReleasePlot(player)
		plot = PlotService.AssignPlot(player)
	end

	EconomyService.InitPlayer(player, newCiv.resources)
	SkillService.InitPlayer(player, newCiv.civilizationSkills)
	BuildingService.InitPlayer(player, newCiv.buildings)
	BuildingService.InitCamps(player, newCiv.camps)
	BuildingService.InitDefenses(player, newCiv.defenses)
	PassiveIncomeService.InitPlayer(player, newCiv.passiveIncome)
	ProductionService.InitPlayer(player, newCiv.productionJobs)
	UnitService.InitPlayer(player, newCiv.workers)
	CombatService.InitPlayer(player, newCiv.combat)
	KingService.InitPlayer(player)
	KingService.RefreshStats(player)
	UnitService.SetPlayerFrozen(player, false)
	CombatService.SetPlayerFrozen(player, false)
	ProductionService.SetPlayerFrozen(player, false)
	KingService.SetPlayerFrozen(player, false)

	if plot then
		PlotService.ApplyKeepAgeVisual(plot.plotId, newCiv.age or 1)
		local rngSum = RNGService.GetSummary(player)
		local varDef = rngSum and Config.RNG.KEEP_VARIANTS[rngSum.activeVariant]
		if varDef then
			PlotService.ApplyKeepVariantVisual(plot.plotId, varDef.bannerColor)
		end
	end
end

local function applyCommittedLocalResetSafely(player: Player, committedCiv: any): (boolean, string?)
	-- Post-commit local reset: if first attempt throws, NEVER roll back DataStore; recover cleanly from committedCiv (M1-T17)
	local ok1, err1 = pcall(resetLocalGameplayToNewCivilization, player, committedCiv, true)
	if ok1 then
		return true, nil
	end
	warn("[IdleKingdoms] Post-commit local init failed; recovering from committed civilization:", player.Name, err1)
	local ok2, err2 = pcall(resetLocalGameplayToNewCivilization, player, committedCiv, false)
	if ok2 then
		return true, nil
	end
	-- Keep player frozen if even recovery failed; saved DataStore record remains authoritative
	EconomyService.LockPlayer(player)
	UnitService.SetPlayerFrozen(player, true)
	CombatService.SetPlayerFrozen(player, true)
	ProductionService.SetPlayerFrozen(player, true)
	KingService.SetPlayerFrozen(player, true)
	return false, "Yeni medeniyet yerel olarak kurtarılamadı; lütfen yeniden bağlan (" .. tostring(err2) .. ")"
end

-- Unified atomic transition core shared by NewWorld and Merge (W6.3 / M1)
local function executeTransition(
	player: Player,
	transitionId: any,
	confirmed: any,
	reason: string,
	expectedSourceCivId: string?,
	expectedMergeCount: number?,
	profilePatch: { mergeDelta: number?, unlocks: { [string]: boolean }? }?,
	preCommitValidator: (() -> (boolean, string?))?
): (boolean, string?, any?)
	local userId = player.UserId
	if not PlayerStateService.IsSessionActive(player) or not PlayerStateService.IsInitialized(player) then
		return false, "Aktif ve başlatılmış oturum gerekli", nil
	end
	if PlayerStateService.IsTransitionUnknown(player) then
		return false, "Önceki geçiş sonucu doğrulanıyor; lütfen yeni işlem başlatma veya yeniden bağlan", { unknown = true }
	end
	if confirmed ~= true then
		return false, "Geçiş için açık onay gerekli", nil
	end
	if type(transitionId) ~= "string" or transitionId == "" or #transitionId > 64 then
		return false, "Geçersiz geçiş kimliği (transitionId)", nil
	end
	if transitionInProgress[userId] then
		return false, "Devam eden bir dünya geçişi var", nil
	end
	if PlayerStateService.IsSaveInProgress(player) then
		return false, "Ödül veya kayıt işlemi devam ediyor; tamamlanınca tekrar dene", nil
	end
	-- G6 / G8: Reject Merge/NewWorld cleanly while player is in an active Dungeon/BattleTower encounter or Duel
	if activeEncounterChecker and activeEncounterChecker(player) then
		return false, "Aktif karşılaşma (Zindan/Kule) sırasında dünya geçişi veya Merge yapılamaz; önce güvenli çıkış yap", nil
	end
	for _, checkFn in ipairs(extraActiveActivityCheckers) do
		local blocked, blockMsg = checkFn(player)
		if blocked then
			return false, blockMsg or "Aktif savaş/düello sırasında dünya geçişi veya Merge yapılamaz", nil
		end
	end

	-- Idempotency check against in-memory and persisted recent transitionIds (prevents Merge 1 id reuse in Merge 2)
	local procMap = processedTransitions[userId]
	if (procMap and procMap[transitionId]) or PlayerStateService.HasProcessedTransitionId(player, transitionId) then
		return false, "Bu geçiş kimliği zaten işlendi", { duplicate = true }
	end

	local prevMeta = PlayerStateService.GetActiveCivilizationMeta(player)
	if not prevMeta then
		return false, "Geçerli aktif medeniyet kaydı bulunamadı", nil
	end
	if expectedSourceCivId ~= nil and prevMeta.civilizationRunId ~= expectedSourceCivId then
		return false, "Eski medeniyete ait onay artık geçersiz", nil
	end

	local sourceCivId = prevMeta.civilizationRunId
	local sourceMerge = PlayerStateService.GetMergeCount(player)
	if expectedMergeCount ~= nil and sourceMerge ~= expectedMergeCount then
		return false, "Beklenen Merge seviyesi artık geçersiz", nil
	end
	local prevRev = PlayerStateService.GetSessionRevision(player)

	-- Acquire per-player transition lock & freeze ALL progression loops for this player only
	transitionInProgress[userId] = true
	local savedPassiveSnap = freezePlayerGameplay(player)

	-- Re-validate domain requirements under lock (e.g., Merge requirements right before commit — M1 Section 9 Step 7)
	if preCommitValidator then
		local vOk, vErr = preCommitValidator()
		if not vOk then
			unfreezePlayerGameplay(player, savedPassiveSnap)
			transitionInProgress[userId] = nil
			return false, vErr or "Geçiş gereksinimleri karşılanmıyor", nil
		end
	end

	-- Same logical world keeps the SAME WorldRunId; only player's CivilizationRunId rotates (W6.3 Section 5)
	local plot = PlotService.GetPlotForPlayer(player)
	local now = os.time()
	local targetWorldRunId = prevMeta.worldRunId
	local newCiv = buildFreshCivilizationPayload(plot and plot.plotId or nil, targetWorldRunId, now)

	-- Pre-commit target preparation (never teleports player before DataStore commit)
	local prepFn = activeAdapter.prepareTarget or activeAdapter.prepareAndRoute
	if prepFn then
		local prepOk, prepErr = prepFn(player, targetWorldRunId, transitionId)
		if not prepOk then
			unfreezePlayerGameplay(player, savedPassiveSnap)
			transitionInProgress[userId] = nil
			return false, prepErr or "Hedef dünya hazırlanamadı; mevcut medeniyet korundu", nil
		end
	end

	-- Single atomic UpdateAsync committing profilePatch + fresh ActiveCivilization + revision bump
	local outcome, commitErr, isDup = PlayerStateService.CommitCivilizationTransition(
		player,
		newCiv,
		transitionId,
		reason,
		profilePatch,
		sourceCivId,
		sourceMerge
	)

	if outcome == "DefinitiveFailure" then
		unfreezePlayerGameplay(player, savedPassiveSnap)
		transitionInProgress[userId] = nil
		return false, commitErr or "Geçiş kesin olarak reddedildi; mevcut medeniyet korundu", { duplicate = isDup == true }
	elseif outcome == "Unknown" then
		-- W6.3 Section 2: NEVER unlock economy on Unknown! Verify cache-free authoritative record first.
		local vOk, authRec = PlayerStateService.VerifyAuthoritativeRecord(player)
		if not vOk or type(authRec) ~= "table" then
			-- Still Unknown: keep player frozen and locked until safe reconnect
			transitionInProgress[userId] = nil
			return false, "Geçiş sonucu doğrulanamadı; ilerleme güvenlik için kilitlendi, lütfen yeniden bağlan", { unknown = true }
		end

		local authCiv = authRec.activeCivilization
		local authProf = authRec.persistentProfile
		if authRec.lastTransitionId == transitionId or (type(authCiv) == "table" and authCiv.civilizationRunId == newCiv.civilizationRunId) then
			-- Authoritative DataStore confirms the transition COMMITTED! Sync & apply committed civilization cleanly (M1-T16)
			PlayerStateService.SyncFromAuthoritativeRecord(player, authRec)
			processedTransitions[userId] = processedTransitions[userId] or {}
			processedTransitions[userId][transitionId] = true
			local recOk, recErr = applyCommittedLocalResetSafely(player, authCiv)
			transitionInProgress[userId] = nil
			if not recOk then
				return false, recErr, { recoveredCommit = true }
			end
			return true, nil, {
				worldRunId = authCiv.worldRunId,
				civilizationRunId = authCiv.civilizationRunId,
				transitionId = transitionId,
				mergeCount = authProf and authProf.mergeCount or PlayerStateService.GetMergeCount(player),
				recoveredFromUnknown = true,
			}
		elseif type(authCiv) == "table" and authCiv.civilizationRunId == sourceCivId and tonumber(authRec.saveRevision) == prevRev then
			-- Authoritative DataStore proves transition did NOT happen: safe to clear Unknown & resume old session
			PlayerStateService.ClearTransitionUnknown(player)
			unfreezePlayerGameplay(player, savedPassiveSnap)
			transitionInProgress[userId] = nil
			return false, commitErr or "Geçiş kaydedilmedi; mevcut medeniyet güvenle korundu", { verifiedNotCommitted = true }
		else
			-- Unexpected divergent state: keep frozen for safe reconnect
			transitionInProgress[userId] = nil
			return false, "Kayıt durumu tutarsız; güvenlik için kilitlendi, lütfen yeniden bağlan", { unknown = true }
		end
	end

	-- outcome == "Committed"
	processedTransitions[userId] = processedTransitions[userId] or {}
	processedTransitions[userId][transitionId] = true

	-- Apply fresh civilization locally (never reverts DataStore on local error — M1-T17)
	local applyOk, applyErr = applyCommittedLocalResetSafely(player, newCiv)
	transitionInProgress[userId] = nil
	if not applyOk then
		return false, applyErr, nil
	end

	return true, nil, {
		worldRunId = newCiv.worldRunId,
		civilizationRunId = newCiv.civilizationRunId,
		transitionId = transitionId,
		mergeCount = PlayerStateService.GetMergeCount(player),
	}
end

-- W6.3 Safe New World transition (never increments MergeCount; preserves PersistentProfile & same WorldRunId locally)
function WorldSessionService.RequestNewWorld(
	player: Player,
	transitionId: any,
	confirmed: any,
	reason: any?,
	expectedSourceCivId: string?
): (boolean, string?, any?)
	local trReason = if type(reason) == "string" and reason ~= "" then reason else "NewWorld"
	if trReason == "Merge" then
		return false, "Merge işlemi yalnızca MergeService üzerinden başlatılabilir", nil
	elseif trReason ~= "NewWorld" then
		return false, "Desteklenmeyen geçiş nedeni: " .. tostring(trReason), nil
	end
	if not WorldSessionService.IsNewWorldAllowed() then
		return false, "Yeni dünya başlatma üretim ortamında henüz etkinleştirilmedi", nil
	end
	return executeTransition(player, transitionId, confirmed, "NewWorld", expectedSourceCivId, nil, nil, nil)
end

-- M1 Atomic Merge transition entry point called exclusively by MergeService
function WorldSessionService.ExecuteMergeTransition(
	player: Player,
	transitionId: any,
	confirmed: any,
	expectedSourceCivId: string?,
	expectedMergeCount: number,
	unlockIds: { string },
	preCommitValidator: () -> (boolean, string?)
): (boolean, string?, any?)
	if not WorldSessionService.IsMergeAllowed() then
		return false, "Merge işlemi üretim ortamında henüz etkinleştirilmedi", nil
	end
	local unlockMap: { [string]: boolean } = {}
	for _, id in ipairs(unlockIds or {}) do
		unlockMap[id] = true
	end
	return executeTransition(
		player,
		transitionId,
		confirmed,
		"Merge",
		expectedSourceCivId,
		expectedMergeCount,
		{ mergeDelta = 1, unlocks = unlockMap },
		preCommitValidator
	)
end

function WorldSessionService.CleanupPlayer(player: Player)
	local uid = player.UserId
	transitionInProgress[uid] = nil
	processedTransitions[uid] = nil
	studioLocalInitFaultUsers[uid] = nil
end

return WorldSessionService
