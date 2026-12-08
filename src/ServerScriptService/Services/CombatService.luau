-- ServerScriptService/Services/CombatService.luau
-- Server-authoritative PvE combat coordinator facade (R2.1 modularization).
-- Owns the single authoritative shared mutable combat state table and the single RunService.Heartbeat loop.
-- Delegates domain logic to Combat/* sub-modules without altering public API, formulas, timers, or execution order.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ContentCatalog = require(Shared:WaitForChild("ContentCatalog"))
local UnitCommands = require(Shared:WaitForChild("UnitCommands"))
local PlotService = require(script.Parent.PlotService)
local EconomyService = require(script.Parent.EconomyService)
local BuildingService = require(script.Parent.BuildingService)
local RNGService = require(script.Parent.RNGService)
local NavigationService = require(script.Parent.NavigationService)
local ResourceService = require(script.Parent.ResourceService)
local ModifierService = require(script.Parent.ModifierService)

local CombatFolder = script.Parent.Combat
local AttackResolver = require(CombatFolder.AttackResolver)
local EnemyAI = require(CombatFolder.EnemyAI)
local GuardManager = require(CombatFolder.GuardManager)
local SoldierCombat = require(CombatFolder.SoldierCombat)
local TowerCombat = require(CombatFolder.TowerCombat)

local CombatService = {}

export type AttackerContext = {
	kind: string, -- "Soldier" | "King" | "Tower"
	userId: number?,
	unitId: string?,
	pos: Vector3?,
}

-- Single authoritative mutable state table owned exclusively by CombatService (R2.1 invariant).
-- Sub-modules operate on this table via narrow ctx injection and hold zero duplicate mutable registries.
local state = {
	playerSoldiers = {} :: { [number]: { any } },
	mobs = {} :: { [string]: any },
	campHpByUser = {} :: { [number]: number },
	campConqueredByUser = {} :: { [number]: boolean },
	campAttackTimerByUser = {} :: { [number]: number },
	towerCooldowns = {} :: { [string]: number },
	towerTargets = {} :: { [string]: { mobId: string, spawnGen: number } },
	frozenUsers = {} :: { [number]: boolean? },
	campThreatScanTimer = 0,
	nextSoldierSeq = 0,
	dismissSoldierDedupRings = {} :: { [number]: { map: { [string]: boolean }, queue: { string } } },
	callbacks = {
		onStateChanged = nil :: ((Player) -> ())?,
		damageKing = nil :: ((number, number, string?) -> ())?,
		getKingPos = nil :: ((number) -> Vector3?)?,
		onTowerShot = nil :: ((Vector3, Vector3) -> ())?,
		onMobKilled = nil :: ((Player, { id: string, defId: string }, AttackerContext?) -> ())?,
		sessionValidator = nil :: ((number) -> boolean)?,
		civRunIdProvider = nil :: ((Player) -> string?)?,
		worldBossCombatHooks = nil :: {
			getAliveBoss: (string) -> ({ id: string, pos: Vector3, spawnGen: number, model: Model? }?),
			damageBoss: (Player, string, number?, number, Vector3) -> (boolean, string?, any?),
		}?,
	},
	perf = {
		stepTotalSec = 0,
		stepCount = 0,
		targetScans = 0,
	},
	loopStarted = false,
}

local function makePart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		(part :: any)[k] = v
	end
	return part
end

local function isOwnerSessionValid(owner: any): boolean
	local uid = if type(owner) == "table" or typeof(owner) == "Instance" then owner.UserId else nil
	if type(uid) ~= "number" then
		return false
	end
	if state.frozenUsers[uid] then
		return false
	end
	if state.callbacks.sessionValidator then
		return state.callbacks.sessionValidator(uid)
	end
	return true
end

local ctx: any
local areaDamageDeps = {
	mobs = state.mobs,
	isOwnerSessionValid = isOwnerSessionValid,
	isInsideAnyPlot = ResourceService.IsInsideAnyPlot,
	damageMob = function(attackerPlayer: Player, mobId: string, amount: number, attackerCtx: any?): (boolean, string?, boolean)
		return EnemyAI.DamageMob(ctx, attackerPlayer, mobId, amount, attackerCtx)
	end,
	hasRangedLineOfSight = AttackResolver.HasRangedLineOfSight,
}

local selectAreaHooks = {
	isInsideAnyPlot = ResourceService.IsInsideAnyPlot,
	hasRangedLineOfSight = AttackResolver.HasRangedLineOfSight,
}

ctx = {
	shared = {
		Config = Config,
		ContentCatalog = ContentCatalog,
		UnitCommands = UnitCommands,
	},
	services = {
		PlotService = PlotService,
		EconomyService = EconomyService,
		BuildingService = BuildingService,
		RNGService = RNGService,
		NavigationService = NavigationService,
		ResourceService = ResourceService,
		ModifierService = ModifierService,
	},
	state = state,
	attackResolver = AttackResolver,
	guardManager = GuardManager,
	helpers = {
		makePart = makePart,
		isOwnerSessionValid = isOwnerSessionValid,
		assignSoldierPath = function(s: any, goalPos: Vector3): boolean
			return SoldierCombat.AssignSoldierPath(ctx, s, goalPos)
		end,
		damageMob = function(attackerPlayer: Player, mobId: string, amount: number, attackerCtx: AttackerContext?): (boolean, string?, boolean)
			return EnemyAI.DamageMob(ctx, attackerPlayer, mobId, amount, attackerCtx)
		end,
		applyAreaDamage = function(
			attackerPlayer: Player,
			primaryMobId: string,
			expectedPrimaryGen: number?,
			primaryDamage: number,
			splashRadius: number,
			maxTargets: number,
			secondaryMult: number,
			attackerCtx: AttackerContext?
		): (boolean, string?, { targetsHit: number, kills: number, totalDamage: number, hitIds: { string }, primaryKilled: boolean }?)
			return AttackResolver.ApplyAreaDamage(
				areaDamageDeps,
				attackerPlayer,
				primaryMobId,
				expectedPrimaryGen,
				primaryDamage,
				splashRadius,
				maxTargets,
				secondaryMult,
				attackerCtx
			)
		end,
	},
}

-- Callbacks, performance metrics & session freeze controls
function CombatService.SetWorldBossCombatHooks(hooks: {
	getAliveBoss: (string) -> ({ id: string, pos: Vector3, spawnGen: number, model: Model? }?),
	damageBoss: (Player, string, number?, number, Vector3) -> (boolean, string?, any?),
}?)
	state.callbacks.worldBossCombatHooks = hooks
end

function CombatService.SetSessionValidator(fn: ((number) -> boolean)?)
	state.callbacks.sessionValidator = fn
end

function CombatService.SetCivRunIdProvider(fn: ((Player) -> string?)?)
	state.callbacks.civRunIdProvider = fn
end

function CombatService.SetOnMobKilled(fn: ((Player, { id: string, defId: string }, AttackerContext?) -> ())?)
	state.callbacks.onMobKilled = fn
end

function CombatService.ResetPerfMetrics()
	state.perf.stepTotalSec = 0
	state.perf.stepCount = 0
	state.perf.targetScans = 0
end

function CombatService.GetPerfMetrics(): { totalMs: number, avgStepMs: number, steps: number, targetScans: number, activeTowers: number, activeMobs: number }
	local avg = if state.perf.stepCount > 0 then (state.perf.stepTotalSec / state.perf.stepCount) * 1000 else 0
	local activeMobs = 0
	for _, m in pairs(state.mobs) do
		if m.alive then
			activeMobs += 1
		end
	end
	return {
		totalMs = math.floor(state.perf.stepTotalSec * 100000) / 100,
		avgStepMs = math.floor(avg * 1000) / 1000,
		steps = state.perf.stepCount,
		targetScans = state.perf.targetScans,
		activeTowers = #BuildingService.GetAllActiveDefenses(),
		activeMobs = activeMobs,
	}
end

function CombatService.SetPlayerFrozen(player: Player, frozen: boolean)
	state.frozenUsers[player.UserId] = if frozen then true else nil
end

-- World enemy initialization & mob management (delegated to EnemyAI)
function CombatService.Init()
	EnemyAI.InitWorldEnemies(ctx)
end

function CombatService.SpawnManagedMob(mobId: string, defId: string, spawnPos: Vector3, customHp: number?): boolean
	return EnemyAI.SpawnManagedMob(ctx, mobId, defId, spawnPos, customHp)
end

function CombatService.RemoveManagedMob(mobId: string)
	EnemyAI.RemoveManagedMob(ctx, mobId)
end

function CombatService.IsMobAlive(mobId: string): boolean
	return EnemyAI.IsMobAlive(ctx, mobId)
end

function CombatService.SpawnTestMob(mobId: string, defId: string, spawnPos: Vector3, customHp: number?): boolean
	return EnemyAI.SpawnTestMob(ctx, mobId, defId, spawnPos, customHp)
end

function CombatService.RemoveTestMob(mobId: string)
	EnemyAI.RemoveTestMob(ctx, mobId)
end

function CombatService.GetMobInfo(mobId: string)
	return EnemyAI.GetMobInfo(ctx, mobId)
end

function CombatService.DamageMob(attackerPlayer: Player, mobId: string, amount: number, attackerCtx: AttackerContext?): (boolean, string?, boolean)
	return EnemyAI.DamageMob(ctx, attackerPlayer, mobId, amount, attackerCtx)
end

function CombatService.FindNearestAliveMob(pos: Vector3, maxRange: number): (string?, number?)
	return EnemyAI.FindNearestAliveMob(ctx, pos, maxRange)
end

-- Attack resolution, LoS & deterministic AoE (delegated to AttackResolver)
function CombatService.HasRangedLineOfSight(
	fromPos: Vector3,
	toPos: Vector3,
	targetModel: Model?,
	sourceModel: Model?,
	fromHeightOffset: number?
): boolean
	return AttackResolver.HasRangedLineOfSight(fromPos, toPos, targetModel, sourceModel, fromHeightOffset)
end

function CombatService.SelectAreaSecondaryTargets(
	primaryId: string,
	centerPos: Vector3,
	primaryModel: Model?,
	candidateMap: { [string]: any },
	splashRadius: number,
	maxTargets: number,
	excludeSafePlots: boolean?
): { { mob: any, spawnGen: number, dist: number, id: string } }
	return AttackResolver.SelectAreaSecondaryTargets(
		primaryId,
		centerPos,
		primaryModel,
		candidateMap,
		splashRadius,
		maxTargets,
		excludeSafePlots,
		selectAreaHooks
	)
end

function CombatService.ApplyAreaDamage(
	attackerPlayer: Player,
	primaryMobId: string,
	expectedPrimaryGen: number?,
	primaryDamage: number,
	splashRadius: number,
	maxTargets: number,
	secondaryMult: number,
	attackerCtx: AttackerContext?
): (boolean, string?, { targetsHit: number, kills: number, totalDamage: number, hitIds: { string }, primaryKilled: boolean }?)
	return AttackResolver.ApplyAreaDamage(
		areaDamageDeps,
		attackerPlayer,
		primaryMobId,
		expectedPrimaryGen,
		primaryDamage,
		splashRadius,
		maxTargets,
		secondaryMult,
		attackerCtx
	)
end

-- Single unified Heartbeat step (exact baseline phase order preserved)
local function stepCombat(dt: number)
	local perfT0 = os.clock()
	local dirtyPlayers: { [number]: Player } = {}

	-- 1. Soldiers (WorldBoss F02/F07, Guard patrol/chase/return, Mob & EnemyCamp combat)
	SoldierCombat.StepAllSoldiers(ctx, dt, dirtyPlayers)

	-- 2. Open-world mobs (respawn, target validation, aggro/CampRaider scan, attack/movement)
	EnemyAI.StepMobs(ctx, dt, dirtyPlayers)

	-- 3. Centralized camp threat evaluator (throttled every SCAN_INTERVAL)
	EnemyAI.StepCampThreats(ctx, dt, dirtyPlayers)

	-- 4. Centralized defense towers (ArcherTower & MageTower)
	TowerCombat.StepTowers(ctx, dt)

	-- 5. Flush state notifications to affected owners
	if state.callbacks.onStateChanged then
		for _, p in pairs(dirtyPlayers) do
			state.callbacks.onStateChanged(p)
		end
	end

	-- 6. Performance metrics accumulation
	state.perf.stepTotalSec += (os.clock() - perfT0)
	state.perf.stepCount += 1
end

function CombatService.Start(
	onStateChanged: (Player) -> (),
	onDamageKing: ((number, number, string?) -> ())?,
	onGetKingPos: ((number) -> Vector3?)?,
	onTowerShot: ((Vector3, Vector3) -> ())?
)
	state.callbacks.onStateChanged = onStateChanged
	state.callbacks.damageKing = onDamageKing
	state.callbacks.getKingPos = onGetKingPos
	state.callbacks.onTowerShot = onTowerShot
	if not state.loopStarted then
		state.loopStarted = true
		RunService.Heartbeat:Connect(stepCombat)
	end
end

-- Defense tower state cleanup (delegated to TowerCombat)
function CombatService.ClearTowerState(defenseId: any)
	TowerCombat.ClearTowerState(ctx, defenseId)
end

-- Camp & Territory guards (delegated to GuardManager)
function CombatService.GetCampGuardCount(player: Player, campId: string): number
	return GuardManager.GetCampGuardCount(ctx, player, campId)
end

function CombatService.GetCampGuardSummary(player: Player, campId: string)
	return GuardManager.GetCampGuardSummary(ctx, player, campId)
end

function CombatService.AssignSoldierToCamp(player: Player, soldierId: any, campId: any, allowPending: boolean?): (boolean, string?)
	return GuardManager.AssignSoldierToCamp(ctx, player, soldierId, campId, allowPending)
end

function CombatService.UnassignSoldierFromCamp(player: Player, soldierId: any): (boolean, string?)
	return GuardManager.UnassignSoldierFromCamp(ctx, player, soldierId)
end

function CombatService.CampAdjustGuard(player: Player, campId: any, delta: any): (boolean, string?, any?)
	return GuardManager.CampAdjustGuard(ctx, player, campId, delta)
end

function CombatService.AssignSoldiersToCamp(player: Player, soldierIds: any, campId: any): (boolean, string?, number)
	return GuardManager.AssignSoldiersToCamp(ctx, player, soldierIds, campId)
end

function CombatService.RefreshCampGuards(player: Player, campId: string)
	GuardManager.RefreshCampGuards(ctx, player, campId)
end

function CombatService.GetAssignedTerritoryGuardCount(userId: number, territoryId: string, centerPos: Vector3?, maxRadius: number?): number
	return GuardManager.GetAssignedTerritoryGuardCount(ctx, userId, territoryId, centerPos, maxRadius)
end

function CombatService.AssignSoldierToTerritory(
	player: Player,
	soldierId: any,
	territoryId: string,
	centerPos: Vector3,
	guardRadius: number?
): (boolean, string?)
	return GuardManager.AssignSoldierToTerritory(ctx, player, soldierId, territoryId, centerPos, guardRadius)
end

function CombatService.UnassignSoldierFromTerritory(player: Player, soldierId: any): (boolean, string?)
	return GuardManager.UnassignSoldierFromTerritory(ctx, player, soldierId)
end

function CombatService.ClearTerritoryGuardsForPlayer(playerOrUserId: any, territoryId: string?)
	GuardManager.ClearTerritoryGuardsForPlayer(ctx, playerOrUserId, territoryId)
end

function CombatService.PickUnassignedSoldierForTerritory(player: Player): string?
	return GuardManager.PickUnassignedSoldierForTerritory(ctx, player)
end

-- Player lifecycle & soldier combat/commands (delegated to SoldierCombat)
function CombatService.RefreshSoldierStats(player: Player)
	SoldierCombat.RefreshSoldierStats(ctx, player)
end

function CombatService.InitPlayer(player: Player, savedCombat: any?)
	SoldierCombat.InitPlayer(ctx, player, savedCombat)
end

function CombatService.Serialize(player: Player)
	return SoldierCombat.Serialize(ctx, player)
end

function CombatService.CleanupPlayer(player: Player)
	SoldierCombat.CleanupPlayerSoldiers(ctx, player)
	TowerCombat.ClearPlayerTowers(ctx, player)
	EnemyAI.ClearPlayerTargets(ctx, player.UserId)
end

function CombatService.GetLivingSoldierCountByType(player: Player, unitType: string): number
	return SoldierCombat.GetLivingSoldierCountByType(ctx, player, unitType)
end

function CombatService.GetSummary(player: Player)
	return SoldierCombat.GetSummary(ctx, player)
end

function CombatService.TrainSoldier(player: Player, unitType: any?, variantId: any?): (boolean, string?)
	return SoldierCombat.TrainSoldier(ctx, player, unitType, variantId)
end

function CombatService.IssueSquadCommand(player: Player, squadId: any, commandType: string, payload: any?): (boolean, string?, number)
	return SoldierCombat.IssueSquadCommand(ctx, player, squadId, commandType, payload)
end

function CombatService.IssueCommand(
	player: Player,
	soldierId: any,
	commandType: string,
	payload: any?,
	source: string?
): (boolean, string?)
	return SoldierCombat.IssueCommand(ctx, player, soldierId, commandType, payload, source)
end

function CombatService.AttackCamp(player: Player): (boolean, string?)
	return SoldierCombat.AttackCamp(ctx, player)
end

function CombatService.GetLivingSoldiersInRadius(centerPos: Vector3, radius: number): { [number]: { string } }
	return SoldierCombat.GetLivingSoldiersInRadius(ctx, centerPos, radius)
end

function CombatService.SendSoldiersToPoint(player: Player, targetPos: Vector3, soldierIds: { string }?): (boolean, string?, number)
	return SoldierCombat.SendSoldiersToPoint(ctx, player, targetPos, soldierIds)
end

function CombatService.CommandSoldiersAttackWorldBoss(player: Player, bossId: string, soldierIds: { string }?): (boolean, string?, number)
	return SoldierCombat.CommandSoldiersAttackWorldBoss(ctx, player, bossId, soldierIds)
end

function CombatService.DismissSoldier(
	player: Player,
	soldierId: any,
	requestId: any?,
	expectedSourceCivId: any?
): (boolean, string?, any?)
	return SoldierCombat.DismissSoldier(ctx, player, soldierId, requestId, expectedSourceCivId)
end

function CombatService.GetValidatedDuelSoldierSnapshot(
	player: Player,
	soldierIds: { any },
	maxCount: number
): (boolean, string?, { any }?)
	return SoldierCombat.GetValidatedDuelSoldierSnapshot(ctx, player, soldierIds, maxCount)
end

function CombatService.SetSoldierPosForTest(player: Player, soldierId: string, pos: Vector3): boolean
	return SoldierCombat.SetSoldierPosForTest(ctx, player, soldierId, pos)
end

function CombatService.KillSoldierForTest(player: Player, soldierId: string): boolean
	return SoldierCombat.KillSoldierForTest(ctx, player, soldierId)
end

function CombatService.GetLivingSoldiersForPlayer(userId: number): { { id: string, pos: Vector3, hp: number, maxHp: number, damage: number, range: number, attackInterval: number, splashRadius: number, maxTargets: number, secondaryDamageMultiplier: number, unitType: string, model: Model } }
	return SoldierCombat.GetLivingSoldiersForPlayer(ctx, userId)
end

function CombatService.DamageSoldierFromWorldBoss(userId: number, soldierId: string, damage: number): boolean
	return SoldierCombat.DamageSoldierFromWorldBoss(ctx, userId, soldierId, damage)
end

return CombatService
