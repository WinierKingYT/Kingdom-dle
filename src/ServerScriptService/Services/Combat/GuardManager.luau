-- ServerScriptService/Services/Combat/GuardManager.luau
-- R2.1-C: Camp guard & Territory guard assignment, threat scanning, F03 physical presence checks, and mutual exclusion.
-- Single authoritative state lives in CombatService (ctx.state.playerSoldiers, ctx.state.mobs, ctx.state.perf).
-- Zero independent Heartbeats; never requires CombatService.

local GuardManager = {}

local GUARD_RING_OFFSETS = {
	{ -2, -1 }, { 2, -1 }, { -2, 2 }, { 2, 2 },
	{ 0, -2 }, { 1, 2 }, { -2, 0 }, { 2, 1 },
}

function GuardManager.ComputeGuardPost(ctx: any, camp: any, slotIndex: number): Vector3
	local NavigationService = ctx.services.NavigationService
	local ResourceService = ctx.services.ResourceService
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

function GuardManager.FindGuardThreatAtPos(ctx: any, anchorPos: Vector3, guardRadius: number, soldierPos: Vector3?, soldierRange: number?): any?
	local ResourceService = ctx.services.ResourceService
	ctx.state.perf.targetScans += 1
	local bestMob: any = nil
	local bestDist = math.huge
	local effectiveRadius = math.max(guardRadius, soldierRange or 0)
	for _, mob in pairs(ctx.state.mobs) do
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

function GuardManager.TransitionGuardReturn(s: any)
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

function GuardManager.GetCampGuardCount(ctx: any, player: Player, campId: string): number
	local count = 0
	for _, s in ipairs(ctx.state.playerSoldiers[player.UserId] or {}) do
		if s.hp > 0 and s.assignedGuardCampId == campId then
			count += 1
		end
	end
	return count
end

function GuardManager.GetCampGuardSummary(ctx: any, player: Player, campId: string)
	local Config = ctx.shared.Config
	local BuildingService = ctx.services.BuildingService
	local ModifierService = ctx.services.ModifierService
	local camp = BuildingService.GetCamp(campId)
	local cap = if camp then ModifierService.GetCampGuardCapacity(player, camp.definitionId) else Config.CAMP_GUARD.MAX_GUARDS
	local total, guarding, fighting, moving, manual = 0, 0, 0, 0, 0
	for _, s in ipairs(ctx.state.playerSoldiers[player.UserId] or {}) do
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

function GuardManager.AssignSoldierToCamp(ctx: any, player: Player, soldierId: any, campId: any, allowPending: boolean?): (boolean, string?)
	local Config = ctx.shared.Config
	local UnitCommands = ctx.shared.UnitCommands
	local BuildingService = ctx.services.BuildingService
	local ModifierService = ctx.services.ModifierService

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
	local list = ctx.state.playerSoldiers[player.UserId]
	if not list then
		return false, "Asker bulunamadı"
	end
	local soldier: any = nil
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
	local currentCount = GuardManager.GetCampGuardCount(ctx, player, campId)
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
		soldier.guardPosition = GuardManager.ComputeGuardPost(ctx, camp, currentCount + 1)
		soldier.state = "MovingToGuard"
		ctx.helpers.assignSoldierPath(soldier, soldier.guardPosition)
	end
	return true, nil
end

function GuardManager.UnassignSoldierFromCamp(ctx: any, player: Player, soldierId: any): (boolean, string?)
	local UnitCommands = ctx.shared.UnitCommands
	if type(soldierId) ~= "string" then
		return false, "Geçersiz birim kimliği"
	end
	local list = ctx.state.playerSoldiers[player.UserId]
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

function GuardManager.CampAdjustGuard(ctx: any, player: Player, campId: any, delta: any): (boolean, string?)
	local BuildingService = ctx.services.BuildingService
	if type(campId) ~= "string" or type(delta) ~= "number" or delta == 0 then
		return false, "Geçersiz parametre"
	end
	local camp = BuildingService.GetCamp(campId)
	if not camp or camp.ownerUserId ~= player.UserId then
		return false, "Bu kamp sana ait değil"
	end
	local list = ctx.state.playerSoldiers[player.UserId] or {}
	if delta > 0 then
		if camp.pendingPlacement then
			return false, "Bekleyen kampa yerleşmeden muhafız atanamaz"
		end
		-- Prefer Idle unassigned living soldier, then any autoEnabled unassigned soldier (never steal territory guards)
		for _, s in ipairs(list) do
			if s.hp > 0 and s.assignedGuardCampId == nil and s.assignedTerritoryId == nil and s.state == "Idle" then
				return GuardManager.AssignSoldierToCamp(ctx, player, s.id, campId, false)
			end
		end
		for _, s in ipairs(list) do
			if s.hp > 0 and s.assignedGuardCampId == nil and s.assignedTerritoryId == nil and s.autoEnabled then
				return GuardManager.AssignSoldierToCamp(ctx, player, s.id, campId, false)
			end
		end
		return false, "Kampa atanabilecek boşta asker yok"
	else
		for _, s in ipairs(list) do
			if s.hp > 0 and s.assignedGuardCampId == campId then
				return GuardManager.UnassignSoldierFromCamp(ctx, player, s.id)
			end
		end
		return false, "Kampta atanmış muhafız yok"
	end
