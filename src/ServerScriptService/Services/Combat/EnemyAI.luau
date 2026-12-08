-- ServerScriptService/Services/Combat/EnemyAI.luau
-- R2.1-C: Open-world PvE mob spawning, movement, aggro/CampRaider AI, damage/kill rewards, and centralized Camp Threat Evaluator.
-- Single authoritative state lives in CombatService (ctx.state.mobs, ctx.state.playerSoldiers, ctx.state.campThreatScanTimer).
-- Zero independent Heartbeats; never requires CombatService.

local Players = game:GetService("Players")

local EnemyAI = {}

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

local function spawnMobRecord(ctx: any, mobId: string, defId: string, customPos: Vector3?): any?
	local Config = ctx.shared.Config
	local NavigationService = ctx.services.NavigationService
	local makePart = ctx.helpers.makePart
	local mobs = ctx.state.mobs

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

	local rec = {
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

local function assignMobPath(ctx: any, mob: any, goalPos: Vector3): boolean
	local Config = ctx.shared.Config
	local NavigationService = ctx.services.NavigationService
	local ResourceService = ctx.services.ResourceService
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

local function stepMobMove(ctx: any, mob: any, goalPos: Vector3, dt: number): (boolean, boolean)
	local Config = ctx.shared.Config
	local NavigationService = ctx.services.NavigationService
	local ResourceService = ctx.services.ResourceService
	local curVer = NavigationService.GetVersion()
	if not mob.path then
		if mob.unreachableRetryTimer > 0 then
			return false, true
		end
		if not assignMobPath(ctx, mob, goalPos) then
			return false, true
		end
	elseif mob.pathNavVersion ~= curVer then
		if NavigationService.IsPathBlocked(mob.path, mob.pathIndex) then
			mob.path = nil
			if mob.unreachableRetryTimer > 0 or not assignMobPath(ctx, mob, goalPos) then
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

function EnemyAI.InitWorldEnemies(ctx: any)
	local Config = ctx.shared.Config
	local makePart = ctx.helpers.makePart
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

	table.clear(ctx.state.mobs)
	for defId in pairs(Config.ENEMIES) do
		spawnMobRecord(ctx, defId .. "_1", defId, nil)
	end
end

-- Studio/test helper for deterministic PvE mob placement without breaking production spawns
function EnemyAI.SpawnManagedMob(ctx: any, mobId: string, defId: string, spawnPos: Vector3, customHp: number?): boolean
	local rec = spawnMobRecord(ctx, mobId, defId, spawnPos)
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

function EnemyAI.RemoveManagedMob(ctx: any, mobId: string)
	local mob = ctx.state.mobs[mobId]
	if mob then
		mob.alive = false
		if mob.model then
			mob.model:Destroy()
		end
		ctx.state.mobs[mobId] = nil
	end
end

function EnemyAI.IsMobAlive(ctx: any, mobId: string): boolean
	local mob = ctx.state.mobs[mobId]
	return mob ~= nil and mob.alive == true
end

function EnemyAI.SpawnTestMob(ctx: any, mobId: string, defId: string, spawnPos: Vector3, customHp: number?): boolean
	local rec = spawnMobRecord(ctx, mobId, defId, spawnPos)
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

function EnemyAI.RemoveTestMob(ctx: any, mobId: string)
	local mob = ctx.state.mobs[mobId]
	if mob then
		if mob.model then
			mob.model:Destroy()
		end
		ctx.state.mobs[mobId] = nil
	end
end

function EnemyAI.GetMobInfo(ctx: any, mobId: string)
	local mob = ctx.state.mobs[mobId]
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

function EnemyAI.DamageMob(ctx: any, attackerPlayer: Player, mobId: string, amount: number, attackerCtx: any?): (boolean, string?, boolean)
	local Config = ctx.shared.Config
	local EconomyService = ctx.services.EconomyService
	local RNGService = ctx.services.RNGService
	local ResourceService = ctx.services.ResourceService
	local AttackResolver = ctx.attackResolver
	local state = ctx.state

	if not ctx.helpers.isOwnerSessionValid(attackerPlayer) then
		return false, "Geçersiz veya kilitli oyuncu oturumu", false
	end
	if type(mobId) ~= "string" then
		return false, "Geçersiz hedef kimliği", false
	end
	local mob = state.mobs[mobId]
	if not mob or not mob.alive then
		return false, "Hedef ölü veya geçersiz", false
	end
	if ResourceService.IsInsideAnyPlot(mob.pos) then
		return false, "Güvenli köy sınırındaki hedefe hasar verilemez", false
	end
	if not AttackResolver.IsValidPositiveNumber(amount) then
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
		if state.callbacks.onMobKilled then
			state.callbacks.onMobKilled(attackerPlayer, { id = mob.id, defId = mob.defId }, attackerCtx)
		end
		if state.callbacks.onStateChanged then
			state.callbacks.onStateChanged(attackerPlayer)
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

function EnemyAI.FindNearestAliveMob(ctx: any, pos: Vector3, maxRange: number): (string?, number?)
	local ResourceService = ctx.services.ResourceService
	local bestId: string? = nil
	local bestDist = maxRange
	for id, mob in pairs(ctx.state.mobs) do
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

function EnemyAI.ClearPlayerTargets(ctx: any, userId: number)
	for _, mob in pairs(ctx.state.mobs) do
		if mob.currentTargetUserId == userId then
			mob.currentTargetKind = nil
			mob.currentTargetUserId = nil
			mob.currentTargetUnitId = nil
			mob.currentTargetCampId = nil
			mob.path = nil
		end
	end
end

-- Step open-world repeatable mobs (W4.1: sticky throttled target scan, unreachable retry backoff, safe-plot A* avoidance)
function EnemyAI.StepMobs(ctx: any, dt: number, dirtyPlayers: { [number]: Player })
	local Config = ctx.shared.Config
	local BuildingService = ctx.services.BuildingService
	local ResourceService = ctx.services.ResourceService
	local state = ctx.state
	local mobs = state.mobs
	local playerSoldiers = state.playerSoldiers
	local cg = Config.CAMP_GUARD
	local getKingPosCallback = state.callbacks.getKingPos
	local damageKingCallback = state.callbacks.damageKing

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
		local bestSoldierRef: any = nil
		local bestSoldierList: { any }? = nil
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
			state.perf.targetScans += 1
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
				local chosenCamp: any = nil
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
						assignMobPath(ctx, mob, bestPos)
					end
				end
				if mob.path then
					local arrived, blocked = stepMobMove(ctx, mob, bestPos, dt)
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
					assignMobPath(ctx, mob, mob.spawnPos)
				end
				if mob.path then
					local arrived, blocked = stepMobMove(ctx, mob, mob.spawnPos, dt)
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
end

-- Centralized Camp Threat Evaluator (W5 Section 8: zero per-camp loops, throttled every SCAN_INTERVAL)
function EnemyAI.StepCampThreats(ctx: any, dt: number, dirtyPlayers: { [number]: Player })
	local Config = ctx.shared.Config
	local BuildingService = ctx.services.BuildingService
	local ResourceService = ctx.services.ResourceService
	local state = ctx.state
	local mobs = state.mobs
	local ctCfg = Config.CAMP_THREAT

	state.campThreatScanTimer -= dt
	if state.campThreatScanTimer <= 0 then
		local scanDt = (ctCfg and ctCfg.SCAN_INTERVAL) or 0.5
		state.campThreatScanTimer = scanDt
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
end

return EnemyAI
