--!strict
-- ArenaDuelServiceV05.luau
-- R19 (A51-A53 + A40): Shared ArmyDuel (real army temporary snapshot) and
-- CollectionArena (zero real army required, R8 owned soldier variants + stages,
-- 100-pt / 1-8 unit budget, strict R9 CollectionArena normalization) lifecycle:
-- Invite -> Preparing (immutable mode, hidden loadouts, dual ready) -> Active
-- (180s) -> Finalized (VoluntaryForfeit vs TechnicalCancel) -> Durable mode-
-- scoped stats in operations.duelReceipts (preserved across Merge & rejoin).
-- Pure standalone module (0 require(), 0 direct DataStoreService bindings).

local ArenaDuelServiceV05 = {}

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

function ArenaDuelServiceV05.CreateArenaState(cfg: { [string]: any }): { [string]: any }
	return {
		cfg = cfg,
		matches = {}, -- [matchId] = match
		activeMatchByUserId = {}, -- [userId] = matchId
		nextMatchSeq = 1,
	}
end

function ArenaDuelServiceV05.CreateInvite(
	aState: any,
	req: {
		inviterUserId: number,
		inviteeUserId: number,
		mode: string,
		isProduction: boolean?,
		now: number,
	}
): (boolean, any)
	if not aState.cfg.MODES[req.mode] then
		return false, { code = "InvalidArenaMode" }
	end
	if req.inviterUserId == req.inviteeUserId then
		return false, { code = "CannotInviteSelf" }
	end
	-- Enforce dual production safety flags (A51, F05)
	if req.isProduction == true then
		if not aState.cfg.ALLOW_PVP_IN_PROD then
			return false, { code = "PvPDisabledInProduction" }
		end
		if req.mode == "CollectionArena" and not aState.cfg.ALLOW_RNG_ARENA_IN_PROD then
			return false, { code = "RngArenaDisabledInProduction" }
		end
	end
	if aState.activeMatchByUserId[req.inviterUserId] or aState.activeMatchByUserId[req.inviteeUserId] then
		return false, { code = "PlayerAlreadyInMatch" }
	end

	local matchId = "match_" .. req.mode .. "_" .. tostring(aState.nextMatchSeq)
	aState.nextMatchSeq += 1
	local match = {
		matchId = matchId,
		mode = req.mode, -- Immutable once accepted!
		state = "Invited",
		playerA = req.inviterUserId,
		playerB = req.inviteeUserId,
		loadouts = {}, -- [userId] = { units = ..., totalPoints = ..., formation = ... }
		ready = {}, -- [userId] = boolean
		createdAt = req.now,
		startedAt = nil,
		endsAt = nil,
		finalizedAt = nil,
		outcomeKind = nil, -- "Normal" | "Timeout" | "VoluntaryForfeit" | "TechnicalCancel"
		winnerUserId = nil, -- nil on Draw or TechnicalCancel
		isDraw = false,
	}
	aState.matches[matchId] = match
	return true, match
end

function ArenaDuelServiceV05.AcceptInvite(aState: any, matchId: string, userId: number, now: number): (boolean, any)
	local match = aState.matches[matchId]
	if not match or match.state ~= "Invited" then
		return false, { code = "InviteNotPending" }
	end
	if match.playerB ~= userId then
		return false, { code = "OnlyInviteeCanAccept" }
	end
	if aState.activeMatchByUserId[match.playerA] or aState.activeMatchByUserId[match.playerB] then
		return false, { code = "PlayerAlreadyInMatch" }
	end
	match.state = "Preparing"
	match.acceptedAt = now
	aState.activeMatchByUserId[match.playerA] = matchId
	aState.activeMatchByUserId[match.playerB] = matchId
	return true, match
end

-- Hidden loadout view: opponent NEVER sees submitted loadout during Preparing! (A51)
function ArenaDuelServiceV05.GetPreparingViewForPlayer(aState: any, matchId: string, viewerUserId: number): (boolean, any)
	local match = aState.matches[matchId]
	if not match then
		return false, { code = "MatchNotFound" }
	end
	local oppId = if viewerUserId == match.playerA then match.playerB else match.playerA
	return true, {
		matchId = matchId,
		mode = match.mode,
		state = match.state,
		ownLoadout = match.loadouts[viewerUserId] and deepCopy(match.loadouts[viewerUserId]) or nil,
		opponentSubmitted = match.loadouts[oppId] ~= nil,
		opponentLoadout = if match.state == "Active" or match.state == "Finalized" then deepCopy(match.loadouts[oppId]) else nil,
		ownReady = match.ready[viewerUserId] == true,
		opponentReady = match.ready[oppId] == true,
	}
