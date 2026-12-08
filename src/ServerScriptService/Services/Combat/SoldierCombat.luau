-- ServerScriptService/Services/Combat/SoldierCombat.luau
-- R2.1-C: Soldier lifecycle, movement, unified WorldBoss/Mob/EnemyCamp combat step, RTS commands, dismissal (G9.3-C), and Duel snapshot validation (G8.2/G9.4).
-- Single authoritative state lives in CombatService (ctx.state.*).
-- Zero independent Heartbeats; never requires CombatService.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local SoldierCombat = {}

local WORLD_BOSS_TARGET_PREFIX = "WorldBoss:"
local MAX_DISMISS_SOLDIER_DEDUP = 64

function SoldierCombat.ParseWorldBossTargetId(targetId: string?): string?
	if type(targetId) == "string" and string.sub(targetId, 1, #WORLD_BOSS_TARGET_PREFIX) == WORLD_BOSS_TARGET_PREFIX then
		local bossId = string.sub(targetId, #WORLD_BOSS_TARGET_PREFIX + 1)
		if bossId ~= "" then
			return bossId
		end
	end
	return nil
end

local function isDuplicateSoldierDismiss(ctx: any, userId: number, key: string): boolean
	local rec = ctx.state.dismissSoldierDedupRings[userId]
	return rec ~= nil and rec.map[key] == true
end

local function recordSoldierDismiss(ctx: any, userId: number, key: string)
	local rings = ctx.state.dismissSoldierDedupRings
	local rec = rings[userId]
	if not rec then
		rec = { map = {}, queue = {} }
		rings[userId] = rec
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

local function isRangedSoldier(s: any): boolean
	return s.range > 10
end

local function faceSoldierToward(s: any, targetPos: Vector3)
	local p = s.pos + Vector3.new(0, 1.3, 0)
	local flat = Vector3.new(targetPos.X - s.pos.X, 0, targetPos.Z - s.pos.Z)
	if flat.Magnitude > 0.05 then
		s.model:PivotTo(CFrame.lookAt(p, p + flat))
	end
end

local function spawnSoldierModel(ctx: any, ownerUserId: number, soldierId: string, pos: Vector3, armorColor: Color3, unitType: string?): Model
	local makePart = ctx.helpers.makePart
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

function SoldierCombat.AssignSoldierPath(ctx: any, s: any, goalPos: Vector3): boolean
	local NavigationService = ctx.services.NavigationService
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

local function stepSoldierMove(ctx: any, s: any, goalPos: Vector3, dt: number): (boolean, boolean)
	local NavigationService = ctx.services.NavigationService
	local curVer = NavigationService.GetVersion()
	if not s.path then
		if not SoldierCombat.AssignSoldierPath(ctx, s, goalPos) then
			return false, true
		end
	elseif s.pathNavVersion ~= curVer then
		if NavigationService.IsPathBlocked(s.path, s.pathIndex) then
			if not SoldierCombat.AssignSoldierPath(ctx, s, goalPos) then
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

local function createSoldierRecord(
	ctx: any,
	player: Player,
	plotOrigin: Vector3,
	listCount: number,
	typeKey: string,
	squadId: number?,
	forcedPersistentId: string?,
	soldierVariantId: string?
): any
	local Config = ctx.shared.Config
	local ContentCatalog = ctx.shared.ContentCatalog
	local UnitCommands = ctx.shared.UnitCommands
	local ModifierService = ctx.services.ModifierService

	local def = Config.SOLDIER_TYPES[typeKey] or Config.SOLDIER_TYPES.Infantry
	local resolvedVariantId: string? = nil
	local vDef = if type(soldierVariantId) == "string" and Config.RNG.SOLDIER_VARIANTS then Config.RNG.SOLDIER_VARIANTS[soldierVariantId] else nil
	if vDef and vDef.baseType == def.id and vDef.enabled ~= false then
		resolvedVariantId = vDef.id
	else
		resolvedVariantId = ContentCatalog.GetDefaultSoldierVariant(def.id)
		vDef = resolvedVariantId and Config.RNG.SOLDIER_VARIANTS and Config.RNG.SOLDIER_VARIANTS[resolvedVariantId] or nil
	end

	ctx.state.nextSoldierSeq += 1
	local seq = ctx.state.nextSoldierSeq
	local sid = "Soldier_" .. tostring(seq)
	local pid = forcedPersistentId or ("S_" .. tostring(player.UserId) .. "_" .. tostring(seq))
	local angle = listCount * 0.8
	local homePos = plotOrigin + Vector3.new(math.cos(angle) * 5, 0.5, -10 + math.sin(angle) * 3)
	local armorColor = (vDef and vDef.visualRef and vDef.visualRef.armorColor) or def.armorColor
	local model = spawnSoldierModel(ctx, player.UserId, sid, homePos, armorColor, def.id)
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

function SoldierCombat.StepAllSoldiers(ctx: any, dt: number, dirtyPlayers: { [number]: Player })
	local Config = ctx.shared.Config
	local BuildingService = ctx.services.BuildingService
	local EconomyService = ctx.services.EconomyService
	local RNGService = ctx.services.RNGService
	local ResourceService = ctx.services.ResourceService
	local AttackResolver = ctx.attackResolver
	local GuardManager = ctx.guardManager
	local state = ctx.state
	local playerSoldiers = state.playerSoldiers
	local mobs = state.mobs
	local campHpByUser = state.campHpByUser
	local campConqueredByUser = state.campConqueredByUser
	local campAttackTimerByUser = state.campAttackTimerByUser
	local frozenUsers = state.frozenUsers
	local worldBossCombatHooks = state.callbacks.worldBossCombatHooks
	local onTowerShotCallback = state.callbacks.onTowerShot
	local applyAreaDamage = ctx.helpers.applyAreaDamage
	local damageMob = ctx.helpers.damageMob

	local campPos = Config.ENEMY_CAMP.POSITION
	local cg = Config.CAMP_GUARD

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
				local arrived, blocked = stepSoldierMove(ctx, s, s.guardPosition, dt)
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
					local threat = GuardManager.FindGuardThreatAtPos(ctx, guardAnchorPos, s.guardRadius, s.pos, s.range)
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
					GuardManager.TransitionGuardReturn(s)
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
					GuardManager.TransitionGuardReturn(s)
					dirty = true
					continue
				end

				local distToMob = (mobTarget.pos - s.pos).Magnitude
				local canShoot = distToMob <= s.range and (not isRangedSoldier(s) or AttackResolver.HasRangedLineOfSight(s.pos, mobTarget.pos, mobTarget.model))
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
						if not SoldierCombat.AssignSoldierPath(ctx, s, mobTarget.pos) then
							s.unreachableRetryTimer = cg.UNREACHABLE_RETRY_INTERVAL
							continue
						end
					end
					local arrived, blocked = stepSoldierMove(ctx, s, mobTarget.pos, dt)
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
				local arrived, blocked = stepSoldierMove(ctx, s, s.guardPosition, dt)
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
				local bossTargetId = SoldierCombat.ParseWorldBossTargetId(s.targetId)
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
					and (not isRangedSoldier(s) or AttackResolver.HasRangedLineOfSight(s.pos, targetPos, targetModel, s.model))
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
							if not SoldierCombat.AssignSoldierPath(ctx, s, targetPos) then
								s.unreachableRetryTimer = cg.UNREACHABLE_RETRY_INTERVAL
								continue
							end
						end
					end
					local arrived, blocked = stepSoldierMove(ctx, s, targetPos, dt)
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
				local bossTargetId = SoldierCombat.ParseWorldBossTargetId(s.targetId)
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
						if isRangedSoldier(s) and not AttackResolver.HasRangedLineOfSight(s.pos, bossTarget.pos, bossTarget.model, s.model) then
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
							GuardManager.TransitionGuardReturn(s)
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
						if isRangedSoldier(s) and not AttackResolver.HasRangedLineOfSight(s.pos, mobTarget.pos, mobTarget.model) then
							s.path = nil
							s.repathTimer = 0
							s.state = if isGuardAuto then "GuardChasing" else "Marching"
							continue
						end
						s.attackTimer = s.attackInterval
						faceSoldierToward(s, mobTarget.pos)
						local atkCtx = {
							kind = "Soldier",
							userId = userId,
							unitId = s.id,
							pos = s.pos,
						}
						local okHit: boolean
						if s.splashRadius > 0 and s.maxTargets > 1 and s.secondaryDamageMultiplier > 0 then
							okHit = applyAreaDamage(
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
							okHit = damageMob(ownerRef, mobTarget.id, s.damage, atkCtx)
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
						if isRangedSoldier(s) and not AttackResolver.HasRangedLineOfSight(s.pos, campPos, campModel) then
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
				local arrived, blocked = stepSoldierMove(ctx, s, s.moveTargetPos, dt)
				if arrived or blocked then
					s.moveTargetPos = nil
					s.path = nil
					s.state = "Idle"
					dirty = true
				end
			elseif s.state == "ReturningHome" then
				local arrived, blocked = stepSoldierMove(ctx, s, s.homePos, dt)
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
end

-- G5.1 / G5.3 / M2.2 / M3.1: Recompute living soldiers' effective stats preserving each soldier's variant bonus (never heals, never double-stacks)
function SoldierCombat.RefreshSoldierStats(ctx: any, player: Player)
	local ModifierService = ctx.services.ModifierService
	for _, s in ipairs(ctx.state.playerSoldiers[player.UserId] or {}) do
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

function SoldierCombat.InitPlayer(ctx: any, player: Player, savedCombat: any?)
	local Config = ctx.shared.Config
	local UnitCommands = ctx.shared.UnitCommands
	local PlotService = ctx.services.PlotService
	local BuildingService = ctx.services.BuildingService
	local GuardManager = ctx.guardManager
	local state = ctx.state

	state.playerSoldiers[player.UserId] = {}
	state.campHpByUser[player.UserId] = Config.ENEMY_CAMP.MAX_HP
	state.campConqueredByUser[player.UserId] = false
	state.campAttackTimerByUser[player.UserId] = Config.ENEMY_CAMP.ATTACK_INTERVAL

	if type(savedCombat) == "table" then
		if savedCombat.campConquered == true then
			state.campConqueredByUser[player.UserId] = true
			state.campHpByUser[player.UserId] = 0
		end
		if type(savedCombat.soldiers) == "table" then
			local plot = PlotService.GetPlotForPlayer(player)
			if plot then
				local list = state.playerSoldiers[player.UserId]
				for _, sData in ipairs(savedCombat.soldiers) do
					local typeKey = if type(sData.unitType) == "string" and Config.SOLDIER_TYPES[sData.unitType] then sData.unitType else "Infantry"
					local savedVarId = if type(sData.soldierVariantId) == "string" then sData.soldierVariantId else nil
					local rec = createSoldierRecord(
						ctx,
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
						GuardManager.AssignSoldierToCamp(ctx, player, rec.id, sData.assignedGuardCampId, true)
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

function SoldierCombat.Serialize(ctx: any, player: Player)
	local list = ctx.state.playerSoldiers[player.UserId] or {}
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
		campConquered = ctx.state.campConqueredByUser[player.UserId] == true,
		soldiers = savedSoldiers,
	}
end

function SoldierCombat.CleanupPlayerSoldiers(ctx: any, player: Player)
	local state = ctx.state
	local list = state.playerSoldiers[player.UserId]
	if list then
		for _, s in ipairs(list) do
			if s.model then
				s.model:Destroy()
			end
		end
	end
	state.playerSoldiers[player.UserId] = nil
	state.frozenUsers[player.UserId] = nil
	state.dismissSoldierDedupRings[player.UserId] = nil
	state.campHpByUser[player.UserId] = nil
	state.campConqueredByUser[player.UserId] = nil
	state.campAttackTimerByUser[player.UserId] = nil
end

function SoldierCombat.GetLivingSoldierCountByType(ctx: any, player: Player, unitType: string): number
	local count = 0
	for _, s in ipairs(ctx.state.playerSoldiers[player.UserId] or {}) do
		if s.hp > 0 and s.unitType == unitType then
			count += 1
		end
	end
	return count
end

function SoldierCombat.GetSummary(ctx: any, player: Player)
	local Config = ctx.shared.Config
	local BuildingService = ctx.services.BuildingService
	local state = ctx.state
	local list = state.playerSoldiers[player.UserId] or {}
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
		campHp = state.campHpByUser[player.UserId] or Config.ENEMY_CAMP.MAX_HP,
		campMaxHp = Config.ENEMY_CAMP.MAX_HP,
		campConquered = state.campConqueredByUser[player.UserId] == true,
	}
end

-- M1 / G5.3: Data-driven soldier training with strict SoldierVariant ownership, BaseType match, Merge unlock, building, cap, plot & scaled cost checks
function SoldierCombat.TrainSoldier(ctx: any, player: Player, unitType: any?, variantId: any?): (boolean, string?)
	local Config = ctx.shared.Config
	local ContentCatalog = ctx.shared.ContentCatalog
	local PlotService = ctx.services.PlotService
	local EconomyService = ctx.services.EconomyService
	local BuildingService = ctx.services.BuildingService
	local RNGService = ctx.services.RNGService
	local ModifierService = ctx.services.ModifierService
	local state = ctx.state

	if state.frozenUsers[player.UserId] then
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

	local list = state.playerSoldiers[player.UserId] or {}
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

	local targetList = state.playerSoldiers[player.UserId]
	if not targetList then
		targetList = {}
		state.playerSoldiers[player.UserId] = targetList
	end

	local rec = createSoldierRecord(ctx, player, plot.origin, #targetList, def.id, def.defaultSquad, nil, chosenVariantId)
	table.insert(targetList, rec)
	return true, nil
end

function SoldierCombat.IssueSquadCommand(ctx: any, player: Player, squadId: any, commandType: string, payload: any?): (boolean, string?, number)
	local UnitCommands = ctx.shared.UnitCommands
	if type(squadId) ~= "number" then
		return false, "Geçersiz birlik", 0
	end
	local list = ctx.state.playerSoldiers[player.UserId]
	if not list then
		return false, "Asker yok", 0
	end
	local applied = 0
	for _, s in ipairs(list) do
		if s.squadId == squadId then
			local ok = SoldierCombat.IssueCommand(ctx, player, s.id, commandType, payload, UnitCommands.Source.Manual)
			if ok then applied += 1 end
		end
	end
	return applied > 0, if applied > 0 then nil else "Birlikte asker yok", applied
end

function SoldierCombat.IssueCommand(
	ctx: any,
	player: Player,
	soldierId: any,
	commandType: string,
	payload: any?,
	source: string?
): (boolean, string?)
	local Config = ctx.shared.Config
	local UnitCommands = ctx.shared.UnitCommands
	local BuildingService = ctx.services.BuildingService
	local NavigationService = ctx.services.NavigationService
	local ResourceService = ctx.services.ResourceService
	local AttackResolver = ctx.attackResolver
	local GuardManager = ctx.guardManager
	local state = ctx.state

	if type(soldierId) ~= "string" then
		return false, "Geçersiz birim kimliği"
	end
	local list = state.playerSoldiers[player.UserId]
	if not list then
		return false, "Asker bulunamadı"
	end

	local soldier: any = nil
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
					soldier.guardPosition = GuardManager.ComputeGuardPost(ctx, camp, 1)
				end
				soldier.activeOrder = "Guard"
				soldier.state = "GuardReturning"
				SoldierCombat.AssignSoldierPath(ctx, soldier, soldier.guardPosition :: Vector3)
			else
				soldier.state = "Idle"
			end
		elseif soldier.assignedTerritoryId and soldier.territoryCenterPos then
			if not soldier.guardPosition then
				soldier.guardPosition = soldier.territoryCenterPos
			end
			soldier.activeOrder = "Guard"
			soldier.state = "GuardReturning"
			SoldierCombat.AssignSoldierPath(ctx, soldier, soldier.guardPosition :: Vector3)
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
			if state.campConqueredByUser[player.UserId] then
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
		elseif SoldierCombat.ParseWorldBossTargetId(targetId) then
			local bossId = SoldierCombat.ParseWorldBossTargetId(targetId) :: string
			local worldBossCombatHooks = state.callbacks.worldBossCombatHooks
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
				and AttackResolver.HasRangedLineOfSight(soldier.pos, boss.pos, boss.model, soldier.model)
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
			local mob = type(targetId) == "string" and state.mobs[targetId] or nil
			if not mob or not mob.alive then
				return false, "Hedef ölü veya geçersiz"
			end
			if ResourceService.IsInsideAnyPlot(mob.pos) then
				return false, "Güvenli köy sınırındaki hedefe saldırılamaz"
			end
			local inRangedDirect = isRangedSoldier(soldier)
				and (mob.pos - soldier.pos).Magnitude <= soldier.range
				and AttackResolver.HasRangedLineOfSight(soldier.pos, mob.pos, mob.model)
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
function SoldierCombat.AttackCamp(ctx: any, player: Player): (boolean, string?)
	local UnitCommands = ctx.shared.UnitCommands
	local state = ctx.state
	if state.campConqueredByUser[player.UserId] then
		return false, "Haydut Kampı zaten fethedildi"
	end
	local list = state.playerSoldiers[player.UserId]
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
		local ok = SoldierCombat.IssueCommand(ctx, player, s.id, UnitCommands.Type.Attack, nil, UnitCommands.Source.Manual)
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
function SoldierCombat.GetLivingSoldiersInRadius(ctx: any, centerPos: Vector3, radius: number): { [number]: { string } }
	local ResourceService = ctx.services.ResourceService
	local byUser: { [number]: { string } } = {}
	for userId, list in pairs(ctx.state.playerSoldiers) do
		if not ctx.helpers.isOwnerSessionValid({ UserId = userId }) then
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

function SoldierCombat.SendSoldiersToPoint(ctx: any, player: Player, targetPos: Vector3, soldierIds: { string }?): (boolean, string?, number)
	local UnitCommands = ctx.shared.UnitCommands
	local list = ctx.state.playerSoldiers[player.UserId]
	if not list or #list == 0 then
		return false, "Gönderilebilecek asker yok", 0
	end
	local wanted: { [string]: boolean }? = nil
	if type(soldierIds) == "table" and #soldierIds > 0 then
		local wantedMap: { [string]: boolean } = {}
		for _, id in ipairs(soldierIds) do
			if type(id) == "string" then
				wantedMap[id] = true
			end
		end
		wanted = wantedMap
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
		local ok = SoldierCombat.IssueCommand(ctx, player, s.id, UnitCommands.Type.Move, { position = targetPos }, UnitCommands.Source.Manual)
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
function SoldierCombat.CommandSoldiersAttackWorldBoss(ctx: any, player: Player, bossId: string, soldierIds: { string }?): (boolean, string?, number)
	local UnitCommands = ctx.shared.UnitCommands
	if not ctx.helpers.isOwnerSessionValid(player) then
		return false, "Aktif oturum gerekli", 0
	end
	local list = ctx.state.playerSoldiers[player.UserId]
	if not list or #list == 0 then
		return false, "Gönderilebilecek asker yok", 0
	end
	local wanted: { [string]: boolean }? = nil
	if type(soldierIds) == "table" and #soldierIds > 0 then
		local wantedMap: { [string]: boolean } = {}
		for _, id in ipairs(soldierIds) do
			if type(id) == "string" then
				wantedMap[id] = true
			end
		end
		wanted = wantedMap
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
		local ok, err = SoldierCombat.IssueCommand(ctx, player, s.id, UnitCommands.Type.Attack, {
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
function SoldierCombat.DismissSoldier(
	ctx: any,
	player: Player,
	soldierId: any,
	requestId: any?,
	expectedSourceCivId: any?
): (boolean, string?, any?)
	local UnitCommands = ctx.shared.UnitCommands
	local EconomyService = ctx.services.EconomyService
	local state = ctx.state
	local uid = player.UserId

	if not ctx.helpers.isOwnerSessionValid(player) or EconomyService.IsLocked(player) then
		return false, "Geçersiz veya kilitli oyuncu oturumu", nil
	end
	if type(soldierId) ~= "string" or soldierId == "" or #soldierId > 96 then
		return false, "Geçersiz asker kimliği", nil
	end
	if type(requestId) ~= "string" or requestId == "" or #requestId > 64 then
		return false, "Geçerli işlem kimliği (requestId) zorunludur", nil
	end
	local civRunIdProvider = state.callbacks.civRunIdProvider
	local activeCivId = if civRunIdProvider then civRunIdProvider(player) else nil
	if expectedSourceCivId ~= nil and activeCivId ~= nil and expectedSourceCivId ~= activeCivId then
		return false, "Eski medeniyete ait asker terhis isteği reddedildi", nil
	end
	local dedupKey = (activeCivId or "civ") .. ":" .. requestId
	if isDuplicateSoldierDismiss(ctx, uid, dedupKey) then
		return false, "Mükerrer asker terhis isteği reddedildi", { duplicate = true }
	end

	local list = state.playerSoldiers[uid]
	if not list or #list == 0 then
		return false, "Asker bulunamadı", nil
	end

	local targetIdx: number? = nil
	local target: any = nil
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
	for _, mob in pairs(state.mobs) do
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
	for _, mob in pairs(state.mobs) do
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
	recordSoldierDismiss(ctx, uid, dedupKey)

	return true, nil, {
		dismissedSoldierId = target.id,
		unitType = target.unitType,
		soldierVariantId = target.soldierVariantId,
		remainingSoldiers = #list,
		refund = 0,
	}
end

-- G8.2 Server-authoritative Duel Army Snapshot Validator (excludes open-world territory bonuses; never heals/modifies real soldiers)
function SoldierCombat.GetValidatedDuelSoldierSnapshot(
	ctx: any,
	player: Player,
	soldierIds: { any },
	maxCount: number
): (boolean, string?, { any }?)
	local Config = ctx.shared.Config
	local RNGService = ctx.services.RNGService
	local ModifierService = ctx.services.ModifierService

	if type(soldierIds) ~= "table" or #soldierIds == 0 then
		return false, "Düello için en az 1 asker seçmelisin", nil
	end
	local cap = math.max(1, math.floor(tonumber(maxCount) or 8))
	if #soldierIds > cap then
		return false, string.format("Düello için en fazla %d asker seçilebilir", cap), nil
	end
	local list = ctx.state.playerSoldiers[player.UserId]
	if not list or #list == 0 then
		return false, "Yaşayan askerin yok", nil
	end
	local byId: { [string]: any } = {}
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
function SoldierCombat.SetSoldierPosForTest(ctx: any, player: Player, soldierId: string, pos: Vector3): boolean
	if not RunService:IsStudio() then
		return false
	end
	for _, s in ipairs(ctx.state.playerSoldiers[player.UserId] or {}) do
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

function SoldierCombat.KillSoldierForTest(ctx: any, player: Player, soldierId: string): boolean
	if not RunService:IsStudio() then
		return false
	end
	local list = ctx.state.playerSoldiers[player.UserId]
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

function SoldierCombat.GetLivingSoldiersForPlayer(ctx: any, userId: number): { any }
	local out = {}
	for _, s in ipairs(ctx.state.playerSoldiers[userId] or {}) do
		if s.hp > 0 then
			table.insert(out, s :: any)
		end
	end
	return out
end

function SoldierCombat.DamageSoldierFromWorldBoss(ctx: any, userId: number, soldierId: string, damage: number): boolean
	local ResourceService = ctx.services.ResourceService
	local AttackResolver = ctx.attackResolver
	if not AttackResolver.IsValidPositiveNumber(damage) then
		return false
	end
	local list = ctx.state.playerSoldiers[userId]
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

return SoldierCombat
