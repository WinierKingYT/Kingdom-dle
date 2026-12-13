--!strict
-- KingServiceV05.luau
-- R14 (A36-A37): Independent player-controlled King bound to R8 collection,
-- permanent kingLevel/kingXP, equipment, 5 base + rare special abilities with
-- server cooldowns, R9 aura feeding nearby own NPCs only, open-world lossless
-- respawn vs Dungeon failure, contribution-based XP with dedup, and 3-component
-- permanent Gear Score (Army + Defense + King).
-- Pure standalone module (0 require(), 0 direct DataStoreService bindings).

local KingServiceV05 = {}

local function deepCopy(val: any): any
	if type(val) ~= "table" then
		return val
	end
	local out = {}
	for k, v in pairs(val) do
		out[deepCopy(k)] = deepCopy(v)
	end
	return out
end

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function distance2D(ax: number, az: number, bx: number, bz: number): number
	local dx = ax - bx
	local dz = az - bz
	return math.sqrt(dx * dx + dz * dz)
end

function KingServiceV05.CreateKingRuntimeState(
	record: any,
	userId: number,
	deps: { KingConfigV05: any, CollectionService: any?, CollectionCatalogV05: any? }
): { [string]: any }
	local cfg = deps.KingConfigV05
	local activeKingId = (record and record.profile and record.profile.activeKingId) or "King_Starter"
	local ownedStage = 1
	if deps.CollectionService and deps.CollectionCatalogV05 then
		local st = deps.CollectionService.GetOwnedStage(record, activeKingId, deps.CollectionCatalogV05)
		if st <= 0 then
			activeKingId = "King_Starter"
			ownedStage = math.max(1, deps.CollectionService.GetOwnedStage(record, activeKingId, deps.CollectionCatalogV05))
		else
			ownedStage = st
		end
	end
	local lv = math.max(1, math.floor((record and record.profile and record.profile.kingLevel) or 1))
	local maxHp = cfg.BASE_HP + (lv - 1) * cfg.HP_PER_LEVEL
	return {
		userId = userId,
		kingId = activeKingId,
		stage = ownedStage,
		level = lv,
		alive = true,
		hp = maxHp,
		maxHp = maxHp,
		attack = cfg.BASE_ATTACK + (lv - 1) * cfg.ATTACK_PER_LEVEL,
		defense = cfg.BASE_DEFENSE + (lv - 1) * cfg.DEFENSE_PER_LEVEL,
		x = 0,
		z = 0,
		respawnAt = nil,
		guardUntil = 0,
		cooldowns = {}, -- [abilityId] = readyAt
	}
end

function KingServiceV05.ExecuteKingAbility(
	kingState: any,
	abilityId: string,
	target: any?,
	contextName: string,
	now: number,
	opts: { record: any?, runtimeInputs: { [string]: any }? }?,
	deps: {
		KingConfigV05: any,
		ModifierServiceV05: any?,
		ModifierConfigV05: any?,
		CollectionService: any?,
		CollectionCatalogV05: any?,
	}
): (boolean, any)
	if not kingState or kingState.alive ~= true then
		return false, { code = "KingDead" }
	end
	if not isFiniteNumber(now) then
		return false, { code = "InvalidTime" }
	end

	local cfg = deps.KingConfigV05
	local abil = cfg.BASE_ABILITIES[abilityId]
	if not abil then
		local special = cfg.RARE_SPECIAL_ABILITIES and cfg.RARE_SPECIAL_ABILITIES[kingState.kingId]
		if special and special.id == abilityId then
			abil = special
		end
	end
	if not abil then
		return false, { code = "AbilityNotOwnedOrUnknown", abilityId = abilityId }
	end

	local readyAt = kingState.cooldowns[abilityId] or -1e9
	if now < readyAt then
		return false, { code = "AbilityOnCooldown", remaining = readyAt - now }
	end

	if abil.id == "Guard" then
		kingState.guardUntil = now + (abil.duration or 3.0)
		kingState.cooldowns[abilityId] = now + abil.cooldown
		return true, { abilityId = abilityId, guardUntil = kingState.guardUntil }
	end

	if abil.isMovement then
		if type(target) == "table" and isFiniteNumber(target.x) and isFiniteNumber(target.z) then
			local d = distance2D(kingState.x, kingState.z, target.x, target.z)
			if d > abil.range then
				return false, { code = "OutOfRange", distance = d, range = abil.range }
			end
			kingState.x = target.x
			kingState.z = target.z
		end
		kingState.cooldowns[abilityId] = now + abil.cooldown
		return true, { abilityId = abilityId, x = kingState.x, z = kingState.z }
	end

	-- Offensive ability
	if type(target) ~= "table" or target.alive ~= true or (target.hp or 0) <= 0 then
		return false, { code = "InvalidOrDeadTarget" }
	end
	local dist = distance2D(kingState.x, kingState.z, target.x or 0, target.z or 0)
	if dist > abil.range then
		return false, { code = "OutOfRange", distance = dist, range = abil.range }
	end

	local effectiveAtk = kingState.attack
	if deps.ModifierServiceV05 and deps.ModifierConfigV05 and opts and opts.record then
		local eval = deps.ModifierServiceV05.EvaluateStat(
			kingState.attack,
			"kingDamage",
			opts.record,
			contextName,
			opts.runtimeInputs,
			deps
		)
		if type(eval) == "table" and isFiniteNumber(eval.finalValue) then
			effectiveAtk = eval.finalValue
		end
	end

	local rawDmg = math.max(1, math.floor(effectiveAtk * (abil.damageMult or 1.0) - (target.defense or 0) * 0.5 + 0.5))
	local actualDmg = math.min(target.hp, rawDmg)
	target.hp -= actualDmg
	local killed = false
	if target.hp <= 0 then
		target.hp = 0
		target.alive = false
		killed = true
	end
	kingState.cooldowns[abilityId] = now + abil.cooldown

	return true, {
		abilityId = abilityId,
		actualDamage = actualDmg,
		overkillExcluded = math.max(0, rawDmg - actualDmg),
		killed = killed,
	}
