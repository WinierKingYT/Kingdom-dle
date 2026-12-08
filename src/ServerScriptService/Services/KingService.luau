-- ServerScriptService/Services/KingService.luau
-- Server-authoritative Playable King: movement, active gathering, G6.0 combat abilities, Guard DR, CombatContext isolation

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local PlotService = require(script.Parent.PlotService)
local EconomyService = require(script.Parent.EconomyService)
local RNGService = require(script.Parent.RNGService)
local NavigationService = require(script.Parent.NavigationService)
local CombatService = require(script.Parent.CombatService)
local ResourceService = require(script.Parent.ResourceService)
local ModifierService = require(script.Parent.ModifierService)

local KingService = {}

export type ArenaBounds = {
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
}

export type EncounterCombatHooks = {
	findNearestTarget: (userId: number, encounterRunId: string, fromPos: Vector3, maxRange: number) -> (string?, number?),
	damageTarget: (player: Player, encounterRunId: string, enemyId: string, damage: number) -> (boolean, string?, boolean),
	applyAreaDamage: (player: Player, encounterRunId: string, primaryEnemyId: string, primaryDamage: number, splashRadius: number, maxTargets: number, secondaryMult: number) -> (boolean, string?, any?),
	onKingDied: (userId: number, encounterRunId: string) -> (),
}

type KingRecord = {
	ownerUserId: number,
	plotId: number,
	plotOrigin: Vector3,
	combatContext: string, -- "World" | "Encounter"
	encounterRunId: string?,
	arenaBounds: ArenaBounds?,
	hp: number,
	maxHp: number,
	pos: Vector3,
	spawnPos: Vector3,
	moveDir: Vector3,
	facingDir: Vector3,
	lastInputAt: number,
	lastGatherAt: number,
	lastAttackAt: number,
	abilityCooldowns: { [string]: number }, -- Server os.clock() ready timestamps
	guardActiveUntil: number,
	safeRegenAccum: number,
	model: Model,
}

local kings: { [number]: KingRecord } = {}
local frozenUsers: { [number]: boolean } = {} -- G9.2-C F08: Per-player freeze on SessionLost/TransitionUnknown
local onStateChangedCallback: ((Player) -> ())? = nil
local sessionValidator: ((number) -> boolean)? = nil
local civRunIdProvider: ((Player) -> string?)? = nil
local encounterHooks: EncounterCombatHooks? = nil
local worldBossHooks: {
	findNearestBoss: (pos: Vector3, maxRange: number) -> (string?, number?),
	damageBoss: (player: Player, bossId: string, expectedGen: number?, rawDamage: number, sourceKind: string, attackerPos: Vector3?, attackId: string?) -> (boolean, string?, any?),
}? = nil

function KingService.SetWorldBossCombatHooks(hooks: {
	findNearestBoss: (pos: Vector3, maxRange: number) -> (string?, number?),
	damageBoss: (player: Player, bossId: string, expectedGen: number?, rawDamage: number, sourceKind: string, attackerPos: Vector3?, attackId: string?) -> (boolean, string?, any?),
}?)
	worldBossHooks = hooks
end
local loopStarted = false

local KING_SPEED = 18
local INPUT_TIMEOUT = 1.5
local GATHER_RANGE = 11
local GATHER_COOLDOWN = 1.5
local GATHER_AMOUNTS = { Wood = 5, Stone = 4, Food = 5, IronOre = 3 }

function KingService.SetSessionValidator(fn: ((number) -> boolean)?)
	sessionValidator = fn
end

function KingService.SetCivRunIdProvider(fn: ((Player) -> string?)?)
	civRunIdProvider = fn
end

function KingService.SetEncounterCombatHooks(hooks: EncounterCombatHooks?)
	encounterHooks = hooks
end

function KingService.SetPlayerFrozen(player: Player, frozen: boolean)
	local uid = player.UserId
	if frozen then
		frozenUsers[uid] = true
		local k = kings[uid]
		if k then
			k.moveDir = Vector3.zero
			k.safeRegenAccum = 0
		end
	else
		frozenUsers[uid] = nil
	end
end

function KingService.IsPlayerFrozen(player: Player): boolean
	return frozenUsers[player.UserId] == true
end

local function isSessionValid(userId: number): boolean
	if frozenUsers[userId] then
		return false
	end
	if sessionValidator then
		return sessionValidator(userId)
	end
	return true
end

