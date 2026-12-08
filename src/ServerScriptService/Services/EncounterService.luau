-- ServerScriptService/Services/EncounterService.luau
-- G6.1 Unified Server-Authoritative Encounter Coordinator (Dungeons & Battle Tower)
-- Owns: arena slot allocation, isolated encounter enemies, stage/floor progression, failure/exit cleanup, boss hooks

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local EncounterCatalog = require(Shared:WaitForChild("EncounterCatalog"))

local CombatService = require(script.Parent.CombatService)
local KingService = require(script.Parent.KingService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local EconomyService = require(script.Parent.EconomyService)
local RNGService = require(script.Parent.RNGService)
local WorldSessionService = require(script.Parent.WorldSessionService)

local EncounterService = {}

export type EncounterEnemy = {
	id: string,
	defId: string,
	name: string,
	encounterRunId: string,
	stageIndex: number,
	spawnGen: number,
	isBoss: boolean,
	hp: number,
	maxHp: number,
	baseDamage: number,
	damage: number,
	baseAttackInterval: number,
	attackInterval: number,
	range: number,
	moveSpeed: number,
	pos: Vector3,
	alive: boolean,
	attackTimer: number,
	bossAbilities: { string },
	abilityCooldowns: { [string]: number },
	triggeredPhases: { [string]: boolean },
	enraged: boolean,
	activeTelegraph: {
		abilityId: string,
		centerPos: Vector3,
		radius: number,
		damage: number,
		remaining: number,
		part: Part?,
	}?,
	model: Model?,
	hpLabel: TextLabel?,
}

export type EncounterRun = {
	encounterRunId: string,
	rewardId: string,
	ownerUserId: number,
	sourceCivRunId: string,
	sourceCivGen: number,
	encounterId: string,
	kind: string, -- "Dungeon" | "BattleTower"
	state: string, -- "Preparing" | "Active" | "StageCleared" | "Completed" | "Failed" | "Cancelled" | "RewardPending" | "Rewarded"
	stageIndex: number,
	totalStages: number,
	clearedStages: { [number]: boolean },
	stageRewardsGranted: { [number]: boolean },
	slotIndex: number,
	arenaOrigin: Vector3,
	arenaBounds: KingService.ArenaBounds,
	arenaModel: Model?,
	enemies: { [string]: EncounterEnemy },
	stageAdvanceTimer: number,
	rewardGranted: boolean,
	hasEarnedAnyStageReward: boolean,
	rolledLootByRewardId: { [string]: { dropTriggered: boolean, rolled: any? } },
	startedAt: number,
	lastRewardSummary: any?,
}

local activeRunsByUser: { [number]: EncounterRun } = {}
local occupiedSlots: { [number]: string } = {} -- slotIndex -> encounterRunId
local lastOutcomeByUser: { [number]: { state: string, encounterId: string, stageCleared: number, reward: any?, endedAt: number } } = {}
local maxSlotsOverride: number? = nil
local nextEnemySeq = 0
local loopStarted = false

local onStateChangedCallback: ((Player) -> ())? = nil
local sessionValidator: ((number) -> boolean)? = nil
local extraActivityBlocker: ((Player) -> (boolean, string?))? = nil
local studioRewardFaultInjector: ((string, Player) -> ())? = nil
local processedRewardIdsInMemory: { [number]: { [string]: boolean } } = {}
local pendingPersistRewardIds: { [number]: { [string]: boolean } } = {}
local settlementInProgress: { [number]: boolean } = {} -- G9.2-A F05: Blocks Merge/NewWorld during reward save/verify
local stageRewardCallback: ((Player, EncounterRun, number) -> (boolean, string?, any?))? = nil
local completionRewardCallback: ((Player, EncounterRun) -> (boolean, string?, any?))? = nil
local cooldownProvider: ((Player, string) -> number)? = nil

function EncounterService.SetStudioRewardFaultInjector(fn: ((string, Player) -> ())?)
	if RunService:IsStudio() then
		studioRewardFaultInjector = fn
	end
end

-- G6.4 Dedicated server-side Encounter production gate (independent of Merge/NewWorld/ArcherTower flags)
function EncounterService.IsEncountersAllowed(): boolean
	if RunService:IsStudio() then
		return true
	end
	return Config.WORLD_SESSION ~= nil and Config.WORLD_SESSION.ALLOW_ENCOUNTERS_IN_PROD == true
end

local function recordInMemoryRewardId(userId: number, rewardId: string)
	local m = processedRewardIdsInMemory[userId]
	if not m then
		m = {}
		processedRewardIdsInMemory[userId] = m
	end
	m[rewardId] = true
end

local function isRewardAlreadyProcessed(player: Player, rewardId: string): boolean
	local m = processedRewardIdsInMemory[player.UserId]
	if m and m[rewardId] then
		return true
	end
	local pend = pendingPersistRewardIds[player.UserId]
	if pend and pend[rewardId] then
		return true
	end
	return PlayerStateService.HasProcessedRewardId(player, rewardId)
end

-- Verify whether a rewardId landed in the authoritative DataStore snapshot after an uncertain SavePlayer result
local function verifyRewardInAuthoritativeStore(player: Player, rewardId: string): boolean
	local vOk, authRec = PlayerStateService.VerifyAuthoritativeRecord(player)
	if not vOk or type(authRec) ~= "table" then
		return false
	end
	local prof = authRec.persistentProfile
	if type(prof) == "table" and type(prof.recentRewardIds) == "table" then
		for _, oldId in ipairs(prof.recentRewardIds) do
			if oldId == rewardId then
				return true
			end
		end
	end
	return false
end

-- G9.2-A F05: Reconcile uncertain pending rewards ONLY after an authoritative SavePlayer confirms persistence (never re-grants)
function EncounterService.ReconcilePendingRewards(player: Player)
	local uid = player.UserId
	local pend = pendingPersistRewardIds[uid]
	if not pend then
		return
	end
	for rewardId in pairs(pend) do
		recordInMemoryRewardId(uid, rewardId)
	end
	pendingPersistRewardIds[uid] = nil
end

function EncounterService.HasPendingOrSettlingReward(player: Player): boolean
	local uid = player.UserId
	if settlementInProgress[uid] then
		return true
	end
	local pend = pendingPersistRewardIds[uid]
	if pend then
		for _ in pairs(pend) do
			return true
		end
	end
	return false
end

function EncounterService.CheckTransitionBlock(player: Player): (boolean, string?)
	if EncounterService.HasActiveEncounter(player) then
		return true, "Aktif karşılaşma (Zindan/Kule) sırasında dünya geçişi veya Merge yapılamaz; önce güvenli çıkış yap"
	end
	if EncounterService.HasPendingOrSettlingReward(player) then
		return true, "Doğrulanmayı bekleyen karşılaşma ödülü kaydı tamamlanmadan Merge veya Yeni Dünya başlatılamaz"
	end
	return false, nil
end

-- Persist permanent reward + rewardId in the single authoritative player record; NEVER claim confirmed persistence if SavePlayer fails
local function persistAndVerifyReward(player: Player, rewardId: string): (boolean, boolean, string?)
	if PlayerStateService.IsTestSession(player) then
		-- Studio synthetic test session intentionally skips live DataStore writes
		return true, false, nil
	end
	local uid = player.UserId
	settlementInProgress[uid] = true
	local saveOk, saveErr = PlayerStateService.SavePlayer(player, false)
	if saveOk then
		settlementInProgress[uid] = nil
		return true, true, nil
	end
	-- Uncertain save outcome: verify authoritative record BEFORE reporting status (never re-apply reward!)
	if verifyRewardInAuthoritativeStore(player, rewardId) then
		settlementInProgress[uid] = nil
		return true, true, nil
	end
	-- Record remains unconfirmed in DataStore: block duplicate in-memory grants & block Merge/NW until reconciled
	local pend = pendingPersistRewardIds[uid]
	if not pend then
		pend = {}
		pendingPersistRewardIds[uid] = pend
	end
	pend[rewardId] = true
	settlementInProgress[uid] = nil
	return false, false, saveErr or "Kalıcı ödül kaydı doğrulanamadı"
end

-- G6.4 Hardened Server-Authoritative Stage Reward Settlement (pre-validated, rollback-safe, idempotent)
local function defaultGrantStageReward(player: Player, run: EncounterRun, stageIndex: number): (boolean, string?, any?)
	if not isPlayerSessionValid(player) then
		return false, "Oturum ödül için uygun değil", nil
	end
	if not isRunCivStillValid(player, run) then
		return false, "Eski medeniyete ait karşılaşma ödülü reddedildi", nil
	end
	local def = EncounterCatalog.ENCOUNTERS[run.encounterId]
	local stageDef = def and def.stages and def.stages[stageIndex]
	local rawRew = stageDef and stageDef.floorReward
	if type(rawRew) ~= "table" then
		return true, nil, nil
	end
	if type(run.rewardId) ~= "string" or run.rewardId == "" then
		return false, "Geçersiz ödül kimliği", nil
	end
	local rewardId = string.format("%s_S%d", run.rewardId, stageIndex)
	if isRewardAlreadyProcessed(player, rewardId) then
		return false, "Mükerrer kat ödülü reddedildi", nil
	end

	local floorKey = string.format("%s_Floor%d", run.encounterId, stageIndex)
	local isFirstFloorClear = not PlayerStateService.HasEncounterFirstClear(player, floorKey)
	local mult = if isFirstFloorClear then 1.0 else (def.repeatFloorRewardMult or 0.50)

	local wood = if (rawRew.Wood or 0) > 0 then math.max(1, math.floor(rawRew.Wood * mult)) else 0
	local stone = if (rawRew.Stone or 0) > 0 then math.max(1, math.floor(rawRew.Stone * mult)) else 0
	local food = if (rawRew.Food or 0) > 0 then math.max(1, math.floor(rawRew.Food * mult)) else 0
	local gold = if (rawRew.Gold or 0) > 0 then math.max(1, math.floor(rawRew.Gold * mult)) else 0
	local xp = if (rawRew.XP or 0) > 0 then math.max(1, math.floor(rawRew.XP * mult)) else 0

	-- Snapshot before any mutation so partial error rolls back cleanly without marking rewardId completed
	local walletSnap = EconomyService.GetResources(player)
	local profileSnap = PlayerStateService.SnapshotPersistentProfile(player)
	local committed = false
	local xpInfo: any = nil

	local okExec, errExec = pcall(function()
		if not PlayerStateService.RecordProcessedRewardId(player, rewardId) then
			error("Ödül kimliği kaydedilemedi")
		end
		if isFirstFloorClear then
			PlayerStateService.MarkEncounterFirstClear(player, floorKey)
		end
		if wood > 0 or stone > 0 or food > 0 or gold > 0 then
			if not EconomyService.AddResources(player, { Wood = wood, Stone = stone, Food = food, Gold = gold }) then
				error("Kaynak kredisi başarısız")
			end
		end
		if xp > 0 then
			local xOk, xErr, xi = PlayerStateService.AddPlayerXP(player, xp, "EncounterStage:" .. run.encounterId)
			if not xOk then
				error(xErr or "XP kredisi başarısız")
			end
			xpInfo = xi
		end
		if RunService:IsStudio() and studioRewardFaultInjector then
			studioRewardFaultInjector("StageRewardPostMutate", player)
		end
		committed = true
	end)

	if not committed then
		EconomyService.RestoreWalletSnapshot(player, walletSnap)
		PlayerStateService.RestorePersistentProfileSnapshot(player, profileSnap)
		KingService.RefreshStats(player)
		return false, "Kat ödülü sırasında hata (geri alındı): " .. tostring(errExec), nil
	end

	recordInMemoryRewardId(player.UserId, rewardId)
	run.hasEarnedAnyStageReward = true
	-- Stamp BattleTower cooldown immediately upon earning any stage reward so death/disconnect/early leave NEVER bypasses cooldown (G6.4)
	if type(def.reentryCooldown) == "number" and def.reentryCooldown > 0 then
		PlayerStateService.SetEncounterCooldown(player, def.id, def.reentryCooldown)
	end

	local persistedOk, wroteStore, persistErr = persistAndVerifyReward(player, rewardId)
	return true, persistErr, {
		rewardId = rewardId,
		kind = "StageFloor",
		stageIndex = stageIndex,
		firstClear = isFirstFloorClear,
		Wood = wood,
		Stone = stone,
		Food = food,
		Gold = gold,
		Shards = 0,
		XP = xp,
		levelsGained = xpInfo and xpInfo.levelsGained or 0,
		equipmentLoot = nil,
		persisted = persistedOk,
		wroteDataStore = wroteStore,
		persistenceUncertain = not persistedOk,
	}
end

-- G6.4 Hardened Server-Authoritative Completion Reward Settlement
-- Pre-validates everything, caches deterministic loot decision per rewardId (retries never re-roll loot),
-- rolls back completely on partial error, and checks/verifies SavePlayer before reporting permanent completion.
local function defaultGrantCompletionReward(player: Player, run: EncounterRun): (boolean, string?, any?)
	if not isPlayerSessionValid(player) then
		return false, "Oturum ödül için uygun değil", nil
	end
	if not isRunCivStillValid(player, run) then
		return false, "Eski medeniyete ait karşılaşma ödülü reddedildi", nil
	end
	if type(run.rewardId) ~= "string" or run.rewardId == "" then
		return false, "Geçersiz ödül kimliği", nil
	end
	if isRewardAlreadyProcessed(player, run.rewardId) then
		return false, "Mükerrer karşılaşma ödülü reddedildi", nil
	end

	local def = EncounterCatalog.ENCOUNTERS[run.encounterId]
	if not def then
		return false, "Karşılaşma tanımı bulunamadı", nil
	end

	-- Determine reward amounts & deterministic pre-rolled loot BEFORE mutating state (retries reuse exact same loot outcome)
	local wood, stone, food, gold, shards, xp = 0, 0, 0, 0, 0, 0
	local firstClearKey: string? = nil
	local shouldRollEquip = false
	local equipTableId: string? = nil
	local equipChance = 0

	if def.completionReward then
		local r = def.completionReward
		if not PlayerStateService.HasEncounterFirstClear(player, def.id) then
			firstClearKey = def.id
		end
		wood = r.Wood or 0
		stone = r.Stone or 0
		food = r.Food or 0
		gold = r.Gold or 0
		shards = r.Shards or 0
		xp = r.XP or 0
		if r.equipDropTable and (r.equipDropChance or 0) > 0 then
			shouldRollEquip = true
			equipTableId = r.equipDropTable
			equipChance = r.equipDropChance
		end
	elseif def.firstClearMilestone then
		local m = def.firstClearMilestone
		if not PlayerStateService.HasEncounterFirstClear(player, m.id) then
			firstClearKey = m.id
			shards = m.Shards or 0
			if m.guaranteedEquip and m.equipDropTable then
				shouldRollEquip = true
				equipTableId = m.equipDropTable
				equipChance = 1.0
			end
		elseif def.repeatCompletionReward then
			local rep = def.repeatCompletionReward
			shards = rep.Shards or 0
			if rep.equipDropTable and (rep.equipDropChance or 0) > 0 then
				shouldRollEquip = true
				equipTableId = rep.equipDropTable
				equipChance = rep.equipDropChance
			end
		end
	end

	run.rolledLootByRewardId = run.rolledLootByRewardId or {}
	local cachedLoot = run.rolledLootByRewardId[run.rewardId]
	if not cachedLoot then
		local triggered = shouldRollEquip and equipTableId ~= nil and (equipChance >= 1.0 or math.random() <= equipChance)
		local preview = if triggered and equipTableId then RNGService.PreviewMobLoot(player, equipTableId) else nil
		cachedLoot = { dropTriggered = triggered and preview ~= nil, rolled = preview }
		run.rolledLootByRewardId[run.rewardId] = cachedLoot
	end

	-- Snapshot ALL mutable state before applying changes so partial failure leaves zero partial mutation or orphan rewardId
	local walletSnap = EconomyService.GetResources(player)
	local profileSnap = PlayerStateService.SnapshotPersistentProfile(player)
	local prevShards = RNGService.GetSummary(player).shards
	local lootTargetId = if cachedLoot.dropTriggered and cachedLoot.rolled then cachedLoot.rolled.id else nil
	local hadLootBefore = if lootTargetId then RNGService.HasContent(player, lootTargetId) else true

	local committed = false
	local equipLoot: any = nil
	local xpInfo: any = nil
	local firstClearTriggered = false

	local okExec, errExec = pcall(function()
		if not PlayerStateService.RecordProcessedRewardId(player, run.rewardId) then
			error("Ödül kimliği kaydedilemedi")
		end
		if firstClearKey then
			firstClearTriggered = PlayerStateService.MarkEncounterFirstClear(player, firstClearKey)
		end
		if wood > 0 or stone > 0 or food > 0 or gold > 0 then
			if not EconomyService.AddResources(player, { Wood = wood, Stone = stone, Food = food, Gold = gold }) then
				error("Kaynak kredisi başarısız")
			end
		end
		if shards > 0 then
			RNGService.AddShards(player, shards)
		end
		if cachedLoot.dropTriggered and cachedLoot.rolled then
			local applied = RNGService.ApplyPreRolledLoot(player, cachedLoot.rolled)
			if applied then
				equipLoot = { id = applied.id, name = applied.name, isDuplicate = applied.isDuplicate }
			end
		end
		if xp > 0 then
			local xOk, xErr, xi = PlayerStateService.AddPlayerXP(player, xp, "EncounterComplete:" .. run.encounterId)
			if not xOk then
				error(xErr or "XP kredisi başarısız")
			end
			xpInfo = xi
		end
		if type(def.reentryCooldown) == "number" and def.reentryCooldown > 0 then
			PlayerStateService.SetEncounterCooldown(player, def.id, def.reentryCooldown)
		end
		if RunService:IsStudio() and studioRewardFaultInjector then
			studioRewardFaultInjector("CompletionRewardPostMutate", player)
		end
		committed = true
	end)

	if not committed then
		-- Full atomic in-memory rollback: rewardId is NOT recorded as completed; cachedLoot stays deterministic for safe retry
		EconomyService.RestoreWalletSnapshot(player, walletSnap)
		PlayerStateService.RestorePersistentProfileSnapshot(player, profileSnap)
		RNGService.RollbackLootAndShards(player, prevShards, if not hadLootBefore then lootTargetId else nil)
		KingService.RefreshStats(player)
		return false, "Tamamlama ödülü sırasında hata (geri alındı): " .. tostring(errExec), nil
	end

	recordInMemoryRewardId(player.UserId, run.rewardId)
	local persistedOk, wroteStore, persistErr = persistAndVerifyReward(player, run.rewardId)

	return true, persistErr, {
		rewardId = run.rewardId,
		kind = "Completion",
		encounterId = run.encounterId,
		firstClear = firstClearTriggered,
		Wood = wood,
		Stone = stone,
		Food = food,
		Gold = gold,
		Shards = shards,
		XP = xp,
		levelsGained = xpInfo and xpInfo.levelsGained or 0,
		equipmentLoot = equipLoot,
		persisted = persistedOk,
		wroteDataStore = wroteStore,
		persistenceUncertain = not persistedOk,
	}
end

-- Public idempotent reward settlement entry point (used by completion & directly testable for negative security checks)
function EncounterService.GrantCompletionRewardForRun(player: Player, run: EncounterRun): (boolean, string?, any?)
	if completionRewardCallback then
		return completionRewardCallback(player, run)
	end
	return defaultGrantCompletionReward(player, run)
end

function EncounterService.SetSessionValidator(fn: ((number) -> boolean)?)
	sessionValidator = fn
end

function EncounterService.SetExtraActivityBlocker(fn: ((Player) -> (boolean, string?))?)
	extraActivityBlocker = fn
end

function EncounterService.SetRewardCallbacks(
	onStageReward: ((Player, EncounterRun, number) -> (boolean, string?, any?))?,
	onCompletionReward: ((Player, EncounterRun) -> (boolean, string?, any?))?,
	getCooldownRemaining: ((Player, string) -> number)?
)
	stageRewardCallback = onStageReward
	completionRewardCallback = onCompletionReward
	cooldownProvider = getCooldownRemaining
end

function EncounterService.SetMaxSlotsForTest(maxSlots: number?)
	if not RunService:IsStudio() then
		return
	end
	maxSlotsOverride = maxSlots
end

local function getMaxSlots(): number
	if RunService:IsStudio() and type(maxSlotsOverride) == "number" then
		return math.max(0, math.floor(maxSlotsOverride))
	end
	return (EncounterCatalog.ARENA and EncounterCatalog.ARENA.MAX_SLOTS) or 4
end

local function isFinitePositive(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge and n > 0
end

local function isPlayerSessionValid(player: Player): boolean
	if not PlayerStateService.IsSessionActive(player) or not PlayerStateService.IsInitialized(player) then
		return false
	end
	if PlayerStateService.IsTransitionUnknown(player) or WorldSessionService.IsTransitionInProgress(player) then
		return false
	end
	if EconomyService.IsLocked(player) then
		return false
	end
	if sessionValidator and not sessionValidator(player.UserId) then
		return false
	end
	return true
end

local function isRunCivStillValid(player: Player, run: EncounterRun): boolean
	local meta = PlayerStateService.GetActiveCivilizationMeta(player)
	local curCivId = meta and meta.civilizationRunId or nil
	local curGen = PlayerStateService.GetCivGeneration(player)
	return curCivId ~= nil and curCivId == run.sourceCivRunId and curGen == run.sourceCivGen
end

local function getPlayerRef(userId: number): Player?
	return Players:GetPlayerByUserId(userId)
end

local function notifyUser(userId: number)
	local p = getPlayerRef(userId)
	if p and onStateChangedCallback then
		onStateChangedCallback(p)
	end
end

local function makePart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		(part :: any)[k] = v
	end
	return part
end

local function getOrCreateWorldSubfolder(name: string): Folder?
	local worldFolder = workspace:FindFirstChild("World")
	if not worldFolder then
		return nil
	end
	local sub = worldFolder:FindFirstChild(name)
	if not sub then
		sub = Instance.new("Folder")
		sub.Name = name
		sub.Parent = worldFolder
	end
	return sub :: Folder
end

local function buildArenaModel(slotIndex: number, runId: string, origin: Vector3): Model?
	local arenasFolder = getOrCreateWorldSubfolder("EncounterArenas")
	if not arenasFolder then
		return nil
	end
	local wallOff = EncounterCatalog.ARENA.WALL_OFFSET or 24
	local floorSize = wallOff * 2
	local model = Instance.new("Model")
	model.Name = string.format("Arena_Slot%d_%s", slotIndex, runId)
	model:SetAttribute("EncounterRunId", runId)
	model:SetAttribute("ArenaSlot", slotIndex)

	local floor = makePart({
		Name = "ArenaFloor",
		Size = Vector3.new(floorSize, 1, floorSize),
		Position = Vector3.new(origin.X, -0.5, origin.Z),
		Color = Color3.fromRGB(68, 62, 58),
		Material = Enum.Material.Slate,
		CanCollide = true,
		Parent = model,
	})

	-- Perimeter solid walls (CanCollide = true so Dash/movement cannot leave arena)
	local wallSpecs = {
		{ name = "WallNorth", size = Vector3.new(floorSize + 2, 6, 2), pos = origin + Vector3.new(0, 3, -wallOff) },
		{ name = "WallSouth", size = Vector3.new(floorSize + 2, 6, 2), pos = origin + Vector3.new(0, 3, wallOff) },
		{ name = "WallWest", size = Vector3.new(2, 6, floorSize + 2), pos = origin + Vector3.new(-wallOff, 3, 0) },
		{ name = "WallEast", size = Vector3.new(2, 6, floorSize + 2), pos = origin + Vector3.new(wallOff, 3, 0) },
	}
	for _, ws in ipairs(wallSpecs) do
		makePart({
			Name = ws.name,
			Size = ws.size,
			Position = ws.pos,
			Color = Color3.fromRGB(48, 44, 42),
			Material = Enum.Material.Brick,
			CanCollide = true,
			Parent = model,
		})
	end

	model.PrimaryPart = floor
	model.Parent = arenasFolder
	return model
end

local function destroyEnemyVisuals(enemy: EncounterEnemy)
	if enemy.activeTelegraph and enemy.activeTelegraph.part then
		enemy.activeTelegraph.part:Destroy()
		enemy.activeTelegraph.part = nil
	end
	enemy.activeTelegraph = nil
	if enemy.model then
		enemy.model:Destroy()
		enemy.model = nil
	end
	enemy.hpLabel = nil
end

local function clearRunEnemies(run: EncounterRun)
	for _, enemy in pairs(run.enemies) do
		enemy.alive = false
		destroyEnemyVisuals(enemy)
	end
	run.enemies = {}
end

local function spawnEncounterEnemy(run: EncounterRun, defId: string, offset: Vector3, spawnOrder: number?): EncounterEnemy?
	local def = EncounterCatalog.ENEMIES[defId]
	if not def then
		return nil
	end
	nextEnemySeq += 1
	local enemyId = string.format("%s_S%d_%s_%d", run.encounterRunId, run.stageIndex, defId, nextEnemySeq)
	local ab = run.arenaBounds
	local rawPos = run.arenaOrigin + offset
	local spawnPos = Vector3.new(
		math.clamp(rawPos.X, ab.minX, ab.maxX),
		0.5,
		math.clamp(rawPos.Z, ab.minZ, ab.maxZ)
	)

	local mModel: Model? = nil
	local hpLbl: TextLabel? = nil
	local folder = getOrCreateWorldSubfolder("EncounterEnemies")
	if folder then
		local model = Instance.new("Model")
		model.Name = enemyId
		model:SetAttribute("EncounterRunId", run.encounterRunId)
		model:SetAttribute("EnemyId", enemyId)
		model:SetAttribute("OwnerUserId", run.ownerUserId)
		model:SetAttribute("IsBoss", def.isBoss == true)

		local sz = def.size or Vector3.new(2.4, 2.8, 2.0)
		local body = makePart({
			Name = "Body",
			Size = sz,
			Position = spawnPos + Vector3.new(0, sz.Y * 0.5, 0),
			Color = def.bodyColor or Color3.fromRGB(168, 62, 54),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			Parent = model,
		})

		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.fromOffset(if def.isBoss then 180 else 140, 26)
		bb.StudsOffset = Vector3.new(0, sz.Y * 0.6 + 1.4, 0)
		bb.AlwaysOnTop = true
		bb.MaxDistance = 260
		bb.Parent = body

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundColor3 = if def.isBoss then Color3.fromRGB(108, 20, 28) else Color3.fromRGB(58, 26, 26)
		lbl.BackgroundTransparency = 0.15
		lbl.TextColor3 = Color3.fromRGB(255, 240, 232)
		lbl.Font = Enum.Font.GothamBold
		lbl.TextSize = if def.isBoss then 13 else 11
		lbl.Text = string.format("%s · %d/%d", def.name, def.maxHp, def.maxHp)
		lbl.Parent = bb
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 6)
		c.Parent = lbl

		model.PrimaryPart = body
		model.Parent = folder
		mModel = model
		hpLbl = lbl
	end

	local abilitiesCopy = {}
	for _, aid in ipairs(def.bossAbilities or {}) do
		table.insert(abilitiesCopy, aid)
	end

	local rec: EncounterEnemy = {
		id = enemyId,
		defId = def.id,
		name = def.name,
		encounterRunId = run.encounterRunId,
		stageIndex = run.stageIndex,
		spawnGen = 1,
		isBoss = def.isBoss == true,
		hp = def.maxHp,
		maxHp = def.maxHp,
		baseDamage = def.damage,
		damage = def.damage,
		baseAttackInterval = def.attackInterval,
		attackInterval = def.attackInterval,
		range = def.range,
		moveSpeed = def.moveSpeed,
		pos = spawnPos,
		alive = true,
		attackTimer = 0.6 + math.max(0, (spawnOrder or 1) - 1) * 0.45, -- Staggered initial swing prevents simultaneous alpha-strike on solo starter gear (G6 Section 8)
		bossAbilities = abilitiesCopy,
		abilityCooldowns = {},
		triggeredPhases = {},
		enraged = false,
		activeTelegraph = nil,
		model = mModel,
		hpLabel = hpLbl,
	}
	run.enemies[enemyId] = rec
	return rec
end

local function spawnStageEnemies(run: EncounterRun): boolean
	local def = EncounterCatalog.ENCOUNTERS[run.encounterId]
	if not def or not def.stages or not def.stages[run.stageIndex] then
		return false
	end
	clearRunEnemies(run)
	local stageDef = def.stages[run.stageIndex]
	local count = 0
	for idx, sp in ipairs(stageDef.spawns or {}) do
		local e = spawnEncounterEnemy(run, sp.defId, sp.offset or Vector3.new(0, 0.5, -10), idx)
		if e then
			count += 1
		end
	end
	return count > 0
end

local function countAliveStageEnemies(run: EncounterRun): number
	local alive = 0
	for _, e in pairs(run.enemies) do
		if e.alive and e.stageIndex == run.stageIndex and e.encounterRunId == run.encounterRunId then
			alive += 1
		end
	end
	return alive
end

local function allocateArenaSlot(runId: string): (number?, Vector3?, KingService.ArenaBounds?)
	local maxSlots = getMaxSlots()
	for slot = 1, maxSlots do
		if occupiedSlots[slot] == nil then
			occupiedSlots[slot] = runId
			local baseX = EncounterCatalog.ARENA.BASE_X or 480
			local spacing = EncounterCatalog.ARENA.SLOT_SPACING_X or 120
			local baseZ = EncounterCatalog.ARENA.BASE_Z or 0
			local half = EncounterCatalog.ARENA.HALF_SIZE or 22
			local origin = Vector3.new(baseX + (slot - 1) * spacing, 0, baseZ)
			local bounds: KingService.ArenaBounds = {
				minX = origin.X - half,
				maxX = origin.X + half,
				minZ = origin.Z - half,
				maxZ = origin.Z + half,
			}
			return slot, origin, bounds
		end
	end
	return nil, nil, nil
end

local function releaseRunResources(run: EncounterRun, finalState: string, rewardSummary: any?)
	-- G6.4 Enforce re-entry cooldown on ANY exit path (leave, death, disconnect) whenever BattleTower stage rewards were already earned
	if run.hasEarnedAnyStageReward then
		local p = getPlayerRef(run.ownerUserId)
		local pRef: any = p or { UserId = run.ownerUserId }
		local def = EncounterCatalog.ENCOUNTERS[run.encounterId]
		if def and type(def.reentryCooldown) == "number" and def.reentryCooldown > 0 then
			PlayerStateService.SetEncounterCooldown(pRef, def.id, def.reentryCooldown)
		end
	end
	run.state = finalState
	clearRunEnemies(run)
	if run.arenaModel then
		run.arenaModel:Destroy()
		run.arenaModel = nil
	end
	if occupiedSlots[run.slotIndex] == run.encounterRunId then
		occupiedSlots[run.slotIndex] = nil
	end
	if activeRunsByUser[run.ownerUserId] == run then
		activeRunsByUser[run.ownerUserId] = nil
	end
	lastOutcomeByUser[run.ownerUserId] = {
		state = finalState,
		encounterId = run.encounterId,
		stageCleared = run.stageIndex,
		reward = rewardSummary or run.lastRewardSummary,
		endedAt = os.time(),
	}
	KingService.ExitEncounterContext(run.ownerUserId, run.encounterRunId)
	notifyUser(run.ownerUserId)
end

-- Check eligibility for an encounter (does NOT mutate any state)
function EncounterService.CheckEligibility(player: Player, encounterId: any): (boolean, string?, number)
	if not EncounterService.IsEncountersAllowed() then
		return false, "Zindan ve Savaş Kulesi erişimi üretim ortamında henüz etkinleştirilmedi", 0
	end
	if type(encounterId) ~= "string" then
		return false, "Geçersiz karşılaşma kimliği", 0
	end
	local def = EncounterCatalog.ENCOUNTERS[encounterId]
	if not def then
		return false, "Bilinmeyen karşılaşma: " .. tostring(encounterId), 0
	end
	if not isPlayerSessionValid(player) then
		return false, "Aktif ve geçerli oturum gerekli", 0
	end
	if activeRunsByUser[player.UserId] ~= nil then
		return false, "Zaten aktif bir karşılaşmadasın", 0
	end
	if extraActivityBlocker then
		local blocked, msg = extraActivityBlocker(player)
		if blocked then
			return false, msg or "Aktif düello sırasında zindan/kule başlatılamaz", 0
		end
	end
	local req = def.requirements or {}
	local age = PlayerStateService.GetAge(player)
	if type(req.minAge) == "number" and age < req.minAge then
		return false, string.format("Çağ %d gerekli (Mevcut: Çağ %d)", req.minAge, age), 0
	end
	local mergeCount = PlayerStateService.GetMergeCount(player)
	if type(req.minMerge) == "number" and mergeCount < req.minMerge then
		return false, string.format("Merge %d gerekli (Mevcut: Merge %d)", req.minMerge, mergeCount), 0
	end
	local remCd = if cooldownProvider
		then cooldownProvider(player, encounterId)
		else PlayerStateService.GetEncounterCooldownRemaining(player, encounterId)
	if remCd > 0 then
		return false, string.format("Tekrar giriş bekleme süresinde (%d sn)", math.ceil(remCd)), math.ceil(remCd)
	end
	return true, nil, 0
end

function EncounterService.HasActiveEncounter(player: Player): boolean
	return activeRunsByUser[player.UserId] ~= nil
end

function EncounterService.GetActiveRun(userId: number): EncounterRun?
	return activeRunsByUser[userId]
end

function EncounterService.GetOccupiedSlotCount(): number
	local n = 0
	for _ in pairs(occupiedSlots) do
		n += 1
	end
	return n
end

-- Read-only boss state inspection helper for HUD/diagnostics/tests
function EncounterService.GetActiveBossSnapshot(userId: number)
	local run = activeRunsByUser[userId]
	if not run then
		return nil
	end
	for _, e in pairs(run.enemies) do
		if e.alive and e.isBoss and e.stageIndex == run.stageIndex then
			return {
				id = e.id,
				defId = e.defId,
				name = e.name,
				hp = e.hp,
				maxHp = e.maxHp,
				damage = e.damage,
				attackInterval = e.attackInterval,
				pos = e.pos,
				enraged = e.enraged == true,
				triggeredPhases = e.triggeredPhases,
				telegraph = if e.activeTelegraph
					then {
						abilityId = e.activeTelegraph.abilityId,
						centerPos = e.activeTelegraph.centerPos,
						radius = e.activeTelegraph.radius,
						damage = e.activeTelegraph.damage,
						remaining = e.activeTelegraph.remaining,
					}
					else nil,
			}
		end
	end
	return nil
end

-- Start a Dungeon or BattleTower encounter (never mutates player/civ state if slots are full or checks fail)
function EncounterService.StartEncounter(player: Player, encounterId: any): (boolean, string?, any?)
	local okElig, errElig = EncounterService.CheckEligibility(player, encounterId)
	if not okElig then
		return false, errElig, nil
	end
	local def = EncounterCatalog.ENCOUNTERS[encounterId]
	local meta = PlayerStateService.GetActiveCivilizationMeta(player)
	if not meta or not meta.civilizationRunId then
		return false, "Aktif medeniyet kimliği bulunamadı", nil
	end
	if not KingService.GetPosition(player.UserId) then
		return false, "Kral karakteri bulunamadı", nil
	end

	local runId = "Enc_" .. HttpService:GenerateGUID(false)
	local slotIndex, origin, bounds = allocateArenaSlot(runId)
	if not slotIndex or not origin or not bounds then
		return false, "Boş savaş alanı yok; lütfen biraz sonra tekrar dene", nil
	end

	local arenaModel = buildArenaModel(slotIndex, runId, origin)
	local run: EncounterRun = {
		encounterRunId = runId,
		rewardId = "Rew_" .. HttpService:GenerateGUID(false),
		ownerUserId = player.UserId,
		sourceCivRunId = meta.civilizationRunId,
		sourceCivGen = PlayerStateService.GetCivGeneration(player),
		encounterId = def.id,
		kind = def.kind,
		state = "Preparing",
		stageIndex = 1,
		totalStages = #(def.stages or {}),
		clearedStages = {},
		stageRewardsGranted = {},
		slotIndex = slotIndex,
		arenaOrigin = origin,
		arenaBounds = bounds,
		arenaModel = arenaModel,
		enemies = {},
		stageAdvanceTimer = 0,
		rewardGranted = false,
		hasEarnedAnyStageReward = false,
		rolledLootByRewardId = {},
		startedAt = os.time(),
		lastRewardSummary = nil,
	}

	activeRunsByUser[player.UserId] = run

	-- Spawn Stage 1 enemies and move King into isolated arena (NO free HP heal, NO cooldown reset!)
	local spawnedOk = spawnStageEnemies(run)
	if not spawnedOk then
		releaseRunResources(run, "Cancelled", nil)
		return false, "Karşılaşma düşmanları oluşturulamadı", nil
	end

	local kingSpawn = origin + (EncounterCatalog.ARENA.KING_SPAWN_OFFSET or Vector3.new(0, 0.5, 14))
	local entered = KingService.EnterEncounterContext(player, runId, kingSpawn, bounds)
	if not entered then
		releaseRunResources(run, "Cancelled", nil)
		return false, "Kral savaş alanına taşınamadı", nil
	end

	run.state = "Active"
	notifyUser(player.UserId)
	return true, nil, EncounterService.GetSummary(player)
end

-- Complete current stage once ALL alive stage enemies are genuinely dead (single-shot per stageIndex)
local function handleStageCleared(player: Player, run: EncounterRun)
	if run.state ~= "Active" then
		return
	end
	if run.clearedStages[run.stageIndex] then
		return -- Never clear the same stage/floor twice
	end
	if countAliveStageEnemies(run) > 0 then
		return
	end

	run.clearedStages[run.stageIndex] = true
	run.state = "StageCleared"

	-- G6.2 Record highest cleared BattleTower floor on PersistentProfile (preserved across Merge)
	if run.kind == "BattleTower" and isPlayerSessionValid(player) and isRunCivStillValid(player, run) then
		PlayerStateService.RecordHighestTowerFloor(player, run.stageIndex)
	end

	-- Per-stage reward (e.g. BattleTower floor reward; idempotent per run + stageIndex)
	if not run.stageRewardsGranted[run.stageIndex] then
		if isPlayerSessionValid(player) and isRunCivStillValid(player, run) then
			run.stageRewardsGranted[run.stageIndex] = true
			local fn = stageRewardCallback or defaultGrantStageReward
			local rOk, _, rInfo = fn(player, run, run.stageIndex)
			if rOk and rInfo then
				run.lastRewardSummary = rInfo
			end
		end
	end

	local def = EncounterCatalog.ENCOUNTERS[run.encounterId]
	if run.stageIndex >= run.totalStages then
		-- Final stage cleared -> Completed -> RewardPending -> Rewarded (atomic single completion reward!)
		run.state = "Completed"
		local finalReward: any = nil
		if not run.rewardGranted then
			run.state = "RewardPending"
			if isPlayerSessionValid(player) and isRunCivStillValid(player, run) then
				local rOk, _, rInfo = EncounterService.GrantCompletionRewardForRun(player, run)
				if rOk then
					run.rewardGranted = true
					finalReward = rInfo
					run.lastRewardSummary = rInfo
					-- G6.4: Only report "Rewarded" when DataStore persistence succeeded (or Studio test session); keep "RewardPending" if uncertain
					local endState = if type(rInfo) == "table" and rInfo.persistenceUncertain then "RewardPending" else "Rewarded"
					releaseRunResources(run, endState, finalReward)
					return
				end
			end
		end
		releaseRunResources(run, "Completed", finalReward)
		return
	end

	if def and def.autoAdvanceStages then
		run.stageAdvanceTimer = def.stageAdvanceDelay or 1.0
	else
		run.stageAdvanceTimer = 0
	end
	notifyUser(run.ownerUserId)
end

-- Advance from StageCleared -> next stage/floor (used automatically by Dungeon and manually by BattleTower)
function EncounterService.AdvanceStage(player: Player): (boolean, string?, any?)
	if not isPlayerSessionValid(player) then
		return false, "Aktif oturum gerekli", nil
	end
	local run = activeRunsByUser[player.UserId]
	if not run then
		return false, "Aktif karşılaşma yok", nil
	end
	if run.state ~= "StageCleared" then
		return false, "Sonraki aşamaya geçmek için mevcut aşama temizlenmeli", nil
	end
	if not run.clearedStages[run.stageIndex] or countAliveStageEnemies(run) > 0 then
		return false, "Mevcut aşamada hâlâ yaşayan düşman var", nil
	end
	if run.stageIndex >= run.totalStages then
		return false, "Zaten son aşamadasın", nil
	end

	run.stageIndex += 1
	run.stageAdvanceTimer = 0
	local spawnedOk = spawnStageEnemies(run)
	if not spawnedOk then
		releaseRunResources(run, "Cancelled", nil)
		return false, "Sonraki aşama düşmanları oluşturulamadı", nil
	end
	-- Keep King HP untouched between stages/floors (NO free heal — G6 Section 9 & 11)
	run.state = "Active"
	notifyUser(player.UserId)
	return true, nil, EncounterService.GetSummary(player)
end

-- Safe manual leave (cancels active stage without completion reward; preserves already-earned BattleTower cleared-floor rewards & applies cooldown if rewards were earned)
function EncounterService.LeaveEncounter(player: Player): (boolean, string?, any?)
	local run = activeRunsByUser[player.UserId]
	if not run then
		return false, "Aktif karşılaşma yok", nil
	end
	local clearedAnyFloor = false
	for _, v in pairs(run.stageRewardsGranted) do
		if v then
			clearedAnyFloor = true
			break
		end
	end
	if clearedAnyFloor then
		local def = EncounterCatalog.ENCOUNTERS[run.encounterId]
		if def and type(def.reentryCooldown) == "number" and def.reentryCooldown > 0 then
			PlayerStateService.SetEncounterCooldown(player, def.id, def.reentryCooldown)
		end
	end
	local finalState = if run.kind == "BattleTower" and run.state == "StageCleared" then "Completed" else "Cancelled"
	releaseRunResources(run, finalState, run.lastRewardSummary)
	return true, nil, EncounterService.GetSummary(player)
end

-- Called by KingService when King HP hits 0 inside an Encounter (zero completion reward, clean arena teardown)
function EncounterService.HandleKingDeath(userId: number, encounterRunId: string)
	local run = activeRunsByUser[userId]
	if not run or run.encounterRunId ~= encounterRunId then
		return
	end
	releaseRunResources(run, "Failed", nil)
end

function EncounterService.CleanupPlayer(player: Player)
	local run = activeRunsByUser[player.UserId]
	if run then
		releaseRunResources(run, "Cancelled", nil)
	end
	lastOutcomeByUser[player.UserId] = nil
	processedRewardIdsInMemory[player.UserId] = nil
	pendingPersistRewardIds[player.UserId] = nil
	settlementInProgress[player.UserId] = nil
end

-- KingService Encounter combat hooks (strictly scoped to ownerUserId + active encounterRunId + current stageIndex)
function EncounterService.FindNearestEnemy(userId: number, encounterRunId: string, fromPos: Vector3, maxRange: number): (string?, number?)
	local run = activeRunsByUser[userId]
	if not run or run.encounterRunId ~= encounterRunId or run.state ~= "Active" then
		return nil, nil
	end
	local bestId: string? = nil
	local bestDist = maxRange
	for id, e in pairs(run.enemies) do
		if e.alive and e.encounterRunId == encounterRunId and e.stageIndex == run.stageIndex then
			local d = (e.pos - fromPos).Magnitude
			if d <= bestDist then
				bestDist = d
				bestId = id
			end
		end
	end
	return bestId, if bestId then bestDist else nil
end

local function checkBossPhaseTransitions(enemy: EncounterEnemy)
	if not enemy.isBoss or not enemy.alive then
		return
	end
	local ratio = enemy.hp / math.max(1, enemy.maxHp)
	for _, aid in ipairs(enemy.bossAbilities) do
		local abDef = EncounterCatalog.BOSS_ABILITIES and EncounterCatalog.BOSS_ABILITIES[aid]
		if abDef and abDef.kind == "HealthThresholdPhase" and not enemy.triggeredPhases[aid] then
			if ratio <= (abDef.hpThresholdRatio or 0.5) then
				-- Strictly one-time phase trigger (never re-triggers — G6.2 Section 10)
				enemy.triggeredPhases[aid] = true
				enemy.enraged = true
				enemy.damage = math.max(1, math.round(enemy.baseDamage * (abDef.damageMult or 1.25)))
				local spdMult = 1 + (abDef.attackSpeedBonus or 0.15)
				enemy.attackInterval = math.max(0.6, math.round((enemy.baseAttackInterval / spdMult) * 1000) / 1000)
				if enemy.hpLabel then
					enemy.hpLabel.Text = string.format("%s [ÖFKELİ] · %d/%d", enemy.name, enemy.hp, enemy.maxHp)
				end
			end
		end
	end
end

function EncounterService.DamageEnemy(
	attackerPlayer: Player,
	encounterRunId: string,
	enemyId: string,
	amount: number,
	expectedSpawnGen: number?
): (boolean, string?, boolean)
	if not isPlayerSessionValid(attackerPlayer) then
		return false, "Geçersiz veya kilitli oyuncu oturumu", false
	end
	if not isFinitePositive(amount) then
		return false, "Geçersiz hasar değeri", false
	end
	local run = activeRunsByUser[attackerPlayer.UserId]
	if not run or run.ownerUserId ~= attackerPlayer.UserId or run.encounterRunId ~= encounterRunId or run.state ~= "Active" then
		return false, "Bu karşılaşma üzerinde işlem yapılamaz", false
	end
	local enemy = run.enemies[enemyId]
	if not enemy or not enemy.alive or enemy.encounterRunId ~= run.encounterRunId or enemy.stageIndex ~= run.stageIndex then
		return false, "Karşılaşma hedefi ölü veya geçersiz", false
	end
	if expectedSpawnGen ~= nil and enemy.spawnGen ~= expectedSpawnGen then
		return false, "Eski hedef nesli reddedildi", false
	end

	enemy.hp = math.max(0, enemy.hp - math.round(amount))
	local killed = false
	if enemy.hp <= 0 then
		enemy.alive = false
		destroyEnemyVisuals(enemy)
		killed = true
		-- Boss/mob death NEVER grants open-world loot; only checks stage completion once (G6 Section 12 & 13)
		if countAliveStageEnemies(run) == 0 then
			handleStageCleared(attackerPlayer, run)
		else
			notifyUser(run.ownerUserId)
		end
	else
		if enemy.hpLabel then
			local tag = if enemy.enraged then " [ÖFKELİ]" else ""
			enemy.hpLabel.Text = string.format("%s%s · %d/%d", enemy.name, tag, enemy.hp, enemy.maxHp)
		end
		checkBossPhaseTransitions(enemy)
		notifyUser(run.ownerUserId)
	end
	return true, nil, killed
end

-- Reuses M3 CombatService.SelectAreaSecondaryTargets for King AreaStrike inside Encounters (G6 Section 3)
function EncounterService.ApplyAreaDamage(
	attackerPlayer: Player,
	encounterRunId: string,
	primaryEnemyId: string,
	primaryDamage: number,
	splashRadius: number,
	maxTargets: number,
	secondaryMult: number
): (boolean, string?, { targetsHit: number, kills: number, totalDamage: number, hitIds: { string }, primaryKilled: boolean }?)
	if not isPlayerSessionValid(attackerPlayer) then
		return false, "Geçersiz veya kilitli oyuncu oturumu", nil
	end
	if not isFinitePositive(primaryDamage) then
		return false, "Geçersiz hasar değeri", nil
	end
	local run = activeRunsByUser[attackerPlayer.UserId]
	if not run or run.ownerUserId ~= attackerPlayer.UserId or run.encounterRunId ~= encounterRunId or run.state ~= "Active" then
		return false, "Bu karşılaşma üzerinde işlem yapılamaz", nil
	end
	local primary = run.enemies[primaryEnemyId]
	if not primary or not primary.alive or primary.stageIndex ~= run.stageIndex then
		return false, "Ana karşılaşma hedefi ölü veya geçersiz", nil
	end

	local centerPos = primary.pos
	local primaryModel = primary.model
	local targetCap = math.max(1, math.floor(tonumber(maxTargets) or 1))
	local validSplash = isFinitePositive(splashRadius) and isFinitePositive(secondaryMult)
	local priDmg = math.max(1, math.round(primaryDamage))
	local secDmg = if validSplash then math.max(1, math.round(primaryDamage * secondaryMult)) else 0

	-- Filter candidate map strictly to current stage enemies in this encounter run
	local stageMap: { [string]: any } = {}
	for id, e in pairs(run.enemies) do
		if e.alive and e.encounterRunId == run.encounterRunId and e.stageIndex == run.stageIndex then
			stageMap[id] = e
		end
	end
	local selectedSecondary = if validSplash and targetCap > 1
		then CombatService.SelectAreaSecondaryTargets(primary.id, centerPos, primaryModel, stageMap, splashRadius, targetCap, false)
		else {}

	local hitIds: { string } = {}
	local kills = 0
	local totalDamage = 0
	local primaryKilled = false

	local okPri, priErr, kPri = EncounterService.DamageEnemy(attackerPlayer, encounterRunId, primary.id, priDmg, primary.spawnGen)
	if not okPri then
		return false, priErr, nil
	end
	table.insert(hitIds, primary.id)
	totalDamage += priDmg
	if kPri then
		kills += 1
		primaryKilled = true
	end

	local maxSec = math.min(#selectedSecondary, targetCap - 1)
	for i = 1, maxSec do
		local entry = selectedSecondary[i]
		if run.state ~= "Active" then
			break
		end
		if entry.mob.alive and entry.mob.spawnGen == entry.spawnGen then
			local okSec, _, kSec = EncounterService.DamageEnemy(attackerPlayer, encounterRunId, entry.id, secDmg, entry.spawnGen)
			if okSec then
				table.insert(hitIds, entry.id)
				totalDamage += secDmg
				if kSec then
					kills += 1
				end
			end
		end
	end

	return true, nil, {
		targetsHit = #hitIds,
		kills = kills,
		totalDamage = totalDamage,
		hitIds = hitIds,
		primaryKilled = primaryKilled,
	}
end

local function spawnTelegraphIndicator(centerPos: Vector3, radius: number, runId: string): Part?
	local folder = getOrCreateWorldSubfolder("EncounterArenas")
	if not folder then
		return nil
	end
	return makePart({
		Name = "BossTelegraph_" .. runId,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.35, radius * 2, radius * 2),
		CFrame = CFrame.new(centerPos.X, 0.2, centerPos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(238, 64, 42),
		Material = Enum.Material.Neon,
		Transparency = 0.45,
		CanCollide = false,
		Parent = folder,
	})
end

-- Step boss telegraphed AoE abilities (G6.2 shared BossAbility hook; verifies REAL live King position before damage)
local function stepBossAbilities(run: EncounterRun, enemy: EncounterEnemy, kingPos: Vector3, dt: number): boolean
	if not enemy.isBoss or #enemy.bossAbilities == 0 then
		return false
	end
	for aid, rem in pairs(enemy.abilityCooldowns) do
		if rem > 0 then
			enemy.abilityCooldowns[aid] = math.max(0, rem - dt)
		end
	end

	if enemy.activeTelegraph then
		local tg = enemy.activeTelegraph
		tg.remaining -= dt
		if tg.remaining <= 0 then
			if tg.part then
				tg.part:Destroy()
				tg.part = nil
			end
			enemy.activeTelegraph = nil
			-- Verify REAL live King position & encounter ownership right before impact (dodgeable — G6.2 Section 10)
			local livePos = KingService.GetPosition(run.ownerUserId)
			local liveCtx, liveRunId = KingService.GetCombatContext(run.ownerUserId)
			if livePos and liveCtx == "Encounter" and liveRunId == run.encounterRunId then
				local dist = (Vector3.new(livePos.X, 0, livePos.Z) - Vector3.new(tg.centerPos.X, 0, tg.centerPos.Z)).Magnitude
				if dist <= tg.radius then
					KingService.DamageKing(run.ownerUserId, tg.damage, "Encounter", run.encounterRunId)
				end
			end
		end
		return true -- Boss pauses normal attack while telegraphing slam
	end

	-- Try starting a ready TelegraphedAoE boss ability when King is within trigger range
	for _, aid in ipairs(enemy.bossAbilities) do
		local abDef = EncounterCatalog.BOSS_ABILITIES and EncounterCatalog.BOSS_ABILITIES[aid]
		if abDef and abDef.kind == "TelegraphedAoE" and (enemy.abilityCooldowns[aid] or 0) <= 0 then
			local dist = (kingPos - enemy.pos).Magnitude
			local triggerRange = abDef.triggerRange or (abDef.radius + 4)
			if dist <= triggerRange then
				local lockedPos = Vector3.new(kingPos.X, 0.5, kingPos.Z)
				local dmg = abDef.damage or 18
				if enemy.enraged then
					dmg = math.max(1, math.round(dmg * 1.25))
				end
				enemy.abilityCooldowns[aid] = abDef.cooldown or 8.0
				enemy.activeTelegraph = {
					abilityId = aid,
					centerPos = lockedPos,
					radius = abDef.radius or 6.0,
					damage = dmg,
					remaining = abDef.telegraphDuration or 1.0,
					part = spawnTelegraphIndicator(lockedPos, abDef.radius or 6.0, run.encounterRunId),
				}
				return true
			end
		end
	end
	return false
end

-- Studio-only deterministic step helper for automated testing without waiting real seconds
function EncounterService.StepForTest(dt: number)
	if not RunService:IsStudio() then
		return
	end
	local safeDt = math.clamp(dt, 0.01, 2.0)
	local snapshot: { EncounterRun } = {}
	for _, r in pairs(activeRunsByUser) do
		table.insert(snapshot, r)
	end
	for _, run in ipairs(snapshot) do
		if activeRunsByUser[run.ownerUserId] ~= run then
			continue
		end
		local p = getPlayerRef(run.ownerUserId)
		local pRef: any = p or { UserId = run.ownerUserId }
		if run.state == "StageCleared" and run.stageAdvanceTimer > 0 then
			run.stageAdvanceTimer -= safeDt
			if run.stageAdvanceTimer <= 0 then
				EncounterService.AdvanceStage(pRef)
			end
			continue
		end
		if run.state ~= "Active" then
			continue
		end
		local kingPos = KingService.GetPosition(run.ownerUserId)
		local ctx, ctxRunId = KingService.GetCombatContext(run.ownerUserId)
		if not kingPos or ctx ~= "Encounter" or ctxRunId ~= run.encounterRunId then
			continue
		end
		for _, enemy in pairs(run.enemies) do
			if not enemy.alive or run.state ~= "Active" then
				continue
			end
			if stepBossAbilities(run, enemy, kingPos, safeDt) then
				continue
			end
			local delta = Vector3.new(kingPos.X - enemy.pos.X, 0, kingPos.Z - enemy.pos.Z)
			local dist = delta.Magnitude
			if dist <= enemy.range then
				enemy.attackTimer -= safeDt
				if enemy.attackTimer <= 0 then
					enemy.attackTimer = enemy.attackInterval
					KingService.DamageKing(run.ownerUserId, enemy.damage, "Encounter", run.encounterRunId)
				end
			elseif dist > 0.05 then
				local step = math.min(enemy.moveSpeed * safeDt, dist)
				local ab = run.arenaBounds
				local nextPos = enemy.pos + delta.Unit * step
				enemy.pos = Vector3.new(
					math.clamp(nextPos.X, ab.minX, ab.maxX),
					0.5,
					math.clamp(nextPos.Z, ab.minZ, ab.maxZ)
				)
				if enemy.model and enemy.model.PrimaryPart then
					local halfY = enemy.model.PrimaryPart.Size.Y * 0.5
					enemy.model:PivotTo(CFrame.new(enemy.pos + Vector3.new(0, halfY, 0)))
				end
			end
		end
	end
end

local function stepEncounters(dt: number)
	local clampedDt = math.min(dt, 0.25)
	local snapshot: { EncounterRun } = {}
	for _, r in pairs(activeRunsByUser) do
		table.insert(snapshot, r)
	end
	for _, run in ipairs(snapshot) do
		if activeRunsByUser[run.ownerUserId] ~= run then
			continue
		end
		local p = getPlayerRef(run.ownerUserId)
		if not p then
			-- Owner disconnected: immediate safe cleanup
			releaseRunResources(run, "Cancelled", nil)
			continue
		end
		if not isPlayerSessionValid(p) or not isRunCivStillValid(p, run) then
			releaseRunResources(run, "Cancelled", nil)
			continue
		end

		if run.state == "StageCleared" and run.stageAdvanceTimer > 0 then
			run.stageAdvanceTimer -= clampedDt
			if run.stageAdvanceTimer <= 0 then
				EncounterService.AdvanceStage(p)
			end
			continue
		end

		if run.state ~= "Active" then
			continue
		end

		local kingPos = KingService.GetPosition(run.ownerUserId)
		local ctx, ctxRunId = KingService.GetCombatContext(run.ownerUserId)
		if not kingPos or ctx ~= "Encounter" or ctxRunId ~= run.encounterRunId then
			continue
		end

		for _, enemy in pairs(run.enemies) do
			if not enemy.alive or run.state ~= "Active" then
				continue
			end
			if stepBossAbilities(run, enemy, kingPos, clampedDt) then
				continue
			end
			local delta = Vector3.new(kingPos.X - enemy.pos.X, 0, kingPos.Z - enemy.pos.Z)
			local dist = delta.Magnitude
			if dist <= enemy.range then
				enemy.attackTimer -= clampedDt
				if enemy.attackTimer <= 0 then
					enemy.attackTimer = enemy.attackInterval
					KingService.DamageKing(run.ownerUserId, enemy.damage, "Encounter", run.encounterRunId)
				end
			elseif dist > 0.05 then
				local step = math.min(enemy.moveSpeed * clampedDt, dist)
				local ab = run.arenaBounds
				local nextPos = enemy.pos + delta.Unit * step
				enemy.pos = Vector3.new(
					math.clamp(nextPos.X, ab.minX, ab.maxX),
					0.5,
					math.clamp(nextPos.Z, ab.minZ, ab.maxZ)
				)
				if enemy.model and enemy.model.PrimaryPart then
					local halfY = enemy.model.PrimaryPart.Size.Y * 0.5
					enemy.model:PivotTo(CFrame.new(enemy.pos + Vector3.new(0, halfY, 0)))
				end
			end
		end
	end
end

function EncounterService.Start(onStateChanged: (Player) -> ())
	onStateChangedCallback = onStateChanged
	KingService.SetEncounterCombatHooks({
		findNearestTarget = EncounterService.FindNearestEnemy,
		damageTarget = function(player: Player, runId: string, enemyId: string, dmg: number)
			return EncounterService.DamageEnemy(player, runId, enemyId, dmg, nil)
		end,
		applyAreaDamage = EncounterService.ApplyAreaDamage,
		onKingDied = EncounterService.HandleKingDeath,
	})
	if not loopStarted then
		loopStarted = true
		RunService.Heartbeat:Connect(stepEncounters)
	end
end

function EncounterService.GetSummary(player: Player)
	local run = activeRunsByUser[player.UserId]
	local available: { [string]: any } = {}
	for eid, def in pairs(EncounterCatalog.ENCOUNTERS) do
		local ok, reason, cdRem = EncounterService.CheckEligibility(player, eid)
		available[eid] = {
			id = def.id,
			kind = def.kind,
			displayName = def.displayName,
			eligible = ok,
			reason = reason,
			cooldownRemaining = cdRem,
			totalStages = #(def.stages or {}),
			minAge = def.requirements and def.requirements.minAge or 1,
			minMerge = def.requirements and def.requirements.minMerge or 0,
		}
	end

	local activeSummary: any = nil
	if run then
		local def = EncounterCatalog.ENCOUNTERS[run.encounterId]
		local stageDef = def and def.stages and def.stages[run.stageIndex]
		local aliveCount = 0
		local bossInfo: any = nil
		for _, e in pairs(run.enemies) do
			if e.alive and e.stageIndex == run.stageIndex then
				aliveCount += 1
				if e.isBoss then
					bossInfo = {
						id = e.id,
						name = e.name,
						hp = e.hp,
						maxHp = e.maxHp,
						enraged = e.enraged == true,
						telegraphActive = e.activeTelegraph ~= nil,
						telegraphRemaining = if e.activeTelegraph then math.round(e.activeTelegraph.remaining * 10) / 10 else 0,
					}
				end
			end
		end
		activeSummary = {
			encounterRunId = run.encounterRunId,
			encounterId = run.encounterId,
			displayName = def and def.displayName or run.encounterId,
			kind = run.kind,
			state = run.state,
			stageIndex = run.stageIndex,
			totalStages = run.totalStages,
			stageName = stageDef and stageDef.name or ("Aşama " .. tostring(run.stageIndex)),
			aliveEnemies = aliveCount,
			canAdvanceStage = (run.state == "StageCleared" and run.stageIndex < run.totalStages and not (def and def.autoAdvanceStages)),
			boss = bossInfo,
			lastReward = run.lastRewardSummary,
		}
	end

	return {
		active = activeSummary,
		available = available,
		occupiedSlots = EncounterService.GetOccupiedSlotCount(),
		maxSlots = getMaxSlots(),
		lastOutcome = lastOutcomeByUser[player.UserId],
	}
end

return EncounterService
