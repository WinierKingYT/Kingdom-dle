-- ServerScriptService/Services/CombatService.luau
-- Server-authoritative PvE combat: soldiers, camp guards (W4), multi-target open-world mobs & bandit camp

local Players = game:GetService("Players")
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

local CombatService = {}

type SoldierRecord = {
	id: string,
	persistentId: string,
	unitType: string, -- "Infantry" | "Cavalry" | "Archer" | "Mage"
	soldierVariantId: string?, -- G5.3 / M2.2 / M3.2 RNG collection variant for baseType
	effectiveStats: { maxHp: number, damage: number, moveSpeed: number, range: number, attackInterval: number, splashRadius: number, maxTargets: number, secondaryDamageMultiplier: number },
	squadId: number,
	ownerUserId: number,
	hp: number,
	maxHp: number,
	damage: number,
	range: number,
	moveSpeed: number,
	attackInterval: number,
	splashRadius: number,
	maxTargets: number,
	secondaryDamageMultiplier: number,
	state: string, -- "Idle" | "Marching" | "Fighting" | "MovingToPoint" | "ReturningHome" | "Holding" | "MovingToGuard" | "Guarding" | "GuardChasing" | "GuardReturning"
	targetId: string?, -- "EnemyCamp" or mob id e.g. "Slime_1"
	targetGen: number?,
	activeOrder: string,
	orderSource: string,
	autoEnabled: boolean,
	assignedGuardCampId: string?,
	assignedTerritoryId: string?, -- G8.1 mutually exclusive with assignedGuardCampId
	territoryCenterPos: Vector3?,
	guardPosition: Vector3?,
	guardRadius: number,
	maxChaseDistance: number,
	guardScanTimer: number,
	repathTimer: number,
	lastTargetPos: Vector3?,
	unreachableRetryTimer: number,
	moveTargetPos: Vector3?,
	path: { Vector3 }?,
	pathIndex: number,
	pathNavVersion: number,
	attackTimer: number,
	pos: Vector3,
	homePos: Vector3,
	model: Model,
}

type MobRecord = {
	id: string,
	defId: string,
	name: string,
	hp: number,
	maxHp: number,
	damage: number,
	range: number,
	aggroRange: number,
	leashRange: number,
	moveSpeed: number,
	attackInterval: number,
	respawnTime: number,
	reward: { Wood: number, Stone: number, Food: number, Shards: number },
	spawnPos: Vector3,
	pos: Vector3,
	alive: boolean,
	spawnGen: number,
	respawnTimer: number,
	attackTimer: number,
	scanTimer: number,
	repathTimer: number,
	unreachableRetryTimer: number,
	currentTargetKind: string?, -- "King" | "Soldier" | "Camp"
	currentTargetUserId: number?,
	currentTargetUnitId: string?,
	currentTargetCampId: string?,
	provokedChase: boolean?, -- M3.1 Section 7: Allows mob to retaliate up to leashRange when struck from beyond aggroRange
	canThreatenCamps: boolean,
	manualRespawnOnly: boolean?, -- G8.1 TerritoryGuard respawns only via TerritoryService
	regionId: string?,
	campThreatRange: number,
	lastTargetPos: Vector3?,
	returningHome: boolean,
	path: { Vector3 }?,
	pathIndex: number,
	pathNavVersion: number,
	model: Model,
	hpLabel: TextLabel,
}

local playerSoldiers: { [number]: { SoldierRecord } } = {}
local mobs: { [string]: MobRecord } = {}
local campHpByUser: { [number]: number } = {}
local campConqueredByUser: { [number]: boolean } = {}
local campAttackTimerByUser: { [number]: number } = {}
local towerCooldowns: { [string]: number } = {}
local towerTargets: { [string]: { mobId: string, spawnGen: number } } = {}
local frozenUsers: { [number]: boolean } = {}
local campThreatScanTimer = 0
local nextSoldierSeq = 0
local onStateChangedCallback: ((Player) -> ())? = nil
local damageKingCallback: ((number, number, string?) -> ())? = nil
local getKingPosCallback: ((number) -> Vector3?)? = nil
local onTowerShotCallback: ((Vector3, Vector3) -> ())? = nil
local onMobKilledCallback: ((Player, { id: string, defId: string }, AttackerContext?) -> ())? = nil
local sessionValidator: ((number) -> boolean)? = nil
local civRunIdProvider: ((Player) -> string?)? = nil
local dismissSoldierDedupRings: { [number]: { map: { [string]: boolean }, queue: { string } } } = {}
local MAX_DISMISS_SOLDIER_DEDUP = 64
local worldBossCombatHooks: {
	getAliveBoss: (string) -> ({ id: string, pos: Vector3, spawnGen: number, model: Model? }?),
	damageBoss: (Player, string, number?, number, Vector3) -> (boolean, string?, any?),
}? = nil
local loopStarted = false

local WORLD_BOSS_TARGET_PREFIX = "WorldBoss:"