end

-- A36: King aura applies ONLY to nearby own NPCs (context isolation enforced by R9 ModifierServiceV05)
function KingServiceV05.GetKingAuraInput(
	kingState: any,
	unitOwnerUserId: number,
	distanceStuds: number,
	cfg: { [string]: any }
): { kingDistanceStuds: number? }
	if not kingState or kingState.alive ~= true then
		return { kingDistanceStuds = nil }
	end
	if kingState.userId ~= unitOwnerUserId then
		return { kingDistanceStuds = nil }
	end
	if not isFiniteNumber(distanceStuds) or distanceStuds > (cfg.AURA_RANGE_STUDS or 24) then
		return { kingDistanceStuds = nil }
	end
	return { kingDistanceStuds = distanceStuds }
end

-- A36: Open-world death -> lossless main-village respawn while army continues; Dungeon death -> fails run!
function KingServiceV05.HandleKingDeath(
	kingState: any,
	contextName: string,
	now: number,
	cfg: { [string]: any }
): { [string]: any }
	kingState.alive = false
	kingState.hp = 0
	if contextName == "Dungeon" or contextName == "Encounter" then
		return {
			dungeonFailed = true,
			armyContinues = false,
			losslessVillageRespawn = false,
		}
	end
	kingState.respawnAt = (now or 0) + (cfg.OPEN_WORLD_RESPAWN_SECONDS or 15)
	return {
		dungeonFailed = false,
		armyContinues = true,
		losslessVillageRespawn = true,
		respawnAt = kingState.respawnAt,
	}
end

function KingServiceV05.TryRespawnKing(kingState: any, now: number): boolean
	if kingState.alive or kingState.respawnAt == nil or now < kingState.respawnAt then
		return false
	end
	kingState.alive = true
	kingState.hp = kingState.maxHp
	kingState.x = 0
	kingState.z = 0
	kingState.respawnAt = nil
	return true
end

-- A37: Active-contribution based King XP (NOT last-hit only) with durable dedup
function KingServiceV05.AwardKingXP(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		contributionDamage: number,
		xpAmount: number,
		source: string?,
	},
	deps: { KingConfigV05: any },
	coordinator: any?
): { [string]: any }
	if not isFiniteNumber(req.contributionDamage) or req.contributionDamage <= 0 then
		return { status = "DefinitiveFailure", reason = "ZeroContributionNoXP" }
	end
	if not isFiniteNumber(req.xpAmount) or req.xpAmount <= 0 then
		return { status = "DefinitiveFailure", reason = "InvalidXPAmount" }
	end

	local function execute()
		local key = "player_" .. tostring(req.userId)
		local abortReason: string? = nil
		local isDup = false

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				if type(oldData) ~= "table" or oldData.schemaVersion ~= 8 then
					abortReason = "InvalidSchema"
					return nil
				end
				local fence = oldData.operations and oldData.operations.sessionFence
				if not fence or fence.sessionId ~= req.expectedSessionId then
					abortReason = "SessionFenceMismatch"
					return nil
				end
				if oldData.operations.rewardReceipts and oldData.operations.rewardReceipts[req.operationId] then
					isDup = true
					return nil
				end
				if (oldData.operations.saveRevision or 0) ~= req.expectedRevision then
					abortReason = "RevisionMismatch"
					return nil
				end

				local rec = deepCopy(oldData)
				local lv = math.max(1, math.floor(tonumber(rec.profile.kingLevel) or 1))
				local xp = math.max(0, math.floor(tonumber(rec.profile.kingXP) or 0)) + math.floor(req.xpAmount)
				local maxLv = deps.KingConfigV05.MAX_KING_LEVEL or 50

				while lv < maxLv do
					local needed = deps.KingConfigV05.XPForNextLevel(lv)
					if xp >= needed then
						xp -= needed
						lv += 1
					else
						break
					end
				end

				rec.profile.kingLevel = lv
				rec.profile.kingXP = xp
				rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
				rec.operations.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "KingXP",
					status = "Committed",
					source = req.source or "CombatContribution",
					fingerprint = "KingXP|" .. tostring(math.floor(req.xpAmount)),
					committedAt = req.now,
					revision = rec.operations.saveRevision,
				}
				return rec
			end)
		end)

		if isDup then
			return { status = "Committed", isDuplicate = true, authoritativeRecord = updated }
		end
		if abortReason ~= nil then
			return { status = "DefinitiveFailure", reason = abortReason }
		end
		if not ok or type(updated) ~= "table" then
			return { status = "Unknown", reason = tostring(updated) }
		end
		return {
			status = "Committed",
			isDuplicate = false,
			kingLevel = updated.profile.kingLevel,
			kingXP = updated.profile.kingXP,
			newRevision = updated.operations.saveRevision,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "DurableReward", req.operationId, execute)
	end
	return execute()
