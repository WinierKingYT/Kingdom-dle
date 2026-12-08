-- ServerScriptService/Services/WorldBossService.luau
-- G8.3 Server-Authoritative Shared World Boss (StoneGolem), Contribution Ledger & Per-Player Isolated Reward Safety
-- Reuses G6 BOSS_ABILITIES, CombatService LoS/soldier stats, KingService combat & G6.4 per-player rollback/SavePlayer verification

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local EncounterCatalog = require(Shared:WaitForChild("EncounterCatalog"))

local CombatService = require(script.Parent.CombatService)
local EconomyService = require(script.Parent.EconomyService)
local KingService = require(script.Parent.KingService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local ResourceService = require(script.Parent.ResourceService)
local RNGService = require(script.Parent.RNGService)

local WorldBossService = {}

export type ContributionEntry = {
	BossSpawnGeneration: number,
	UserId: number,
	CivilizationRunId: string,
	CivGen: number,
	EffectiveDamage: number,
	ActiveKingDamage: number,
	LastContributionTime: number,
}

export type WorldBossRecord = {
	id: string,
	displayName: string,
	hp: number,
	maxHp: number,
	damage: number,
	attackInterval: number,
	range: number,
	aggroRange: number,
	leashRange: number,
	moveSpeed: number,
	respawnTime: number,
	spawnPos: Vector3,
	pos: Vector3,
	alive: boolean,
	spawnGen: number,
	bossSpawnId: string, -- G9.2-A F01: Globally unique per boss lifecycle (prevents cross-server rewardId collisions)
	respawnTimer: number,
	attackTimer: number,
	aoeCooldownTimer: number,
	idleResetTimer: number,
	activeTelegraph: {
		centerPos: Vector3,
		radius: number,
		damage: number,
		remaining: number,
		part: Part?,
	}?,
	contributions: { [number]: ContributionEntry },
	totalEffectiveDamage: number,
	processedAttackIds: { [string]: boolean },
	model: Model?,
	hpLabel: TextLabel?,
}

local bosses: { [string]: WorldBossRecord } = {}
local processedRewardIdsInMemory: { [number]: { [string]: boolean } } = {}
local pendingPersistRewardIds: { [number]: { [string]: boolean } } = {}
local settlementInProgress: { [number]: boolean } = {} -- G9.2-A F05: Blocks Merge/NewWorld during WorldBoss reward save/verify
local lastRewardByUser: { [number]: any } = {}
local initialized = false
local loopStarted = false

local sessionValidator: ((number) -> boolean)? = nil
local onStateChangedCallback: ((Player) -> ())? = nil
local onShotVisualCallback: ((Vector3, Vector3) -> ())? = nil
local studioTestPlayers: { [number]: any } = {}
local studioForceProdGate = false
local studioRewardFaultInjector: ((string, Player) -> ())? = nil
local syncBossVisualsForGate: (() -> ())? = nil

function WorldBossService.SetSessionValidator(fn: ((number) -> boolean)?)
	sessionValidator = fn
end

function WorldBossService.SetShotVisualCallback(fn: ((Vector3, Vector3) -> ())?)
	onShotVisualCallback = fn
end

function WorldBossService.RegisterTestPlayer(mockPlayer: any)
	if RunService:IsStudio() and type(mockPlayer) == "table" and type(mockPlayer.UserId) == "number" then
		studioTestPlayers[mockPlayer.UserId] = mockPlayer
	end
end

function WorldBossService.UnregisterTestPlayer(userId: number)
	if RunService:IsStudio() then
		studioTestPlayers[userId] = nil
	end
end

function WorldBossService.SetForceProdGateForTest(enabled: boolean)
	if RunService:IsStudio() then
		studioForceProdGate = enabled == true
		if syncBossVisualsForGate then
			syncBossVisualsForGate()
		end
	end
end

function WorldBossService.SetStudioRewardFaultInjector(fn: ((string, Player) -> ())?)
	if RunService:IsStudio() then
		studioRewardFaultInjector = fn
	end
end

-- G8.3 Dedicated server-side World Boss production gate (never bypassable from clients)
function WorldBossService.IsWorldBossesAllowed(): boolean
	if RunService:IsStudio() and not studioForceProdGate then
		return true
	end
	return Config.WORLD_SESSION ~= nil and Config.WORLD_SESSION.ALLOW_WORLD_BOSSES_IN_PROD == true
end

local function findPlayer(userId: number): any?
	local real = Players:GetPlayerByUserId(userId)
	if real then
		return real
	end
	if RunService:IsStudio() then
		return studioTestPlayers[userId]
	end
	return nil
end

local function getAllActivePlayers(): { any }
	local out = {}
	local seen: { [number]: boolean } = {}
	for _, p in ipairs(Players:GetPlayers()) do
		seen[p.UserId] = true
		table.insert(out, p)
	end
	if RunService:IsStudio() then
		for uid, mp in pairs(studioTestPlayers) do
			if not seen[uid] then
				seen[uid] = true
				table.insert(out, mp)
			end
		end
	end
	return out
end

local function isPlayerSessionValid(userId: number): boolean
	if sessionValidator then
		return sessionValidator(userId)
	end
	local p = findPlayer(userId)
	if not p then
		return false
	end
	return PlayerStateService.IsSessionActive(p)
		and PlayerStateService.IsInitialized(p)
		and not PlayerStateService.IsTransitionUnknown(p)
		and not EconomyService.IsLocked(p)
end

local function getCivContext(playerOrUid: any): (string?, number)
	local p = if type(playerOrUid) == "number" then findPlayer(playerOrUid) else playerOrUid
	if not p then
		return nil, 0
	end
	local meta = PlayerStateService.GetActiveCivilizationMeta(p)
	return meta and meta.civilizationRunId or nil, PlayerStateService.GetCivGeneration(p)
end

local function notifyAllPlayers()
	if not onStateChangedCallback then
		return
	end
	for _, p in ipairs(Players:GetPlayers()) do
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

local function clearBossTelegraph(boss: WorldBossRecord)
	if boss.activeTelegraph and boss.activeTelegraph.part then
		boss.activeTelegraph.part:Destroy()
		boss.activeTelegraph.part = nil
	end
	boss.activeTelegraph = nil
end

local function updateBossVisual(boss: WorldBossRecord)
	if boss.hpLabel then
		if boss.alive then
			boss.hpLabel.Text = string.format("%s · %d/%d", boss.displayName, boss.hp, boss.maxHp)
		else
			boss.hpLabel.Text = string.format("%s · Yeniden Doğuş: %dsn", boss.displayName, math.ceil(math.max(0, boss.respawnTimer)))
		end
	end
	if boss.model and boss.model.PrimaryPart then
		local sz = boss.model.PrimaryPart.Size
		if boss.alive then
			boss.model:PivotTo(CFrame.new(boss.pos + Vector3.new(0, sz.Y * 0.5, 0)))
		else
			boss.model:PivotTo(CFrame.new(boss.spawnPos + Vector3.new(0, -40, 0)))
		end
	end
end

local function spawnBossVisual(boss: WorldBossRecord, def: any)
	local worldFolder = workspace:FindFirstChild("World")
	if not worldFolder then
		return
	end
	local folder = worldFolder:FindFirstChild("WorldBosses")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "WorldBosses"
		folder.Parent = worldFolder
	end
	local existing = folder:FindFirstChild(boss.id)
	if existing then
		existing:Destroy()
	end

	local model = Instance.new("Model")
	model.Name = boss.id
	model:SetAttribute("WorldBossId", boss.id)
	model:SetAttribute("IsWorldBoss", true)

	local sz = def.size or Vector3.new(5.5, 6.5, 4.8)
	local body = makePart({
		Name = "Body",
		Size = sz,
		Position = boss.pos + Vector3.new(0, sz.Y * 0.5, 0),
		Color = def.bodyColor or Color3.fromRGB(112, 108, 102),
		Material = Enum.Material.Rock,
		CanCollide = false,
		Parent = model,
	})

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(220, 32)
	bb.StudsOffset = Vector3.new(0, sz.Y * 0.6 + 2.0, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 320
	bb.Parent = body

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(92, 24, 24)
	lbl.BackgroundTransparency = 0.15
	lbl.TextColor3 = Color3.fromRGB(255, 242, 230)
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 13
	lbl.Parent = bb
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = lbl

	model.PrimaryPart = body
	model.Parent = folder
	boss.model = model
	boss.hpLabel = lbl
	updateBossVisual(boss)
end

local function destroyBossVisual(boss: WorldBossRecord)
	clearBossTelegraph(boss)
	if boss.model then
		boss.model:Destroy()
		boss.model = nil
	end
	boss.hpLabel = nil
end

syncBossVisualsForGate = function()
	local allowed = WorldBossService.IsWorldBossesAllowed()
	for id, boss in pairs(bosses) do
		if allowed then
			if not boss.model then
				local def = Config.WORLD_BOSSES and Config.WORLD_BOSSES[id]
				if def then
					spawnBossVisual(boss, def)
				end
			end
		else
			destroyBossVisual(boss)
		end
	end
end

function WorldBossService.Init()
	if initialized then
		return
	end
	initialized = true
	bosses = {}
	for id, def in pairs(Config.WORLD_BOSSES or {}) do
		local rec: WorldBossRecord = {
			id = id,
			displayName = def.displayName or id,
			hp = def.maxHp or 2500,
			maxHp = def.maxHp or 2500,
			damage = def.damage or 18,
			attackInterval = def.attackInterval or 2.5,
			range = def.range or 7.5,
			aggroRange = def.aggroRange or 22,
			leashRange = def.leashRange or 26,
			moveSpeed = def.moveSpeed or 7.5,
			respawnTime = def.respawnTime or 600,
			spawnPos = def.spawnPos or Vector3.new(0, 0.5, 144),
			pos = def.spawnPos or Vector3.new(0, 0.5, 144),
			alive = true,
			spawnGen = 1,
			bossSpawnId = "BossSpawn_" .. HttpService:GenerateGUID(false),
			respawnTimer = 0,
			attackTimer = 1.0,
			aoeCooldownTimer = 3.0,
			idleResetTimer = 0,
			activeTelegraph = nil,
			contributions = {},
			totalEffectiveDamage = 0,
			processedAttackIds = {},
			model = nil,
			hpLabel = nil,
		}
		bosses[id] = rec
		-- G9.2-C F06: Do NOT spawn visible 3D WorldBoss model when prod gate is closed
		if WorldBossService.IsWorldBossesAllowed() then
			spawnBossVisual(rec, def)
		end
	end
	-- G9.2-B F02/F07: Unify WorldBoss soldier combat inside CombatService (single cooldown/state machine)
	CombatService.SetWorldBossCombatHooks({
		getAliveBoss = WorldBossService.GetAliveBossInfo,
		damageBoss = function(attackerPlayer: Player, bossId: string, expectedSpawnGen: number?, rawDamage: number, attackerPos: Vector3)
			return WorldBossService.DamageBoss(attackerPlayer, bossId, expectedSpawnGen, rawDamage, "Soldier", attackerPos, nil)
		end,
	})
end

-- Explicitly documented reset/heal policy: when StoneGolem resets out of combat, HP returns to max & contribution ledger is cleared cleanly
function WorldBossService.ResetBossEncounter(bossId: string)
	local boss = bosses[bossId]
	if not boss then
		return
	end
	clearBossTelegraph(boss)
	boss.hp = boss.maxHp
	boss.pos = boss.spawnPos
	boss.idleResetTimer = 0
	boss.attackTimer = 1.0
	boss.contributions = {}
	boss.totalEffectiveDamage = 0
	boss.processedAttackIds = {}
	updateBossVisual(boss)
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

local function recordInMemoryRewardId(userId: number, rewardId: string)
	local m = processedRewardIdsInMemory[userId]
	if not m then
		m = {}
		processedRewardIdsInMemory[userId] = m
	end
	m[rewardId] = true
end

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

-- G9.2-A F05: Reconcile pending WorldBoss rewards ONLY after an authoritative SavePlayer confirms persistence (never re-grants)
function WorldBossService.ReconcilePendingRewards(player: Player)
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

function WorldBossService.HasPendingOrSettlingReward(player: Player): boolean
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

function WorldBossService.CheckTransitionBlock(player: Player): (boolean, string?)
	if WorldBossService.HasPendingOrSettlingReward(player) then
		return true, "Dünya bossu ödül kaydı doğrulanmadan Merge veya Yeni Dünya başlatılamaz"
	end
	return false, nil
end

-- Limited reconciliation retry for uncertain pending WorldBoss saves (never re-applies rewards)
function WorldBossService.TryReconcilePendingSave(player: Player): (boolean, string?)
	local uid = player.UserId
	local pend = pendingPersistRewardIds[uid]
	if not pend then
		return true, nil
	end
	local hasAny = false
	for _ in pairs(pend) do
		hasAny = true
		break
	end
	if not hasAny then
		pendingPersistRewardIds[uid] = nil
		return true, nil
	end
	if PlayerStateService.IsTestSession(player) then
		WorldBossService.ReconcilePendingRewards(player)
		return true, nil
	end
	settlementInProgress[uid] = true
	local ok, err = PlayerStateService.SavePlayer(player, false)
	settlementInProgress[uid] = nil
	if ok then
		WorldBossService.ReconcilePendingRewards(player)
		return true, nil
	end
	return false, err or "Bekleyen ödül kaydı uzlaştırılamadı"
end

-- G6.4 / G9.2-A per-player authoritative persistence verification (never claims confirmed persistence if SavePlayer fails)
local function persistAndVerifyPlayerReward(player: Player, rewardId: string): (boolean, boolean, string?)
	if PlayerStateService.IsTestSession(player) then
		return true, false, nil
	end
	local uid = player.UserId
	settlementInProgress[uid] = true
	local saveOk, saveErr = PlayerStateService.SavePlayer(player, false)
	if saveOk then
		settlementInProgress[uid] = nil
		return true, true, nil
	end
	if verifyRewardInAuthoritativeStore(player, rewardId) then
		settlementInProgress[uid] = nil
		return true, true, nil
	end
	local pend = pendingPersistRewardIds[uid]
	if not pend then
		pend = {}
		pendingPersistRewardIds[uid] = pend
	end
	pend[rewardId] = true
	settlementInProgress[uid] = nil
	return false, false, saveErr or "Dünya bossu ödül kaydı doğrulanamadı"
end

-- Settle ONE player's proportional reward in their own authoritative context (failure NEVER rolls back other players' rewards!)
local function settleSinglePlayerBossReward(
	player: Player,
	bossId: string,
	bossSpawnId: string,
	spawnGen: number,
	entry: ContributionEntry,
	totalValidDamage: number,
	shares: { Wood: number, Stone: number, Food: number, Gold: number, Shards: number, XP: number }
): (boolean, string?, any?)
	local uid = player.UserId
	if not isPlayerSessionValid(uid) then
		return false, "Oturum ödül için uygun değil", nil
	end
	local curCid, curGen = getCivContext(player)
	if curCid == nil or curCid ~= entry.CivilizationRunId or curGen ~= entry.CivGen then
		return false, "Eski medeniyet katkısı yeni medeniyette ödül oluşturmaz", nil
	end
	-- G9.2-A F01: Globally unique per-lifecycle BossSpawnId prevents cross-server/restart collisions while remaining deterministic on retries
	local rewardId = string.format("WorldBoss:%s:%d", bossSpawnId, uid)
	if isRewardAlreadyProcessed(player, rewardId) then
		return false, "Mükerrer dünya bossu ödülü reddedildi", nil
	end

	local walletSnap = EconomyService.GetResources(player)
	local profileSnap = PlayerStateService.SnapshotPersistentProfile(player)
	local prevShards = RNGService.GetSummary(player).shards
	local committed = false
	local xpInfo: any = nil

	local okExec, errExec = pcall(function()
		if not PlayerStateService.RecordProcessedRewardId(player, rewardId) then
			error("Ödül kimliği kaydedilemedi")
		end
		if shares.Wood > 0 or shares.Stone > 0 or shares.Food > 0 or shares.Gold > 0 then
			if not EconomyService.AddResources(player, {
				Wood = shares.Wood,
				Stone = shares.Stone,
				Food = shares.Food,
				Gold = shares.Gold,
			}) then
				error("Kaynak kredisi başarısız")
			end
		end
		if shares.Shards > 0 then
			RNGService.AddShards(player, shares.Shards)
		end
		if shares.XP > 0 then
			local xOk, xErr, xi = PlayerStateService.AddPlayerXP(player, shares.XP, "WorldBoss:" .. bossId)
			if not xOk then
				error(xErr or "XP kredisi başarısız")
			end
			xpInfo = xi
		end
		if RunService:IsStudio() and studioRewardFaultInjector then
			studioRewardFaultInjector("WorldBossRewardPostMutate", player)
		end
		committed = true
	end)

	if not committed then
		EconomyService.RestoreWalletSnapshot(player, walletSnap)
		PlayerStateService.RestorePersistentProfileSnapshot(player, profileSnap)
		RNGService.RollbackLootAndShards(player, prevShards, nil)
		KingService.RefreshStats(player)
		return false, "Dünya bossu ödülü sırasında hata (yalnızca bu oyuncu geri alındı): " .. tostring(errExec), nil
	end

	recordInMemoryRewardId(uid, rewardId)
	local persistedOk, wroteStore, persistErr = persistAndVerifyPlayerReward(player, rewardId)

	local summary = {
		rewardId = rewardId,
		bossId = bossId,
		spawnGen = spawnGen,
		effectiveDamage = entry.EffectiveDamage,
		activeKingDamage = entry.ActiveKingDamage,
		contributionPct = math.round((entry.EffectiveDamage / math.max(1, totalValidDamage)) * 1000) / 10,
		Wood = shares.Wood,
		Stone = shares.Stone,
		Food = shares.Food,
		Gold = shares.Gold,
		Shards = shares.Shards,
		XP = shares.XP,
		levelsGained = xpInfo and xpInfo.levelsGained or 0,
		persisted = persistedOk,
		wroteDataStore = wroteStore,
		persistenceUncertain = not persistedOk,
		persistError = persistErr,
	}
	lastRewardByUser[uid] = summary
	return true, persistErr, summary
end

-- Pure proportional pool calculation guaranteeing rounded totals NEVER exceed pool caps (reused by tests)
function WorldBossService.ComputeProportionalRewards(
	contributions: { [number]: ContributionEntry },
	totalValidDamage: number,
	rewardPool: { Wood: number, Stone: number, Food: number, Gold: number, Shards: number, XP: number },
	minRatio: number
): { [number]: { Wood: number, Stone: number, Food: number, Gold: number, Shards: number, XP: number } }
	local out: { [number]: { Wood: number, Stone: number, Food: number, Gold: number, Shards: number, XP: number } } = {}
	if totalValidDamage <= 0 then
		return out
	end
	local sortedUids = {}
	for uid in pairs(contributions) do
		table.insert(sortedUids, uid)
	end
	table.sort(sortedUids)

	local rem = {
		Wood = math.max(0, math.floor(rewardPool.Wood or 0)),
		Stone = math.max(0, math.floor(rewardPool.Stone or 0)),
		Food = math.max(0, math.floor(rewardPool.Food or 0)),
		Gold = math.max(0, math.floor(rewardPool.Gold or 0)),
		Shards = math.max(0, math.floor(rewardPool.Shards or 0)),
		XP = math.max(0, math.floor(rewardPool.XP or 0)),
	}

	for _, uid in ipairs(sortedUids) do
		local entry = contributions[uid]
		if entry and entry.EffectiveDamage > 0 then
			local ratio = entry.EffectiveDamage / totalValidDamage
			if ratio >= minRatio then
				-- Active-King-only XP ratio: soldier-only damage yields 0 XP (Section 22)
				local kingRatio = math.clamp((entry.ActiveKingDamage or 0) / totalValidDamage, 0, ratio)
				local remAny: any = rem
				local function take(key: string, r: number): number
					local raw = math.floor(((rewardPool :: any)[key] or 0) * r)
					local granted = math.min(math.max(0, raw), remAny[key])
					remAny[key] -= granted
					return granted
				end
				out[uid] = {
					Wood = take("Wood", ratio),
					Stone = take("Stone", ratio),
					Food = take("Food", ratio),
					Gold = take("Gold", ratio),
					Shards = take("Shards", ratio),
					XP = take("XP", kingRatio),
				}
			end
		end
	end
	return out
end

local function distributeBossDeathRewards(boss: WorldBossRecord): { [number]: any }
	local def = Config.WORLD_BOSSES[boss.id]
	if not def or boss.totalEffectiveDamage <= 0 then
		return {}
	end
	local minRatio = def.minContributionRatio or 0.05
	local pool = def.rewardPool or { Wood = 300, Stone = 200, Food = 150, Gold = 100, Shards = 30, XP = 200 }
	local sharesByUser = WorldBossService.ComputeProportionalRewards(boss.contributions, boss.totalEffectiveDamage, pool, minRatio)

	local results: { [number]: any } = {}
	local sortedUids = {}
	for uid in pairs(sharesByUser) do
		table.insert(sortedUids, uid)
	end
	table.sort(sortedUids)

	for _, uid in ipairs(sortedUids) do
		local entry = boss.contributions[uid]
		local p = findPlayer(uid)
		if p and entry and entry.BossSpawnGeneration == boss.spawnGen then
			local ok, err, sum = settleSinglePlayerBossReward(p, boss.id, boss.bossSpawnId, boss.spawnGen, entry, boss.totalEffectiveDamage, sharesByUser[uid])
			results[uid] = { ok = ok, err = err, summary = sum }
		end
	end
	return results
end

function WorldBossService.FindNearestAliveBoss(pos: Vector3, maxRange: number): (string?, number?)
	if not WorldBossService.IsWorldBossesAllowed() then
		return nil, nil
	end
	local bestId: string? = nil
	local bestGen: number? = nil
	local bestDist = maxRange
	for id, boss in pairs(bosses) do
		if boss.alive then
			local d = (boss.pos - pos).Magnitude
			if d <= bestDist then
				bestDist = d
				bestId = id
				bestGen = boss.spawnGen
			end
		end
	end
	return bestId, bestGen
end

-- Authoritative World Boss damage & contribution recording (zero overkill contribution, duplicate attackId rejected, stale spawnGen/civ rejected)
function WorldBossService.DamageBoss(
	player: Player,
	bossId: any,
	expectedSpawnGen: number?,
	rawDamage: any,
	sourceKind: string, -- "King" | "Soldier"
	attackerPos: Vector3?,
	attackId: string?
): (boolean, string?, any?)
	if not WorldBossService.IsWorldBossesAllowed() then
		return false, "Dünya bossu üretim ortamında henüz etkinleştirilmedi", nil
	end
	if not player or not isPlayerSessionValid(player.UserId) then
		return false, "Geçersiz veya kilitli oyuncu oturumu", nil
	end
	if sourceKind ~= "King" and sourceKind ~= "Soldier" then
		-- Fixed defense towers are explicitly excluded from World Boss targeting (Section 20)
		return false, "Bu kaynak türü dünya bossuna hasar veremez", nil
	end
	if type(bossId) ~= "string" then
		return false, "Geçersiz dünya bossu kimliği", nil
	end
	local boss = bosses[bossId]
	if not boss or not boss.alive or boss.hp <= 0 then
		return false, "Dünya bossu şu anda hayatta değil", nil
	end
	if expectedSpawnGen ~= nil and expectedSpawnGen ~= boss.spawnGen then
		return false, "Eski boss spawn nesline (BossSpawnGeneration) saldırı reddedildi", nil
	end
	if type(rawDamage) ~= "number" or rawDamage ~= rawDamage or rawDamage == math.huge or rawDamage <= 0 then
		return false, "Geçersiz hasar değeri", nil
	end
	if attackerPos and ResourceService.IsInsideAnyPlot(attackerPos) then
		return false, "Güvenli köy içinden dünya bossuna saldırılamaz", nil
	end
	if type(attackId) == "string" and attackId ~= "" then
		if boss.processedAttackIds[attackId] then
			return false, "Mükerrer saldırı callback'i reddedildi", nil
		end
		boss.processedAttackIds[attackId] = true
	end

	local curCid, curGen = getCivContext(player)
	if not curCid then
		return false, "Aktif medeniyet bağlamı bulunamadı", nil
	end

	-- Exact effective damage capped by boss remaining HP (NO overkill contribution — Section 21)
	local appliedRaw = math.max(1, math.round(rawDamage))
	local effective = math.min(boss.hp, appliedRaw)
	if effective <= 0 then
		return false, "Dünya bossu zaten yenildi", nil
	end

	boss.hp -= effective
	boss.idleResetTimer = 0
	boss.totalEffectiveDamage += effective

	local uid = player.UserId
	local entry = boss.contributions[uid]
	if not entry or entry.BossSpawnGeneration ~= boss.spawnGen or entry.CivilizationRunId ~= curCid or entry.CivGen ~= curGen then
		entry = {
			BossSpawnGeneration = boss.spawnGen,
			UserId = uid,
			CivilizationRunId = curCid,
			CivGen = curGen,
			EffectiveDamage = 0,
			ActiveKingDamage = 0,
			LastContributionTime = os.clock(),
		}
		boss.contributions[uid] = entry
	end
	entry.EffectiveDamage += effective
	if sourceKind == "King" then
		entry.ActiveKingDamage += effective
	end
	entry.LastContributionTime = os.clock()

	local killed = false
	local rewardResults: { [number]: any }? = nil
	if boss.hp <= 0 then
		killed = true
		boss.alive = false
		boss.hp = 0
		boss.respawnTimer = boss.respawnTime
		clearBossTelegraph(boss)
		-- Distribute proportional rewards (NO normal mob last-hit reward, NO WORLD_KING_KILL_XP!)
		rewardResults = distributeBossDeathRewards(boss)
	end
	updateBossVisual(boss)
	if killed then
		notifyAllPlayers()
	end
	return true, nil, {
		bossId = boss.id,
		spawnGen = boss.spawnGen,
		effectiveDamage = effective,
		remainingHp = boss.hp,
		killed = killed,
		rewardResults = rewardResults,
	}
end

function WorldBossService.GetAliveBossInfo(bossId: string): { id: string, pos: Vector3, spawnGen: number, model: Model? }?
	if not WorldBossService.IsWorldBossesAllowed() then
		return nil
	end
	local boss = bosses[bossId]
	if not boss or not boss.alive or boss.hp <= 0 then
		return nil
	end
	return {
		id = boss.id,
		pos = boss.pos,
		spawnGen = boss.spawnGen,
		model = boss.model,
	}
end

function WorldBossService.SendSoldiersToBoss(player: Player, bossId: any?, soldierIds: { string }?): (boolean, string?, number)
	if not WorldBossService.IsWorldBossesAllowed() then
		return false, "Dünya bossu üretim ortamında henüz etkinleştirilmedi", 0
	end
	if not isPlayerSessionValid(player.UserId) then
		return false, "Aktif oturum gerekli", 0
	end
	local targetId = if type(bossId) == "string" and bossId ~= "" then bossId else "StoneGolem"
	local boss = bosses[targetId]
	if not boss or not boss.alive or boss.hp <= 0 then
		return false, "Dünya bossu şu anda hayatta değil", 0
	end
	return CombatService.CommandSoldiersAttackWorldBoss(player, boss.id, soldierIds)
end

local function stepWorldBoss(boss: WorldBossRecord, dt: number): boolean
	if not WorldBossService.IsWorldBossesAllowed() then
		return false
	end
	local def = Config.WORLD_BOSSES[boss.id]
	if not def then
		return false
	end

	if not boss.alive then
		boss.respawnTimer -= dt
		if boss.respawnTimer <= 0 then
			boss.alive = true
			boss.spawnGen += 1 -- New BossSpawnGeneration + globally unique BossSpawnId
			boss.bossSpawnId = "BossSpawn_" .. HttpService:GenerateGUID(false)
			boss.hp = boss.maxHp
			boss.pos = boss.spawnPos
			boss.attackTimer = 1.0
			boss.aoeCooldownTimer = 3.0
			boss.idleResetTimer = 0
			boss.contributions = {}
			boss.totalEffectiveDamage = 0
			boss.processedAttackIds = {}
			updateBossVisual(boss)
			return true
		end
		return false
	end

	local dirty = false
	local activePlayers = getAllActivePlayers()

	-- 1. Soldier attacks on WorldBoss are now unified inside CombatService (G9.2-B F02/F07)
	-- 2. Resolve active telegraphed AoE (GolemQuake: 8 stud radius, 25 dmg, 1.5s pre-warning; never hits inside safe plots)
	if boss.activeTelegraph then
		boss.activeTelegraph.remaining -= dt
		if boss.activeTelegraph.remaining <= 0 then
			local tg = boss.activeTelegraph
			clearBossTelegraph(boss)
			for _, p in ipairs(activePlayers) do
				local uid = p.UserId
				if not isPlayerSessionValid(uid) then
					continue
				end
				local kPos = KingService.GetWorldPosition(uid)
				if kPos and not ResourceService.IsInsideAnyPlot(kPos) and (kPos - tg.centerPos).Magnitude <= tg.radius then
					KingService.DamageKing(uid, tg.damage, "World")
				end
				for _, s in ipairs(CombatService.GetLivingSoldiersForPlayer(uid)) do
					if not ResourceService.IsInsideAnyPlot(s.pos) and (s.pos - tg.centerPos).Magnitude <= tg.radius then
						CombatService.DamageSoldierFromWorldBoss(uid, s.id, tg.damage)
					end
				end
			end
			dirty = true
		end
		return dirty
	end

	-- 3. Pick nearest valid open-world combatant (King in World context or living open-world soldier) within leashRange (NEVER safe plots/workers/buildings)
	local bestKind: string? = nil
	local bestUserId: number? = nil
	local bestSoldierId: string? = nil
	local bestPos: Vector3? = nil
	local bestDist = boss.aggroRange

	for _, p in ipairs(activePlayers) do
		local uid = p.UserId
		if not isPlayerSessionValid(uid) then
			continue
		end
		local kPos = KingService.GetWorldPosition(uid)
		if kPos and not ResourceService.IsInsideAnyPlot(kPos) and (kPos - boss.spawnPos).Magnitude <= boss.leashRange then
			local d = (kPos - boss.pos).Magnitude
			if d <= bestDist then
				bestDist = d
				bestKind = "King"
				bestUserId = uid
				bestSoldierId = nil
				bestPos = kPos
			end
		end
		for _, s in ipairs(CombatService.GetLivingSoldiersForPlayer(uid)) do
			if not ResourceService.IsInsideAnyPlot(s.pos) and (s.pos - boss.spawnPos).Magnitude <= boss.leashRange then
				local d = (s.pos - boss.pos).Magnitude
				if d <= bestDist then
					bestDist = d
					bestKind = "Soldier"
					bestUserId = uid
					bestSoldierId = s.id
					bestPos = s.pos
				end
			end
		end
	end

	if not bestPos or not bestKind or not bestUserId then
		-- Out of combat: return to spawnPos; if damaged for resetIdleTimeout -> full heal + clear contributions
		local homeDelta = boss.spawnPos - boss.pos
		if homeDelta.Magnitude > 0.5 then
			local step = math.min(homeDelta.Magnitude, boss.moveSpeed * dt)
			boss.pos = boss.pos + homeDelta.Unit * step
			updateBossVisual(boss)
		end
		if boss.hp < boss.maxHp then
			boss.idleResetTimer += dt
			if boss.idleResetTimer >= (def.resetIdleTimeout or 20.0) then
				WorldBossService.ResetBossEncounter(boss.id)
				return true
			end
		end
		return dirty
	end

	boss.idleResetTimer = 0
	if boss.aoeCooldownTimer > 0 then
		boss.aoeCooldownTimer = math.max(0, boss.aoeCooldownTimer - dt)
	end
	if boss.attackTimer > 0 then
		boss.attackTimer = math.max(0, boss.attackTimer - dt)
	end

	-- Trigger telegraphed GolemQuake (shared G6 BOSS_ABILITIES.GolemQuake)
	local quakeDef = EncounterCatalog.BOSS_ABILITIES and EncounterCatalog.BOSS_ABILITIES.GolemQuake
	local quakeTriggerRange = (quakeDef and quakeDef.triggerRange) or 12.0
	if boss.aoeCooldownTimer <= 0 and bestDist <= quakeTriggerRange then
		local radius = (quakeDef and quakeDef.radius) or (def.aoeRadius or 8.0)
		local dmg = (quakeDef and quakeDef.damage) or (def.aoeDamage or 25)
		local teleDur = (quakeDef and quakeDef.telegraphDuration) or (def.aoeTelegraphDuration or 1.5)
		local cd = (quakeDef and quakeDef.cooldown) or (def.aoeCooldown or 10.0)
		local ringPart: Part? = nil
		local worldFolder = workspace:FindFirstChild("World")
		if worldFolder then
			ringPart = makePart({
				Name = "WorldBossTelegraph_" .. boss.id,
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(0.25, radius * 2, radius * 2),
				CFrame = CFrame.new(boss.pos.X, 0.16, boss.pos.Z) * CFrame.Angles(0, 0, math.rad(90)),
				Color = Color3.fromRGB(232, 68, 42),
				Material = Enum.Material.Neon,
				Transparency = 0.45,
				CanCollide = false,
				Parent = worldFolder,
			})
		end
		boss.activeTelegraph = {
			centerPos = boss.pos,
			radius = radius,
			damage = dmg,
			remaining = teleDur,
			part = ringPart,
		}
		boss.aoeCooldownTimer = cd
		return true
	end

	-- Move toward target inside leashRange or execute basic attack
	if bestDist <= boss.range then
		if boss.attackTimer <= 0 then
			boss.attackTimer = boss.attackInterval
			if bestKind == "King" then
				KingService.DamageKing(bestUserId, boss.damage, "World")
			elseif bestKind == "Soldier" and bestSoldierId then
				CombatService.DamageSoldierFromWorldBoss(bestUserId, bestSoldierId, boss.damage)
			end
			dirty = true
		end
	else
		local delta = Vector3.new(bestPos.X - boss.pos.X, 0, bestPos.Z - boss.pos.Z)
		local d = delta.Magnitude
		if d > 0.1 then
			local cand = boss.pos + (delta / d) * math.min(d, boss.moveSpeed * dt)
			if (cand - boss.spawnPos).Magnitude <= boss.leashRange and not ResourceService.IsInsideAnyPlot(cand) then
				boss.pos = cand
				updateBossVisual(boss)
			end
		end
	end
	return dirty
end

function WorldBossService.StepForTest(dt: number)
	if not RunService:IsStudio() then
		return
	end
	local rem = math.max(0, dt)
	local slice = 0.25
	while rem > 0 do
		local step = math.min(slice, rem)
		for _, boss in pairs(bosses) do
			stepWorldBoss(boss, step)
		end
		rem -= step
	end
end

function WorldBossService.RespawnBossForTest(bossId: string)
	if not RunService:IsStudio() then
		return
	end
	local boss = bosses[bossId]
	if boss then
		clearBossTelegraph(boss)
		boss.alive = true
		boss.spawnGen += 1
		boss.bossSpawnId = "BossSpawn_" .. HttpService:GenerateGUID(false)
		boss.hp = boss.maxHp
		boss.pos = boss.spawnPos
		boss.respawnTimer = 0
		boss.attackTimer = 1.0
		boss.aoeCooldownTimer = 3.0
		boss.idleResetTimer = 0
		boss.contributions = {}
		boss.totalEffectiveDamage = 0
		boss.processedAttackIds = {}
		updateBossVisual(boss)
	end
end

function WorldBossService.GetBossState(bossId: string?): WorldBossRecord?
	return bosses[bossId or "StoneGolem"]
end

-- Invalidate stale-civ contributions on Merge / NewWorld (Section 21)
function WorldBossService.OnPlayerCivilizationChanged(player: Player)
	local uid = player.UserId
	for _, boss in pairs(bosses) do
		if boss.contributions[uid] then
			boss.contributions[uid] = nil
		end
	end
end

function WorldBossService.CleanupPlayer(player: Player)
	local uid = player.UserId
	lastRewardByUser[uid] = nil
	processedRewardIdsInMemory[uid] = nil
	pendingPersistRewardIds[uid] = nil
	settlementInProgress[uid] = nil
end

function WorldBossService.GetSummary(player: Player)
	local uid = player.UserId
	-- G9.2-C F06: Never leak live WorldBoss state when prod gate is disabled
	if not WorldBossService.IsWorldBossesAllowed() then
		return { allowed = false, boss = nil, lastReward = nil }
	end
	local curCid, curGen = getCivContext(player)
	local boss = bosses["StoneGolem"]
	if not boss then
		return { allowed = true, boss = nil, lastReward = lastRewardByUser[uid] }
	end
	local myEntry = boss.contributions[uid]
	local myValid = myEntry ~= nil
		and myEntry.BossSpawnGeneration == boss.spawnGen
		and myEntry.CivilizationRunId == curCid
		and myEntry.CivGen == curGen
	local myDmg = if myValid and myEntry then myEntry.EffectiveDamage else 0
	local myKingDmg = if myValid and myEntry then myEntry.ActiveKingDamage else 0
	local myPct = if boss.totalEffectiveDamage > 0 then math.round((myDmg / boss.totalEffectiveDamage) * 1000) / 10 else 0
	local def = Config.WORLD_BOSSES[boss.id]
	local minPct = math.round(((def and def.minContributionRatio) or 0.05) * 1000) / 10
	return {
		allowed = WorldBossService.IsWorldBossesAllowed(),
		boss = {
			id = boss.id,
			displayName = boss.displayName,
			alive = boss.alive,
			hp = boss.hp,
			maxHp = boss.maxHp,
			spawnGen = boss.spawnGen,
			respawnRemaining = if boss.alive then 0 else math.ceil(math.max(0, boss.respawnTimer)),
			pos = boss.pos,
			totalEffectiveDamage = boss.totalEffectiveDamage,
			myEffectiveDamage = myDmg,
			myActiveKingDamage = myKingDmg,
			myContributionPct = myPct,
			minContributionPct = minPct,
			qualifiesForReward = myPct >= minPct,
			telegraphActive = boss.activeTelegraph ~= nil,
		},
		lastReward = lastRewardByUser[uid],
	}
end

function WorldBossService.Start(onStateChanged: (Player) -> ())
	onStateChangedCallback = onStateChanged
	if not initialized then
		WorldBossService.Init()
	end
	if loopStarted then
		return
	end
	loopStarted = true
	local interval = 0.25
	task.spawn(function()
		while true do
			task.wait(interval)
			local anyDirty = false
			for _, boss in pairs(bosses) do
				if stepWorldBoss(boss, interval) then
					anyDirty = true
				end
			end
			if anyDirty then
				notifyAllPlayers()
			end
		end
	end)
end

return WorldBossService