end

function ArenaDuelServiceV05.SubmitLoadout(
	aState: any,
	matchId: string,
	userId: number,
	record: any,
	req: {
		variantIds: { string }?, -- For CollectionArena
		formation: string?,
	},
	deps: {
		CollectionCatalogV05: any,
		CollectionService: any,
		CombatConfigV05: any,
		ModifierServiceV05: any?,
		ModifierConfigV05: any?,
	}
): (boolean, any)
	local match = aState.matches[matchId]
	if not match or match.state ~= "Preparing" then
		return false, { code = "CannotChangeLoadoutAfterStart" }
	end
	if userId ~= match.playerA and userId ~= match.playerB then
		return false, { code = "NotMatchParticipant" }
	end

	local formation = req.formation or "Balanced"
	if not deps.CombatConfigV05.FORMATIONS[formation] then
		return false, { code = "InvalidFormation" }
	end

	local units = {}
	local totalPoints = 0

	if match.mode == "ArmyDuel" then
		-- Temporary snapshot of player's real army (zero real loss/duplication!)
		local realSoldiers = (record and record.kingdom and record.kingdom.soldiers) or {}
		if #realSoldiers == 0 then
			return false, { code = "ArmyDuelRequiresLivingSoldiers" }
		end
		for i, s in ipairs(realSoldiers) do
			if i > aState.cfg.MAX_UNITS then
				break
			end
			local cls = s.unitClass or s.class or "Infantry"
			local cDef = deps.CombatConfigV05.CLASSES[cls] or deps.CombatConfigV05.CLASSES.Infantry
			table.insert(units, {
				unitId = "duel_" .. matchId .. "_" .. tostring(userId) .. "_" .. tostring(i),
				class = cls,
				ownerUserId = userId,
				faction = "Team_" .. tostring(userId),
				isTemporaryCopy = true,
				alive = true,
				hp = cDef.hp,
				maxHp = cDef.hp,
				attack = cDef.attack,
				defense = cDef.defense,
				x = if userId == match.playerA then 0 else 4,
				z = (i - 1) * 2,
				worldRunId = matchId,
			})
		end
	else
		-- CollectionArena: ZERO real army required! Strictly validates owned R8 soldier variants + budget!
		local vIds = req.variantIds
		if type(vIds) ~= "table" or #vIds < aState.cfg.MIN_UNITS or #vIds > aState.cfg.MAX_UNITS then
			return false, { code = "InvalidArenaUnitCount" }
		end
		local mergeCount = (record and record.profile and record.profile.mergeCount) or 0
		for i, vid in ipairs(vIds) do
			local def = deps.CollectionCatalogV05.ITEMS and deps.CollectionCatalogV05.ITEMS[vid]
			if type(def) ~= "table" or def.category ~= "Soldier" then
				return false, { code = "InvalidSoldierVariant:" .. tostring(vid) }
			end
			local stage = deps.CollectionService.GetOwnedStage(record, vid, deps.CollectionCatalogV05)
			if stage <= 0 then
				return false, { code = "VariantNotOwned:" .. tostring(vid) }
			end
			if (def.minMerge or 0) > mergeCount then
				return false, { code = "VariantLockedByMerge:" .. tostring(vid) }
			end
			local pts = aState.cfg.ComputeUnitPointCost(def.rarity, stage)
			totalPoints += pts
			if totalPoints > aState.cfg.DEFAULT_BUDGET_POINTS then
				return false, { code = "ArenaBudgetExceeded", totalPoints = totalPoints, cap = aState.cfg.DEFAULT_BUDGET_POINTS }
			end

			local cls = def.unitClass or "Infantry"
			local cDef = deps.CombatConfigV05.CLASSES[cls] or deps.CombatConfigV05.CLASSES.Infantry
			local normAtk = cDef.attack
			local normHp = cDef.hp
			if deps.ModifierServiceV05 and deps.ModifierConfigV05 then
				-- Strictly CollectionArena context: Base + Variant + Stage ONLY!
				local atkEv = deps.ModifierServiceV05.EvaluateStat(cDef.attack, "soldierDamage", record, "CollectionArena", { unitVariantId = vid }, deps)
				local hpEv = deps.ModifierServiceV05.EvaluateStat(cDef.hp, "soldierHp", record, "CollectionArena", { unitVariantId = vid }, deps)
				normAtk = math.floor(atkEv.finalValue + 0.5)
				normHp = math.floor(hpEv.finalValue + 0.5)
			end
			table.insert(units, {
				unitId = "arena_" .. matchId .. "_" .. tostring(userId) .. "_" .. tostring(i),
				variantId = vid,
				stage = stage,
				class = cls,
				ownerUserId = userId,
				faction = "Team_" .. tostring(userId),
				isTemporaryCopy = true,
				alive = true,
				hp = normHp,
				maxHp = normHp,
				attack = normAtk,
				defense = cDef.defense,
				x = if userId == match.playerA then 0 else 4,
				z = (i - 1) * 2,
				worldRunId = matchId,
			})
		end
	end

	match.loadouts[userId] = {
		units = units,
		totalPoints = totalPoints,
		formation = formation,
	}
	match.ready[userId] = false
	return true, { unitCount = #units, totalPoints = totalPoints }
end

function ArenaDuelServiceV05.SetReady(aState: any, matchId: string, userId: number, now: number): (boolean, any)
	local match = aState.matches[matchId]
	if not match or match.state ~= "Preparing" then
		return false, { code = "MatchNotInPreparing" }
	end
	if not match.loadouts[userId] then
		return false, { code = "SubmitLoadoutBeforeReady" }
	end
	match.ready[userId] = true
	if match.ready[match.playerA] and match.ready[match.playerB] then
		match.state = "Active"
		match.startedAt = now
		match.endsAt = now + (aState.cfg.MATCH_DURATION_SECONDS or 180)
	end
	return true, { state = match.state, startedAt = match.startedAt }
end

local function cleanupActiveMatch(aState: any, match: any)
	if aState.activeMatchByUserId[match.playerA] == match.matchId then
		aState.activeMatchByUserId[match.playerA] = nil
	end
	if aState.activeMatchByUserId[match.playerB] == match.matchId then
		aState.activeMatchByUserId[match.playerB] = nil
	end
end

-- Deterministic arena battle resolution using R12 ExecuteAttack (zero real NPC loss, zero economy/XP!)
function ArenaDuelServiceV05.ResolveArenaMatch(
	aState: any,
	matchId: string,
	now: number,
	opts: {
		forfeitByUserId: number?,
		technicalCancelReason: string?,
	}?,
	deps: {
		ArmyCombatServiceV05: any,
		CombatConfigV05: any,
	}
): (boolean, any)
	local match = aState.matches[matchId]
	if not match then
		return false, { code = "MatchNotFound" }
	end
	if match.state == "Finalized" then
		return true, { idempotent = true, match = match }
	end

	-- TechnicalCancel NEVER writes permanent win/loss stats! (A52)
	if opts and type(opts.technicalCancelReason) == "string" and opts.technicalCancelReason ~= "" then
		match.state = "Finalized"
		match.finalizedAt = now
		match.outcomeKind = "TechnicalCancel"
		match.winnerUserId = nil
		match.isDraw = false
		cleanupActiveMatch(aState, match)
		return true, { match = match, writesStats = false }
	end

	-- B5: VoluntaryForfeit ONLY allowed by real match participant in Preparing or Active state!
	if opts and type(opts.forfeitByUserId) == "number" then
		if opts.forfeitByUserId ~= match.playerA and opts.forfeitByUserId ~= match.playerB then
			return false, { code = "ForfeitNotParticipant" }
		end
		if match.state ~= "Preparing" and match.state ~= "Active" then
			return false, { code = "InvalidStateForForfeit" }
		end
		match.state = "Finalized"
		match.finalizedAt = now
		match.outcomeKind = "VoluntaryForfeit"
		match.winnerUserId = if opts.forfeitByUserId == match.playerA then match.playerB else match.playerA
		match.isDraw = false
		cleanupActiveMatch(aState, match)
		return true, { match = match, writesStats = true }
	end

	if match.state ~= "Active" then
		return false, { code = "MatchNotActive" }
	end

	-- B5: Deterministic combat simulation aligned 1:1 with MATCH_DURATION_SECONDS (180s, dt=1.0s)
	local cState = deps.ArmyCombatServiceV05.CreateCombatState(matchId, deps.CombatConfigV05)
	local teamA = match.loadouts[match.playerA].units
	local teamB = match.loadouts[match.playerB].units

	local durationSec = aState.cfg.MATCH_DURATION_SECONDS or 180
	local simStart = now
	local simTime = simStart
	local timedOut = false
	for step = 1, durationSec do
		local aliveA, aliveB = {}, {}
		for _, u in ipairs(teamA) do
			if u.alive then table.insert(aliveA, u) end
		end
		for _, u in ipairs(teamB) do
			if u.alive then table.insert(aliveB, u) end
		end
		if #aliveA == 0 or #aliveB == 0 then
			break
		end
		for _, u in ipairs(aliveA) do
			if aliveB[1] and aliveB[1].alive then
				deps.ArmyCombatServiceV05.ExecuteAttack(cState, u, aliveB[1], match.mode, simTime, nil, nil)
			end
		end
		for _, u in ipairs(aliveB) do
			if aliveA[1] and aliveA[1].alive then
				deps.ArmyCombatServiceV05.ExecuteAttack(cState, u, aliveA[1], match.mode, simTime, nil, nil)
			end
		end
		simTime = simStart + step
		if step == durationSec then
			timedOut = true
		end
	end

	local function teamHpRatio(team: { any }): number
		local cur, maxH = 0, 0
		for _, u in ipairs(team) do
			cur += math.max(0, u.hp or 0)
			maxH += math.max(1, u.maxHp or 1)
		end
		return if maxH > 0 then (cur / maxH) else 0
	end

	local ratioA = teamHpRatio(teamA)
	local ratioB = teamHpRatio(teamB)

	match.state = "Finalized"
	match.finalizedAt = simTime
	match.simulatedSeconds = simTime - simStart
	match.outcomeKind = if timedOut then "Timeout" else "Normal"
	if math.abs(ratioA - ratioB) < 1e-6 then
		match.isDraw = true
		match.winnerUserId = nil
	elseif ratioA > ratioB then
		match.isDraw = false
		match.winnerUserId = match.playerA
	else
		match.isDraw = false
		match.winnerUserId = match.playerB
	end
	cleanupActiveMatch(aState, match)

	return true, {
		match = match,
		ratioA = ratioA,
		ratioB = ratioB,
		writesStats = true,
		realNpcLoss = 0,
		economyGranted = 0,
	}
end

-- A53 + R20-A B5/B6: Durable mode-scoped stats committed ONCE per matchId in operations.duelReceipts
function ArenaDuelServiceV05.CommitArenaMatchStats(
	adapter: any,
	match: any,
	req: {
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		epoch: number?,
	},
	coordinator: any?,
	mutationGuard: any?
): { [string]: any }
	if type(match) ~= "table" or match.state ~= "Finalized" then
		return { status = "DefinitiveFailure", reason = "MatchNotFinalized" }
	end
	if match.outcomeKind == "TechnicalCancel" then
		return { status = "Skipped", reason = "TechnicalCancelWritesNoStats" }
	end

	local opId = "ArenaMatch:" .. match.matchId .. ":" .. tostring(req.userId)
	local fp = match.mode .. "|" .. match.matchId .. "|" .. tostring(match.winnerUserId or "Draw")
	local function execute()
		local key = "player_" .. tostring(req.userId)
		local abortReason: string? = nil
		local isDup = false

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				local gReq = {
					operationId = opId,
					expectedSessionId = req.expectedSessionId,
					expectedRevision = req.expectedRevision,
					expectedGeneration = req.expectedGeneration,
					now = req.now,
					epoch = req.epoch,
				}
				if mutationGuard then
					local pre = mutationGuard.ValidatePreconditions(oldData, gReq, "duelReceipts", match.mode, fp)
					if not pre.ok then abortReason = pre.reason; return nil end
					if pre.isDuplicate then isDup = true; return nil end
				else
					if type(oldData) ~= "table" or oldData.schemaVersion ~= 8 then abortReason = "InvalidSchema"; return nil end
					local fence = oldData.operations and oldData.operations.sessionFence
					if not fence or fence.sessionId ~= req.expectedSessionId then abortReason = "SessionFenceMismatch"; return nil end
					if oldData.operations.duelReceipts and oldData.operations.duelReceipts[opId] then isDup = true; return nil end
					if (oldData.operations.saveRevision or 0) ~= req.expectedRevision then abortReason = "RevisionMismatch"; return nil end
				end

				local rec = deepCopy(oldData)
				local won = (not match.isDraw) and (match.winnerUserId == req.userId)
				local lost = (not match.isDraw) and (match.winnerUserId ~= req.userId)

				if match.mode == "CollectionArena" then
					rec.profile.arenaStats = rec.profile.arenaStats or { arenaWins = 0, arenaLosses = 0, arenaDraws = 0, arenaMatchesPlayed = 0 }
					rec.profile.arenaStats.arenaMatchesPlayed += 1
					if match.isDraw then
						rec.profile.arenaStats.arenaDraws += 1
					elseif won then
						rec.profile.arenaStats.arenaWins += 1
					elseif lost then
						rec.profile.arenaStats.arenaLosses += 1
					end
				else
					rec.profile.duelStats = rec.profile.duelStats or { wins = 0, losses = 0, draws = 0 }
					if match.isDraw then
						rec.profile.duelStats.draws += 1
					elseif won then
						rec.profile.duelStats.wins += 1
					elseif lost then
						rec.profile.duelStats.losses += 1
					end
				end

				rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
				rec.operations.duelReceipts = rec.operations.duelReceipts or {}
				rec.operations.duelReceipts[opId] = {
					operationId = opId,
					kind = match.mode,
					status = "Committed",
					source = match.matchId,
					epoch = req.epoch,
					fingerprint = fp,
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
			if coordinator then
				coordinator:SetUnknownState(req.userId, opId, "DuelResult", tostring(updated))
			end
			return { status = "Unknown", reason = tostring(updated) }
		end
		return {
			status = "Committed",
			isDuplicate = false,
			mode = match.mode,
			newRevision = updated.operations.saveRevision,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "DuelResult", opId, execute)
	end
	return execute()
end

-- B5: Recoverable two-player match stats commit (partial failure retries only the pending player!)
function ArenaDuelServiceV05.CommitBothPlayersMatchStats(
	adapterA: any,
	adapterB: any,
	match: any,
	reqA: any,
	reqB: any,
	coordinator: any?,
	mutationGuard: any?
): { [string]: any }
	if type(match) ~= "table" or match.state ~= "Finalized" then
		return { allCommitted = false, reason = "MatchNotFinalized" }
	end
	if match.outcomeKind == "TechnicalCancel" then
		return { allCommitted = true, skipped = true, reason = "TechnicalCancelWritesNoStats" }
	end
	match.statCommitStatus = match.statCommitStatus or {}
	local resA = ArenaDuelServiceV05.CommitArenaMatchStats(adapterA, match, reqA, coordinator, mutationGuard)
	local resB = ArenaDuelServiceV05.CommitArenaMatchStats(adapterB, match, reqB, coordinator, mutationGuard)
	match.statCommitStatus[reqA.userId] = if resA.status == "Committed" then "Committed" else "PendingRetry"
	match.statCommitStatus[reqB.userId] = if resB.status == "Committed" then "Committed" else "PendingRetry"
	return {
		allCommitted = (resA.status == "Committed" and resB.status == "Committed"),
		playerA = resA,
		playerB = resB,
		statCommitStatus = deepCopy(match.statCommitStatus),
	}
end

function ArenaDuelServiceV05.BuildArenaHudSnapshot(aState: any, record: any, userId: number): { [string]: any }
	local mid = aState and aState.activeMatchByUserId and aState.activeMatchByUserId[userId]
	local match = mid and aState.matches[mid] or nil
	return {
		activeMatchId = mid,
		activeMode = match and match.mode or nil,
		activeState = match and match.state or "Idle",
		duelStats = record and record.profile and record.profile.duelStats or { wins = 0, losses = 0, draws = 0 },
		arenaStats = record and record.profile and record.profile.arenaStats or { arenaWins = 0, arenaLosses = 0, arenaDraws = 0, arenaMatchesPlayed = 0 },
	}
end

return ArenaDuelServiceV05
