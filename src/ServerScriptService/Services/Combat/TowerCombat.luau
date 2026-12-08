-- ServerScriptService/Services/Combat/TowerCombat.luau
-- R2.1-C: Centralized defense structure (ArcherTower & MageTower) targeting and attack step.
-- Single authoritative state lives in CombatService (ctx.state.towerCooldowns, ctx.state.towerTargets, ctx.state.mobs).
-- Zero per-tower Heartbeats; never requires CombatService.

local Players = game:GetService("Players")

local TowerCombat = {}

function TowerCombat.ClearTowerState(ctx: any, defenseId: any)
	if type(defenseId) ~= "string" then
		return
	end
	ctx.state.towerCooldowns[defenseId] = nil
	ctx.state.towerTargets[defenseId] = nil
end

function TowerCombat.ClearPlayerTowers(ctx: any, player: Player)
	local BuildingService = ctx.services.BuildingService
	for _, d in ipairs(BuildingService.GetPlayerDefenses(player)) do
		ctx.state.towerCooldowns[d.id] = nil
		ctx.state.towerTargets[d.id] = nil
	end
end

-- Centralized Defense Structures (ArcherTower & MageTower) combat loop (W5 / M3.1: zero per-tower Heartbeats, session & LoS enforced)
function TowerCombat.StepTowers(ctx: any, dt: number)
	local state = ctx.state
	local mobs = state.mobs
	local towerCooldowns = state.towerCooldowns
	local towerTargets = state.towerTargets
	local BuildingService = ctx.services.BuildingService
	local ModifierService = ctx.services.ModifierService
	local ResourceService = ctx.services.ResourceService
	local AttackResolver = ctx.attackResolver
	local isOwnerSessionValid = ctx.helpers.isOwnerSessionValid
	local applyAreaDamage = ctx.helpers.applyAreaDamage
	local damageMob = ctx.helpers.damageMob
	local onTowerShotCallback = state.callbacks.onTowerShot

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
		local chosenMob: any = nil
		local cached = towerTargets[tower.id]
		if cached then
			local m = mobs[cached.mobId]
			if m and m.alive and m.spawnGen == cached.spawnGen
				and not ResourceService.IsInsideAnyPlot(m.pos)
				and (m.pos - tower.worldPos).Magnitude <= range
				and AttackResolver.HasRangedLineOfSight(tower.worldPos, m.pos, m.model, tower.model, 7.2)
			then
				chosenMob = m
			else
				towerTargets[tower.id] = nil
			end
		end

		if not chosenMob then
			state.perf.targetScans += 1
			local bestDist = range
			for _, m in pairs(mobs) do
				if m.alive and not ResourceService.IsInsideAnyPlot(m.pos) then
					local d = (m.pos - tower.worldPos).Magnitude
					if d <= bestDist and AttackResolver.HasRangedLineOfSight(tower.worldPos, m.pos, m.model, tower.model, 7.2) then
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
				and AttackResolver.HasRangedLineOfSight(tower.worldPos, chosenMob.pos, chosenMob.model, tower.model, 7.2)
			then
				towerCooldowns[tower.id] = interval
				local towerCtx = { kind = "Tower", userId = tower.ownerUserId, pos = tower.worldPos }
				local okHit, killed = false, false
				if (tStats.splashRadius or 0) > 0 and (tStats.maxTargets or 1) > 1 and (tStats.secondaryDamageMultiplier or 0) > 0 then
					local okAoe, _, aoeInfo = applyAreaDamage(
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
					local okSingle, _, kSingle = damageMob(ownerRef, chosenMob.id, dmg, towerCtx)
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
end

return TowerCombat