end

function GuardManager.AssignSoldiersToCamp(ctx: any, player: Player, soldierIds: any, campId: any): (boolean, string?, number)
	if type(soldierIds) ~= "table" or type(campId) ~= "string" then
		return false, "Geçersiz parametre", 0
	end
	local applied = 0
	local lastErr: string? = nil
	local maxBatch = math.min(#soldierIds, 20)
	for i = 1, maxBatch do
		local sid = soldierIds[i]
		if type(sid) == "string" and string.sub(sid, 1, 8) == "Soldier_" then
			local ok, reason = GuardManager.AssignSoldierToCamp(ctx, player, sid, campId, false)
			if ok then
				applied += 1
			else
				lastErr = reason
			end
		end
	end
	return applied > 0, if applied > 0 then nil else (lastErr or "Kampa asker atanamadı"), applied
end

function GuardManager.RefreshCampGuards(ctx: any, player: Player, campId: string)
	local BuildingService = ctx.services.BuildingService
	local camp = BuildingService.GetCamp(campId)
	local slot = 0
	for _, s in ipairs(ctx.state.playerSoldiers[player.UserId] or {}) do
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
				s.guardPosition = GuardManager.ComputeGuardPost(ctx, camp, slot)
				if s.autoEnabled then
					s.targetId = nil
					s.targetGen = nil
					s.path = nil
					s.state = "MovingToGuard"
					ctx.helpers.assignSoldierPath(s, s.guardPosition)
				end
			end
		end
	end
end

-- G9.2-B F03: Validates active session, living state, exclusive territory guard assignment, and when centerPos is provided, physical presence inside radius & outside safe plots
function GuardManager.GetAssignedTerritoryGuardCount(
	ctx: any,
	userId: number,
	territoryId: string,
	centerPos: Vector3?,
	maxRadius: number?
): number
	local Config = ctx.shared.Config
	local ResourceService = ctx.services.ResourceService
	if not ctx.helpers.isOwnerSessionValid({ UserId = userId }) then
		return 0
	end
	local list = ctx.state.playerSoldiers[userId]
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

function GuardManager.AssignSoldierToTerritory(
	ctx: any,
	player: Player,
	soldierId: any,
	territoryId: string,
	centerPos: Vector3,
	guardRadius: number?
): (boolean, string?)
	local Config = ctx.shared.Config
	local UnitCommands = ctx.shared.UnitCommands
	local NavigationService = ctx.services.NavigationService

	if type(soldierId) ~= "string" or type(territoryId) ~= "string" or territoryId == "" then
		return false, "Geçersiz parametre"
	end
	local list = ctx.state.playerSoldiers[player.UserId]
	if not list then
		return false, "Asker bulunamadı"
	end
	local soldier: any = nil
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

	local slotIdx = GuardManager.GetAssignedTerritoryGuardCount(ctx, player.UserId, territoryId) + 1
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
	ctx.helpers.assignSoldierPath(soldier, guardPost)
	return true, nil
end

function GuardManager.UnassignSoldierFromTerritory(ctx: any, player: Player, soldierId: any): (boolean, string?)
	local UnitCommands = ctx.shared.UnitCommands
	if type(soldierId) ~= "string" then
		return false, "Geçersiz asker kimliği"
	end
	local list = ctx.state.playerSoldiers[player.UserId]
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
			ctx.helpers.assignSoldierPath(s, s.homePos)
			return true, nil
		end
	end
	return false, "Bu asker sana ait değil"
end

function GuardManager.ClearTerritoryGuardsForPlayer(ctx: any, playerOrUserId: any, territoryId: string?)
	local UnitCommands = ctx.shared.UnitCommands
	local uid = if type(playerOrUserId) == "number" then playerOrUserId else (playerOrUserId and playerOrUserId.UserId)
	if type(uid) ~= "number" then
		return
	end
	local list = ctx.state.playerSoldiers[uid]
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

function GuardManager.PickUnassignedSoldierForTerritory(ctx: any, player: Player): string?
	local list = ctx.state.playerSoldiers[player.UserId] or {}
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

return GuardManager
