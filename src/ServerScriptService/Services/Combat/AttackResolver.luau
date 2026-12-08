-- ServerScriptService/Services/Combat/AttackResolver.luau
-- R2.1-B: Pure extraction of Ranged Line-of-Sight, Raycast filters, deterministic AoE secondary target selection, and AoE splash damage application.
-- Behavior-preserving: exact damage formulas, rounding, deterministic tie-breaking (distance asc, id asc), LoS height/transparency rules, and callbacks.
-- Zero new counter-class bonuses or balance modifications.

local Players = if game then game:GetService("Players") else nil

local AttackResolver = {}

function AttackResolver.IsValidPositiveNumber(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge and n > 0
end

-- M2.1 / M3.1 Explicit Ranged & AoE Line-of-Sight rule (bounded Roblox Raycast, zero projectile physics):
-- BLOCKS LoS: solid village buildings (Keep, House, Barracks, Stable, ArcheryRange, MageAcademy), solid world Camps & Defenses,
-- and any solid physical wall/obstacle (CanCollide == true, Transparency < 0.85, top Y > 1.0).
-- IGNORES: friendly/hostile NPCs (World.Soldiers, World.Workers, World.Kings, World.Mobs), Player characters,
-- the target model, the optional sourceModel (so a tower NEVER blocks its own shots — M3.1 Section 7),
-- ground/floors, and natural resource scatter (SharedResources, Plots/*/Resources).
function AttackResolver.BuildRangedLosExcludeList(targetModel: Model?, sourceModel: Model?): { Instance }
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
	if Players then
		for _, p in ipairs(Players:GetPlayers()) do
			if p.Character then
				table.insert(exclude, p.Character)
			end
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

function AttackResolver.HasRangedLineOfSight(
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
	params.FilterDescendantsInstances = AttackResolver.BuildRangedLosExcludeList(targetModel, sourceModel)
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
function AttackResolver.SelectAreaSecondaryTargets(
	primaryId: string,
	centerPos: Vector3,
	primaryModel: Model?,
	candidateMap: { [string]: any },
	splashRadius: number,
	maxTargets: number,
	excludeSafePlots: boolean?,
	hooks: {
		isInsideAnyPlot: ((Vector3) -> boolean)?,
		hasRangedLineOfSight: ((Vector3, Vector3, Model?, Model?, number?) -> boolean)?,
	}?
): { { mob: any, spawnGen: number, dist: number, id: string } }
	local selected: { { mob: any, spawnGen: number, dist: number, id: string } } = {}
	local targetCap = math.max(1, math.floor(tonumber(maxTargets) or 1))
	if not AttackResolver.IsValidPositiveNumber(splashRadius) or targetCap <= 1 then
		return selected
	end
	local isInsideAnyPlot = hooks and hooks.isInsideAnyPlot or nil
	local hasLoS = (hooks and hooks.hasRangedLineOfSight) or AttackResolver.HasRangedLineOfSight
	local seen: { [string]: boolean } = { [primaryId] = true }
	for id, m in pairs(candidateMap) do
		if not seen[id] and m.alive and (not excludeSafePlots or not isInsideAnyPlot or not isInsideAnyPlot(m.pos)) then
			local dist = (m.pos - centerPos).Magnitude
			if dist <= splashRadius and hasLoS(centerPos, m.pos, m.model, primaryModel, 1.8) then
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
function AttackResolver.ApplyAreaDamage(
	deps: {
		mobs: { [string]: any },
		isOwnerSessionValid: (any) -> boolean,
		isInsideAnyPlot: (Vector3) -> boolean,
		damageMob: (Player, string, number, any?) -> (boolean, string?, boolean),
		hasRangedLineOfSight: ((Vector3, Vector3, Model?, Model?, number?) -> boolean)?,
	},
	attackerPlayer: Player,
	primaryMobId: string,
	expectedPrimaryGen: number?,
	primaryDamage: number,
	splashRadius: number,
	maxTargets: number,
	secondaryMult: number,
	attackerCtx: any?
): (boolean, string?, { targetsHit: number, kills: number, totalDamage: number, hitIds: { string }, primaryKilled: boolean }?)
	if not deps.isOwnerSessionValid(attackerPlayer) then
		return false, "Geçersiz veya kilitli oyuncu oturumu", nil
	end
	if type(primaryMobId) ~= "string" then
		return false, "Geçersiz ana hedef", nil
	end
	if not AttackResolver.IsValidPositiveNumber(primaryDamage) then
		return false, "Geçersiz hasar değeri", nil
	end
	local primaryMob = deps.mobs[primaryMobId]
	if not primaryMob or not primaryMob.alive then
		return false, "Ana hedef ölü veya geçersiz", nil
	end
	if expectedPrimaryGen ~= nil and primaryMob.spawnGen ~= expectedPrimaryGen then
		return false, "Eski spawnGeneration hedefi reddedildi", nil
	end
	if deps.isInsideAnyPlot(primaryMob.pos) then
		return false, "Güvenli köy sınırındaki hedefe alan hasarı verilemez", nil
	end

	local centerPos = primaryMob.pos
	local primaryModel = primaryMob.model
	local targetCap = math.max(1, math.floor(tonumber(maxTargets) or 1))
	local validSplash = AttackResolver.IsValidPositiveNumber(splashRadius) and AttackResolver.IsValidPositiveNumber(secondaryMult)
	local secDmg = if validSplash then math.max(1, math.round(primaryDamage * secondaryMult)) else 0
	local priDmg = math.max(1, math.round(primaryDamage))

	-- Collect & deterministically sort eligible secondary PvE mobs BEFORE applying damage (prevents double-hit & dead-pos drift)
	local selectedSecondary = if validSplash and targetCap > 1
		then AttackResolver.SelectAreaSecondaryTargets(primaryMob.id, centerPos, primaryModel, deps.mobs, splashRadius, targetCap, true, {
			isInsideAnyPlot = deps.isInsideAnyPlot,
			hasRangedLineOfSight = deps.hasRangedLineOfSight,
		})
		else {}

	local hitIds: { string } = {}
	local kills = 0
	local totalDamage = 0
	local primaryKilled = false

	-- 1. Primary target (full damage)
	local okPri, priErr, kPri = deps.damageMob(attackerPlayer, primaryMob.id, priDmg, attackerCtx)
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
		if entry.mob.alive and entry.mob.spawnGen == entry.spawnGen and not deps.isInsideAnyPlot(entry.mob.pos) then
			local okSec, _, kSec = deps.damageMob(attackerPlayer, entry.id, secDmg, attackerCtx)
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

return AttackResolver