local function isFiniteNumber(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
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

local function spawnKingModel(player: Player, pos: Vector3): Model
	local world = workspace:FindFirstChild("World")
	local folder = world and world:FindFirstChild("Kings")
	if world and not folder then
		folder = Instance.new("Folder")
		folder.Name = "Kings"
		folder.Parent = world
	end

	local model = Instance.new("Model")
	model.Name = "King_" .. tostring(player.UserId)
	model:SetAttribute("OwnerUserId", player.UserId)

	local body = makePart({
		Name = "Robe",
		Size = Vector3.new(2.0, 2.6, 1.6),
		Position = pos + Vector3.new(0, 1.3, 0),
		Color = Color3.fromRGB(118, 48, 178), -- Royal purple
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	local head = makePart({
		Name = "Head",
		Size = Vector3.new(1.4, 1.4, 1.4),
		Position = body.Position + Vector3.new(0, 2.0, 0),
		Color = Color3.fromRGB(246, 214, 180),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	makePart({
		Name = "Crown",
		Size = Vector3.new(1.5, 0.55, 1.5),
		Position = head.Position + Vector3.new(0, 0.9, 0),
		Color = Color3.fromRGB(242, 198, 48), -- Golden crown
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(130, 24)
	billboard.StudsOffset = Vector3.new(0, 2.8, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 260
	billboard.Parent = head

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(68, 28, 108)
	lbl.BackgroundTransparency = 0.2
	lbl.TextColor3 = Color3.fromRGB(255, 238, 172)
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 11
	lbl.Text = "Kral " .. player.DisplayName
	lbl.Parent = billboard
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = lbl

	model.PrimaryPart = body
	model.Parent = folder or workspace
	return model
end

local function isInSafeVillageRecord(k: KingRecord): boolean
	if k.combatContext == "Encounter" then
		return false
	end
	if ResourceService.IsInsideAnyPlot(k.pos) then
		return true
	end
	return (k.pos - k.plotOrigin).Magnitude <= 42
end

local function isInsideArenaBounds(bounds: ArenaBounds, pos: Vector3): boolean
	return pos.X >= bounds.minX and pos.X <= bounds.maxX and pos.Z >= bounds.minZ and pos.Z <= bounds.maxZ
end

-- Check physical raycast clearance against solid CanCollide obstacles (walls, buildings, arena walls) so Dash never phases through solids
local function hasPhysicalClearance(fromPos: Vector3, toPos: Vector3, kingModel: Model?): boolean
	local origin = Vector3.new(fromPos.X, math.max(fromPos.Y, 0.5) + 1.5, fromPos.Z)
	local dest = Vector3.new(toPos.X, math.max(toPos.Y, 0.5) + 1.5, toPos.Z)
	local dir = dest - origin
	if dir.Magnitude < 0.05 then
		return true
	end
	local exclude: { Instance } = {}
	local worldFolder = workspace:FindFirstChild("World")
	if worldFolder then
		for _, fname in ipairs({ "Soldiers", "Workers", "Kings", "Mobs", "SharedResources", "EncounterEnemies" }) do
			local f = worldFolder:FindFirstChild(fname)
			if f then
				table.insert(exclude, f)
			end
		end
		local baseplate = worldFolder:FindFirstChild("Baseplate")
		if baseplate then
			table.insert(exclude, baseplate)
		end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	if kingModel then
		table.insert(exclude, kingModel)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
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

local function isWalkableForKing(k: KingRecord, targetPos: Vector3): boolean
	if k.combatContext == "Encounter" then
		if not k.arenaBounds then
			return false
		end
		return isInsideArenaBounds(k.arenaBounds, targetPos)
	end
	local b = Config.WORLD_BOUNDS
	if targetPos.X < b.MinX or targetPos.X > b.MaxX or targetPos.Z < b.MinZ or targetPos.Z > b.MaxZ then
		return false
	end
	return NavigationService.IsWalkableWorldPos(targetPos)
end

local function stepKings(dt: number)
	local b = Config.CAMERA.PAN_BOUNDS
	local now = os.clock()
	local regenRate = (Config.KING_COMBAT and Config.KING_COMBAT.SAFE_VILLAGE_REGEN_PER_SEC) or 0
	for uid, k in pairs(kings) do
		-- G9.2-C F08: Frozen/invalid-session player's King halts movement & regen without affecting other players
		if frozenUsers[uid] or not isSessionValid(uid) then
			k.moveDir = Vector3.zero
			k.safeRegenAccum = 0
			continue
		end
		if k.moveDir.Magnitude > 0.05 then
			-- Auto-stop King if client movement input times out (G0.3)
			if (now - k.lastInputAt) > INPUT_TIMEOUT then
				k.moveDir = Vector3.zero
			else
				k.facingDir = k.moveDir.Unit
				local nextPos = k.pos + k.moveDir * (KING_SPEED * dt)
				if k.combatContext == "Encounter" and k.arenaBounds then
					local ab = k.arenaBounds
					local clamped = Vector3.new(
						math.clamp(nextPos.X, ab.minX, ab.maxX),
						0.5,
						math.clamp(nextPos.Z, ab.minZ, ab.maxZ)
					)
					if hasPhysicalClearance(k.pos, clamped, k.model) then
						k.pos = clamped
					else
						local slideX = Vector3.new(clamped.X, 0.5, k.pos.Z)
						local slideZ = Vector3.new(k.pos.X, 0.5, clamped.Z)
						if hasPhysicalClearance(k.pos, slideX, k.model) then
							k.pos = slideX
						elseif hasPhysicalClearance(k.pos, slideZ, k.model) then
							k.pos = slideZ
						end
					end
				else
					local clamped = Vector3.new(
						math.clamp(nextPos.X, b.MinX, b.MaxX),
						0.5,
						math.clamp(nextPos.Z, b.MinZ, b.MaxZ)
					)
					-- G1 King obstacle collision with smooth X/Z axis sliding (zero per-frame A*)
					if NavigationService.IsWalkableWorldPos(clamped) then
						k.pos = clamped
					else
						local slideX = Vector3.new(clamped.X, 0.5, k.pos.Z)
						local slideZ = Vector3.new(k.pos.X, 0.5, clamped.Z)
						if NavigationService.IsWalkableWorldPos(slideX) then
							k.pos = slideX
						elseif NavigationService.IsWalkableWorldPos(slideZ) then
							k.pos = slideZ
						end
					end
				end
				local bob = math.abs(math.sin(now * 12)) * 0.25
				local p = k.pos + Vector3.new(0, 1.3 + bob, 0)
				k.model:PivotTo(CFrame.lookAt(p, p + Vector3.new(k.facingDir.X, 0, k.facingDir.Z)))
			end
		end

		-- G6.0 Limited data-driven safe-village recovery (World safe village ONLY; never heals inside Encounter)
		if regenRate > 0 and k.hp > 0 and k.hp < k.maxHp and isInSafeVillageRecord(k) then
			k.safeRegenAccum += regenRate * dt
			if k.safeRegenAccum >= 1 then
				local gain = math.floor(k.safeRegenAccum)
				k.safeRegenAccum -= gain
				k.hp = math.min(k.maxHp, k.hp + gain)
				local p = Players:GetPlayerByUserId(uid)
				if p and onStateChangedCallback then
					onStateChangedCallback(p)
				end
			end
		else
			k.safeRegenAccum = 0
		end
	end
end

function KingService.Start(onStateChanged: (Player) -> ())
	onStateChangedCallback = onStateChanged
	if not loopStarted then
		loopStarted = true
		RunService.Heartbeat:Connect(stepKings)
	end
end

function KingService.InitPlayer(player: Player)
	local plot = PlotService.GetPlotForPlayer(player)
	if not plot then
		return
	end
	local spawnPos = plot.origin + Vector3.new(-6, 0.5, 10)
	local model = spawnKingModel(player, spawnPos)
	local stats = ModifierService.GetKingEffectiveStats(player)
	kings[player.UserId] = {
		ownerUserId = player.UserId,
		plotId = plot.plotId,
		plotOrigin = plot.origin,
		combatContext = "World",
		encounterRunId = nil,
		arenaBounds = nil,
		hp = stats.maxHp,
		maxHp = stats.maxHp,
		pos = spawnPos,
		spawnPos = spawnPos,
		moveDir = Vector3.zero,
		facingDir = Vector3.new(0, 0, -1),
		lastInputAt = 0,
		lastGatherAt = 0,
		lastAttackAt = 0,
		abilityCooldowns = {},
		guardActiveUntil = 0,
		safeRegenAccum = 0,
		model = model,
	}
	KingService.ApplyKingVariantVisual(player)
end

function KingService.IsKingInSafeVillage(player: Player): boolean
	local k = kings[player.UserId]
	if not k then
		return true -- No active King entity (e.g., headless mock test without King spawned)
	end
	return isInSafeVillageRecord(k)
end

function KingService.GetCombatContext(userId: number): (string, string?)
	local k = kings[userId]
	if not k then
		return "World", nil
	end
	return k.combatContext, k.encounterRunId
end

-- Enter isolated Encounter arena: NEVER free-heals King HP and NEVER resets ability cooldowns (G6 Section 3 & 9)
function KingService.EnterEncounterContext(player: Player, encounterRunId: string, arenaSpawnPos: Vector3, arenaBounds: ArenaBounds): boolean
	local k = kings[player.UserId]
	if not k then
		return false
	end
	k.combatContext = "Encounter"
	k.encounterRunId = encounterRunId
	k.arenaBounds = arenaBounds
	k.pos = Vector3.new(arenaSpawnPos.X, 0.5, arenaSpawnPos.Z)
	k.moveDir = Vector3.zero
	k.safeRegenAccum = 0
	if k.model then
		k.model:PivotTo(CFrame.new(k.pos + Vector3.new(0, 1.3, 0)))
	end
	return true
end

-- Return King cleanly to own safe village (preserves HP unless caller died; never resets ability cooldowns)
function KingService.ExitEncounterContext(playerOrUserId: any, expectedRunId: string?)
	local userId = if type(playerOrUserId) == "number" then playerOrUserId else playerOrUserId.UserId
	local k = kings[userId]
	if not k then
		return
	end
	if expectedRunId ~= nil and k.encounterRunId ~= nil and k.encounterRunId ~= expectedRunId then
		return
	end
	k.combatContext = "World"
	k.encounterRunId = nil
	k.arenaBounds = nil
	k.pos = k.spawnPos
	k.moveDir = Vector3.zero
	k.safeRegenAccum = 0
	if k.model then
		k.model:PivotTo(CFrame.new(k.pos + Vector3.new(0, 1.3, 0)))
	end
end

function KingService.ApplyKingVariantVisual(player: Player)
	local k = kings[player.UserId]
	if not k or not k.model then
		return
	end
	local kingId = RNGService.GetActiveKing(player)
	local def = Config.RNG.KINGS[kingId] or Config.RNG.KINGS.VillageKing
	local vis = def and def.visualRef
	local robe = k.model:FindFirstChild("Robe")
	if robe and robe:IsA("BasePart") and vis and vis.robeColor then
		robe.Color = vis.robeColor
	end
	local crown = k.model:FindFirstChild("Crown")
	if crown and crown:IsA("BasePart") and vis and vis.crownColor then
		crown.Color = vis.crownColor
	end
	local head = k.model:FindFirstChild("Head")
	local bb = head and head:FindFirstChildOfClass("BillboardGui")
	local lbl = bb and bb:FindFirstChildOfClass("TextLabel")
	if lbl and def then
		lbl.Text = string.format("%s · %s", def.displayName or def.name, player.DisplayName)
	end
end

-- Actual live King position (World or Encounter)
function KingService.GetPosition(userId: number): Vector3?
	local k = kings[userId]
	return k and k.pos or nil
end

-- Open-world King position ONLY (returns nil while King is inside an isolated Encounter so world mobs never aggro)
function KingService.GetWorldPosition(userId: number): Vector3?
	local k = kings[userId]
	if not k or k.combatContext == "Encounter" then
		return nil
	end
	return k.pos
end

-- Studio-only deterministic position/health helpers for automated tests
function KingService.SetPositionForTest(player: Player, pos: Vector3)
	if not RunService:IsStudio() then
		return
	end
	local k = kings[player.UserId]
	if k then
		k.pos = Vector3.new(pos.X, 0.5, pos.Z)
		if k.model then
			k.model:PivotTo(CFrame.new(k.pos + Vector3.new(0, 1.3, 0)))
		end
	end
end

function KingService.SetHealthForTest(player: Player, hp: number)
	if not RunService:IsStudio() then
		return
	end
	local k = kings[player.UserId]
	if k and isFiniteNumber(hp) then
		k.hp = math.clamp(math.floor(hp), 1, k.maxHp)
	end
end

function KingService.ResetCooldownsForTest(player: Player)
	if not RunService:IsStudio() then
		return
	end
	local k = kings[player.UserId]
	if k then
		k.lastAttackAt = 0
		k.abilityCooldowns = {}
		k.guardActiveUntil = 0
	end
end

function KingService.RefreshStats(player: Player)
	local k = kings[player.UserId]
	if not k then
		return
	end
	local stats = ModifierService.GetKingEffectiveStats(player)
	k.maxHp = stats.maxHp
	-- NEVER heal on armor, King variant swap, or XP level-up; NEVER reset ability cooldowns (G4-T09 / G5-T13 / G6 Section 3 & 4)
	k.hp = math.min(k.hp, k.maxHp)
	KingService.ApplyKingVariantVisual(player)
end

function KingService.GetHealth(player: Player): (number, number)
	local k = kings[player.UserId]
	if not k then
		local stats = ModifierService.GetKingEffectiveStats(player)
		return 0, stats.maxHp
	end
	return k.hp, k.maxHp
end

function KingService.IsGuardActive(userId: number): (boolean, number)
	local k = kings[userId]
	if not k then
		return false, 0
	end
	local rem = k.guardActiveUntil - os.clock()
	if rem > 0 then
		return true, math.round(rem * 10) / 10
	end
	return false, 0
end

function KingService.GetAbilityCooldowns(player: Player): { [string]: number }
	local k = kings[player.UserId]
	local out: { [string]: number } = {}
	local now = os.clock()
	local stats = ModifierService.GetKingEffectiveStats(player)
	if not k then
		for id in pairs(Config.KING_ABILITIES) do
			out[id] = 0
		end
		return out
	end
	for id in pairs(Config.KING_ABILITIES) do
		if id == "BasicAttack" then
			local rem = (k.lastAttackAt + stats.attackInterval) - now
			out[id] = if rem > 0 then math.round(rem * 100) / 100 else 0
		else
			local readyAt = k.abilityCooldowns[id] or 0
			local rem = readyAt - now
			out[id] = if rem > 0 then math.round(rem * 100) / 100 else 0
		end
	end
	return out
end

function KingService.GetSummary(player: Player)
	local k = kings[player.UserId]
	local stats = ModifierService.GetKingEffectiveStats(player)
	local hp, maxHp = KingService.GetHealth(player)
	local guardActive, guardRem = KingService.IsGuardActive(player.UserId)
	return {
		playerId = player.UserId,
		civilizationRunId = if civRunIdProvider then civRunIdProvider(player) else nil,
		combatContext = if k then k.combatContext else "World",
		encounterRunId = if k then k.encounterRunId else nil,
		pos = if k then k.pos else nil,
		hp = hp,
		maxHp = maxHp,
		damage = stats.damage,
		defense = stats.defense,
		attackInterval = stats.attackInterval,
		levelBonus = stats.levelBonus,
		guardActive = guardActive,
		guardRemaining = guardRem,
		cooldowns = KingService.GetAbilityCooldowns(player),
	}
end

function KingService.DamageKing(userId: number, amount: number, sourceContext: string?, expectedEncounterRunId: string?): number
	local k = kings[userId]
	if not k or not isFiniteNumber(amount) or amount <= 0 then
		return 0
	end
	if frozenUsers[userId] or not isSessionValid(userId) then
		return 0
	end
	-- Strict CombatContext isolation (G6 Section 5)
	if sourceContext == "World" and k.combatContext == "Encounter" then
		return 0
	end
	if sourceContext == "Encounter" then
		if k.combatContext ~= "Encounter" then
			return 0
		end
		if expectedEncounterRunId ~= nil and k.encounterRunId ~= expectedEncounterRunId then
			return 0
		end
	end

	local p = Players:GetPlayerByUserId(userId)
	local playerRef: any = p or { UserId = userId }
	local stats = ModifierService.GetKingEffectiveStats(playerRef)
	local afterDef = math.max(1, math.round(amount) - (stats.defense or 0))
	local effectiveDmg = afterDef
	if os.clock() < k.guardActiveUntil then
		local dr = (Config.KING_ABILITIES.Guard and Config.KING_ABILITIES.Guard.damageReduction) or 0.50
		effectiveDmg = math.max(1, math.round(afterDef * (1 - dr)))
	end

	k.hp = math.max(0, k.hp - effectiveDmg)
	if k.hp <= 0 then
		if k.combatContext == "Encounter" and k.encounterRunId then
			local failedRunId = k.encounterRunId
			k.combatContext = "World"
			k.encounterRunId = nil
			k.arenaBounds = nil
			k.hp = k.maxHp
			k.pos = k.spawnPos
			k.moveDir = Vector3.zero
			k.guardActiveUntil = 0
			k.safeRegenAccum = 0
			if k.model then
				k.model:PivotTo(CFrame.new(k.pos + Vector3.new(0, 1.3, 0)))
			end
			if encounterHooks and encounterHooks.onKingDied then
				encounterHooks.onKingDied(userId, failedRunId)
			end
		else
			-- Safe respawn at own village with ZERO permanent loss (G2-T12 / G4-T12)
			k.hp = k.maxHp
			k.pos = k.spawnPos
			k.moveDir = Vector3.zero
			k.guardActiveUntil = 0
			k.safeRegenAccum = 0
			if k.model then
				k.model:PivotTo(CFrame.new(k.pos + Vector3.new(0, 1.3, 0)))
			end
		end
	end
	if p and onStateChangedCallback then
		onStateChangedCallback(p)
	end
	return effectiveDmg
end

-- Server-authoritative Active King Ability Executor (G6.0 Section 3: BasicAttack, HeavyAttack, Dash, AreaStrike, Guard)
-- Client CANNOT dictate damage, cooldown, target list, or teleport position.
function KingService.UseAbility(player: Player, abilityId: any, dirX: any?, dirZ: any?): (boolean, string?, any?)
	local userId = player.UserId
	if not isSessionValid(userId) then
		return false, "Geçersiz veya kilitli oyuncu oturumu", nil
	end
	local k = kings[userId]
	if not k then
		return false, "Kral bulunamadı", nil
	end
	if type(abilityId) ~= "string" then
		return false, "Geçersiz yetenek kimliği", nil
	end
	local def = Config.KING_ABILITIES and Config.KING_ABILITIES[abilityId]
	if not def then
		return false, "Bilinmeyen kral yeteneği: " .. tostring(abilityId), nil
	end

	local now = os.clock()
	local stats = ModifierService.GetKingEffectiveStats(player)

	if abilityId == "BasicAttack" then
		if (now - k.lastAttackAt) < stats.attackInterval then
			return false, "Saldırı bekleme süresinde", nil
		end
		local range = def.range or Config.KING_COMBAT.ATTACK_RANGE
		local dmg = math.max(1, math.round(stats.damage * (def.damageMult or 1.0)))
		if k.combatContext == "Encounter" and k.encounterRunId and encounterHooks then
			local targetId = encounterHooks.findNearestTarget(userId, k.encounterRunId, k.pos, range)
			if not targetId then
				return false, "Menzilde karşılaşma düşmanı yok", nil
			end
			k.lastAttackAt = now
			local ok, reason, killed = encounterHooks.damageTarget(player, k.encounterRunId, targetId, dmg)
			if not ok then
				return false, reason, nil
			end
			return true, nil, { abilityId = abilityId, targetId = targetId, damage = dmg, killed = killed, combatContext = "Encounter" }
		else
			local mobId = CombatService.FindNearestAliveMob(k.pos, range)
			if not mobId and worldBossHooks then
				local bossId, bossGen = worldBossHooks.findNearestBoss(k.pos, range)
				if bossId then
					k.lastAttackAt = now
					local bOk, bErr, bInfo = worldBossHooks.damageBoss(player, bossId, bossGen, dmg, "King", k.pos, nil)
					if not bOk then
						return false, bErr, nil
					end
					return true, nil, { abilityId = abilityId, targetId = bossId, damage = bInfo and bInfo.effectiveDamage or dmg, killed = bInfo and bInfo.killed == true, combatContext = "World" }
				end
			end
			if not mobId then
				return false, "Menzilde düşman yok (Slime'a yaklaş)", nil
			end
			k.lastAttackAt = now
			local ok, reason, killed = CombatService.DamageMob(player, mobId, dmg, {
				kind = "King",
				userId = userId,
				pos = k.pos,
			})
			if not ok then
				return false, reason, nil
			end
			return true, nil, { abilityId = abilityId, mobId = mobId, targetId = mobId, damage = dmg, killed = killed, combatContext = "World" }
		end
	elseif abilityId == "HeavyAttack" then
		local readyAt = k.abilityCooldowns.HeavyAttack or 0
		if now < readyAt then
			return false, string.format("Ağır Darbe bekleme süresinde (%.1f sn)", readyAt - now), nil
		end
		local range = def.range or Config.KING_COMBAT.ATTACK_RANGE
		local dmg = math.max(1, math.round(stats.damage * (def.damageMult or 1.8)))
		if k.combatContext == "Encounter" and k.encounterRunId and encounterHooks then
			local targetId = encounterHooks.findNearestTarget(userId, k.encounterRunId, k.pos, range)
			if not targetId then
				return false, "Menzilde karşılaşma düşmanı yok", nil
			end
			k.abilityCooldowns.HeavyAttack = now + (def.cooldown or 6.0)
			local ok, reason, killed = encounterHooks.damageTarget(player, k.encounterRunId, targetId, dmg)
			if not ok then
				return false, reason, nil
			end
			if onStateChangedCallback then
				onStateChangedCallback(player)
			end
			return true, nil, { abilityId = abilityId, targetId = targetId, damage = dmg, killed = killed, combatContext = "Encounter" }
		else
			local mobId = CombatService.FindNearestAliveMob(k.pos, range)
			if not mobId and worldBossHooks then
				local bossId, bossGen = worldBossHooks.findNearestBoss(k.pos, range)
				if bossId then
					k.abilityCooldowns.HeavyAttack = now + (def.cooldown or 6.0)
					local bOk, bErr, bInfo = worldBossHooks.damageBoss(player, bossId, bossGen, dmg, "King", k.pos, nil)
					if not bOk then
						return false, bErr, nil
					end
					if onStateChangedCallback then
						onStateChangedCallback(player)
					end
					return true, nil, { abilityId = abilityId, targetId = bossId, damage = bInfo and bInfo.effectiveDamage or dmg, killed = bInfo and bInfo.killed == true, combatContext = "World" }
				end
			end
			if not mobId then
				return false, "Menzilde düşman yok", nil
			end
			k.abilityCooldowns.HeavyAttack = now + (def.cooldown or 6.0)
			local ok, reason, killed = CombatService.DamageMob(player, mobId, dmg, {
				kind = "King",
				userId = userId,
				pos = k.pos,
			})
			if not ok then
				return false, reason, nil
			end
			if onStateChangedCallback then
				onStateChangedCallback(player)
			end
			return true, nil, { abilityId = abilityId, mobId = mobId, targetId = mobId, damage = dmg, killed = killed, combatContext = "World" }
		end
	elseif abilityId == "Dash" then
		local readyAt = k.abilityCooldowns.Dash or 0
		if now < readyAt then
			return false, string.format("Atılma bekleme süresinde (%.1f sn)", readyAt - now), nil
		end
		-- Determine server-sanitized unit direction (optional client hint OR current moveDir OR facingDir)
		local dashDir = k.facingDir
		if isFiniteNumber(dirX) and isFiniteNumber(dirZ) then
			local raw = Vector3.new(dirX, 0, dirZ)
			if raw.Magnitude > 0.05 then
				dashDir = raw.Unit
			end
		elseif k.moveDir.Magnitude > 0.05 then
			dashDir = k.moveDir.Unit
		end
		if dashDir.Magnitude < 0.05 then
			dashDir = Vector3.new(0, 0, -1)
		end

		local maxDist = def.distance or 8
		local steps = math.max(1, math.ceil(maxDist))
		local stepLen = maxDist / steps
		local startPos = k.pos
		local curPos = startPos
		local moved = 0
		for _ = 1, steps do
			local cand = Vector3.new(curPos.X + dashDir.X * stepLen, 0.5, curPos.Z + dashDir.Z * stepLen)
			if not isWalkableForKing(k, cand) or not hasPhysicalClearance(curPos, cand, k.model) then
				break
			end
			curPos = cand
			moved += stepLen
		end
		if moved < 0.5 then
			return false, "Atılma yönünde engel veya sınır var", nil
		end
		k.pos = curPos
		k.facingDir = dashDir
		k.abilityCooldowns.Dash = now + (def.cooldown or 5.0)
		if k.model then
			local p = k.pos + Vector3.new(0, 1.3, 0)
			k.model:PivotTo(CFrame.lookAt(p, p + dashDir))
		end
		if onStateChangedCallback then
			onStateChangedCallback(player)
		end
		return true, nil, {
			abilityId = abilityId,
			fromPos = startPos,
			toPos = curPos,
			distanceMoved = math.round(moved * 100) / 100,
			grantsImmunity = false,
		}
	elseif abilityId == "AreaStrike" then
		local readyAt = k.abilityCooldowns.AreaStrike or 0
		if now < readyAt then
			return false, string.format("Alan Vuruşu bekleme süresinde (%.1f sn)", readyAt - now), nil
		end
		local range = def.range or Config.KING_COMBAT.ATTACK_RANGE
		local priDmg = math.max(1, math.round(stats.damage * (def.damageMult or 1.0)))
		local splash = def.splashRadius or 6
		local maxTargets = def.maxTargets or 4
		local secMult = def.secondaryDamageMultiplier or 0.60

		if k.combatContext == "Encounter" and k.encounterRunId and encounterHooks then
			local targetId = encounterHooks.findNearestTarget(userId, k.encounterRunId, k.pos, range)
			if not targetId then
				return false, "Menzilde karşılaşma düşmanı yok", nil
			end
			k.abilityCooldowns.AreaStrike = now + (def.cooldown or 10.0)
			local ok, reason, info = encounterHooks.applyAreaDamage(player, k.encounterRunId, targetId, priDmg, splash, maxTargets, secMult)
			if not ok then
				return false, reason, nil
			end
			if onStateChangedCallback then
				onStateChangedCallback(player)
			end
			return true, nil, { abilityId = abilityId, primaryTargetId = targetId, aoe = info, combatContext = "Encounter" }
		else
			local mobId = CombatService.FindNearestAliveMob(k.pos, range)
			if not mobId and worldBossHooks then
				local bossId, bossGen = worldBossHooks.findNearestBoss(k.pos, range)
				if bossId then
					k.abilityCooldowns.AreaStrike = now + (def.cooldown or 10.0)
					local bOk, bErr, bInfo = worldBossHooks.damageBoss(player, bossId, bossGen, priDmg, "King", k.pos, nil)
					if not bOk then
						return false, bErr, nil
					end
					if onStateChangedCallback then
						onStateChangedCallback(player)
					end
					return true, nil, { abilityId = abilityId, primaryTargetId = bossId, aoe = { targetsHit = 1, totalDamage = bInfo and bInfo.effectiveDamage or priDmg }, combatContext = "World" }
				end
			end
			if not mobId then
				return false, "Menzilde düşman yok", nil
			end
			local mobInfo = CombatService.GetMobInfo(mobId)
			k.abilityCooldowns.AreaStrike = now + (def.cooldown or 10.0)
			local ok, reason, info = CombatService.ApplyAreaDamage(
				player,
				mobId,
				mobInfo and mobInfo.spawnGen or nil,
				priDmg,
				splash,
				maxTargets,
				secMult,
				{ kind = "King", userId = userId, pos = k.pos }
			)
			if not ok then
				return false, reason, nil
			end
			if onStateChangedCallback then
				onStateChangedCallback(player)
			end
			return true, nil, { abilityId = abilityId, primaryTargetId = mobId, aoe = info, combatContext = "World" }
		end
	elseif abilityId == "Guard" then
		if now < k.guardActiveUntil then
			return false, "Siper zaten aktif (istiflenemez)", nil
		end
		local readyAt = k.abilityCooldowns.Guard or 0
		if now < readyAt then
			return false, string.format("Siper bekleme süresinde (%.1f sn)", readyAt - now), nil
		end
		local dur = def.duration or 3.0
		k.guardActiveUntil = now + dur
		k.abilityCooldowns.Guard = now + (def.cooldown or 15.0)
		if onStateChangedCallback then
			onStateChangedCallback(player)
		end
		return true, nil, {
			abilityId = abilityId,
			duration = dur,
			damageReduction = def.damageReduction or 0.50,
		}
	end

	return false, "Desteklenmeyen yetenek: " .. tostring(abilityId), nil
end

function KingService.TryAttackNearest(player: Player): (boolean, string?, { mobId: string?, targetId: string?, killed: boolean }?)
	local ok, reason, info = KingService.UseAbility(player, "BasicAttack")
	if not ok then
		return false, reason, nil
	end
	return true, nil, {
		mobId = info and (info.mobId or info.targetId) or nil,
		targetId = info and info.targetId or nil,
		killed = info and info.killed == true or false,
	}
end

function KingService.CleanupPlayer(player: Player)
	local k = kings[player.UserId]
	if k and k.model then
		k.model:Destroy()
	end
	kings[player.UserId] = nil
	frozenUsers[player.UserId] = nil
end

function KingService.SetMoveInput(player: Player, dirX: any, dirZ: any)
	local k = kings[player.UserId]
	if not k or not isSessionValid(player.UserId) or type(dirX) ~= "number" or type(dirZ) ~= "number" then
		return
	end
	if dirX ~= dirX or dirZ ~= dirZ or math.abs(dirX) == math.huge or math.abs(dirZ) == math.huge then
		k.moveDir = Vector3.zero
		return
	end
	k.lastInputAt = os.clock()
	local v = Vector3.new(math.clamp(dirX, -1, 1), 0, math.clamp(dirZ, -1, 1))
	k.moveDir = if v.Magnitude > 1 then v.Unit else v
	if k.moveDir.Magnitude > 0.05 then
		k.facingDir = k.moveDir.Unit
	end
end

function KingService.TryGatherNearest(player: Player): (boolean, string?, { resourceType: string, amount: number }?)
	if not isSessionValid(player.UserId) then
		return false, "Geçersiz veya kilitli oyuncu oturumu", nil
	end
	local k = kings[player.UserId]
	if not k then
		return false, "Kral bulunamadı", nil
	end
	-- G6 Section 5: King inside an Encounter MUST NOT gather open-world resources
	if k.combatContext == "Encounter" then
		return false, "Karşılaşma içindeyken açık dünyadan kaynak toplanamaz", nil
	end
	local now = os.clock()
	if (now - k.lastGatherAt) < GATHER_COOLDOWN then
		return false, "Toplama bekleme süresinde", nil
	end

	local nearestNode = ResourceService.FindNearestActive(k.plotId, nil, k.pos, GATHER_RANGE)
	if not nearestNode or not ResourceService.CanPlayerAccess(player, nearestNode) then
		return false, "Yakında erişilebilir aktif kaynak yok", nil
	end

	local baseAmt = GATHER_AMOUNTS[nearestNode.resourceType] or 4
	local actual = ResourceService.Consume(nearestNode.id, baseAmt)
	if actual <= 0 then
		return false, "Kaynak tükendi", nil
	end

	k.lastGatherAt = now
	local mult = RNGService.GetModifiers(player).productionMult
	local finalAmt = math.max(1, math.round(actual * mult))

	EconomyService.AddResources(player, { [nearestNode.resourceType] = finalAmt })

	if onStateChangedCallback then
		onStateChangedCallback(player)
	end
	return true, nil, { resourceType = nearestNode.resourceType, amount = finalAmt }
end

return KingService