end

-- A37: 3-component permanent Gear Score (Army + Defense + King).
-- Strictly ignores resources, unused collection items, and temporary buffs!
function KingServiceV05.ComputeGearScore(
	record: any,
	deps: { KingConfigV05: any, CollectionService: any?, CollectionCatalogV05: any? }
): {
	armyPower: number,
	defensePower: number,
	kingPower: number,
	totalGS: number,
	dungeonRecommendedGS: number,
}
	local w = deps.KingConfigV05.GS_WEIGHTS

	-- 1. Army Power (living permanent soldiers only)
	local armyPower = 0
	for _, s in ipairs((record and record.kingdom and record.kingdom.soldiers) or {}) do
		local cls = s.unitClass or s.class or "Infantry"
		armyPower += (w.soldierBase[cls] or 25)
	end

	-- 2. Defense Power (wall level + defense towers only)
	local wallLv = (record and record.kingdom and record.kingdom.wall and record.kingdom.wall.level) or 0
	local defensePower = wallLv * w.wallLevelWeight
	for _, b in ipairs((record and record.kingdom and record.kingdom.buildings) or {}) do
		local defId = b.definitionId or b.buildingType or ""
		if defId == "ArcherTower" or defId == "MageTower" or defId == "DefenseTower" then
			defensePower += (tonumber(b.level) or 1) * w.defenseTowerWeight
		end
	end

	-- 3. King Power (permanent level + ACTIVE king stage + EQUIPPED equipment stages only)
	local kingLv = math.max(1, math.floor((record and record.profile and record.profile.kingLevel) or 1))
	local activeKingId = (record and record.profile and record.profile.activeKingId) or "King_Starter"
	local activeKingStage = 1
	if deps.CollectionService and deps.CollectionCatalogV05 then
		activeKingStage = math.max(1, deps.CollectionService.GetOwnedStage(record, activeKingId, deps.CollectionCatalogV05))
	end
	local equipPower = 0
	for _, eqId in pairs((record and record.profile and record.profile.equipment) or {}) do
		if type(eqId) == "string" and eqId ~= "" then
			local eqStage = 1
			if deps.CollectionService and deps.CollectionCatalogV05 then
				eqStage = deps.CollectionService.GetOwnedStage(record, eqId, deps.CollectionCatalogV05)
			end
			if eqStage > 0 then
				equipPower += eqStage * w.equipmentStageWeight
			end
		end
	end
	local kingPower = kingLv * w.kingLevelWeight + activeKingStage * w.kingStageWeight + equipPower

	local totalGS = armyPower + defensePower + kingPower
	local dungeonRecommendedGS = armyPower + kingPower -- Dungeon uses King + Army only (A37)
	return {
		armyPower = armyPower,
		defensePower = defensePower,
		kingPower = kingPower,
		totalGS = totalGS,
		dungeonRecommendedGS = dungeonRecommendedGS,
	}
end

function KingServiceV05.BuildKingHudSnapshot(
	kingState: any,
	record: any,
	deps: { KingConfigV05: any, CollectionService: any?, CollectionCatalogV05: any? }
): { [string]: any }
	local gs = KingServiceV05.ComputeGearScore(record, deps)
	return {
		kingId = kingState and kingState.kingId or "King_Starter",
		kingLevel = (record and record.profile and record.profile.kingLevel) or 1,
		kingXP = (record and record.profile and record.profile.kingXP) or 0,
		alive = kingState and kingState.alive == true or false,
		gearScore = gs,
	}
end

return KingServiceV05