local function parseWorldBossTargetId(targetId: string?): string?
	if type(targetId) == "string" and string.sub(targetId, 1, #WORLD_BOSS_TARGET_PREFIX) == WORLD_BOSS_TARGET_PREFIX then
		local bossId = string.sub(targetId, #WORLD_BOSS_TARGET_PREFIX + 1)
		if bossId ~= "" then
			return bossId
		end
	end
	return nil
end

function CombatService.SetWorldBossCombatHooks(hooks: {
	getAliveBoss: (string) -> ({ id: string, pos: Vector3, spawnGen: number, model: Model? }?),
	damageBoss: (Player, string, number?, number, Vector3) -> (boolean, string?, any?),
}?)
	worldBossCombatHooks = hooks
end

function CombatService.SetSessionValidator(fn: ((number) -> boolean)?)
	sessionValidator = fn
end

function CombatService.SetCivRunIdProvider(fn: ((Player) -> string?)?)
	civRunIdProvider = fn
end

local function isDuplicateSoldierDismiss(userId: number, key: string): boolean
	local rec = dismissSoldierDedupRings[userId]
	return rec ~= nil and rec.map[key] == true
end

local function recordSoldierDismiss(userId: number, key: string)
	local rec = dismissSoldierDedupRings[userId]
	if not rec then
		rec = { map = {}, queue = {} }
		dismissSoldierDedupRings[userId] = rec
	end
	if not rec.map[key] then
		rec.map[key] = true
		table.insert(rec.queue, key)
		while #rec.queue > MAX_DISMISS_SOLDIER_DEDUP do
			local oldest = table.remove(rec.queue, 1)
			if oldest then
				rec.map[oldest] = nil
			end
		end
	end
end

function CombatService.SetOnMobKilled(fn: ((Player, { id: string, defId: string }, AttackerContext?) -> ())?)
	onMobKilledCallback = fn
end

local function isValidPositiveNumber(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge and n > 0
end

local function isOwnerSessionValid(owner: any): boolean
	local uid = if type(owner) == "table" or typeof(owner) == "Instance" then owner.UserId else nil
	if type(uid) ~= "number" then
		return false
	end
	if frozenUsers[uid] then
		return false
	end
	if sessionValidator then
		return sessionValidator(uid)
	end
	return true
end

local perfStepTotalSec = 0
local perfStepCount = 0
local perfTargetScans = 0

local GUARD_RING_OFFSETS = {
	{ -2, -1 }, { 2, -1 }, { -2, 2 }, { 2, 2 },
	{ 0, -2 }, { 1, 2 }, { -2, 0 }, { 2, 1 },
}

function CombatService.ResetPerfMetrics()
	perfStepTotalSec = 0
	perfStepCount = 0
	perfTargetScans = 0
end

function CombatService.GetPerfMetrics(): { totalMs: number, avgStepMs: number, steps: number, targetScans: number, activeTowers: number, activeMobs: number }
	local avg = if perfStepCount > 0 then (perfStepTotalSec / perfStepCount) * 1000 else 0
	local activeMobs = 0
	for _, m in pairs(mobs) do
		if m.alive then activeMobs += 1 end
	end
	return {
		totalMs = math.floor(perfStepTotalSec * 100000) / 100,
		avgStepMs = math.floor(avg * 1000) / 1000,
		steps = perfStepCount,
		targetScans = perfTargetScans,
		activeTowers = #BuildingService.GetAllActiveDefenses(),
		activeMobs = activeMobs,
	}
end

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

local function getMobsFolder(): Folder?
	local worldFolder = workspace:FindFirstChild("World")
	if not worldFolder then
		return nil
	end
	local mobsFolder = worldFolder:FindFirstChild("Mobs")
	if not mobsFolder then
		mobsFolder = Instance.new("Folder")
		mobsFolder.Name = "Mobs"
		mobsFolder.Parent = worldFolder
	end
	return mobsFolder :: Folder
end

local function spawnMobRecord(mobId: string, defId: string, customPos: Vector3?): MobRecord?
	local sDef = Config.ENEMIES[defId]
	local mobsFolder = getMobsFolder()
	if not sDef or not mobsFolder then
		return nil
	end

	-- Remove any existing mob with same ID cleanly
	if mobs[mobId] then
		if mobs[mobId].model then
			mobs[mobId].model:Destroy()
		end
		mobs[mobId] = nil
	end

	local rawSpawn = customPos or sDef.spawnPos
	local spawnPos = NavigationService.FindNearestWalkable(rawSpawn, 3) or rawSpawn

	local mModel = Instance.new("Model")
	mModel.Name = mobId
	mModel:SetAttribute("MobId", mobId)

	local bodyColor = if sDef.enemyRole == "CampRaider"
		then Color3.fromRGB(168, 62, 54)
		elseif defId == "ForestSlime" then Color3.fromRGB(52, 168, 72)
		elseif defId == "QuarrySlime" then Color3.fromRGB(116, 134, 152)
		else Color3.fromRGB(76, 212, 88)

	local body = makePart({
		Name = "SlimeBody",
		Size = Vector3.new(3.2, 2.4, 3.2),
		Position = spawnPos + Vector3.new(0, 1.2, 0),
		Color = bodyColor,
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.15,
		Parent = mModel,
	})

	local mbb = Instance.new("BillboardGui")
	mbb.Size = UDim2.fromOffset(145, 26)
	mbb.StudsOffset = Vector3.new(0, 3.0, 0)
	mbb.AlwaysOnTop = true
	mbb.MaxDistance = 260
	mbb.Parent = body

	local mlbl = Instance.new("TextLabel")
	mlbl.Size = UDim2.fromScale(1, 1)
	mlbl.BackgroundColor3 = Color3.fromRGB(28, 72, 34)
	mlbl.BackgroundTransparency = 0.2
	mlbl.TextColor3 = Color3.fromRGB(235, 255, 235)
	mlbl.Font = Enum.Font.GothamBold
	mlbl.TextSize = 12
	mlbl.Text = string.format("%s · %d/%d", sDef.name, sDef.maxHp, sDef.maxHp)
	mlbl.Parent = mbb
	local mc = Instance.new("UICorner")
	mc.CornerRadius = UDim.new(0, 6)
	mc.Parent = mlbl

	mModel.PrimaryPart = body
	mModel.Parent = mobsFolder

	local rec: MobRecord = {
		id = mobId,
		defId = sDef.id,
		name = sDef.name,
		hp = sDef.maxHp,
		maxHp = sDef.maxHp,
		damage = sDef.damage,
		range = sDef.range,
		aggroRange = sDef.aggroRange,
		leashRange = sDef.leashRange,
		moveSpeed = sDef.moveSpeed,
		attackInterval = sDef.attackInterval,
		respawnTime = sDef.respawnTime,
		reward = sDef.reward,
		spawnPos = spawnPos,
		pos = spawnPos,
		alive = true,
		spawnGen = 1,
		respawnTimer = 0,
		attackTimer = 0,
		scanTimer = 0,
		repathTimer = 0,
		unreachableRetryTimer = 0,
		currentTargetKind = nil,
		currentTargetUserId = nil,
		currentTargetUnitId = nil,
		currentTargetCampId = nil,
		canThreatenCamps = sDef.canThreatenCamps == true,
		manualRespawnOnly = sDef.manualRespawnOnly == true,
		regionId = sDef.regionId,
		campThreatRange = sDef.campThreatRange or 36,
		lastTargetPos = nil,
		returningHome = false,
		path = nil,
		pathIndex = 1,
		pathNavVersion = 0,
		model = mModel,
		hpLabel = mlbl,
	}
	mobs[mobId] = rec
	return rec
end

function CombatService.Init()
	local worldFolder = workspace:FindFirstChild("World")
	if not worldFolder then
		return
	end
	local existing = worldFolder:FindFirstChild("EnemyCamp")
	if existing then
		existing:Destroy()
	end

	local camp = Instance.new("Model")
	camp.Name = "EnemyCamp"
	local pos = Config.ENEMY_CAMP.POSITION

	local tent = makePart({
		Name = "BanditTent",
		Size = Vector3.new(9, 5.5, 9),
		Position = pos + Vector3.new(0, 2.75, 0),
		Color = Color3.fromRGB(162, 42, 42),
		Material = Enum.Material.SmoothPlastic,
		Parent = camp,
	})

	makePart({
		Name = "Tower",
		Size = Vector3.new(3.5, 9, 3.5),
		Position = pos + Vector3.new(-6, 4.5, -5),
		Color = Color3.fromRGB(96, 68, 48),
		Material = Enum.Material.SmoothPlastic,
		Parent = camp,
	})

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(170, 34)
	billboard.StudsOffset = Vector3.new(0, 6.5, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 320
	billboard.Parent = tent

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(96, 22, 22)
	lbl.BackgroundTransparency = 0.15
	lbl.TextColor3 = Color3.fromRGB(255, 236, 236)
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 14
	lbl.Text = "Haydut Kampı (PvE)"
	lbl.Parent = billboard
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 8)
	c.Parent = lbl

	camp.PrimaryPart = tent
	camp.Parent = worldFolder

	-- Spawn repeatable open-world mobs from Config.ENEMIES (G2 + W4)
	local existingMobs = worldFolder:FindFirstChild("Mobs")
	if existingMobs then existingMobs:Destroy() end
	local mobsFolder = Instance.new("Folder")
	mobsFolder.Name = "Mobs"
	mobsFolder.Parent = worldFolder

	mobs = {}
	for defId in pairs(Config.ENEMIES) do
		spawnMobRecord(defId .. "_1", defId, nil)
	end
end

-- Studio/test helper for deterministic PvE mob placement without breaking production spawns
function CombatService.SpawnManagedMob(mobId: string, defId: string, spawnPos: Vector3, customHp: number?): boolean
	local rec = spawnMobRecord(mobId, defId, spawnPos)
	if not rec then
		return false
	end
	rec.manualRespawnOnly = true
	if type(customHp) == "number" and customHp > 0 then
		rec.hp = customHp
		rec.maxHp = customHp
		rec.hpLabel.Text = string.format("%s · %d/%d", rec.name, rec.hp, rec.maxHp)
	end
	return true
end

function CombatService.RemoveManagedMob(mobId: string)
	local mob = mobs[mobId]
	if mob then
		mob.alive = false
		if mob.model then
			mob.model:Destroy()
		end
		mobs[mobId] = nil
	end
end

function CombatService.IsMobAlive(mobId: string): boolean
	local mob = mobs[mobId]
	return mob ~= nil and mob.alive == true
end

function CombatService.SpawnTestMob(mobId: string, defId: string, spawnPos: Vector3, customHp: number?): boolean
	local rec = spawnMobRecord(mobId, defId, spawnPos)
	if not rec then
		return false
	end
	if type(customHp) == "number" and customHp > 0 then
		rec.hp = customHp
		rec.maxHp = customHp
		rec.hpLabel.Text = string.format("%s · %d/%d", rec.name, rec.hp, rec.maxHp)
	end
	return true
end

function CombatService.RemoveTestMob(mobId: string)
	local mob = mobs[mobId]
	if mob then
		if mob.model then
			mob.model:Destroy()
		end
		mobs[mobId] = nil
	end
end

function CombatService.GetMobInfo(mobId: string)
	local mob = mobs[mobId]
	if not mob then
		return nil
	end
	return {
		id = mob.id,
		alive = mob.alive,
		hp = mob.hp,
		maxHp = mob.maxHp,
		pos = mob.pos,
		spawnPos = mob.spawnPos,
		spawnGen = mob.spawnGen,
	}
end

function CombatService.SetPlayerFrozen(player: Player, frozen: boolean)
	frozenUsers[player.UserId] = if frozen then true else nil
end

-- G5.1 / G5.3 / M2.2 / M3.1: Recompute living soldiers' effective stats preserving each soldier's variant bonus (never heals, never double-stacks)
function CombatService.RefreshSoldierStats(player: Player)
	for _, s in ipairs(playerSoldiers[player.UserId] or {}) do
		local stats = ModifierService.GetSoldierEffectiveStats(player, s.unitType, s.soldierVariantId)
		s.damage = stats.damage
		s.maxHp = stats.maxHp
		s.moveSpeed = stats.moveSpeed
		s.range = stats.range
		s.attackInterval = stats.attackInterval
		s.splashRadius = stats.splashRadius or 0
		s.maxTargets = stats.maxTargets or 1
		s.secondaryDamageMultiplier = stats.secondaryDamageMultiplier or 0
		s.effectiveStats = stats
		-- Never heal on stat refresh / King swap / Skill upgrade (G5.3 Section 9 / M2.2 / M3.2)
		s.hp = math.min(s.hp, s.maxHp)
	end
end

export type AttackerContext = {
	kind: string, -- "Soldier" | "King" | "Tower"
	userId: number?,
	unitId: string?,
	pos: Vector3?,
}

function CombatService.DamageMob(attackerPlayer: Player, mobId: string, amount: number, attackerCtx: AttackerContext?): (boolean, string?, boolean)
	if not isOwnerSessionValid(attackerPlayer) then
		return false, "Geçersiz veya kilitli oyuncu oturumu", false
	end
	if type(mobId) ~= "string" then
		return false, "Geçersiz hedef kimliği", false
	end
	local mob = mobs[mobId]
	if not mob or not mob.alive then
		return false, "Hedef ölü veya geçersiz", false
	end
	if ResourceService.IsInsideAnyPlot(mob.pos) then
		return false, "Güvenli köy sınırındaki hedefe hasar verilemez", false
	end
	if not isValidPositiveNumber(amount) then
		return false, "Geçersiz hasar", false
	end

	mob.hp = math.max(0, mob.hp - amount)
	local killed = false
	if mob.hp <= 0 then
		-- Atomic single death reward transition (G2-T08 / W4-T09 / M3.1 Section 6)
		mob.alive = false
		mob.path = nil
		mob.returningHome = false
		mob.provokedChase = false
		mob.currentTargetKind = nil
		mob.currentTargetUserId = nil
		mob.currentTargetUnitId = nil
		mob.currentTargetCampId = nil
		mob.respawnTimer = mob.respawnTime
		mob.hpLabel.Text = mob.name .. " (Yeniden doğuyor...)"
		mob.model:PivotTo(CFrame.new(mob.spawnPos + Vector3.new(0, -30, 0)))
		EconomyService.AddResources(attackerPlayer, mob.reward.Wood, mob.reward.Stone, mob.reward.Food)
		if mob.reward.Shards and mob.reward.Shards > 0 then
			RNGService.AddShards(attackerPlayer, mob.reward.Shards)
		end
		local eDef = Config.ENEMIES[mob.defId]
		if eDef and eDef.equipDropTable and math.random() <= (eDef.equipDropChance or 0) then
			RNGService.GrantMobLoot(attackerPlayer, eDef.equipDropTable)
		end
		killed = true
		if onMobKilledCallback then
			onMobKilledCallback(attackerPlayer, { id = mob.id, defId = mob.defId }, attackerCtx)
		end
		if onStateChangedCallback then
			onStateChangedCallback(attackerPlayer)
		end
	else
		mob.hpLabel.Text = string.format("%s · %d/%d", mob.name, mob.hp, mob.maxHp)
		-- M3.1 Section 7: Controlled retaliation against out-of-aggro-range mobile attackers (fixed towers kept separate; safe-plot & leash strictly respected)
		if attackerCtx and (attackerCtx.kind == "Soldier" or attackerCtx.kind == "King")
			and type(attackerCtx.userId) == "number"
			and typeof(attackerCtx.pos) == "Vector3"
			and (mob.currentTargetKind == nil or mob.currentTargetKind == "Camp")
			and not ResourceService.IsInsideAnyPlot(attackerCtx.pos)
			and (attackerCtx.pos - mob.spawnPos).Magnitude <= mob.leashRange
		then
			mob.currentTargetKind = attackerCtx.kind
			mob.currentTargetUserId = attackerCtx.userId
			mob.currentTargetUnitId = attackerCtx.unitId
			mob.currentTargetCampId = nil
			mob.provokedChase = true
			mob.returningHome = false
			mob.unreachableRetryTimer = 0
		end
	end
	return true, nil, killed
end

function CombatService.FindNearestAliveMob(pos: Vector3, maxRange: number): (string?, number?)
	local bestId: string? = nil
	local bestDist = maxRange
	for id, mob in pairs(mobs) do
		if mob.alive and not ResourceService.IsInsideAnyPlot(mob.pos) then
			local d = (mob.pos - pos).Magnitude
			if d <= bestDist then
				bestDist = d
				bestId = id
			end
		end
	end
	return bestId, if bestId then bestDist else nil
end

local function computeGuardPost(camp: BuildingService.CampRecord, slotIndex: number): Vector3
	local cx, cz = NavigationService.WorldToNav(camp.worldPos)
	local validPosts: { Vector3 } = {}
	for _, off in ipairs(GUARD_RING_OFFSETS) do
		local nx, nz = cx + off[1], cz + off[2]
		if NavigationService.IsWalkableNav(nx, nz) then
			local wp = NavigationService.NavToWorld(nx, nz, 0.5)
			if not ResourceService.IsInsideAnyPlot(wp) then
				table.insert(validPosts, wp)
			end
		end
	end
	if #validPosts > 0 then
		local idx = ((math.max(1, slotIndex) - 1) % #validPosts) + 1
		return validPosts[idx]
	end
	return NavigationService.FindNearestWalkable(camp.dropoffPos, 3) or camp.dropoffPos
end

local function spawnSoldierModel(ownerUserId: number, soldierId: string, pos: Vector3, armorColor: Color3, unitType: string?): Model
	local worldFolder = workspace:FindFirstChild("World")
	local folder = worldFolder and worldFolder:FindFirstChild("Soldiers")
	if worldFolder and not folder then
		folder = Instance.new("Folder")
		folder.Name = "Soldiers"
		folder.Parent = worldFolder
	end

	local model = Instance.new("Model")
	model.Name = soldierId
	model:SetAttribute("OwnerUserId", ownerUserId)
	model:SetAttribute("UnitType", unitType or "Infantry")

	local isCavalry = (unitType == "Cavalry")
	local isArcher = (unitType == "Archer")
	local isMage = (unitType == "Mage")
	local body = makePart({
		Name = "Armor",
		Size = if isCavalry then Vector3.new(2.4, 2.2, 4.2) elseif (isArcher or isMage) then Vector3.new(1.7, 2.5, 1.3) else Vector3.new(2.0, 2.6, 1.5),
		Position = pos + Vector3.new(0, if isCavalry then 1.4 else 1.3, 0),
		Color = if isCavalry then Color3.fromRGB(122, 82, 48) else armorColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	if isCavalry then
		makePart({
			Name = "Rider",
			Size = Vector3.new(1.8, 2.2, 1.6),
			Position = body.Position + Vector3.new(0, 2.0, 0),
			Color = armorColor,
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})
	elseif isArcher then
		makePart({
			Name = "Bow",
			Size = Vector3.new(0.35, 2.2, 0.55),
			Position = body.Position + Vector3.new(1.0, 0.2, -0.35),
			Color = Color3.fromRGB(154, 102, 52),
			Material = Enum.Material.Wood,
			Parent = model,
		})
	elseif isMage then
		makePart({
			Name = "Staff",
			Size = Vector3.new(0.3, 3.0, 0.3),
			Position = body.Position + Vector3.new(1.0, 0.4, -0.3),
			Color = Color3.fromRGB(98, 66, 134),
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})
		makePart({
			Name = "StaffOrb",
			Size = Vector3.new(0.65, 0.65, 0.65),
			Position = body.Position + Vector3.new(1.0, 2.0, -0.3),
			Color = Color3.fromRGB(182, 126, 255),
			Material = Enum.Material.Neon,
			Parent = model,
		})
	end

	makePart({
		Name = "Helmet",
		Size = Vector3.new(1.4, 1.4, 1.4),
		Position = body.Position + Vector3.new(0, if isCavalry then 3.6 else 2.0, 0),
		Color = if isCavalry then Color3.fromRGB(238, 206, 108) else Color3.fromRGB(178, 186, 198),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	model.PrimaryPart = body
	model.Parent = folder or workspace
	return model
end

local function assignSoldierPath(s: SoldierRecord, goalPos: Vector3): boolean
	local path, ok = NavigationService.ComputePath(s.pos, goalPos)
	if ok and path then
		local last = path[#path]
		local exactGoal = Vector3.new(goalPos.X, 0.5, goalPos.Z)
		if NavigationService.IsWalkableWorldPos(exactGoal) and (not last or (exactGoal - last).Magnitude > 0.5) then
			table.insert(path, exactGoal)
		end
		s.path = path
		s.pathIndex = 1
		s.pathNavVersion = NavigationService.GetVersion()
		return true
	end
	s.path = nil
	s.pathIndex = 1
	return false
end

local function stepSoldierMove(s: SoldierRecord, goalPos: Vector3, dt: number): (boolean, boolean)
	local curVer = NavigationService.GetVersion()
	if not s.path then
		if not assignSoldierPath(s, goalPos) then
			return false, true
		end
	elseif s.pathNavVersion ~= curVer then
		if NavigationService.IsPathBlocked(s.path, s.pathIndex) then
			if not assignSoldierPath(s, goalPos) then
				return false, true
			end
		else
			s.pathNavVersion = curVer
		end
	end
	local newPos, nextIdx, dir, arrived = NavigationService.FollowPath(s.pos, s.path :: { Vector3 }, s.pathIndex, s.moveSpeed, dt)
	s.pos = newPos
	s.pathIndex = nextIdx
	local bob = math.abs(math.sin(os.clock() * 11)) * 0.25
	local p = s.pos + Vector3.new(0, 1.3 + bob, 0)
	if dir.Magnitude > 0.05 then
		s.model:PivotTo(CFrame.lookAt(p, p + Vector3.new(dir.X, 0, dir.Z)))
	else
		s.model:PivotTo(CFrame.new(p))
	end
	return arrived, false
end

local function assignMobPath(mob: MobRecord, goalPos: Vector3): boolean
	-- W4.1: Avoid safe home village plots directly during A* pathfinding & throttle retries on failure
	local path, ok = NavigationService.ComputePath(mob.pos, goalPos, true)
	if ok and path then
		local last = path[#path]
		local exactGoal = Vector3.new(goalPos.X, 0.5, goalPos.Z)
		if NavigationService.IsWalkableWorldPos(exactGoal) and not ResourceService.IsInsideAnyPlot(exactGoal) and (not last or (exactGoal - last).Magnitude > 0.5) then
			table.insert(path, exactGoal)
		end
		mob.path = path
		mob.pathIndex = 1
		mob.pathNavVersion = NavigationService.GetVersion()
		mob.unreachableRetryTimer = 0
		return true
	end
	mob.path = nil
	mob.pathIndex = 1
	mob.unreachableRetryTimer = Config.CAMP_GUARD.UNREACHABLE_RETRY_INTERVAL
	return false
end

local function stepMobMove(mob: MobRecord, goalPos: Vector3, dt: number): (boolean, boolean)
	local curVer = NavigationService.GetVersion()
	if not mob.path then
		if mob.unreachableRetryTimer > 0 then
			return false, true
		end
		if not assignMobPath(mob, goalPos) then
			return false, true
		end
	elseif mob.pathNavVersion ~= curVer then
		if NavigationService.IsPathBlocked(mob.path, mob.pathIndex) then
			mob.path = nil
			if mob.unreachableRetryTimer > 0 or not assignMobPath(mob, goalPos) then
				return false, true
			end
		else
			mob.pathNavVersion = curVer
		end
	end
	local newPos, nextIdx, _, arrived = NavigationService.FollowPath(mob.pos, mob.path :: { Vector3 }, mob.pathIndex, mob.moveSpeed, dt)
	-- Mobs must NEVER enter home village safe plots (W4 Section 8 / W4.1 Section 4)
	if ResourceService.IsInsideAnyPlot(newPos) then
		mob.path = nil
		mob.unreachableRetryTimer = Config.CAMP_GUARD.UNREACHABLE_RETRY_INTERVAL
		return false, true
	end
	mob.pos = newPos
	mob.pathIndex = nextIdx
	mob.model:PivotTo(CFrame.new(mob.pos + Vector3.new(0, 1.2, 0)))
	return arrived, false
end

-- M2.1 / M3.1 Explicit Ranged & AoE Line-of-Sight rule (bounded Roblox Raycast, zero projectile physics):
-- BLOCKS LoS: solid village buildings (Keep, House, Barracks, Stable, ArcheryRange, MageAcademy), solid world Camps & Defenses,
-- and any solid physical wall/obstacle (CanCollide == true, Transparency < 0.85, top Y > 1.0).
-- IGNORES: friendly/hostile NPCs (World.Soldiers, World.Workers, World.Kings, World.Mobs), Player characters,
-- the target model, the optional sourceModel (so a tower NEVER blocks its own shots — M3.1 Section 7),
-- ground/floors, and natural resource scatter (SharedResources, Plots/*/Resources).
local function buildRangedLosExcludeList(targetModel: Model?, sourceModel: Model?): { Instance }
	local exclude: { Instance } = {}
	local worldFolder = workspace:FindFirstChild("World")
	if worldFolder then
		for _, fname in ipairs({ "Soldiers", "Workers", "Kings", "Mobs", "SharedResources" }) do
			local f = worldFolder:FindFirstChild(fname)
			if f then
				table.insert(exclude, f)
			end
		end
		local baseplate = worldFolder:FindFirstChild("Baseplate")
		if baseplate then
			table.insert(exclude, baseplate)
		end
		local plotsFolder = worldFolder:FindFirstChild("Plots")
		if plotsFolder then
			for _, plotModel in ipairs(plotsFolder:GetChildren()) do
				local resFolder = plotModel:FindFirstChild("Resources")
				if resFolder then
					table.insert(exclude, resFolder)
				end
				local floorPart = plotModel:FindFirstChild("Floor") or plotModel:FindFirstChild("PlotFloor")
				if floorPart then
					table.insert(exclude, floorPart)
				end
			end
		end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	if targetModel then
		table.insert(exclude, targetModel)
	end
	if sourceModel then
		table.insert(exclude, sourceModel)
	end
	return exclude
end

function CombatService.HasRangedLineOfSight(
	fromPos: Vector3,
	toPos: Vector3,
	targetModel: Model?,
	sourceModel: Model?,
	fromHeightOffset: number?
): boolean
	local hOff = if type(fromHeightOffset) == "number" then fromHeightOffset else 2.2
	local origin = Vector3.new(fromPos.X, math.max(fromPos.Y, 0.5) + hOff, fromPos.Z)
	local dest = Vector3.new(toPos.X, math.max(toPos.Y, 0.5) + 1.8, toPos.Z)
	local dir = dest - origin
	if dir.Magnitude < 0.5 then
		return true
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = buildRangedLosExcludeList(targetModel, sourceModel)
	params.RespectCanCollide = true
	params.IgnoreWater = true
	local hit = workspace:Raycast(origin, dir, params)
	if not hit then
		return true
	end
	if hit.Instance:IsA("BasePart") then
		if hit.Instance.Transparency >= 0.85 or (hit.Instance.Position.Y + hit.Instance.Size.Y * 0.5) <= 1.0 then
			return true
		end
	end
	return false
end

-- Shared deterministic AoE secondary target selector (reused by Mage, MageTower, King AreaStrike & EncounterService — M3.1 / G6.0)
function CombatService.SelectAreaSecondaryTargets(
	primaryId: string,
	centerPos: Vector3,
	primaryModel: Model?,
	candidateMap: { [string]: any },
	splashRadius: number,
	maxTargets: number,
	excludeSafePlots: boolean?
): { { mob: any, spawnGen: number, dist: number, id: string } }
	local selected: { { mob: any, spawnGen: number, dist: number, id: string } } = {}
	local targetCap = math.max(1, math.floor(tonumber(maxTargets) or 1))
	if not isValidPositiveNumber(splashRadius) or targetCap <= 1 then
		return selected
	end
	local seen: { [string]: boolean } = { [primaryId] = true }
	for id, m in pairs(candidateMap) do
		if not seen[id] and m.alive and (not excludeSafePlots or not ResourceService.IsInsideAnyPlot(m.pos)) then
			local dist = (m.pos - centerPos).Magnitude
			if dist <= splashRadius and CombatService.HasRangedLineOfSight(centerPos, m.pos, m.model, primaryModel, 1.8) then
				seen[id] = true
				table.insert(selected, { mob = m, spawnGen = m.spawnGen or 1, dist = dist, id = id })
			end
		end
	end
	table.sort(selected, function(a, b)
		if math.abs(a.dist - b.dist) > 1e-4 then
			return a.dist < b.dist
		end
		return a.id < b.id
	end)
	return selected
end

-- M3.1 Shared Server-Authoritative AoE Splash Damage (reused by Mage, MageTower & King AreaStrike — zero per-attack Heartbeats/tasks)
-- Policy: Primary takes full primaryDamage; eligible PvE mobs within splashRadius with clear LoS from impact point take
-- round(primaryDamage * secondaryMult) up to maxTargets total (primary included). Deterministic tie-break: distance asc, id asc.
-- Targets behind solid obstacles, inside safe plots, dead, mismatched spawnGen, friendly units, players & structures are excluded.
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
	if not isOwnerSessionValid(attackerPlayer) then
		return false, "Geçersiz veya kilitli oyuncu oturumu", nil
	end
	if type(primaryMobId) ~= "string" then
		return false, "Geçersiz ana hedef", nil
	end
	if not isValidPositiveNumber(primaryDamage) then
		return false, "Geçersiz hasar değeri", nil
	end
	local primaryMob = mobs[primaryMobId]
	if not primaryMob or not primaryMob.alive then
		return false, "Ana hedef ölü veya geçersiz", nil
	end
	if expectedPrimaryGen ~= nil and primaryMob.spawnGen ~= expectedPrimaryGen then
		return false, "Eski spawnGeneration hedefi reddedildi", nil
	end
	if ResourceService.IsInsideAnyPlot(primaryMob.pos) then
		return false, "Güvenli köy sınırındaki hedefe alan hasarı verilemez", nil
	end

	local centerPos = primaryMob.pos
	local primaryModel = primaryMob.model
	local targetCap = math.max(1, math.floor(tonumber(maxTargets) or 1))
	local validSplash = isValidPositiveNumber(splashRadius) and isValidPositiveNumber(secondaryMult)
	local secDmg = if validSplash then math.max(1, math.round(primaryDamage * secondaryMult)) else 0
	local priDmg = math.max(1, math.round(primaryDamage))

	-- Collect & deterministically sort eligible secondary PvE mobs BEFORE applying damage (prevents double-hit & dead-pos drift)
	local selectedSecondary = if validSplash and targetCap > 1
		then CombatService.SelectAreaSecondaryTargets(primaryMob.id, centerPos, primaryModel, mobs, splashRadius, targetCap, true)
		else {}

	local hitIds: { string } = {}
	local kills = 0
	local totalDamage = 0
	local primaryKilled = false

	-- 1. Primary target (full damage)
	local okPri, priErr, kPri = CombatService.DamageMob(attackerPlayer, primaryMob.id, priDmg, attackerCtx)
	if not okPri then
		return false, priErr, nil
	end
	table.insert(hitIds, primaryMob.id)
	totalDamage += priDmg
	if kPri then
		kills += 1
		primaryKilled = true
	end

	-- 2. Up to (maxTargets - 1) secondary targets (reduced splash damage, verified alive + spawnGen)
	local maxSecondary = math.min(#selectedSecondary, targetCap - 1)
	for i = 1, maxSecondary do
		local entry = selectedSecondary[i]
		if entry.mob.alive and entry.mob.spawnGen == entry.spawnGen and not ResourceService.IsInsideAnyPlot(entry.mob.pos) then
			local okSec, _, kSec = CombatService.DamageMob(attackerPlayer, entry.id, secDmg, attackerCtx)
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

local function isRangedSoldier(s: SoldierRecord): boolean
	return s.range > 10
end

local function faceSoldierToward(s: SoldierRecord, targetPos: Vector3)
	local p = s.pos + Vector3.new(0, 1.3, 0)
	local flat = Vector3.new(targetPos.X - s.pos.X, 0, targetPos.Z - s.pos.Z)
	if flat.Magnitude > 0.05 then
		s.model:PivotTo(CFrame.lookAt(p, p + flat))
	end
end

local function findGuardThreatAtPos(anchorPos: Vector3, guardRadius: number, soldierPos: Vector3?, soldierRange: number?): MobRecord?
	perfTargetScans += 1
	local bestMob: MobRecord? = nil
	local bestDist = math.huge
	local effectiveRadius = math.max(guardRadius, soldierRange or 0)
	for _, mob in pairs(mobs) do
		if mob.alive and not ResourceService.IsInsideAnyPlot(mob.pos) then
			local dAnchor = (mob.pos - anchorPos).Magnitude
			local dSol = if soldierPos then (mob.pos - soldierPos).Magnitude else math.huge
			if dAnchor <= effectiveRadius or (soldierRange and dSol <= soldierRange) then
				if dAnchor < bestDist then
					bestDist = dAnchor
					bestMob = mob
				end
			end
		end
	end
	return bestMob
end

local function findGuardThreat(camp: BuildingService.CampRecord, guardRadius: number, soldierPos: Vector3?, soldierRange: number?): MobRecord?
	return findGuardThreatAtPos(camp.worldPos, guardRadius, soldierPos, soldierRange)
end

local function transitionGuardReturn(s: SoldierRecord)
	s.targetId = nil
	s.targetGen = nil
	s.path = nil
	s.lastTargetPos = nil
	s.repathTimer = 0
	s.unreachableRetryTimer = 0
	if s.guardPosition then
		s.state = "GuardReturning"
	else
		s.state = "Idle"
	end
end

local function stepCombat(dt: number)
	local perfT0 = os.clock()
	local campPos = Config.ENEMY_CAMP.POSITION
	local cg = Config.CAMP_GUARD

	local dirtyPlayers: { [number]: Player } = {}

	for userId, list in pairs(playerSoldiers) do
		if frozenUsers[userId] then
			continue
		end
		local player = Players:GetPlayerByUserId(userId)
		-- Support both real Players and isolated Studio test mock owners
		local ownerRef: any = player or { UserId = userId }
		if #list == 0 then
			continue
		end

		local dirty = false
		local anyFighting = false

		for i = #list, 1, -1 do
			local s = list[i]
			local guardCamp = if s.assignedGuardCampId then BuildingService.GetCamp(s.assignedGuardCampId) else nil
			local guardAnchorPos: Vector3? = if guardCamp and not guardCamp.pendingPlacement
				then guardCamp.worldPos
				elseif s.assignedTerritoryId then s.territoryCenterPos
				else nil

			-- Camp lifecycle check for auto-enabled guards (W4 Section 12)
			if s.assignedGuardCampId and s.autoEnabled then
				if not guardCamp then
					-- Camp removed: safely unassign to Idle
					s.assignedGuardCampId = nil
					s.guardPosition = nil
					s.targetId = nil
					s.targetGen = nil
					s.path = nil
					s.state = "Idle"
					dirty = true
					continue
				elseif guardCamp.pendingPlacement then
					-- Unplaced pending camp must NEVER run guard combat/movement (W4-T16)
					if s.state ~= "Idle" then
						s.targetId = nil
						s.targetGen = nil
						s.path = nil
						s.state = "Idle"
						dirty = true
					end
					continue
				end
			end

			if s.state == "MovingToGuard" then
				if not s.guardPosition then
					s.state = "Idle"
					dirty = true
					continue
				end
				if s.unreachableRetryTimer > 0 then
					s.unreachableRetryTimer -= dt
					continue
				end
				local arrived, blocked = stepSoldierMove(s, s.guardPosition, dt)
				if blocked then
					s.path = nil
					s.unreachableRetryTimer = cg.UNREACHABLE_RETRY_INTERVAL
				elseif arrived then
					s.path = nil
					s.state = "Guarding"
					s.guardScanTimer = 0
					dirty = true
				end
			elseif s.state == "Guarding" then
				if not s.autoEnabled or not guardAnchorPos then
					continue
				end
				s.guardScanTimer -= dt
				if s.guardScanTimer <= 0 then
					s.guardScanTimer = cg.SCAN_INTERVAL
					local threat = findGuardThreatAtPos(guardAnchorPos, s.guardRadius, s.pos, s.range)
					if threat then
						s.targetId = threat.id
						s.targetGen = threat.spawnGen
						s.path = nil
						s.lastTargetPos = nil
						s.repathTimer = 0
						s.unreachableRetryTimer = 0
						s.state = "GuardChasing"
						dirty = true
					end
				end
			elseif s.state == "GuardChasing" then
				if not s.autoEnabled or not guardAnchorPos then
					transitionGuardReturn(s)
					dirty = true
					continue
				end
				local mobTarget = s.targetId and mobs[s.targetId] or nil
				local effLeash = math.max(s.maxChaseDistance, s.range + 12)
				local mobValid = mobTarget ~= nil
					and mobTarget.alive
					and mobTarget.spawnGen == s.targetGen
					and not ResourceService.IsInsideAnyPlot(mobTarget.pos)
					and (mobTarget.pos - guardAnchorPos).Magnitude <= effLeash
					and (s.pos - guardAnchorPos).Magnitude <= effLeash

				if not mobValid or not mobTarget then
					transitionGuardReturn(s)
					dirty = true
					continue
				end

				local distToMob = (mobTarget.pos - s.pos).Magnitude
				local canShoot = distToMob <= s.range and (not isRangedSoldier(s) or CombatService.HasRangedLineOfSight(s.pos, mobTarget.pos, mobTarget.model))
				if canShoot then
					s.path = nil
					s.state = "Fighting"
					s.attackTimer = math.min(s.attackTimer, 0.2)
					faceSoldierToward(s, mobTarget.pos)
					dirty = true
				else
					s.repathTimer -= dt
					if s.unreachableRetryTimer > 0 then
						s.unreachableRetryTimer -= dt
						continue
					end
					local needRepath = (s.path == nil)
						or (s.repathTimer <= 0 and (s.lastTargetPos == nil or (mobTarget.pos - s.lastTargetPos).Magnitude >= cg.REPATH_MOVE_THRESHOLD))
					if needRepath then
						s.repathTimer = cg.REPATH_INTERVAL
						s.lastTargetPos = mobTarget.pos
						if not assignSoldierPath(s, mobTarget.pos) then
							s.unreachableRetryTimer = cg.UNREACHABLE_RETRY_INTERVAL
							continue
						end
					end
					local arrived, blocked = stepSoldierMove(s, mobTarget.pos, dt)
					if blocked then
						s.path = nil
						s.unreachableRetryTimer = cg.UNREACHABLE_RETRY_INTERVAL
					elseif arrived and (mobTarget.pos - s.pos).Magnitude > s.range then
						s.path = nil
					end
				end
			elseif s.state == "GuardReturning" then
				if not s.guardPosition then
					s.state = "Idle"
					dirty = true
					continue
				end
				if s.unreachableRetryTimer > 0 then
					s.unreachableRetryTimer -= dt
					continue
				end
				local arrived, blocked = stepSoldierMove(s, s.guardPosition, dt)
				if blocked then
					s.path = nil
					s.unreachableRetryTimer = cg.UNREACHABLE_RETRY_INTERVAL
				elseif arrived then
					s.path = nil
					s.state = "Guarding"
					s.guardScanTimer = 0
					dirty = true
				end
			elseif s.state == "Marching" then
				local targetPos = campPos
				local targetModel: Model? = nil
				local bossTargetId = parseWorldBossTargetId(s.targetId)
				local bossTarget: { id: string, pos: Vector3, spawnGen: number, model: Model? }? = nil
				local mobTarget = if not bossTargetId and s.targetId then mobs[s.targetId] else nil
				if bossTargetId then
					bossTarget = worldBossCombatHooks and worldBossCombatHooks.getAliveBoss(bossTargetId) or nil
					if not bossTarget or bossTarget.spawnGen ~= s.targetGen or ResourceService.IsInsideAnyPlot(bossTarget.pos) then
						s.state = "Idle"; s.targetId = nil; s.targetGen = nil; s.path = nil; dirty = true; continue
					end
					targetPos = bossTarget.pos
					targetModel = bossTarget.model
				elseif s.targetId and s.targetId ~= "EnemyCamp" then
					if not mobTarget or not mobTarget.alive or mobTarget.spawnGen ~= s.targetGen or ResourceService.IsInsideAnyPlot(mobTarget.pos) then
						s.state = "Idle"; s.targetId = nil; s.targetGen = nil; s.path = nil; dirty = true; continue
					end
					targetPos = mobTarget.pos
					targetModel = mobTarget.model
				else
					local wf = workspace:FindFirstChild("World")
					targetModel = (wf and wf:FindFirstChild("EnemyCamp")) :: Model?
				end
				local toTarget = targetPos - s.pos
				local engageRange = if bossTarget then (s.range + 1.0) else s.range
				local bossSafePlotBlocked = bossTarget ~= nil and ResourceService.IsInsideAnyPlot(s.pos)
				local canEngage = not bossSafePlotBlocked
					and toTarget.Magnitude <= engageRange
					and (not isRangedSoldier(s) or CombatService.HasRangedLineOfSight(s.pos, targetPos, targetModel, s.model))
				if canEngage then
					s.path = nil
					s.state = "Fighting"
					s.attackTimer = math.min(s.attackTimer, 0.2)
					faceSoldierToward(s, targetPos)
					if not s.targetId or s.targetId == "EnemyCamp" then
						anyFighting = true
					end
				else
					-- Throttled repath for moving mob/WorldBoss targets (W4 Section 10 / G9.2-B)
					if mobTarget or bossTarget then
						s.repathTimer -= dt
						if s.unreachableRetryTimer > 0 then
							s.unreachableRetryTimer -= dt
							continue
						end
						local needRepath = (s.path == nil)
							or (s.repathTimer <= 0 and (s.lastTargetPos == nil or (targetPos - s.lastTargetPos).Magnitude >= cg.REPATH_MOVE_THRESHOLD))
						if needRepath then
							s.repathTimer = cg.REPATH_INTERVAL
							s.lastTargetPos = targetPos
							if not assignSoldierPath(s, targetPos) then
								s.unreachableRetryTimer = cg.UNREACHABLE_RETRY_INTERVAL
								continue
							end
						end
					end
					local arrived, blocked = stepSoldierMove(s, targetPos, dt)
					if blocked then
						if mobTarget or bossTarget then
							s.path = nil
							s.unreachableRetryTimer = cg.UNREACHABLE_RETRY_INTERVAL
						else
							s.state = "Idle"
							s.path = nil
							dirty = true
						end
					elseif arrived and (targetPos - s.pos).Magnitude > engageRange then
						s.path = nil
					end
				end
			elseif s.state == "Fighting" then
				local bossTargetId = parseWorldBossTargetId(s.targetId)
				if bossTargetId then
					-- G9.2-B F02/F07: Unified WorldBoss soldier attack inside CombatService (single attackTimer, LoS, no normal mob loot)
					local bossTarget = worldBossCombatHooks and worldBossCombatHooks.getAliveBoss(bossTargetId) or nil
					if not bossTarget or bossTarget.spawnGen ~= s.targetGen or ResourceService.IsInsideAnyPlot(bossTarget.pos) then
						s.state = "Idle"; s.targetId = nil; s.targetGen = nil; s.path = nil; dirty = true; continue
					end
					if ResourceService.IsInsideAnyPlot(s.pos) or (bossTarget.pos - s.pos).Magnitude > s.range + 1.5 then
						s.path = nil
						s.repathTimer = 0
						s.state = "Marching"
						continue
					end
					s.attackTimer -= dt
					if s.attackTimer <= 0 then
						if ResourceService.IsInsideAnyPlot(s.pos) or (bossTarget.pos - s.pos).Magnitude > s.range + 1.0 then
							s.path = nil
							s.repathTimer = 0
							s.state = "Marching"
							continue
						end
						if isRangedSoldier(s) and not CombatService.HasRangedLineOfSight(s.pos, bossTarget.pos, bossTarget.model, s.model) then
							s.path = nil
							s.repathTimer = 0
							s.state = "Marching"
							continue
						end
						s.attackTimer = s.attackInterval
						faceSoldierToward(s, bossTarget.pos)
						local okHit, _, hitInfo = (worldBossCombatHooks :: any).damageBoss(ownerRef, bossTarget.id, s.targetGen, s.damage, s.pos)
						if okHit then
							if isRangedSoldier(s) and onTowerShotCallback then
								onTowerShotCallback(s.pos + Vector3.new(0, 2.2, 0), bossTarget.pos + Vector3.new(0, 2.5, 0))
							end
							if type(hitInfo) == "table" and hitInfo.killed then
								s.state = "Idle"; s.targetId = nil; s.targetGen = nil; s.path = nil
							end
						end
						dirty = true
					end
					continue
				end
				local mobTarget = s.targetId and mobs[s.targetId] or nil
				if s.targetId and s.targetId ~= "EnemyCamp" then
					local isGuardAuto = (s.autoEnabled and guardAnchorPos ~= nil)
					local effLeash = math.max(s.maxChaseDistance, s.range + 12)
					local leashBroken = false
					if isGuardAuto and guardAnchorPos and mobTarget then
						if (mobTarget.pos - guardAnchorPos).Magnitude > effLeash
							or (s.pos - guardAnchorPos).Magnitude > effLeash
							or ResourceService.IsInsideAnyPlot(mobTarget.pos)
						then
							leashBroken = true
						end
					end
					if not mobTarget or not mobTarget.alive or mobTarget.spawnGen ~= s.targetGen or ResourceService.IsInsideAnyPlot(mobTarget.pos) or leashBroken then
						if isGuardAuto then
							transitionGuardReturn(s)
						else
							s.state = "Idle"; s.targetId = nil; s.targetGen = nil; s.path = nil
						end
						dirty = true
						continue
					end
					if (mobTarget.pos - s.pos).Magnitude > s.range + 1.5 then
						s.path = nil
						s.repathTimer = 0
						s.state = if isGuardAuto then "GuardChasing" else "Marching"
						continue
					end
					s.attackTimer -= dt
					if s.attackTimer <= 0 then
						-- Server-authoritative range, safe-plot & Line-of-Sight verification right before applying damage (M2.1 Section 10)
						if (mobTarget.pos - s.pos).Magnitude > s.range + 1.0 or ResourceService.IsInsideAnyPlot(mobTarget.pos) then
							s.path = nil
							s.repathTimer = 0
							s.state = if isGuardAuto then "GuardChasing" else "Marching"
							continue
						end
						if isRangedSoldier(s) and not CombatService.HasRangedLineOfSight(s.pos, mobTarget.pos, mobTarget.model) then
							s.path = nil
							s.repathTimer = 0
							s.state = if isGuardAuto then "GuardChasing" else "Marching"
							continue
						end
						s.attackTimer = s.attackInterval
						faceSoldierToward(s, mobTarget.pos)
						local atkCtx: AttackerContext = {
							kind = "Soldier",
							userId = userId,
							unitId = s.id,
							pos = s.pos,
						}
						local okHit: boolean
						if s.splashRadius > 0 and s.maxTargets > 1 and s.secondaryDamageMultiplier > 0 then
							okHit = CombatService.ApplyAreaDamage(
								ownerRef,
								mobTarget.id,
								s.targetGen,
								s.damage,
								s.splashRadius,
								s.maxTargets,
								s.secondaryDamageMultiplier,
								atkCtx
							)
						else
							okHit = CombatService.DamageMob(ownerRef, mobTarget.id, s.damage, atkCtx)
						end
						if okHit and isRangedSoldier(s) and onTowerShotCallback then
							onTowerShotCallback(s.pos + Vector3.new(0, 2.2, 0), mobTarget.pos + Vector3.new(0, 1.5, 0))
						end
						dirty = true
					end
				else
					local wf = workspace:FindFirstChild("World")
					local campModel = (wf and wf:FindFirstChild("EnemyCamp")) :: Model?
					if (campPos - s.pos).Magnitude > s.range + 1.5 then
						s.path = nil
						s.state = "Marching"
						continue
					end
					anyFighting = true
					s.attackTimer -= dt
					if s.attackTimer <= 0 then
						if isRangedSoldier(s) and not CombatService.HasRangedLineOfSight(s.pos, campPos, campModel) then
							s.path = nil
							s.state = "Marching"
							continue
						end
						s.attackTimer = s.attackInterval
						faceSoldierToward(s, campPos)
						campHpByUser[userId] = math.max(0, (campHpByUser[userId] or Config.ENEMY_CAMP.MAX_HP) - s.damage)
						if isRangedSoldier(s) and onTowerShotCallback then
							onTowerShotCallback(s.pos + Vector3.new(0, 2.2, 0), campPos + Vector3.new(0, 2.5, 0))
						end
						dirty = true
					end
				end
			elseif s.state == "MovingToPoint" and s.moveTargetPos then
				local arrived, blocked = stepSoldierMove(s, s.moveTargetPos, dt)
				if arrived or blocked then
					s.moveTargetPos = nil
					s.path = nil
					s.state = "Idle"
					dirty = true
				end
			elseif s.state == "ReturningHome" then
				local arrived, blocked = stepSoldierMove(s, s.homePos, dt)
				if arrived or blocked then
					s.path = nil
					s.state = "Idle"
					dirty = true
				end
			end
		end

		-- Camp retaliation ONLY against soldiers fighting EnemyCamp (G2.1)
		if anyFighting and (campHpByUser[userId] or 0) > 0 then
			campAttackTimerByUser[userId] = (campAttackTimerByUser[userId] or Config.ENEMY_CAMP.ATTACK_INTERVAL) - dt
			if campAttackTimerByUser[userId] <= 0 then
				campAttackTimerByUser[userId] = Config.ENEMY_CAMP.ATTACK_INTERVAL
				for i, s in ipairs(list) do
					if s.state == "Fighting" and (s.targetId == nil or s.targetId == "EnemyCamp") then
						s.hp -= Config.ENEMY_CAMP.DAMAGE
						if s.hp <= 0 then
							s.model:Destroy()
							table.remove(list, i)
							dirty = true
						end
						break
					end
				end
			end
		end

		-- Check conquest victory (only reset soldiers targeting EnemyCamp — G2.1)
		if not campConqueredByUser[userId] and (campHpByUser[userId] or Config.ENEMY_CAMP.MAX_HP) <= 0 then
			campConqueredByUser[userId] = true
			local reward = Config.ENEMY_CAMP.REWARD
			EconomyService.AddResources(ownerRef, reward.Wood, reward.Stone, reward.Food)
			RNGService.AddShards(ownerRef, 25)
			for _, s in ipairs(list) do
				if s.targetId == nil or s.targetId == "EnemyCamp" then
					s.state = "Idle"
					s.targetId = nil
					s.path = nil
					s.pos = s.homePos
					s.model:PivotTo(CFrame.new(s.pos + Vector3.new(0, 1.3, 0)))
				end
			end
			dirty = true
		end

		if dirty and player then
			dirtyPlayers[userId] = player
		end
	end

	-- Step open-world repeatable mobs (W4.1: sticky throttled target scan, unreachable retry backoff, safe-plot A* avoidance)
	local MOB_SCAN_INTERVAL = 0.4
	for _, mob in pairs(mobs) do
		if not mob.alive then
			if mob.manualRespawnOnly then
				continue
			end
			mob.respawnTimer -= dt
			if mob.respawnTimer <= 0 then
				mob.alive = true
				mob.spawnGen += 1
				mob.hp = mob.maxHp
				mob.pos = mob.spawnPos
				mob.path = nil
				mob.returningHome = false
				mob.provokedChase = false
				mob.unreachableRetryTimer = 0
				mob.scanTimer = 0
				mob.currentTargetKind = nil
				mob.currentTargetUserId = nil
				mob.currentTargetUnitId = nil
				mob.currentTargetCampId = nil
				mob.hpLabel.Text = string.format("%s · %d/%d", mob.name, mob.hp, mob.maxHp)
				mob.model:PivotTo(CFrame.new(mob.pos + Vector3.new(0, 1.2, 0)))
			end
			continue
		end

		mob.repathTimer -= dt
		if mob.unreachableRetryTimer > 0 then
			mob.unreachableRetryTimer -= dt
		end
		mob.scanTimer -= dt

		-- Resolve sticky current target first; drop immediately if dead, inside safe plot, or out of leash (W4.1 Section 3)
		local bestKind: string? = nil
		local bestUserId: number? = nil
		local bestSoldierRef: SoldierRecord? = nil
		local bestSoldierList: { SoldierRecord }? = nil
		local bestSoldierIdx: number? = nil
		local bestPos: Vector3? = nil

		local retainDist = if mob.provokedChase then mob.leashRange else (mob.aggroRange + 6)
		if mob.currentTargetKind == "King" and mob.currentTargetUserId and getKingPosCallback then
			local kPos = getKingPosCallback(mob.currentTargetUserId)
			if kPos and not ResourceService.IsInsideAnyPlot(kPos)
				and (kPos - mob.spawnPos).Magnitude <= mob.leashRange
				and (kPos - mob.pos).Magnitude <= retainDist
			then
				bestKind = "King"
				bestUserId = mob.currentTargetUserId
				bestPos = kPos
			else
				mob.currentTargetKind = nil
				mob.currentTargetUserId = nil
				mob.provokedChase = false
				mob.path = nil
			end
		elseif mob.currentTargetKind == "Soldier" and mob.currentTargetUserId and mob.currentTargetUnitId then
			local sList = playerSoldiers[mob.currentTargetUserId]
			if sList then
				for idx, s in ipairs(sList) do
					if s.id == mob.currentTargetUnitId and s.hp > 0 then
						if not ResourceService.IsInsideAnyPlot(s.pos)
							and (s.pos - mob.spawnPos).Magnitude <= mob.leashRange
							and (s.pos - mob.pos).Magnitude <= retainDist
						then
							bestKind = "Soldier"
							bestUserId = mob.currentTargetUserId
							bestSoldierRef = s
							bestSoldierList = sList
							bestSoldierIdx = idx
							bestPos = s.pos
						end
						break
					end
				end
			end
			if not bestKind then
				mob.currentTargetKind = nil
				mob.currentTargetUserId = nil
				mob.currentTargetUnitId = nil
				mob.provokedChase = false
				mob.path = nil
			end
		elseif mob.currentTargetKind == "Camp" and mob.currentTargetCampId then
			local camp = BuildingService.GetCamp(mob.currentTargetCampId)
			if camp and not camp.pendingPlacement and (camp.worldPos - mob.spawnPos).Magnitude <= mob.leashRange then
				-- If a live King or Soldier is now in aggroRange, switch from threatening camp to fighting defender
				bestKind = "Camp"
				bestUserId = camp.ownerUserId
				bestPos = camp.dropoffPos
			else
				mob.currentTargetKind = nil
				mob.currentTargetCampId = nil
				mob.path = nil
			end
		end

		-- Only scan candidates when no combat target (or CampRaider checking for defenders) AND scanTimer elapsed (W4.1 / W5)
		if (not bestKind or bestKind == "Camp") and mob.scanTimer <= 0 then
			mob.scanTimer = MOB_SCAN_INTERVAL
			perfTargetScans += 1
			local bestDist = mob.aggroRange
			local foundFighter = false
			if getKingPosCallback then
				for _, p in ipairs(Players:GetPlayers()) do
					local kPos = getKingPosCallback(p.UserId)
					if kPos and not ResourceService.IsInsideAnyPlot(kPos) then
						local d = (kPos - mob.pos).Magnitude
						if d < bestDist and (kPos - mob.spawnPos).Magnitude <= mob.leashRange then
							bestDist = d
							bestKind = "King"
							bestUserId = p.UserId
							bestPos = kPos
							foundFighter = true
						end
					end
				end
			end
			for uid, sList in pairs(playerSoldiers) do
				for idx, s in ipairs(sList) do
					if s.hp > 0 and not ResourceService.IsInsideAnyPlot(s.pos) then
						local d = (s.pos - mob.pos).Magnitude
						if d < bestDist and (s.pos - mob.spawnPos).Magnitude <= mob.leashRange then
							bestDist = d
							bestKind = "Soldier"
							bestUserId = uid
							bestSoldierRef = s
							bestSoldierList = sList
							bestSoldierIdx = idx
							bestPos = s.pos
							foundFighter = true
						end
					end
				end
			end

			if foundFighter then
				mob.currentTargetKind = bestKind
				mob.currentTargetUserId = bestUserId
				mob.currentTargetUnitId = if bestSoldierRef then bestSoldierRef.id else nil
				mob.currentTargetCampId = nil
				mob.unreachableRetryTimer = 0
			elseif not bestKind and mob.canThreatenCamps then
				-- W5: CampRaider targets nearest physically placed open-world camp in its region (capped per camp)
				local maxPerCamp = (Config.CAMP_THREAT and Config.CAMP_THREAT.MAX_RAIDERS_PER_CAMP) or 2
				local bestCampDist = mob.campThreatRange
				local chosenCamp: BuildingService.CampRecord? = nil
				for _, camp in ipairs(BuildingService.GetAllActiveCamps()) do
					if (not mob.regionId or camp.regionId == mob.regionId) then
						local d = (camp.worldPos - mob.pos).Magnitude
						if d <= bestCampDist and (camp.worldPos - mob.spawnPos).Magnitude <= mob.leashRange then
							local assignedCount = 0
							for _, other in pairs(mobs) do
								if other.alive and other.currentTargetCampId == camp.id then
									assignedCount += 1
								end
							end
							if assignedCount < maxPerCamp then
								bestCampDist = d
								chosenCamp = camp
							end
						end
					end
				end
				if chosenCamp then
					bestKind = "Camp"
					bestUserId = chosenCamp.ownerUserId
					bestPos = chosenCamp.dropoffPos
					mob.currentTargetKind = "Camp"
					mob.currentTargetUserId = chosenCamp.ownerUserId
					mob.currentTargetUnitId = nil
					mob.currentTargetCampId = chosenCamp.id
					mob.unreachableRetryTimer = 0
				end
			end
		end

		if bestKind and bestUserId and bestPos then
			mob.returningHome = false
			local delta = bestPos - mob.pos
			local stopDist = if bestKind == "Camp" then math.min(mob.range + 4, (Config.CAMP_THREAT and Config.CAMP_THREAT.ATTACK_RADIUS or 14) - 2) else mob.range
			if delta.Magnitude <= stopDist then
				mob.path = nil
				if bestKind == "Camp" then
					-- Raider holds perimeter around camp, keeping camp UnderAttack until driven off or killed (W5 Section 10: no camp destruction)
					continue
				end
				mob.attackTimer -= dt
				if mob.attackTimer <= 0 then
					-- Re-verify target validity & safe-plot boundary right before applying damage (W4.1 Section 3 & 4)
					if ResourceService.IsInsideAnyPlot(bestPos) or delta.Magnitude > mob.range + 1.0 then
						mob.currentTargetKind = nil
						mob.currentTargetUserId = nil
						mob.currentTargetUnitId = nil
						continue
					end
					mob.attackTimer = mob.attackInterval
					if bestKind == "King" then
						if damageKingCallback then
							damageKingCallback(bestUserId, mob.damage, "World")
						end
					elseif bestKind == "Soldier" and bestSoldierRef and bestSoldierList and bestSoldierIdx and bestSoldierRef.hp > 0 then
						bestSoldierRef.hp -= mob.damage
						if bestSoldierRef.hp <= 0 then
							bestSoldierRef.model:Destroy()
							table.remove(bestSoldierList, bestSoldierIdx)
							mob.currentTargetKind = nil
							mob.currentTargetUserId = nil
							mob.currentTargetUnitId = nil
						end
						local ownerP = Players:GetPlayerByUserId(bestUserId)
						if ownerP then
							dirtyPlayers[bestUserId] = ownerP
						end
					end
				end
			else
				if mob.unreachableRetryTimer <= 0 then
					local needRepath = (mob.path == nil)
						or (mob.repathTimer <= 0 and (mob.lastTargetPos == nil or (bestPos - mob.lastTargetPos).Magnitude >= cg.REPATH_MOVE_THRESHOLD))
					if needRepath then
						mob.repathTimer = cg.REPATH_INTERVAL
						mob.lastTargetPos = bestPos
						assignMobPath(mob, bestPos)
					end
				end
				if mob.path then
					local arrived, blocked = stepMobMove(mob, bestPos, dt)
					if blocked then
						mob.path = nil
						mob.unreachableRetryTimer = cg.UNREACHABLE_RETRY_INTERVAL
					elseif arrived then
						mob.path = nil
					end
				end
			end
		else
			-- Obstacle-aware & safe-plot-avoiding return to spawnPos via NavigationService (W4.1)
			local toHome = mob.spawnPos - mob.pos
			if toHome.Magnitude > 1.5 then
				if mob.unreachableRetryTimer <= 0 and (not mob.returningHome or not mob.path) and mob.repathTimer <= 0 then
					mob.returningHome = true
					mob.repathTimer = cg.REPATH_INTERVAL
					assignMobPath(mob, mob.spawnPos)
				end
				if mob.path then
					local arrived, blocked = stepMobMove(mob, mob.spawnPos, dt)
					if blocked then
						mob.path = nil
						mob.unreachableRetryTimer = cg.UNREACHABLE_RETRY_INTERVAL
					elseif arrived then
						mob.path = nil
						mob.returningHome = false
					end
				end
			else
				mob.path = nil
				mob.returningHome = false
			end
		end
	end

	-- Centralized Camp Threat Evaluator (W5 Section 8: zero per-camp loops, throttled every SCAN_INTERVAL)
	local ctCfg = Config.CAMP_THREAT
	campThreatScanTimer -= dt
	if campThreatScanTimer <= 0 then
		local scanDt = (ctCfg and ctCfg.SCAN_INTERVAL) or 0.5
		campThreatScanTimer = scanDt
		local atkRad = (ctCfg and ctCfg.ATTACK_RADIUS) or 14
		local thrRad = (ctCfg and ctCfg.THREAT_RADIUS) or 26
		local recDur = (ctCfg and ctCfg.RECOVER_DURATION) or 3.0

		for _, camp in ipairs(BuildingService.GetAllActiveCamps()) do
			local prevState = camp.threatState
			local minMobDist = math.huge
			for _, mob in pairs(mobs) do
				if mob.alive and not ResourceService.IsInsideAnyPlot(mob.pos) then
					local d = (mob.pos - camp.worldPos).Magnitude
					if d < minMobDist then
						minMobDist = d
					end
				end
			end

			if minMobDist <= atkRad then
				camp.threatState = "UnderAttack"
				camp.recoverTimer = recDur
			elseif minMobDist <= thrRad then
				if camp.threatState == "UnderAttack" then
					camp.threatState = "Recovering"
				elseif camp.threatState ~= "Recovering" then
					camp.threatState = "Threatened"
				end
			else
				if camp.threatState == "UnderAttack" or camp.threatState == "Recovering" then
					camp.threatState = "Recovering"
					camp.recoverTimer -= scanDt
					if camp.recoverTimer <= 0 then
						camp.recoverTimer = 0
						camp.threatState = "Safe"
					end
				else
					camp.threatState = "Safe"
					camp.recoverTimer = 0
				end
			end

			if camp.threatState ~= prevState then
				local ownerP = Players:GetPlayerByUserId(camp.ownerUserId)
				if ownerP then
					dirtyPlayers[camp.ownerUserId] = ownerP
				end
			end
		end
	end

	-- Centralized Defense Structures (ArcherTower & MageTower) combat loop (W5 / M3.1: zero per-tower Heartbeats, session & LoS enforced)
	for _, tower in ipairs(BuildingService.GetAllActiveDefenses()) do
		local ownerPlayer = Players:GetPlayerByUserId(tower.ownerUserId)
		local ownerRef: any = ownerPlayer or { UserId = tower.ownerUserId }
		-- M3.1 Section 7: Disconnected or invalid-session players' towers MUST NOT deal damage or generate rewards
		if not isOwnerSessionValid(ownerRef) then
			towerTargets[tower.id] = nil
			continue
		end
		local cd = (towerCooldowns[tower.id] or 0) - dt
		if cd > 0 then
			towerCooldowns[tower.id] = cd
			continue
		end

		local tStats = ModifierService.GetTowerEffectiveStats(ownerRef, tower.definitionId, tower.buildingVariantId)
		local range = tStats.range
		local dmg = tStats.damage
		local interval = tStats.attackInterval
		if range <= 0 or dmg <= 0 then
			continue
		end

		-- Validate sticky PvE mob target first (NEVER targets players, Kings, workers, or soldiers — W5-T09; elevated parapet LoS excluding own tower — M3.1 Section 7)
		local chosenMob: MobRecord? = nil
		local cached = towerTargets[tower.id]
		if cached then
			local m = mobs[cached.mobId]
			if m and m.alive and m.spawnGen == cached.spawnGen
				and not ResourceService.IsInsideAnyPlot(m.pos)
				and (m.pos - tower.worldPos).Magnitude <= range
				and CombatService.HasRangedLineOfSight(tower.worldPos, m.pos, m.model, tower.model, 7.2)
			then
				chosenMob = m
			else
				towerTargets[tower.id] = nil
			end
		end

		if not chosenMob then
			perfTargetScans += 1
			local bestDist = range
			for _, m in pairs(mobs) do
				if m.alive and not ResourceService.IsInsideAnyPlot(m.pos) then
					local d = (m.pos - tower.worldPos).Magnitude
					if d <= bestDist and CombatService.HasRangedLineOfSight(tower.worldPos, m.pos, m.model, tower.model, 7.2) then
						bestDist = d
						chosenMob = m
					end
				end
			end
			if chosenMob then
				towerTargets[tower.id] = { mobId = chosenMob.id, spawnGen = chosenMob.spawnGen }
			end
		end

		if chosenMob then
			-- Re-verify range, liveness & LoS right before server-authoritative shot
			if chosenMob.alive
				and (chosenMob.pos - tower.worldPos).Magnitude <= range
				and CombatService.HasRangedLineOfSight(tower.worldPos, chosenMob.pos, chosenMob.model, tower.model, 7.2)
			then
				towerCooldowns[tower.id] = interval
				local towerCtx: AttackerContext = { kind = "Tower", userId = tower.ownerUserId, pos = tower.worldPos }
				local okHit, killed = false, false
				if (tStats.splashRadius or 0) > 0 and (tStats.maxTargets or 1) > 1 and (tStats.secondaryDamageMultiplier or 0) > 0 then
					local okAoe, _, aoeInfo = CombatService.ApplyAreaDamage(
						ownerRef,
						chosenMob.id,
						chosenMob.spawnGen,
						dmg,
						tStats.splashRadius,
						tStats.maxTargets,
						tStats.secondaryDamageMultiplier,
						towerCtx
					)
					okHit = okAoe
					killed = aoeInfo ~= nil and aoeInfo.primaryKilled == true
				else
					local okSingle, _, kSingle = CombatService.DamageMob(ownerRef, chosenMob.id, dmg, towerCtx)
					okHit = okSingle
					killed = kSingle
				end
				if okHit and onTowerShotCallback then
					onTowerShotCallback(tower.worldPos + Vector3.new(0, 7.5, 0), chosenMob.pos + Vector3.new(0, 1.5, 0))
				end
				if killed then
					towerTargets[tower.id] = nil
				end
			else
				towerTargets[tower.id] = nil
			end
		else
			towerCooldowns[tower.id] = 0.25 -- Brief idle poll backoff when no mob in range
		end
	end

	if onStateChangedCallback then
		for _, p in pairs(dirtyPlayers) do
			onStateChangedCallback(p)
		end
	end

	perfStepTotalSec += (os.clock() - perfT0)
	perfStepCount += 1
end

function CombatService.Start(
	onStateChanged: (Player) -> (),
	onDamageKing: ((number, number, string?) -> ())?,
	onGetKingPos: ((number) -> Vector3?)?,
	onTowerShot: ((Vector3, Vector3) -> ())?
)
	onStateChangedCallback = onStateChanged
	damageKingCallback = onDamageKing
	getKingPosCallback = onGetKingPos
	onTowerShotCallback = onTowerShot
	if not loopStarted then
		loopStarted = true
		RunService.Heartbeat:Connect(stepCombat)
	end
end

local function createSoldierRecord(
	player: Player,
	plotOrigin: Vector3,
	listCount: number,
	typeKey: string,
	squadId: number?,
	forcedPersistentId: string?,
	soldierVariantId: string?
): SoldierRecord
	local def = Config.SOLDIER_TYPES[typeKey] or Config.SOLDIER_TYPES.Infantry
	local resolvedVariantId: string? = nil
	local vDef = if type(soldierVariantId) == "string" and Config.RNG.SOLDIER_VARIANTS then Config.RNG.SOLDIER_VARIANTS[soldierVariantId] else nil
	if vDef and vDef.baseType == def.id and vDef.enabled ~= false then
		resolvedVariantId = vDef.id
	else
		resolvedVariantId = ContentCatalog.GetDefaultSoldierVariant(def.id)
		vDef = resolvedVariantId and Config.RNG.SOLDIER_VARIANTS and Config.RNG.SOLDIER_VARIANTS[resolvedVariantId] or nil
	end

	nextSoldierSeq += 1
	local sid = "Soldier_" .. tostring(nextSoldierSeq)
	local pid = forcedPersistentId or ("S_" .. tostring(player.UserId) .. "_" .. tostring(nextSoldierSeq))
	local angle = listCount * 0.8
	local homePos = plotOrigin + Vector3.new(math.cos(angle) * 5, 0.5, -10 + math.sin(angle) * 3)
	local armorColor = (vDef and vDef.visualRef and vDef.visualRef.armorColor) or def.armorColor
	local model = spawnSoldierModel(player.UserId, sid, homePos, armorColor, def.id)
	model:SetAttribute("SoldierVariantId", resolvedVariantId or "")
	local stats = ModifierService.GetSoldierEffectiveStats(player, def.id, resolvedVariantId)
	local cg = Config.CAMP_GUARD

	return {
		id = sid,
		persistentId = pid,
		unitType = def.id,
		soldierVariantId = resolvedVariantId,
		effectiveStats = stats,
		squadId = squadId or def.defaultSquad,
		ownerUserId = player.UserId,
		hp = stats.maxHp,
		maxHp = stats.maxHp,
		damage = stats.damage,
		range = stats.range,
		moveSpeed = stats.moveSpeed,
		attackInterval = stats.attackInterval,
		splashRadius = stats.splashRadius or 0,
		maxTargets = stats.maxTargets or 1,
		secondaryDamageMultiplier = stats.secondaryDamageMultiplier or 0,
		state = "Idle",
		targetId = nil,
		targetGen = nil,
		activeOrder = "Stop",
		orderSource = UnitCommands.Source.Auto,
		autoEnabled = true,
		assignedGuardCampId = nil,
		assignedTerritoryId = nil,
		territoryCenterPos = nil,
		guardPosition = nil,
		guardRadius = cg.GUARD_RADIUS,
		maxChaseDistance = cg.MAX_CHASE_DISTANCE,
		guardScanTimer = 0,
		repathTimer = 0,
		lastTargetPos = nil,
		unreachableRetryTimer = 0,
		moveTargetPos = nil,
		path = nil,
		pathIndex = 1,
		pathNavVersion = 0,
		attackTimer = 0,
		pos = homePos,
		homePos = homePos,
		model = model,
	}
end

function CombatService.GetCampGuardCount(player: Player, campId: string): number
	local count = 0
	for _, s in ipairs(playerSoldiers[player.UserId] or {}) do
		if s.hp > 0 and s.assignedGuardCampId == campId then
			count += 1
		end
	end
	return count
end

function CombatService.GetCampGuardSummary(player: Player, campId: string)
	local camp = BuildingService.GetCamp(campId)
	local cap = if camp then ModifierService.GetCampGuardCapacity(player, camp.definitionId) else Config.CAMP_GUARD.MAX_GUARDS
	local total, guarding, fighting, moving, manual = 0, 0, 0, 0, 0
	for _, s in ipairs(playerSoldiers[player.UserId] or {}) do
		if s.hp > 0 and s.assignedGuardCampId == campId then
			total += 1
			if not s.autoEnabled then
				manual += 1
			elseif s.state == "Fighting" or s.state == "GuardChasing" then
				fighting += 1
			elseif s.state == "Guarding" then
				guarding += 1
			else
				moving += 1
			end
		end
	end

	local autoActive = (total > 0 and camp ~= nil and not camp.pendingPlacement and (guarding + fighting + moving) > 0)
	local statusText = "Savunmasız"
	if camp and camp.pendingPlacement then
		statusText = if total > 0 then string.format("Yerleşim bekliyor (%d muhafız)", total) else "Yerleşim bekliyor"
	elseif total > 0 then
		local parts = {}
		if fighting > 0 then table.insert(parts, "Savaşta: " .. tostring(fighting)) end
		if guarding > 0 then table.insert(parts, "Nöbette: " .. tostring(guarding)) end
		if moving > 0 then table.insert(parts, "Yolda: " .. tostring(moving)) end
		if manual > 0 then table.insert(parts, "Manuel: " .. tostring(manual)) end
		statusText = table.concat(parts, " · ")
	end

	return {
		guardCount = total,
		guardCapacity = cap,
		autoDefenseActive = autoActive,
		guardingCount = guarding,
		fightingCount = fighting,
		movingCount = moving,
		guardStatusText = statusText,
	}
end

function CombatService.AssignSoldierToCamp(player: Player, soldierId: any, campId: any, allowPending: boolean?): (boolean, string?)
	if type(soldierId) ~= "string" or type(campId) ~= "string" then
		return false, "Geçersiz parametre"
	end
	local camp = BuildingService.GetCamp(campId)
	if not camp or camp.ownerUserId ~= player.UserId then
		return false, "Bu kamp sana ait değil"
	end
	if camp.pendingPlacement and not allowPending then
		return false, "Bekleyen kampa yerleşmeden muhafız atanamaz"
	end
	local list = playerSoldiers[player.UserId]
	if not list then
		return false, "Asker bulunamadı"
	end
	local soldier: SoldierRecord? = nil
	for _, s in ipairs(list) do
		if s.id == soldierId and s.hp > 0 then
			soldier = s
			break
		end
	end
	if not soldier then
		return false, "Bu asker sana ait değil"
	end
	if soldier.assignedGuardCampId == campId then
		return true, nil
	end
	if soldier.assignedTerritoryId ~= nil then
		return false, "Bu asker şu anda bölge muhafızı olarak atanmış; önce bölgeden geri çağır"
	end

	local guardCap = ModifierService.GetCampGuardCapacity(player, camp.definitionId)
	local currentCount = CombatService.GetCampGuardCount(player, campId)
	if currentCount >= guardCap then
		return false, string.format("Kamp muhafız kapasitesi dolu (%d/%d)", currentCount, guardCap)
	end

	soldier.assignedGuardCampId = campId
	soldier.guardRadius = ModifierService.GetCampGuardRadius(player, camp.definitionId)
	soldier.maxChaseDistance = Config.CAMP_GUARD.MAX_CHASE_DISTANCE
	soldier.targetId = nil
	soldier.targetGen = nil
	soldier.moveTargetPos = nil
	soldier.path = nil
	soldier.lastTargetPos = nil
	soldier.repathTimer = 0
	soldier.unreachableRetryTimer = 0
	soldier.activeOrder = "Guard"
	soldier.orderSource = UnitCommands.Source.Auto
	soldier.autoEnabled = true

	if camp.pendingPlacement then
		soldier.guardPosition = nil
		soldier.state = "Idle"
	else
		soldier.guardPosition = computeGuardPost(camp, currentCount + 1)
		soldier.state = "MovingToGuard"
		assignSoldierPath(soldier, soldier.guardPosition)
	end
	return true, nil
end

function CombatService.UnassignSoldierFromCamp(player: Player, soldierId: any): (boolean, string?)
	if type(soldierId) ~= "string" then
		return false, "Geçersiz birim kimliği"
	end
	local list = playerSoldiers[player.UserId]
	if not list then
		return false, "Asker bulunamadı"
	end
	for _, s in ipairs(list) do
		if s.id == soldierId then
			s.assignedGuardCampId = nil
			s.guardPosition = nil
			s.targetId = nil
			s.targetGen = nil
			s.path = nil
			s.lastTargetPos = nil
			s.activeOrder = UnitCommands.Type.Stop
			s.orderSource = UnitCommands.Source.Auto
			s.autoEnabled = true
			s.state = "Idle"
			return true, nil
		end
	end
	return false, "Bu asker sana ait değil"
end

function CombatService.CampAdjustGuard(player: Player, campId: any, delta: any): (boolean, string?)
	if type(campId) ~= "string" or type(delta) ~= "number" or delta == 0 then
		return false, "Geçersiz parametre"
	end
	local camp = BuildingService.GetCamp(campId)
	if not camp or camp.ownerUserId ~= player.UserId then
		return false, "Bu kamp sana ait değil"
	end
	local list = playerSoldiers[player.UserId] or {}
	if delta > 0 then
		if camp.pendingPlacement then
			return false, "Bekleyen kampa yerleşmeden muhafız atanamaz"
		end
		-- Prefer Idle unassigned living soldier, then any autoEnabled unassigned soldier (never steal territory guards)
		for _, s in ipairs(list) do
			if s.hp > 0 and s.assignedGuardCampId == nil and s.assignedTerritoryId == nil and s.state == "Idle" then
				return CombatService.AssignSoldierToCamp(player, s.id, campId, false)
			end
		end
		for _, s in ipairs(list) do
			if s.hp > 0 and s.assignedGuardCampId == nil and s.assignedTerritoryId == nil and s.autoEnabled then
				return CombatService.AssignSoldierToCamp(player, s.id, campId, false)
			end
		end
		return false, "Kampa atanabilecek boşta asker yok"
	else
		for _, s in ipairs(list) do
			if s.hp > 0 and s.assignedGuardCampId == campId then
				return CombatService.UnassignSoldierFromCamp(player, s.id)
			end
		end
		return false, "Kampta atanmış muhafız yok"
	end
end

function CombatService.AssignSoldiersToCamp(player: Player, soldierIds: any, campId: any): (boolean, string?, number)
	if type(soldierIds) ~= "table" or type(campId) ~= "string" then
		return false, "Geçersiz parametre", 0
	end
	local applied = 0
	local lastErr: string? = nil
	local maxBatch = math.min(#soldierIds, 20)
	for i = 1, maxBatch do
		local sid = soldierIds[i]
		if type(sid) == "string" and string.sub(sid, 1, 8) == "Soldier_" then
			local ok, reason = CombatService.AssignSoldierToCamp(player, sid, campId, false)
			if ok then
				applied += 1
			else
				lastErr = reason
			end
		end
	end
	return applied > 0, if applied > 0 then nil else (lastErr or "Kampa asker atanamadı"), applied
end

function CombatService.ClearTowerState(defenseId: any)
	if type(defenseId) ~= "string" then
		return
	end
	towerCooldowns[defenseId] = nil
	towerTargets[defenseId] = nil
end

function CombatService.RefreshCampGuards(player: Player, campId: string)
	local camp = BuildingService.GetCamp(campId)
	local slot = 0
	for _, s in ipairs(playerSoldiers[player.UserId] or {}) do
		if s.assignedGuardCampId == campId then
			if not camp then
				s.assignedGuardCampId = nil
				s.guardPosition = nil
				s.targetId = nil
				s.targetGen = nil
				s.path = nil
				s.state = "Idle"
			elseif not camp.pendingPlacement then
				slot += 1
				s.guardPosition = computeGuardPost(camp, slot)
				if s.autoEnabled then
					s.targetId = nil
					s.targetGen = nil
					s.path = nil
					s.state = "MovingToGuard"
					assignSoldierPath(s, s.guardPosition)
				end
			end
		end
	end
end

function CombatService.InitPlayer(player: Player, savedCombat: any?)
	playerSoldiers[player.UserId] = {}
	campHpByUser[player.UserId] = Config.ENEMY_CAMP.MAX_HP
	campConqueredByUser[player.UserId] = false
	campAttackTimerByUser[player.UserId] = Config.ENEMY_CAMP.ATTACK_INTERVAL

	if type(savedCombat) == "table" then
		if savedCombat.campConquered == true then
			campConqueredByUser[player.UserId] = true
			campHpByUser[player.UserId] = 0
		end
		if type(savedCombat.soldiers) == "table" then
			local plot = PlotService.GetPlotForPlayer(player)
			if plot then
				local list = playerSoldiers[player.UserId]
				for _, sData in ipairs(savedCombat.soldiers) do
					local typeKey = if type(sData.unitType) == "string" and Config.SOLDIER_TYPES[sData.unitType] then sData.unitType else "Infantry"
					local savedVarId = if type(sData.soldierVariantId) == "string" then sData.soldierVariantId else nil
					local rec = createSoldierRecord(
						player,
						plot.origin,
						#list,
						typeKey,
						tonumber(sData.squadId),
						if type(sData.id) == "string" then sData.id else nil,
						savedVarId
					)
					table.insert(list, rec)
					-- Restore persistent camp guard intent cleanly (including pendingPlacement camps — W4 Section 15)
					if type(sData.assignedGuardCampId) == "string" and BuildingService.GetCamp(sData.assignedGuardCampId) then
						CombatService.AssignSoldierToCamp(player, rec.id, sData.assignedGuardCampId, true)
						if sData.autoEnabled == false then
							rec.autoEnabled = false
							rec.orderSource = UnitCommands.Source.Manual
							rec.path = nil
							rec.state = "Idle"
						end
					end
				end
			end
		end
	end
end

function CombatService.Serialize(player: Player)
	local list = playerSoldiers[player.UserId] or {}
	local savedSoldiers = {}
	for _, s in ipairs(list) do
		if s.hp > 0 then
			table.insert(savedSoldiers, {
				id = s.persistentId,
				unitType = s.unitType,
				soldierVariantId = s.soldierVariantId,
				squadId = s.squadId,
				assignedGuardCampId = s.assignedGuardCampId,
				autoEnabled = s.autoEnabled,
			})
		end
	end
	return {
		campConquered = campConqueredByUser[player.UserId] == true,
		soldiers = savedSoldiers,
	}
end

function CombatService.CleanupPlayer(player: Player)
	local list = playerSoldiers[player.UserId]
	if list then
		for _, s in ipairs(list) do
			if s.model then
				s.model:Destroy()
			end
		end
	end
	playerSoldiers[player.UserId] = nil
	frozenUsers[player.UserId] = nil
	dismissSoldierDedupRings[player.UserId] = nil
	campHpByUser[player.UserId] = nil
	campConqueredByUser[player.UserId] = nil
	campAttackTimerByUser[player.UserId] = nil

	-- Clear tower combat state & any mob aggro targeting this player's leaving camps/units (W5-T20)
	for _, d in ipairs(BuildingService.GetPlayerDefenses(player)) do
		towerCooldowns[d.id] = nil
		towerTargets[d.id] = nil
	end
	for _, mob in pairs(mobs) do
		if mob.currentTargetUserId == player.UserId then
			mob.currentTargetKind = nil
			mob.currentTargetUserId = nil
			mob.currentTargetUnitId = nil
			mob.currentTargetCampId = nil
			mob.path = nil
		end
	end
end

function CombatService.GetLivingSoldierCountByType(player: Player, unitType: string): number
	local count = 0
	for _, s in ipairs(playerSoldiers[player.UserId] or {}) do
		if s.hp > 0 and s.unitType == unitType then
			count += 1
		end
	end
	return count
end

function CombatService.GetSummary(player: Player)
	local list = playerSoldiers[player.UserId] or {}
	local soldiers = {}
	local countsByType: { [string]: number } = {}
	local countsByVariant: { [string]: number } = {}
	for typeId in pairs(Config.SOLDIER_TYPES) do
		countsByType[typeId] = 0
	end
	for _, s in ipairs(list) do
		countsByType[s.unitType] = (countsByType[s.unitType] or 0) + 1
		if s.soldierVariantId then
			countsByVariant[s.soldierVariantId] = (countsByVariant[s.soldierVariantId] or 0) + 1
		end
		local vDef = s.soldierVariantId and Config.RNG.SOLDIER_VARIANTS and Config.RNG.SOLDIER_VARIANTS[s.soldierVariantId]
		table.insert(soldiers, {
			id = s.id,
			persistentId = s.persistentId,
			unitType = s.unitType,
			soldierVariantId = s.soldierVariantId,
			soldierVariantName = if vDef then (vDef.displayName or vDef.name) else nil,
			squadId = s.squadId,
			state = s.state,
			hp = s.hp,
			maxHp = s.maxHp,
			damage = s.damage,
			range = s.range,
			attackInterval = s.attackInterval,
			splashRadius = s.splashRadius,
			maxTargets = s.maxTargets,
			moveSpeed = s.moveSpeed,
			effectiveStats = s.effectiveStats,
			pos = s.pos,
			assignedGuardCampId = s.assignedGuardCampId,
			assignedTerritoryId = s.assignedTerritoryId,
			guardPosition = s.guardPosition,
			targetId = s.targetId,
			activeOrder = s.activeOrder,
			orderSource = s.orderSource,
			autoEnabled = s.autoEnabled,
		})
	end
	return {
		soldierCount = #list,
		armyCap = BuildingService.GetArmyCapacity(player),
		countsByType = countsByType,
		countsByVariant = countsByVariant,
		infantryCount = countsByType.Infantry or 0,
		cavalryCount = countsByType.Cavalry or 0,
		archerCount = countsByType.Archer or 0,
		mageCount = countsByType.Mage or 0,
		soldiers = soldiers,
		campHp = campHpByUser[player.UserId] or Config.ENEMY_CAMP.MAX_HP,
		campMaxHp = Config.ENEMY_CAMP.MAX_HP,
		campConquered = campConqueredByUser[player.UserId] == true,
	}
end

-- M1 / G5.3: Data-driven soldier training with strict SoldierVariant ownership, BaseType match, Merge unlock, building, cap, plot & scaled cost checks
function CombatService.TrainSoldier(player: Player, unitType: any?, variantId: any?): (boolean, string?)
	if frozenUsers[player.UserId] then
		return false, "Dünya geçişi sırasında asker eğitilemez"
	end
	if type(unitType) ~= "string" or not Config.SOLDIER_TYPES[unitType] then
		return false, "Geçersiz asker türü"
	end
	local def = Config.SOLDIER_TYPES[unitType]

	-- Resolve & strictly validate SoldierVariant (explicit invalid variantId NEVER silently falls back to Standard!)
	local chosenVariantId: string? = nil
	if variantId ~= nil then
		if type(variantId) ~= "string" or variantId == "" then
			return false, "Geçersiz asker varyantı"
		end
		local vDef = Config.RNG.SOLDIER_VARIANTS and Config.RNG.SOLDIER_VARIANTS[variantId]
		if not vDef or vDef.enabled == false then
			return false, "Bilinmeyen veya devre dışı asker varyantı"
		end
		if vDef.baseType ~= def.id then
			return false, "Asker varyantı seçilen temel sınıfla uyuşmuyor"
		end
		if not RNGService.HasContent(player, variantId) then
			return false, "Bu asker varyantına sahip değilsin"
		end
		local vUnlockOk, vUnlockReason = BuildingService.CheckUnlockAccess(player, vDef)
		if not vUnlockOk then
			return false, vUnlockReason
		end
		chosenVariantId = vDef.id
	else
		chosenVariantId = ContentCatalog.GetDefaultSoldierVariant(def.id)
	end

	local unlockOk, unlockReason = BuildingService.CheckUnlockAccess(player, def)
	if not unlockOk then
		return false, unlockReason
	end

	local reqBuildingId = def.requiredBuilding or "Barracks"
	if not BuildingService.HasBuilding(player, reqBuildingId) then
		local bDef = Config.BUILDINGS[reqBuildingId]
		local bName = if bDef then bDef.name else reqBuildingId
		return false, string.format("Önce %s inşa etmelisin", bName)
	end

	local list = playerSoldiers[player.UserId] or {}
	local armyCap = BuildingService.GetArmyCapacity(player)
	if #list >= armyCap then
		return false, string.format("Asker kapasitesi dolu (%d/%d — Yeni eğitim binası inşa et)", #list, armyCap)
	end

	local plot = PlotService.GetPlotForPlayer(player)
	if not plot then
		return false, "Plot bulunamadı"
	end

	local scaledCost = ModifierService.GetSoldierTrainingCost(player, def.id, chosenVariantId)
	if not EconomyService.TrySpend(player, scaledCost) then
		local parts = {}
		local labels = { Wood = "Odun", Stone = "Taş", Food = "Gıda", Gold = "Altın" }
		for _, k in ipairs({ "Wood", "Stone", "Food", "Gold" }) do
			if scaledCost[k] and scaledCost[k] > 0 then
				table.insert(parts, string.format("%d %s", scaledCost[k], labels[k]))
			end
		end
		return false, "Yetersiz kaynak (" .. table.concat(parts, ", ") .. ")"
	end

	local targetList = playerSoldiers[player.UserId]
	if not targetList then
		targetList = {}
		playerSoldiers[player.UserId] = targetList
	end

	local rec = createSoldierRecord(player, plot.origin, #targetList, def.id, def.defaultSquad, nil, chosenVariantId)
	table.insert(targetList, rec)
	return true, nil
end

function CombatService.IssueSquadCommand(player: Player, squadId: any, commandType: string, payload: any?): (boolean, string?, number)
	if type(squadId) ~= "number" then
		return false, "Geçersiz birlik", 0
	end
	local list = playerSoldiers[player.UserId]
	if not list then
		return false, "Asker yok", 0
	end
	local applied = 0
	for _, s in ipairs(list) do
		if s.squadId == squadId then
			local ok = CombatService.IssueCommand(player, s.id, commandType, payload, UnitCommands.Source.Manual)
			if ok then applied += 1 end
		end
	end
	return applied > 0, if applied > 0 then nil else "Birlikte asker yok", applied
end

function CombatService.IssueCommand(
	player: Player,
	soldierId: any,
	commandType: string,
	payload: any?,
	source: string?
): (boolean, string?)
	if type(soldierId) ~= "string" then
		return false, "Geçersiz birim kimliği"
	end
	local list = playerSoldiers[player.UserId]
	if not list then
		return false, "Asker bulunamadı"
	end

	local soldier: SoldierRecord? = nil
	for _, s in ipairs(list) do
		if s.id == soldierId then
			soldier = s
			break
		end
	end
	if not soldier then
		return false, "Bu asker sana ait değil"
	end

	local cmdSource = source or UnitCommands.Source.Manual
	if cmdSource == UnitCommands.Source.Auto and not soldier.autoEnabled then
		return false, "Manuel emir devam ediyor"
	end

	if commandType == UnitCommands.Type.ResumeAuto then
		soldier.autoEnabled = true
		soldier.orderSource = UnitCommands.Source.Auto
		soldier.targetId = nil
		soldier.targetGen = nil
		soldier.moveTargetPos = nil
		soldier.path = nil
		soldier.unreachableRetryTimer = 0
		if soldier.assignedGuardCampId then
			local camp = BuildingService.GetCamp(soldier.assignedGuardCampId)
			if camp and not camp.pendingPlacement then
				if not soldier.guardPosition then
					soldier.guardPosition = computeGuardPost(camp, 1)
				end
				soldier.activeOrder = "Guard"
				soldier.state = "GuardReturning"
				assignSoldierPath(soldier, soldier.guardPosition :: Vector3)
			else
				soldier.state = "Idle"
			end
		elseif soldier.assignedTerritoryId and soldier.territoryCenterPos then
			if not soldier.guardPosition then
				soldier.guardPosition = soldier.territoryCenterPos
			end
			soldier.activeOrder = "Guard"
			soldier.state = "GuardReturning"
			assignSoldierPath(soldier, soldier.guardPosition :: Vector3)
		end
		return true, nil
	elseif commandType == UnitCommands.Type.Stop or commandType == UnitCommands.Type.HoldPosition then
		soldier.moveTargetPos = nil
		soldier.targetId = nil
		soldier.targetGen = nil
		soldier.path = nil
		soldier.pathIndex = 1
		soldier.activeOrder = commandType
		soldier.orderSource = cmdSource
		soldier.autoEnabled = (cmdSource == UnitCommands.Source.Auto)
		soldier.state = if commandType == UnitCommands.Type.HoldPosition then "Holding" else "Idle"
		return true, nil
	elseif commandType == UnitCommands.Type.Return then
		local path, ok = NavigationService.ComputePath(soldier.pos, soldier.homePos)
		if not ok or not path then
			return false, "Köye dönüş yolu kapalı"
		end
		soldier.moveTargetPos = nil
		soldier.targetId = nil
		soldier.targetGen = nil
		soldier.path = path
		soldier.pathIndex = 1
		soldier.pathNavVersion = NavigationService.GetVersion()
		soldier.activeOrder = commandType
		soldier.orderSource = cmdSource
		soldier.autoEnabled = (cmdSource == UnitCommands.Source.Auto)
		soldier.state = "ReturningHome"
		return true, nil
	elseif commandType == UnitCommands.Type.Move then
		local pos = payload and payload.position
		if not UnitCommands.isValidWorldPos(pos) then
			return false, "Geçersiz veya sınır dışı hedef konum"
		end
		local goal = Vector3.new(pos.X, 0.5, pos.Z)
		local path, ok = NavigationService.ComputePath(soldier.pos, goal)
		if not ok or not path then
			return false, "Hedefe ulaşılamıyor"
		end
		soldier.targetId = nil
		soldier.targetGen = nil
		soldier.moveTargetPos = goal
		soldier.path = path
		soldier.pathIndex = 1
		soldier.pathNavVersion = NavigationService.GetVersion()
		soldier.activeOrder = commandType
		soldier.orderSource = cmdSource
		soldier.autoEnabled = (cmdSource == UnitCommands.Source.Auto)
		soldier.state = "MovingToPoint"
		return true, nil
	elseif commandType == UnitCommands.Type.Attack then
		local targetId = (payload and payload.targetId) or "EnemyCamp"
		if targetId == "EnemyCamp" then
			if campConqueredByUser[player.UserId] then
				return false, "Haydut Kampı zaten fethedildi"
			end
			local path, ok = NavigationService.ComputePath(soldier.pos, Config.ENEMY_CAMP.POSITION)
			if not ok or not path then
				return false, "Kampa giden yol kapalı"
			end
			soldier.targetId = "EnemyCamp"
			soldier.targetGen = nil
			soldier.moveTargetPos = nil
			soldier.path = path
			soldier.pathIndex = 1
			soldier.pathNavVersion = NavigationService.GetVersion()
			soldier.activeOrder = commandType
			soldier.orderSource = cmdSource
			soldier.autoEnabled = (cmdSource == UnitCommands.Source.Auto)
			soldier.state = "Marching"
			return true, nil
		elseif parseWorldBossTargetId(targetId) then
			local bossId = parseWorldBossTargetId(targetId) :: string
			local boss = worldBossCombatHooks and worldBossCombatHooks.getAliveBoss(bossId) or nil
			if not boss then
				return false, "Dünya bossu şu anda hayatta değil veya devre dışı"
			end
			if ResourceService.IsInsideAnyPlot(boss.pos) then
				return false, "Güvenli köy sınırındaki hedefe saldırılamaz"
			end
			local inRangedDirect = not ResourceService.IsInsideAnyPlot(soldier.pos)
				and isRangedSoldier(soldier)
				and (boss.pos - soldier.pos).Magnitude <= soldier.range + 1.0
				and CombatService.HasRangedLineOfSight(soldier.pos, boss.pos, boss.model, soldier.model)
			local path, ok
			if not inRangedDirect then
				path, ok = NavigationService.ComputePath(soldier.pos, boss.pos)
				if not ok or not path then
					return false, "Dünya bossuna giden yol kapalı"
				end
			end
			soldier.targetId = WORLD_BOSS_TARGET_PREFIX .. boss.id
			soldier.targetGen = boss.spawnGen
			soldier.lastTargetPos = boss.pos
			soldier.repathTimer = Config.CAMP_GUARD.REPATH_INTERVAL
			soldier.unreachableRetryTimer = 0
			soldier.moveTargetPos = nil
			soldier.path = path
			soldier.pathIndex = 1
			soldier.pathNavVersion = NavigationService.GetVersion()
			soldier.activeOrder = commandType
			soldier.orderSource = cmdSource
			soldier.autoEnabled = (cmdSource == UnitCommands.Source.Auto)
			soldier.state = if inRangedDirect then "Fighting" else "Marching"
			if inRangedDirect then
				soldier.attackTimer = math.min(soldier.attackTimer, 0.2)
				faceSoldierToward(soldier, boss.pos)
			end
			return true, nil
		else
			local mob = type(targetId) == "string" and mobs[targetId] or nil
			if not mob or not mob.alive then
				return false, "Hedef ölü veya geçersiz"
			end
			if ResourceService.IsInsideAnyPlot(mob.pos) then
				return false, "Güvenli köy sınırındaki hedefe saldırılamaz"
			end
			local inRangedDirect = isRangedSoldier(soldier)
				and (mob.pos - soldier.pos).Magnitude <= soldier.range
				and CombatService.HasRangedLineOfSight(soldier.pos, mob.pos, mob.model)
			local path, ok
			if not inRangedDirect then
				path, ok = NavigationService.ComputePath(soldier.pos, mob.pos)
				if not ok or not path then
					return false, "Hedefe giden yol kapalı"
				end
			end
			soldier.targetId = mob.id
			soldier.targetGen = mob.spawnGen
			soldier.lastTargetPos = mob.pos
			soldier.repathTimer = Config.CAMP_GUARD.REPATH_INTERVAL
			soldier.unreachableRetryTimer = 0
			soldier.moveTargetPos = nil
			soldier.path = path
			soldier.pathIndex = 1
			soldier.pathNavVersion = NavigationService.GetVersion()
			soldier.activeOrder = commandType
			soldier.orderSource = cmdSource
			soldier.autoEnabled = (cmdSource == UnitCommands.Source.Auto)
			soldier.state = if inRangedDirect then "Fighting" else "Marching"
			if inRangedDirect then
				soldier.attackTimer = math.min(soldier.attackTimer, 0.2)
				faceSoldierToward(soldier, mob.pos)
			end
			return true, nil
		end
	elseif commandType == UnitCommands.Type.Gather then
		return false, "Askerler kaynak toplayamaz"
	end

	return false, "Desteklenmeyen emir"
end

-- General army AttackCamp protects camp guards by default (W4 Section 11 & W4-T22)
function CombatService.AttackCamp(player: Player): (boolean, string?)
	if campConqueredByUser[player.UserId] then
		return false, "Haydut Kampı zaten fethedildi"
	end
	local list = playerSoldiers[player.UserId]
	if not list or #list == 0 then
		return false, "Saldırmak için en az 1 asker eğitmelisin"
	end

	local applied = 0
	local skippedGuards = 0
	for _, s in ipairs(list) do
		if s.assignedGuardCampId ~= nil or s.assignedTerritoryId ~= nil then
			skippedGuards += 1
			continue
		end
		local ok = CombatService.IssueCommand(player, s.id, UnitCommands.Type.Attack, nil, UnitCommands.Source.Manual)
		if ok then
			applied += 1
		end
	end
	if applied == 0 then
		if skippedGuards > 0 then
			return false, "Tüm askerler kamp muhafızı olarak savunmada (yeni asker eğit veya RTS'den seç)"
		end
		return false, "Hiçbir askere saldırı emri verilemedi"
	end
	return true, nil
end

-- G8.1 Territory Guard & Movement Integration Helpers (mutually exclusive with camp guards; zero open-world PvP)
function CombatService.GetLivingSoldiersInRadius(centerPos: Vector3, radius: number): { [number]: { string } }
	local byUser: { [number]: { string } } = {}
	for userId, list in pairs(playerSoldiers) do
		if not isOwnerSessionValid({ UserId = userId }) then
			continue
		end
		for _, s in ipairs(list) do
			if s.hp > 0 and not ResourceService.IsInsideAnyPlot(s.pos) then
				local flatDist = Vector3.new(s.pos.X - centerPos.X, 0, s.pos.Z - centerPos.Z).Magnitude
				if flatDist <= radius then
					if not byUser[userId] then
						byUser[userId] = {}
					end
					table.insert(byUser[userId], s.id)
				end
			end
		end
	end
	return byUser
end

-- G9.2-B F03: Validates active session, living state, exclusive territory guard assignment, and when centerPos is provided, physical presence inside radius & outside safe plots
function CombatService.GetAssignedTerritoryGuardCount(
	userId: number,
	territoryId: string,
	centerPos: Vector3?,
	maxRadius: number?
): number
	if not isOwnerSessionValid({ UserId = userId }) then
		return 0
	end
	local list = playerSoldiers[userId]
	if not list then
		return 0
	end
	local defaultRadius = (Config.TERRITORY_RULES and Config.TERRITORY_RULES.GUARD_RADIUS) or 20
	local count = 0
	for _, s in ipairs(list) do
		if s.hp > 0 and s.assignedTerritoryId == territoryId and s.assignedGuardCampId == nil then
			if centerPos ~= nil then
				if ResourceService.IsInsideAnyPlot(s.pos) then
					continue
				end
				local radius = maxRadius or s.guardRadius or defaultRadius
				local flatDist = Vector3.new(s.pos.X - centerPos.X, 0, s.pos.Z - centerPos.Z).Magnitude
				if flatDist > radius then
					continue
				end
			end
			count += 1
		end
	end
	return count
end

function CombatService.AssignSoldierToTerritory(
	player: Player,
	soldierId: any,
	territoryId: string,
	centerPos: Vector3,
	guardRadius: number?
): (boolean, string?)
	if type(soldierId) ~= "string" or type(territoryId) ~= "string" or territoryId == "" then
		return false, "Geçersiz parametre"
	end
	local list = playerSoldiers[player.UserId]
	if not list then
		return false, "Asker bulunamadı"
	end
	local soldier: SoldierRecord? = nil
	for _, s in ipairs(list) do
		if s.id == soldierId and s.hp > 0 then
			soldier = s
			break
		end
	end
	if not soldier then
		return false, "Bu asker sana ait değil veya hayatta değil"
	end
	if soldier.assignedGuardCampId ~= nil then
		return false, "Bu asker kamp muhafızı olarak atanmış; önce kamptan ayır"
	end
	if soldier.assignedTerritoryId ~= nil and soldier.assignedTerritoryId ~= territoryId then
		return false, "Bu asker başka bir bölgede muhafız olarak atanmış; önce geri çağır"
	end
	if soldier.assignedTerritoryId == territoryId then
		return true, nil
	end

	local slotIdx = CombatService.GetAssignedTerritoryGuardCount(player.UserId, territoryId) + 1
	local off = GUARD_RING_OFFSETS[((slotIdx - 1) % #GUARD_RING_OFFSETS) + 1]
	local rawPost = centerPos + Vector3.new(off[1] * 3, 0, off[2] * 3)
	local guardPost = NavigationService.FindNearestWalkable(rawPost, 4) or centerPos

	soldier.assignedTerritoryId = territoryId
	soldier.territoryCenterPos = centerPos
	soldier.guardPosition = guardPost
	soldier.guardRadius = guardRadius or ((Config.TERRITORY_RULES and Config.TERRITORY_RULES.GUARD_RADIUS) or 20)
	soldier.maxChaseDistance = math.max(soldier.guardRadius + 8, 28)
	soldier.targetId = nil
	soldier.targetGen = nil
	soldier.moveTargetPos = nil
	soldier.path = nil
	soldier.lastTargetPos = nil
	soldier.repathTimer = 0
	soldier.unreachableRetryTimer = 0
	soldier.activeOrder = "Guard"
	soldier.orderSource = UnitCommands.Source.Auto
	soldier.autoEnabled = true
	soldier.state = "MovingToGuard"
	assignSoldierPath(soldier, guardPost)
	return true, nil
end

function CombatService.UnassignSoldierFromTerritory(player: Player, soldierId: any): (boolean, string?)
	if type(soldierId) ~= "string" then
		return false, "Geçersiz asker kimliği"
	end
	local list = playerSoldiers[player.UserId]
	if not list then
		return false, "Asker bulunamadı"
	end
	for _, s in ipairs(list) do
		if s.id == soldierId then
			if s.assignedTerritoryId == nil then
				return false, "Bu asker herhangi bir bölgeye atanmamış"
			end
			s.assignedTerritoryId = nil
			s.territoryCenterPos = nil
			s.guardPosition = nil
			s.targetId = nil
			s.targetGen = nil
			s.path = nil
			s.lastTargetPos = nil
			s.activeOrder = UnitCommands.Type.Return
			s.orderSource = UnitCommands.Source.Manual
			s.autoEnabled = true
			s.state = "ReturningHome"
			assignSoldierPath(s, s.homePos)
			return true, nil
		end
	end
	return false, "Bu asker sana ait değil"
end

function CombatService.ClearTerritoryGuardsForPlayer(playerOrUserId: any, territoryId: string?)
	local uid = if type(playerOrUserId) == "number" then playerOrUserId else (playerOrUserId and playerOrUserId.UserId)
	if type(uid) ~= "number" then
		return
	end
	local list = playerSoldiers[uid]
	if not list then
		return
	end
	for _, s in ipairs(list) do
		if s.assignedTerritoryId ~= nil and (territoryId == nil or s.assignedTerritoryId == territoryId) then
			s.assignedTerritoryId = nil
			s.territoryCenterPos = nil
			s.guardPosition = nil
			s.targetId = nil
			s.targetGen = nil
			s.path = nil
			s.activeOrder = UnitCommands.Type.Stop
			s.orderSource = UnitCommands.Source.Auto
			s.autoEnabled = true
			s.state = "Idle"
		end
	end
end

function CombatService.PickUnassignedSoldierForTerritory(player: Player): string?
	local list = playerSoldiers[player.UserId] or {}
	for _, s in ipairs(list) do
		if s.hp > 0 and s.assignedGuardCampId == nil and s.assignedTerritoryId == nil and s.state == "Idle" then
			return s.id
		end
	end
	for _, s in ipairs(list) do
		if s.hp > 0 and s.assignedGuardCampId == nil and s.assignedTerritoryId == nil and s.autoEnabled then
			return s.id
		end
	end
	return nil
end

function CombatService.SendSoldiersToPoint(player: Player, targetPos: Vector3, soldierIds: { string }?): (boolean, string?, number)
	local list = playerSoldiers[player.UserId]
	if not list or #list == 0 then
		return false, "Gönderilebilecek asker yok", 0
	end
	local wanted: { [string]: boolean }? = nil
	if type(soldierIds) == "table" and #soldierIds > 0 then
		wanted = {}
		for _, id in ipairs(soldierIds) do
			if type(id) == "string" then
				wanted[id] = true
			end
		end
	end
	local applied = 0
	for _, s in ipairs(list) do
		if s.hp <= 0 then
			continue
		end
		if wanted then
			if not wanted[s.id] then
				continue
			end
		elseif s.assignedGuardCampId ~= nil or s.assignedTerritoryId ~= nil then
			continue
		end
		local ok = CombatService.IssueCommand(player, s.id, UnitCommands.Type.Move, { position = targetPos }, UnitCommands.Source.Manual)
		if ok then
			applied += 1
		end
	end
	if applied == 0 then
		return false, "Bölgeye gönderilebilecek uygun asker yok", 0
	end
	return true, nil, applied
end

-- G9.2-B F02: Unified WorldBoss soldier command (never pulls camp/territory guards; uses CombatService single attack/cooldown loop)
function CombatService.CommandSoldiersAttackWorldBoss(player: Player, bossId: string, soldierIds: { string }?): (boolean, string?, number)
	if not isOwnerSessionValid(player) then
		return false, "Aktif oturum gerekli", 0
	end
	local list = playerSoldiers[player.UserId]
	if not list or #list == 0 then
		return false, "Gönderilebilecek asker yok", 0
	end
	local wanted: { [string]: boolean }? = nil
	if type(soldierIds) == "table" and #soldierIds > 0 then
		wanted = {}
		for _, id in ipairs(soldierIds) do
			if type(id) == "string" then
				wanted[id] = true
			end
		end
	end
	local applied = 0
	local skippedGuards = 0
	local lastErr: string? = nil
	for _, s in ipairs(list) do
		if s.hp <= 0 then
			continue
		end
		if wanted and not wanted[s.id] then
			continue
		end
		if s.assignedGuardCampId ~= nil or s.assignedTerritoryId ~= nil then
			skippedGuards += 1
			continue
		end
		local ok, err = CombatService.IssueCommand(player, s.id, UnitCommands.Type.Attack, {
			targetId = WORLD_BOSS_TARGET_PREFIX .. bossId,
		}, UnitCommands.Source.Manual)
		if ok then
			applied += 1
		elseif err then
			lastErr = err
		end
	end
	if applied == 0 then
		if skippedGuards > 0 then
			return false, "Kamp veya bölge muhafızları dünya bossuna gönderilemez; önce muhafızlıktan ayır", 0
		end
		return false, lastErr or "Dünya bossuna gönderilebilecek uygun asker yok", 0
	end
	return true, nil, applied
end

-- G9.3-C: Server-authoritative Soldier Dismissal
-- Zero reward/refund; rejects active combat; clears camp/territory guard, WorldBoss target, timers, paths, mob aggro; preserves SoldierVariant collection & Duel snapshot isolation
function CombatService.DismissSoldier(
	player: Player,
	soldierId: any,
	requestId: any?,
	expectedSourceCivId: any?
): (boolean, string?, any?)
	local uid = player.UserId
	if not isOwnerSessionValid(player) or EconomyService.IsLocked(player) then
		return false, "Geçersiz veya kilitli oyuncu oturumu", nil
	end
	if type(soldierId) ~= "string" or soldierId == "" or #soldierId > 96 then
		return false, "Geçersiz asker kimliği", nil
	end
	if type(requestId) ~= "string" or requestId == "" or #requestId > 64 then
		return false, "Geçerli işlem kimliği (requestId) zorunludur", nil
	end
	local activeCivId = if civRunIdProvider then civRunIdProvider(player) else nil
	if expectedSourceCivId ~= nil and activeCivId ~= nil and expectedSourceCivId ~= activeCivId then
		return false, "Eski medeniyete ait asker terhis isteği reddedildi", nil
	end
	local dedupKey = (activeCivId or "civ") .. ":" .. requestId
	if isDuplicateSoldierDismiss(uid, dedupKey) then
		return false, "Mükerrer asker terhis isteği reddedildi", { duplicate = true }
	end

	local list = playerSoldiers[uid]
	if not list or #list == 0 then
		return false, "Asker bulunamadı", nil
	end

	local targetIdx: number? = nil
	local target: SoldierRecord? = nil
	for idx, s in ipairs(list) do
		if s.id == soldierId and s.hp > 0 then
			targetIdx = idx
			target = s
			break
		end
	end
	if not target or not targetIdx then
		return false, "Bu asker sana ait değil veya hayatta değil", nil
	end

	-- Reject active combat (Fighting / GuardChasing or directly engaged by a live mob)
	if target.state == "Fighting" or target.state == "GuardChasing" then
		return false, "Aktif savaşta olan asker terhis edilemez; önce çatışmadan çıkar", nil
	end
	for _, mob in pairs(mobs) do
		if mob.alive and mob.currentTargetKind == "Soldier" and mob.currentTargetUserId == uid and mob.currentTargetUnitId == target.id then
			return false, "Düşman saldırısı altındaki asker terhis edilemez", nil
		end
	end

	-- Clear camp guard, territory guard, WorldBoss target, timers, paths, orders & any stale mob targeting
	target.assignedGuardCampId = nil
	target.assignedTerritoryId = nil
	target.territoryCenterPos = nil
	target.guardPosition = nil
	target.targetId = nil
	target.targetGen = nil
	target.moveTargetPos = nil
	target.path = nil
	target.attackTimer = 0
	target.repathTimer = 0
	target.unreachableRetryTimer = 0
	target.activeOrder = UnitCommands.Type.Stop
	target.state = "Idle"
	for _, mob in pairs(mobs) do
		if mob.currentTargetUserId == uid and mob.currentTargetUnitId == target.id then
			mob.currentTargetKind = nil
			mob.currentTargetUserId = nil
			mob.currentTargetUnitId = nil
			mob.path = nil
		end
	end

	if target.model then
		target.model:Destroy()
	end
	table.remove(list, targetIdx)
	recordSoldierDismiss(uid, dedupKey)

	return true, nil, {
		dismissedSoldierId = target.id,
		unitType = target.unitType,
		soldierVariantId = target.soldierVariantId,
		remainingSoldiers = #list,
		refund = 0,
	}
end

-- G8.2 Server-authoritative Duel Army Snapshot Validator (excludes open-world territory bonuses; never heals/modifies real soldiers)
function CombatService.GetValidatedDuelSoldierSnapshot(
	player: Player,
	soldierIds: { any },
	maxCount: number
): (boolean, string?, { any }?)
	if type(soldierIds) ~= "table" or #soldierIds == 0 then
		return false, "Düello için en az 1 asker seçmelisin", nil
	end
	local cap = math.max(1, math.floor(tonumber(maxCount) or 8))
	if #soldierIds > cap then
		return false, string.format("Düello için en fazla %d asker seçilebilir", cap), nil
	end
	local list = playerSoldiers[player.UserId]
	if not list or #list == 0 then
		return false, "Yaşayan askerin yok", nil
	end
	local byId: { [string]: SoldierRecord } = {}
	for _, s in ipairs(list) do
		if s.hp > 0 then
			byId[s.id] = s
		end
	end
	local seen: { [string]: boolean } = {}
	local snapshots = {}
	for _, rawId in ipairs(soldierIds) do
		if type(rawId) ~= "string" or rawId == "" then
			return false, "Geçersiz asker kimliği", nil
		end
		if seen[rawId] then
			return false, "Aynı asker düelloya birden fazla kez seçilemez", nil
		end
		local s = byId[rawId]
		if not s or s.hp <= 0 then
			return false, "Seçilen asker sana ait değil veya hayatta değil: " .. rawId, nil
		end
		-- Verify base unitType & variant unlock requirements (legacy soldiers kept if owned, valid catalog entry checked)
		local uDef = Config.SOLDIER_TYPES[s.unitType]
		if not uDef then
			return false, "Geçersiz asker türü", nil
		end
		if s.soldierVariantId and not RNGService.HasContent(player, s.soldierVariantId) then
			return false, "Asker varyant sahipliği doğrulanamadı", nil
		end
		seen[rawId] = true
		-- Recompute arena stats explicitly EXCLUDING open-world territory bonuses (G8.1 Section 10 / G8.2 Section 15)
		-- Included scope: permanent collection (activeKing, SoldierVariant), player's current civilization military skills (ArcheryDamage, MagicMastery)
		local arenaStats = ModifierService.GetSoldierEffectiveStats(player, s.unitType, s.soldierVariantId, {
			excludeTerritoryBonuses = true,
		})
		table.insert(snapshots, {
			sourceSoldierId = s.id,
			unitType = s.unitType,
			soldierVariantId = s.soldierVariantId,
			maxHp = arenaStats.maxHp,
			damage = arenaStats.damage,
			moveSpeed = arenaStats.moveSpeed,
			range = arenaStats.range,
			attackInterval = arenaStats.attackInterval,
			splashRadius = arenaStats.splashRadius or 0,
			maxTargets = arenaStats.maxTargets or 1,
			secondaryDamageMultiplier = arenaStats.secondaryDamageMultiplier or 0,
			armorColor = uDef.armorColor,
		})
	end
	return true, nil, snapshots
end

-- Studio-only deterministic helper for moving or damaging a player's soldier in automated G8 tests
function CombatService.SetSoldierPosForTest(player: Player, soldierId: string, pos: Vector3): boolean
	if not RunService:IsStudio() then
		return false
	end
	for _, s in ipairs(playerSoldiers[player.UserId] or {}) do
		if s.id == soldierId then
			s.pos = pos
			s.path = nil
			if s.model then
				s.model:PivotTo(CFrame.new(pos + Vector3.new(0, 1.3, 0)))
			end
			return true
		end
	end
	return false
end

function CombatService.KillSoldierForTest(player: Player, soldierId: string): boolean
	if not RunService:IsStudio() then
		return false
	end
	local list = playerSoldiers[player.UserId]
	if not list then
		return false
	end
	for i = #list, 1, -1 do
		if list[i].id == soldierId then
			list[i].hp = 0
			if list[i].model then
				list[i].model:Destroy()
			end
			table.remove(list, i)
			return true
		end
	end
	return false
end

function CombatService.GetLivingSoldiersForPlayer(userId: number): { { id: string, pos: Vector3, hp: number, maxHp: number, damage: number, range: number, attackInterval: number, splashRadius: number, maxTargets: number, secondaryDamageMultiplier: number, unitType: string, model: Model } }
	local out = {}
	for _, s in ipairs(playerSoldiers[userId] or {}) do
		if s.hp > 0 then
			table.insert(out, s :: any)
		end
	end
	return out
end

function CombatService.DamageSoldierFromWorldBoss(userId: number, soldierId: string, damage: number): boolean
	if not isValidPositiveNumber(damage) then
		return false
	end
	local list = playerSoldiers[userId]
	if not list then
		return false
	end
	for i = #list, 1, -1 do
		local s = list[i]
		if s.id == soldierId and s.hp > 0 then
			if ResourceService.IsInsideAnyPlot(s.pos) then
				return false
			end
			s.hp = math.max(0, s.hp - math.round(damage))
			if s.hp <= 0 then
				if s.model then
					s.model:Destroy()
				end
				table.remove(list, i)
			end
			return true
		end
	end
	return false
end

return CombatService
