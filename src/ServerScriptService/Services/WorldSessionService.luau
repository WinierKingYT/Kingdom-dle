-- ServerScriptService/Services/WorldSessionService.luau
-- W6.2 Logical world identity (WorldRunId / CivilizationRunId), safe NewWorld transition & M1 Merge-ready foundation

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
local KingService = require(script.Parent.KingService)
local PlayerStateService = require(script.Parent.PlayerStateService)

local WorldSessionService = {}

export type WorldAdapter = {
	name: string,
	prepareAndRoute: (player: Player, targetWorldRunId: string, transitionId: string) -> (boolean, string?),
}

local serverWorldRunId: string = "World_" .. HttpService:GenerateGUID(false)
local transitionInProgress: { [number]: boolean } = {}
local processedTransitions: { [number]: { [string]: boolean } } = {}
local pendingUncertainTransitions: { [number]: string } = {}

-- Default Studio/local adapter: transitions safely on current server without invoking live TeleportService
local studioLocalAdapter: WorldAdapter = {
	name = "StudioLocalAdapter",
	prepareAndRoute = function(_player: Player, _targetWorldRunId: string, _transitionId: string): (boolean, string?)
		return true, nil
	end,
}

-- Modern Roblox ReservedServerId adapter (create.roblox.com/docs/projects/teleport-private-servers)
-- NOTE: Requires a published experience for real cross-server validation; NEVER executed inside Studio.
local reservedServerAdapter: WorldAdapter = {
	name = "ReservedServerIdAdapter",
	prepareAndRoute = function(player: Player, targetWorldRunId: string, _transitionId: string): (boolean, string?)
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

function WorldSessionService.IsTransitionInProgress(player: Player): boolean
	return transitionInProgress[player.UserId] == true
end

function WorldSessionService.SetStudioAdapterForTest(adapter: WorldAdapter?)
	if not RunService:IsStudio() then
		return
	end
	activeAdapter = adapter or studioLocalAdapter
end

function WorldSessionService.GetSummary(player: Player)
	local meta = PlayerStateService.GetActiveCivilizationMeta(player)
	local prof = PlayerStateService.GetPersistentProfile(player)
	return {
		worldRunId = meta and meta.worldRunId or serverWorldRunId,
		civilizationRunId = meta and meta.civilizationRunId or nil,
		serverWorldRunId = serverWorldRunId,
		mapDefinitionId = Config.WORLD_SESSION and Config.WORLD_SESSION.MAP_DEFINITION_ID or "DefaultKingdoms",
		mapVersion = Config.WORLD_SESSION and Config.WORLD_SESSION.MAP_VERSION or 1,
		mergeCount = prof.mergeCount,
		playerLevel = prof.playerLevel,
		age = PlayerStateService.GetAge(player),
		status = if transitionInProgress[player.UserId] then "Transitioning" else "Active",
		allowNewWorld = WorldSessionService.IsNewWorldAllowed(),
		adapterName = activeAdapter.name,
	}
end

local function buildFreshCivilizationPayload(plotId: number?, targetWorldRunId: string, now: number)
	local newCivId = "Civ_" .. HttpService:GenerateGUID(false)
	return {
		worldRunId = targetWorldRunId,
		civilizationRunId = newCivId,
		plotId = plotId,
		age = 1,
		resources = {
			Wood = Config.STARTING_RESOURCES.Wood,
			Stone = Config.STARTING_RESOURCES.Stone,
			Food = Config.STARTING_RESOURCES.Food,
			Gold = 0,
		},
		passiveIncome = { fractionalGold = 0 },
		buildings = {},
		camps = {},
		defenses = {},
		civilizationSkills = {},
		workers = {},
		combat = { campConquered = false, soldiers = {} },
		worldBonuses = {},
		lastSavedAt = now,
		-- Stamp offline baseline to now so previous civilization's offline Food can NEVER leak into the new civilization
		lastOfflineRewardedAt = now,
		lastOfflineCivRunId = newCivId,
	}
end

local function resetLocalGameplayToNewCivilization(player: Player, newCiv: any)
	-- Reset ONLY temporary civilization services; NEVER wipe RNGService (PersistentProfile)
	PassiveIncomeService.CleanupPlayer(player)
	KingService.CleanupPlayer(player)
	SkillService.CleanupPlayer(player)
	CombatService.CleanupPlayer(player)
	UnitService.CleanupPlayer(player)
	BuildingService.CleanupPlayer(player)
	EconomyService.CleanupPlayer(player)

	local plot = PlotService.GetPlotForPlayer(player)
	if plot then
		-- Reset plot occupied grid cleanly for fresh starting village
		PlotService.ReleasePlot(player)
		plot = PlotService.AssignPlot(player)
	end

	EconomyService.InitPlayer(player, newCiv.resources)
	SkillService.InitPlayer(player, nil)
	BuildingService.InitPlayer(player, nil)
	BuildingService.InitCamps(player, nil)
	BuildingService.InitDefenses(player, nil)
	PassiveIncomeService.InitPlayer(player, newCiv.passiveIncome)
	UnitService.InitPlayer(player, nil)
	CombatService.InitPlayer(player, nil)
	KingService.InitPlayer(player)
	KingService.RefreshStats(player)

	if plot then
		PlotService.ApplyKeepAgeVisual(plot.plotId, 1)
		local rngSum = RNGService.GetSummary(player)
		local varDef = rngSum and Config.RNG.KEEP_VARIANTS[rngSum.activeVariant]
		if varDef then
			PlotService.ApplyKeepVariantVisual(plot.plotId, varDef.bannerColor)
		end
	end
end

-- W6.2 Safe New World transition (Steps 1-11 from Section 13; never increments MergeCount; preserves PersistentProfile)
function WorldSessionService.RequestNewWorld(
	player: Player,
	transitionId: any,
	confirmed: any,
	reason: any?
): (boolean, string?, any?)
	local userId = player.UserId
	if not PlayerStateService.IsSessionActive(player) or not PlayerStateService.IsInitialized(player) then
		return false, "Aktif ve başlatılmış oturum gerekli", nil
	end
	if confirmed ~= true then
		return false, "Yeni dünya için açık onay gerekli", nil
	end
	if type(transitionId) ~= "string" or transitionId == "" or #transitionId > 64 then
		return false, "Geçersiz geçiş kimliği (transitionId)", nil
	end

	local trReason = if type(reason) == "string" and reason ~= "" then reason else "NewWorld"
	if trReason == "Merge" then
		return false, "Merge sistemi henüz aktif değil (M1 aşamasında açılacak)", nil
	elseif trReason ~= "NewWorld" then
		return false, "Desteklenmeyen geçiş nedeni: " .. tostring(trReason), nil
	end

	if not WorldSessionService.IsNewWorldAllowed() then
		return false, "Yeni dünya başlatma üretim ortamında henüz etkinleştirilmedi", nil
	end

	if transitionInProgress[userId] then
		return false, "Devam eden bir dünya geçişi var", nil
	end

	-- Idempotency check against in-memory and last committed transitionId (W6-T16)
	local procMap = processedTransitions[userId]
	if (procMap and procMap[transitionId]) or PlayerStateService.GetLastTransitionId(player) == transitionId then
		return false, "Bu geçiş kimliği zaten işlendi", { duplicate = true }
	end

	-- Uncertain prior DataStore failure guard: verify persisted lastTransitionId before starting any new transition
	local pendingId = pendingUncertainTransitions[userId]
	if pendingId then
		local qOk, persistedId = PlayerStateService.QueryPersistedTransitionId(player)
		if not qOk then
			return false, "Önceki geçişin DataStore durumu doğrulanamadı; lütfen tekrar dene", nil
		end
		pendingUncertainTransitions[userId] = nil
		if persistedId == pendingId then
			processedTransitions[userId] = processedTransitions[userId] or {}
			processedTransitions[userId][pendingId] = true
			if pendingId == transitionId then
				return false, "Bu geçiş kimliği zaten işlendi", { duplicate = true }
			end
		end
	end

	local prevMeta = PlayerStateService.GetActiveCivilizationMeta(player)
	if not prevMeta then
		return false, "Geçerli aktif medeniyet kaydı bulunamadı", nil
	end

	-- Step 6-7: Pause economy & flush passive Gold cleanly before transition
	transitionInProgress[userId] = true
	PassiveIncomeService.FlushNow(player)
	local savedPassiveSnap = PassiveIncomeService.Serialize(player)
	EconomyService.LockPlayer(player)
	PassiveIncomeService.CleanupPlayer(player)

	-- Step 10: Prepare target logical WorldRunId & fresh ActiveCivilization (preserving PersistentProfile)
	local plot = PlotService.GetPlotForPlayer(player)
	local now = os.time()
	local targetWorldRunId = "World_" .. HttpService:GenerateGUID(false)
	local newCiv = buildFreshCivilizationPayload(plot and plot.plotId or nil, targetWorldRunId, now)

	-- Step 11 pre-commit adapter check (teleport failure MUST NOT wipe or lose existing civilization — W6-T15)
	local routeOk, routeErr = activeAdapter.prepareAndRoute(player, targetWorldRunId, transitionId)
	if not routeOk then
		-- Roll back local locks cleanly: existing civilization remains 100% intact
		PassiveIncomeService.InitPlayer(player, savedPassiveSnap)
		EconomyService.UnlockPlayer(player)
		transitionInProgress[userId] = nil
		return false, routeErr or "Hedef dünya hazırlanamadı; mevcut medeniyet korundu", nil
	end

	-- Step 8-9: Atomic single UpdateAsync commit (PersistentProfile preserved, MergeCount unchanged, new CivilizationRunId)
	local commitOk, commitErr, isDup = PlayerStateService.CommitCivilizationTransition(player, newCiv, transitionId, "NewWorld", nil)
	if not commitOk then
		if not isDup then
			pendingUncertainTransitions[userId] = transitionId
		end
		-- Restore local locks unless session was lost (SessionLost keeps Economy locked)
		if PlayerStateService.IsSessionActive(player) then
			PassiveIncomeService.InitPlayer(player, savedPassiveSnap)
			EconomyService.UnlockPlayer(player)
		end
		transitionInProgress[userId] = nil
		return false, commitErr or "Yeni dünya kaydı başarısız; mevcut medeniyet korundu", { duplicate = isDup == true }
	end

	processedTransitions[userId] = processedTransitions[userId] or {}
	processedTransitions[userId][transitionId] = true

	-- Apply fresh civilization state locally when staying on current server (Studio / local adapter)
	if activeAdapter == studioLocalAdapter or RunService:IsStudio() then
		resetLocalGameplayToNewCivilization(player, newCiv)
	end

	transitionInProgress[userId] = nil
	return true, nil, {
		worldRunId = newCiv.worldRunId,
		civilizationRunId = newCiv.civilizationRunId,
		transitionId = transitionId,
		mergeCount = PlayerStateService.GetMergeCount(player),
	}
end

function WorldSessionService.CleanupPlayer(player: Player)
	local uid = player.UserId
	transitionInProgress[uid] = nil
	processedTransitions[uid] = nil
	pendingUncertainTransitions[uid] = nil
end

return WorldSessionService
