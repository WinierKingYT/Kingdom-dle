-- ServerScriptService/Services/Economy/EconomyLedgerService.luau
-- R5 (Tasks A, B, C, D, E, F, I): Single-Authority V0.5 6-Resource Economy Ledger, Storage Capacity,
-- Atomic Multi-Resource Spend & R17 Exchange, High-Frequency Normal Production (no DS write per tick),
-- Durable Special Reward Overflow & Partial Claim (delegated to R3 DurableSettlement),
-- V0.5 Offline Production (4h/50% -> 8h/75%, village-only, Game Pass aware, potion/aura/external excluded),
-- Single-Application Food Work-Speed Penalty (1.00 / 0.75, Food exempt), and Minimum HUD Snapshot.
-- Pure standalone module: zero require(), zero direct DataStoreService/MarketplaceService bindings,
-- NEVER imported by active Schema v7 runtime services until v8 activation gate.

local EconomyLedgerService = {}

local NORMAL_RESOURCES = { "Wood", "Stone", "Food", "Gold", "Iron" }
local ALL_RESOURCES = { "Wood", "Stone", "Food", "Gold", "Iron", "Shard" }

local NORMAL_SET: { [string]: boolean } = {
	Wood = true,
	Stone = true,
	Food = true,
	Gold = true,
	Iron = true,
}

local ALL_SET: { [string]: boolean } = {
	Wood = true,
	Stone = true,
	Food = true,
	Gold = true,
	Iron = true,
	Shard = true,
}

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and math.abs(v) ~= math.huge
end

local function isNonNegInt(v: any): boolean
	return isFiniteNumber(v) and v >= 0 and math.floor(v) == v
end

local function isPosInt(v: any): boolean
	return isFiniteNumber(v) and v >= 1 and math.floor(v) == v
end

local function isNonNegNum(v: any): boolean
	return isFiniteNumber(v) and v >= 0
end

local function deepCopy(val: any, seen: { [any]: any }?): any
	if type(val) ~= "table" then
		return val
	end
	local visited = seen or {}
	if visited[val] ~= nil then
		return visited[val]
	end
	local out = {}
	visited[val] = out
	for k, v in pairs(val) do
		out[deepCopy(k, visited)] = deepCopy(v, visited)
	end
	return out
end

local function sortedKeys(t: { [string]: any }): { string }
	local keys = {}
	for k in pairs(t) do
		table.insert(keys, tostring(k))
	end
	table.sort(keys)
	return keys
end

local function getPlayerKey(userId: number): string
	return "player_" .. tostring(userId)
end

local function buildFingerprint(kind: string, payload: { [string]: any }): string
	local parts = { kind }
	for _, k in ipairs(sortedKeys(payload)) do
		local v = payload[k]
		if type(v) == "table" then
			local sub = {}
			for _, sk in ipairs(sortedKeys(v)) do
				table.insert(sub, sk .. "=" .. tostring(v[sk]))
			end
			table.insert(parts, k .. ":{" .. table.concat(sub, ",") .. "}")
		else
			table.insert(parts, k .. "=" .. tostring(v))
		end
	end
	return table.concat(parts, "|")
end

-- Strict R3.4 fence validation
local function validateFenceRequest(req: any): (boolean, string?)
	if type(req) ~= "table" then
		return false, "InvalidRequest"
	end
	if type(req.operationId) ~= "string" or req.operationId == "" or #req.operationId > 128 then
		return false, "InvalidOperationId"
	end
	if not isPosInt(req.userId) then
		return false, "InvalidUserId"
	end
	if type(req.expectedSessionId) ~= "string" or req.expectedSessionId == "" then
		return false, "MissingFenceSessionId"
	end
	if not isNonNegInt(req.expectedRevision) then
		return false, "MissingFenceRevision"
	end
	if not isPosInt(req.expectedGeneration) then
		return false, "MissingFenceGeneration"
	end
	if not isNonNegNum(req.now) then
		return false, "MissingFenceTimestamp"
	end
	return true, nil
end

local function validateSessionOwnership(oldData: any, req: { [string]: any }): (boolean, string?)
	if type(oldData) ~= "table" or oldData.schemaVersion ~= 8 then
		return false, "SchemaVersionMismatch: Schema v8 kaydı gerekli"
	end
	if type(oldData.profile) ~= "table" or type(oldData.kingdom) ~= "table" or type(oldData.operations) ~= "table" then
		return false, "CorruptV8Record"
	end
	local fence = oldData.operations.sessionFence
	if type(fence) ~= "table" or type(fence.sessionId) ~= "string" or fence.sessionId ~= req.expectedSessionId then
		return false, "SessionFenceMismatch: aktif oturum sahipliği uyuşmuyor"
	end
	if not isFiniteNumber(fence.sessionLockExpiresAt) or fence.sessionLockExpiresAt <= 0 or req.now > fence.sessionLockExpiresAt then
		return false, "SessionLockExpired: oturum kilidi süresi dolmuş"
	end
	return true, nil
end

local function validateRevisionAndGeneration(oldData: any, req: { [string]: any }): (boolean, string?)
	local curGen = tonumber(oldData.kingdom.generation) or 0
	if curGen ~= req.expectedGeneration then
		return false, string.format("GenerationMismatch: beklenen %d, mevcut %d", req.expectedGeneration, curGen)
	end
	local curRev = tonumber(oldData.operations.saveRevision) or 0
	if curRev ~= req.expectedRevision then
		return false, string.format("RevisionMismatch: beklenen %d, mevcut %d", req.expectedRevision, curRev)
	end
	return true, nil
end

local function findReceiptAcrossLedgers(op: any, opId: string): (string?, any?)
	for _, mapName in ipairs({ "rewardReceipts", "duelReceipts", "purchaseReceipts" }) do
		if type(op[mapName]) == "table" and op[mapName][opId] ~= nil then
			return mapName, op[mapName][opId]
		end
	end
	return nil, nil
end

-- ============================================================================
-- Task A: 6-Resource Validation, Precision & Access
-- ============================================================================

function EconomyLedgerService.IsValidResource(resId: any): boolean
	return type(resId) == "string" and ALL_SET[resId] == true
end

function EconomyLedgerService.IsNormalResource(resId: any): boolean
	return type(resId) == "string" and NORMAL_SET[resId] == true
end

function EconomyLedgerService.IsPermanentResource(resId: any): boolean
	return resId == "Shard"
end

function EconomyLedgerService.ValidateAmount(amount: any, allowZero: boolean?, cfg: any?): (boolean, string?)
	if not isFiniteNumber(amount) then
		return false, "InvalidAmount: miktar sonlu bir sayı olmalı (NaN/Inf reddedildi)"
	end
	if allowZero == true then
		if amount < 0 then
			return false, "NegativeAmount: negatif miktar reddedildi"
		end
	else
		if amount <= 0 then
			return false, "NonPositiveAmount: miktar pozitif olmalı"
		end
	end
	local maxAmt = if type(cfg) == "table" and type(cfg.PRECISION) == "table" and isFiniteNumber(cfg.PRECISION.maxSingleAmount)
		then cfg.PRECISION.maxSingleAmount
		else 1e12
	if amount > maxAmt then
		return false, "AmountExceedsSanityLimit: miktar izin verilen üst sınırı aşıyor"
	end
	return true, nil
end

function EconomyLedgerService.ValidateResourceMap(costOrGrant: any, allowShard: boolean?, cfg: any?): (boolean, string?)
	if type(costOrGrant) ~= "table" then
		return false, "InvalidResourceMap: tablo olmalı"
	end
	if next(costOrGrant) == nil then
		return false, "EmptyResourceMap: en az bir geçerli kaynak gerekli"
	end
	for resId, amt in pairs(costOrGrant) do
		if resId == "IronOre" then
			return false, "ForbiddenResourceIronOre: V0.5 ekonomisinde IronOre kullanılamaz"
		end
		if allowShard == true then
			if not ALL_SET[resId] then
				return false, "UnknownResource: geçersiz kaynak '" .. tostring(resId) .. "'"
			end
		else
			if not NORMAL_SET[resId] then
				return false, "InvalidNormalResource: normal kaynak değil '" .. tostring(resId) .. "'"
			end
		end
		local okAmt, amtErr = EconomyLedgerService.ValidateAmount(amt, true, cfg)
		if not okAmt then
			return false, amtErr
		end
	end
	return true, nil
end

function EconomyLedgerService.CanAccessResource(
	record: any,
	resId: string,
	deps: { ProgressionResolver: any, ProgressionConfigV05: any }
): (boolean, string?)
	if resId == "IronOre" then
		return false, "ForbiddenResourceIronOre: V0.5 ekonomisinde IronOre kaldırılmıştır"
	end
	if not ALL_SET[resId] then
		return false, "UnknownResource: geçersiz kaynak '" .. tostring(resId) .. "'"
	end
	if resId == "Iron" then
		local hasIron = deps.ProgressionResolver.HasIronAccess(record, deps.ProgressionConfigV05)
		if not hasIron then
			return false, "IronLocked: Demir erişimi Merge 1 veya onaylı legacy Age 3 hakkı gerektirir"
		end
	end
	return true, nil
end

-- ============================================================================
-- Task C: Per-Resource Storage Capacity (ALL 6 Resources including Gold & Shard)
-- ============================================================================

function EconomyLedgerService.GetCapacity(
	record: any,
	resId: string,
	deps: { EconomyConfigV05: any, ProgressionResolver: any?, ProgressionConfigV05: any? },
	modifierHook: ((any, string, number) -> number)?
): number
	if not ALL_SET[resId] or type(record) ~= "table" then
		return 0
	end
	local cfg = deps.EconomyConfigV05
	local def = cfg and cfg.STORAGE_CAPS and cfg.STORAGE_CAPS[resId]
	if type(def) ~= "table" then
		return 0
	end

	local profile = if type(record.profile) == "table" then record.profile else {}
	local kingdom = if type(record.kingdom) == "table" then record.kingdom else {}
	local mergeCount = math.max(0, math.floor(tonumber(profile.mergeCount) or 0))
	local keepLevel = math.max(1, math.floor(tonumber(kingdom.keepLevel) or 1))
	local skillTree = if type(kingdom.skillTree) == "table" then kingdom.skillTree else {}

	local rawCap = (tonumber(def.base) or 0) + (keepLevel * (tonumber(def.perKeepLevel) or 0))

	if resId == "Shard" then
		rawCap += mergeCount * (tonumber(def.perMerge) or 0)
		local skLv = math.max(0, math.floor(tonumber(skillTree[def.skillId]) or 0))
		rawCap += skLv * (tonumber(def.skillFlatPerLevel) or 0)
	else
		-- Sum matching village storage buildings (each bounded by keepLevel per R02-08)
		local buildings = if type(kingdom.buildings) == "table" then kingdom.buildings else {}
		if type(def.buildingId) == "string" then
			local bBase = tonumber(def.buildingBase) or 0
			local bGrowth = tonumber(def.buildingGrowth) or 1.18
			for _, b in ipairs(buildings) do
				if type(b) == "table" and b.definitionId == def.buildingId then
					local bLv = math.clamp(math.floor(tonumber(b.level) or 1), 1, keepLevel)
					rawCap += math.floor(bBase * math.pow(bGrowth, bLv - 1))
				end
			end
		end
		-- Skill Tree percentage capacity modifier
		local skLv = math.max(0, math.floor(tonumber(skillTree[def.skillId]) or 0))
		local skPct = skLv * (tonumber(def.skillPctPerLevel) or 0)
		rawCap = math.floor(rawCap * (1 + skPct))
	end

	-- Future R9 modifier pipeline integration hook (must return finite non-negative number)
	if type(modifierHook) == "function" then
		local okMod, modVal = pcall(modifierHook, record, resId, rawCap)
		if okMod and isFiniteNumber(modVal) and modVal >= 0 then
			rawCap = math.floor(modVal)
		end
	end

	return math.max(0, math.floor(rawCap))
end

function EconomyLedgerService.GetAllCapacities(
	record: any,
	deps: { EconomyConfigV05: any, ProgressionResolver: any?, ProgressionConfigV05: any? },
	modifierHook: ((any, string, number) -> number)?
): { [string]: number }
	local out: { [string]: number } = {}
	for _, resId in ipairs(ALL_RESOURCES) do
		out[resId] = EconomyLedgerService.GetCapacity(record, resId, deps, modifierHook)
	end
	return out
end

-- ============================================================================
-- Task B: Single-Authority Balance, CanAfford, TrySpend & Production
-- ============================================================================

function EconomyLedgerService.GetBalance(record: any, resId: string): number
	if type(record) ~= "table" or not ALL_SET[resId] then
		return 0
	end
	if resId == "Shard" then
		local v = type(record.profile) == "table" and record.profile.shards
		return if isNonNegNum(v) then math.floor(v) else 0
	end
	local v = type(record.kingdom) == "table" and type(record.kingdom.resources) == "table" and record.kingdom.resources[resId]
	return if isNonNegNum(v) then math.floor(v) else 0
end

function EconomyLedgerService.GetAllBalances(record: any): { [string]: number }
	local out: { [string]: number } = {}
	for _, resId in ipairs(ALL_RESOURCES) do
		out[resId] = EconomyLedgerService.GetBalance(record, resId)
	end
	return out
end

function EconomyLedgerService.CanAfford(record: any, costMap: { [string]: any }, cfg: any?): (boolean, string?)
	if type(record) ~= "table" then
		return false, "InvalidRecord"
	end
	local okMap, mapErr = EconomyLedgerService.ValidateResourceMap(costMap, true, cfg)
	if not okMap then
		return false, mapErr
	end
	for resId, rawAmt in pairs(costMap) do
		local need = math.ceil(rawAmt)
		if need > 0 then
			local bal = EconomyLedgerService.GetBalance(record, resId)
			if bal < need then
				return false, string.format("InsufficientResource: %s (%d < %d)", resId, bal, need)
			end
		end
	end
	return true, nil
end

-- Strictly atomic in-memory multi-resource spend: ALL succeed or ZERO balances change!
-- Never clips over-cap balances; spending is ALWAYS allowed even if balance > capacity (U04 policy).
function EconomyLedgerService.TrySpend(
	record: any,
	costMap: { [string]: any },
	cfg: any?,
	opts: { operationId: string?, ramDedupSet: { [string]: boolean }? }?
): (boolean, string?, boolean?)
	if type(opts) == "table" and type(opts.operationId) == "string" and opts.operationId ~= "" and type(opts.ramDedupSet) == "table" then
		if opts.ramDedupSet[opts.operationId] == true then
			return true, nil, true -- duplicate prevented
		end
	end

	local okAfford, err = EconomyLedgerService.CanAfford(record, costMap, cfg)
	if not okAfford then
		return false, err, false
	end

	-- Commit all deductions atomically now that every currency is verified
	for resId, rawAmt in pairs(costMap) do
		local need = math.ceil(rawAmt)
		if need > 0 then
			if resId == "Shard" then
				record.profile.shards = EconomyLedgerService.GetBalance(record, "Shard") - need
			else
				record.kingdom.resources[resId] = EconomyLedgerService.GetBalance(record, resId) - need
			end
		end
	end

	if type(opts) == "table" and type(opts.operationId) == "string" and opts.operationId ~= "" and type(opts.ramDedupSet) == "table" then
		opts.ramDedupSet[opts.operationId] = true
	end
	return true, nil, false
end

-- High-frequency normal production in RAM (ZERO DataStore writes per tick!).
-- Applies accepted = min(amount, max(0, capacity - balance)); overflow is LOST and NEVER creates pending rewards!
function EconomyLedgerService.GrantProduction(
	record: any,
	resId: string,
	rawAmount: number,
	deps: { EconomyConfigV05: any, ProgressionResolver: any, ProgressionConfigV05: any },
	modifierHook: ((any, string, number) -> number)?,
	opts: { carryTable: { [string]: number }? }?
): {
	ok: boolean,
	reason: string?,
	accepted: number,
	overflowLost: number,
	newBalance: number,
	capacity: number,
}
	if resId == "Shard" then
		return { ok = false, reason = "ShardNotNormalProduction: Shard normal üretim kaynağı olamaz", accepted = 0, overflowLost = 0, newBalance = EconomyLedgerService.GetBalance(record, "Shard"), capacity = 0 }
	end
	if resId == "IronOre" then
		return { ok = false, reason = "ForbiddenResourceIronOre: IronOre V0.5 ekonomisinde kaldırıldı", accepted = 0, overflowLost = 0, newBalance = 0, capacity = 0 }
	end
	if not NORMAL_SET[resId] then
		return { ok = false, reason = "InvalidNormalResource", accepted = 0, overflowLost = 0, newBalance = 0, capacity = 0 }
	end
	local okAmt, amtErr = EconomyLedgerService.ValidateAmount(rawAmount, true, deps.EconomyConfigV05)
	if not okAmt then
		return { ok = false, reason = amtErr, accepted = 0, overflowLost = 0, newBalance = EconomyLedgerService.GetBalance(record, resId), capacity = 0 }
	end
	local okAcc, accErr = EconomyLedgerService.CanAccessResource(record, resId, deps)
	if not okAcc then
		return { ok = false, reason = accErr, accepted = 0, overflowLost = 0, newBalance = EconomyLedgerService.GetBalance(record, resId), capacity = 0 }
	end

	local curBal = EconomyLedgerService.GetBalance(record, resId)
	local cap = EconomyLedgerService.GetCapacity(record, resId, deps, modifierHook)
	local totalRaw = rawAmount
	if type(opts) == "table" and type(opts.carryTable) == "table" then
		totalRaw += (tonumber(opts.carryTable[resId]) or 0)
	end

	local whole = math.floor(totalRaw)
	local frac = totalRaw - whole
	if type(opts) == "table" and type(opts.carryTable) == "table" then
		opts.carryTable[resId] = frac
	end

	-- U04 policy: if curBal >= cap (e.g., after capacity reduction), freeSpace = 0; existing balance is NEVER clipped!
	local freeSpace = math.max(0, cap - curBal)
	local accepted = math.min(whole, freeSpace)
	local overflowLost = math.max(0, whole - accepted)

	if accepted > 0 then
		record.kingdom.resources[resId] = curBal + accepted
	end

	return {
		ok = true,
		reason = nil,
		accepted = accepted,
		overflowLost = overflowLost,
		newBalance = curBal + accepted,
		capacity = cap,
	}
end

-- Durable atomic multi-resource spend (Keep, R6 construction, R7 training, R8 Shard upgrade, R17 trade)
function EconomyLedgerService.CommitAtomicSpend(
	adapter: any,
	req: {
		operationId: string,
		spendKind: string?,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		cost: { [string]: number },
	},
	deps: { EconomyConfigV05: any },
	coordinator: any?
): any
	local okReq, reqErr = validateFenceRequest(req)
	if not okReq then
		return { status = "DefinitiveFailure", reason = reqErr }
	end
	local okMap, mapErr = EconomyLedgerService.ValidateResourceMap(req.cost, true, deps.EconomyConfigV05)
	if not okMap then
		return { status = "DefinitiveFailure", reason = mapErr }
	end

	local spendKind = if type(req.spendKind) == "string" and req.spendKind ~= "" then req.spendKind else "AtomicSpend"
	local fp = buildFingerprint(spendKind, { cost = req.cost })

	local function execute(): any
		local key = getPlayerKey(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local dupRec: any = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				dupRec = nil
				local okSess, sessErr = validateSessionOwnership(oldData, req)
				if not okSess then
					abortReason = sessErr
					return nil
				end
				local rec = deepCopy(oldData)
				local op = rec.operations

				local foundLedger, existing = findReceiptAcrossLedgers(op, req.operationId)
				if existing ~= nil then
					if foundLedger == "rewardReceipts" and existing.kind == spendKind and existing.fingerprint == fp then
						isDup = true
						dupRec = rec
						return nil
					end
					abortReason = if foundLedger ~= "rewardReceipts"
						then "OperationIdLedgerCollision: işlem kimliği farklı defterde kayıtlı"
						else "OperationContentMismatch: aynı işlem kimliği farklı içerikle tekrarlandı"
					return nil
				end
				if type(op.pendingIntents) == "table" and op.pendingIntents[req.operationId] ~= nil then
					abortReason = "IntentOperationIdCollision: işlem kimliği bekleyen intent ile çakışıyor"
					return nil
				end

				local okRevGen, rgErr = validateRevisionAndGeneration(oldData, req)
				if not okRevGen then
					abortReason = rgErr
					return nil
				end

				local okSpend, spendErr = EconomyLedgerService.TrySpend(rec, req.cost, deps.EconomyConfigV05)
				if not okSpend then
					abortReason = spendErr
					return nil
				end

				op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
				op.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = spendKind,
					status = "Committed",
					source = "EconomyLedgerService",
					fingerprint = fp,
					committedAt = req.now,
					revision = op.saveRevision,
				}
				return rec
			end)
		end)

		if isDup then
			return {
				status = "Committed",
				isDuplicate = true,
				newRevision = dupRec and dupRec.operations.saveRevision or req.expectedRevision,
				authoritativeRecord = dupRec,
			}
		end
		if abortReason ~= nil then
			return { status = "DefinitiveFailure", reason = abortReason }
		end
		if not ok or type(updated) ~= "table" then
			if coordinator then
				coordinator:SetUnknownState(req.userId, req.operationId, "DurableReward", tostring(updated))
			end
			return { status = "Unknown", reason = tostring(updated) }
		end
		return {
			status = "Committed",
			isDuplicate = false,
			newRevision = updated.operations.saveRevision,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "DurableReward", req.operationId, execute)
	end
	return execute()
end

-- R17-Ready Atomic Resource Exchange Contract (single UpdateAsync: spend giveCost + grant receiveGrant within cap)
function EconomyLedgerService.CommitAtomicExchange(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		priceEpoch: number?,
		expectedPriceEpoch: number?,
		giveCost: { [string]: number },
		receiveGrant: { [string]: number },
	},
	deps: { EconomyConfigV05: any, ProgressionResolver: any, ProgressionConfigV05: any },
	coordinator: any?,
	modifierHook: ((any, string, number) -> number)?
): any
	local okReq, reqErr = validateFenceRequest(req)
	if not okReq then
		return { status = "DefinitiveFailure", reason = reqErr }
	end
	if req.expectedPriceEpoch ~= nil and req.priceEpoch ~= req.expectedPriceEpoch then
		return { status = "DefinitiveFailure", reason = "PriceEpochChanged: fiyat dönemi değişti, yeniden onay gerekli" }
	end
	local okGive, giveErr = EconomyLedgerService.ValidateResourceMap(req.giveCost, true, deps.EconomyConfigV05)
	if not okGive then
		return { status = "DefinitiveFailure", reason = "InvalidGiveCost: " .. tostring(giveErr) }
	end
	local okRecv, recvErr = EconomyLedgerService.ValidateResourceMap(req.receiveGrant, true, deps.EconomyConfigV05)
	if not okRecv then
		return { status = "DefinitiveFailure", reason = "InvalidReceiveGrant: " .. tostring(recvErr) }
	end

	local fp = buildFingerprint("AtomicExchange", {
		priceEpoch = req.priceEpoch or 0,
		giveCost = req.giveCost,
		receiveGrant = req.receiveGrant,
	})

	local function execute(): any
		local key = getPlayerKey(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local dupRec: any = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				dupRec = nil
				local okSess, sessErr = validateSessionOwnership(oldData, req)
				if not okSess then
					abortReason = sessErr
					return nil
				end
				local rec = deepCopy(oldData)
				local op = rec.operations

				local foundLedger, existing = findReceiptAcrossLedgers(op, req.operationId)
				if existing ~= nil then
					if foundLedger == "rewardReceipts" and existing.kind == "AtomicExchange" and existing.fingerprint == fp then
						isDup = true
						dupRec = rec
						return nil
					end
					abortReason = if foundLedger ~= "rewardReceipts"
						then "OperationIdLedgerCollision"
						else "OperationContentMismatch"
					return nil
				end
				if type(op.pendingIntents) == "table" and op.pendingIntents[req.operationId] ~= nil then
					abortReason = "IntentOperationIdCollision"
					return nil
				end

				local okRevGen, rgErr = validateRevisionAndGeneration(oldData, req)
				if not okRevGen then
					abortReason = rgErr
					return nil
				end

				-- Check access & capacity for ALL received resources BEFORE spending
				for resId, amt in pairs(req.receiveGrant) do
					local okAcc, accErr = EconomyLedgerService.CanAccessResource(rec, resId, deps)
					if not okAcc then
						abortReason = accErr
						return nil
					end
					local cap = EconomyLedgerService.GetCapacity(rec, resId, deps, modifierHook)
					local curBal = EconomyLedgerService.GetBalance(rec, resId)
					-- Account for same-resource spend if any
					local spentSame = if req.giveCost[resId] then math.ceil(req.giveCost[resId]) else 0
					local freeAfter = math.max(0, cap - math.max(0, curBal - spentSame))
					if math.floor(amt) > freeAfter then
						abortReason = string.format("ExchangeStorageCapExceeded: %s (%d > boş kapasite %d)", resId, math.floor(amt), freeAfter)
						return nil
					end
				end

				local okSpend, spendErr = EconomyLedgerService.TrySpend(rec, req.giveCost, deps.EconomyConfigV05)
				if not okSpend then
					abortReason = spendErr
					return nil
				end

				for resId, amt in pairs(req.receiveGrant) do
					local addAmt = math.floor(amt)
					if addAmt > 0 then
						if resId == "Shard" then
							rec.profile.shards = EconomyLedgerService.GetBalance(rec, "Shard") + addAmt
						else
							rec.kingdom.resources[resId] = EconomyLedgerService.GetBalance(rec, resId) + addAmt
						end
					end
				end

				op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
				op.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "AtomicExchange",
					status = "Committed",
					source = "EconomyLedgerService",
					fingerprint = fp,
					committedAt = req.now,
					revision = op.saveRevision,
				}
				return rec
			end)
		end)

		if isDup then
			return {
				status = "Committed",
				isDuplicate = true,
				newRevision = dupRec and dupRec.operations.saveRevision or req.expectedRevision,
				authoritativeRecord = dupRec,
			}
		end
		if abortReason ~= nil then
			return { status = "DefinitiveFailure", reason = abortReason }
		end
		if not ok or type(updated) ~= "table" then
			if coordinator then
				coordinator:SetUnknownState(req.userId, req.operationId, "DurableReward", tostring(updated))
			end
			return { status = "Unknown", reason = tostring(updated) }
		end
		return {
			status = "Committed",
			isDuplicate = false,
			newRevision = updated.operations.saveRevision,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "DurableReward", req.operationId, execute)
	end
	return execute()
end

-- ============================================================================
-- Task D: Durable Special Rewards (Direct + Overflow -> Pending) & Partial Claim
-- Delegates directly to R3 DurableSettlement (zero duplicated receipt/quota logic!)
-- ============================================================================

function EconomyLedgerService.GrantReward(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		source: string,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		epoch: number?,
		rewardId: string?,
		category: string?,
		rewardType: string?,
		immutableOutcome: { [string]: any },
	},
	deps: { DurableSettlement: any, EconomyConfigV05: any, ProgressionResolver: any?, ProgressionConfigV05: any? },
	coordinator: any?,
	modifierHook: ((any, string, number) -> number)?
): any
	if type(req) ~= "table" or type(req.immutableOutcome) ~= "table" then
		return { status = "DefinitiveFailure", reason = "InvalidGrantRewardRequest" }
	end
	if type(req.immutableOutcome.resources) == "table" then
		local okRes, resErr = EconomyLedgerService.ValidateResourceMap(req.immutableOutcome.resources, false, deps.EconomyConfigV05)
		if not okRes then
			return { status = "DefinitiveFailure", reason = resErr }
		end
	end
	if req.immutableOutcome.shards ~= nil then
		local okSh, shErr = EconomyLedgerService.ValidateAmount(req.immutableOutcome.shards, false, deps.EconomyConfigV05)
		if not okSh then
			return { status = "DefinitiveFailure", reason = shErr }
		end
	end

	local dsReq = {
		operationId = req.operationId,
		operationKind = deps.DurableSettlement.OPERATION_KINDS.DurableReward,
		userId = req.userId,
		source = req.source,
		expectedSessionId = req.expectedSessionId,
		expectedRevision = req.expectedRevision,
		expectedGeneration = req.expectedGeneration,
		now = req.now,
		createdAt = req.now,
		epoch = req.epoch,
		immutableOutcome = req.immutableOutcome,
		overflowToPending = true,
		overflowMeta = {
			rewardId = req.rewardId or ("Overflow:" .. tostring(req.operationId)),
			category = req.category,
			rewardType = req.rewardType or "SpecialReward",
			source = req.source,
		},
		storageCapResolver = function(rec: any)
			return EconomyLedgerService.GetAllCapacities(rec, deps, modifierHook)
		end,
	}

	return deps.DurableSettlement.CommitDurableReward(adapter, dsReq, coordinator)
end

-- R6 Task I: Register a durable special reward intent with serializable overflowPolicy (zero persisted functions!)
function EconomyLedgerService.CommitRewardIntent(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		source: string,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		epoch: number?,
		rewardId: string?,
		category: string?,
		rewardType: string?,
		immutableOutcome: { [string]: any },
	},
	deps: { DurableSettlement: any, EconomyConfigV05: any },
	coordinator: any?
): any
	if type(req) ~= "table" or type(req.immutableOutcome) ~= "table" then
		return { status = "DefinitiveFailure", reason = "InvalidRewardIntentRequest" }
	end
	if type(req.immutableOutcome.resources) == "table" then
		local okRes, resErr = EconomyLedgerService.ValidateResourceMap(req.immutableOutcome.resources, false, deps.EconomyConfigV05)
		if not okRes then
			return { status = "DefinitiveFailure", reason = resErr }
		end
	end
	if req.immutableOutcome.shards ~= nil then
		local okSh, shErr = EconomyLedgerService.ValidateAmount(req.immutableOutcome.shards, false, deps.EconomyConfigV05)
		if not okSh then
			return { status = "DefinitiveFailure", reason = shErr }
		end
	end

	return deps.DurableSettlement.CommitIntent(adapter, {
		operationId = req.operationId,
		operationKind = deps.DurableSettlement.OPERATION_KINDS.CommitIntent,
		targetKind = deps.DurableSettlement.OPERATION_KINDS.DurableReward,
		userId = req.userId,
		source = req.source,
		expectedSessionId = req.expectedSessionId,
		expectedRevision = req.expectedRevision,
		expectedGeneration = req.expectedGeneration,
		now = req.now,
		createdAt = req.now,
		epoch = req.epoch,
		immutableOutcome = req.immutableOutcome,
		overflowPolicy = {
			mode = "EconomyV05AllCaps",
			rewardId = req.rewardId or ("Overflow:" .. tostring(req.operationId)),
			category = req.category,
			rewardType = req.rewardType or "SpecialReward",
			source = req.source,
		},
	}, coordinator)
end

function EconomyLedgerService.ClaimPending(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		source: string?,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		rewardId: string,
		deliverItems: { [string]: any }?,
		clampToStorageCap: boolean?,
	},
	deps: { DurableSettlement: any, EconomyConfigV05: any, ProgressionResolver: any?, ProgressionConfigV05: any? },
	coordinator: any?,
	modifierHook: ((any, string, number) -> number)?
): any
	if type(req) ~= "table" or type(req.rewardId) ~= "string" or req.rewardId == "" then
		return { status = "DefinitiveFailure", reason = "InvalidClaimPendingRequest" }
	end

	local dsReq = {
		operationId = req.operationId,
		operationKind = deps.DurableSettlement.OPERATION_KINDS.PendingRewardClaim,
		userId = req.userId,
		source = req.source or "EconomyClaimPending",
		expectedSessionId = req.expectedSessionId,
		expectedRevision = req.expectedRevision,
		expectedGeneration = req.expectedGeneration,
		now = req.now,
		createdAt = req.now,
		clampToStorageCap = if req.clampToStorageCap ~= nil then req.clampToStorageCap else true,
		immutableOutcome = {
			rewardId = req.rewardId,
			deliverItems = req.deliverItems,
		},
		storageCapResolver = function(rec: any)
			return EconomyLedgerService.GetAllCapacities(rec, deps, modifierHook)
		end,
	}

	return deps.DurableSettlement.ClaimPendingReward(adapter, dsReq, coordinator)
end

-- ============================================================================
-- Task F: Single-Application Food Work-Speed Penalty (R03-06)
-- ============================================================================

function EconomyLedgerService.EvaluateFoodWorkSpeed(
	foodBalance: number,
	resourceId: string?,
	cfg: any?,
	alreadyAppliedTag: boolean?
): number
	-- Guard against double-application across multiple services
	if alreadyAppliedTag == true then
		return 1.00
	end
	local foodCfg = if type(cfg) == "table" and type(cfg.FOOD) == "table" then cfg.FOOD else nil
	local exempt = if foodCfg and type(foodCfg.EXEMPT_RESOURCE) == "string" then foodCfg.EXEMPT_RESOURCE else "Food"
	if resourceId == exempt then
		return 1.00
	end
	local bal = if isFiniteNumber(foodBalance) then foodBalance else 0
	if bal <= 0 then
		return if foodCfg and isFiniteNumber(foodCfg.ZERO_SPEED_MULT) then foodCfg.ZERO_SPEED_MULT else 0.75
	end
	return if foodCfg and isFiniteNumber(foodCfg.NORMAL_SPEED_MULT) then foodCfg.NORMAL_SPEED_MULT else 1.00
end

function EconomyLedgerService.EvaluateFoodStatus(record: any, cfg: any?): {
	foodBalance: number,
	isStarving: boolean,
	nonFoodSpeedMult: number,
	foodSpeedMult: number,
	armyUpkeepEnabled: boolean,
}
	local foodBal = EconomyLedgerService.GetBalance(record, "Food")
	local isStarving = foodBal <= 0
	return {
		foodBalance = foodBal,
		isStarving = isStarving,
		nonFoodSpeedMult = EconomyLedgerService.EvaluateFoodWorkSpeed(foodBal, "Wood", cfg, false),
		foodSpeedMult = EconomyLedgerService.EvaluateFoodWorkSpeed(foodBal, "Food", cfg, false),
		armyUpkeepEnabled = false,
	}
end

-- ============================================================================
-- Task E: V0.5 Offline Production Calculator & Atomic Commit (R03-02..05, R10-05..06)
-- ============================================================================

function EconomyLedgerService.GetOfflineCapAndEfficiency(record: any, cfg: any): (number, number)
	local offCfg = cfg.OFFLINE
	local skillTree = if type(record) == "table" and type(record.kingdom) == "table" and type(record.kingdom.skillTree) == "table"
		then record.kingdom.skillTree
		else {}
	local capSkillLv = math.max(0, math.floor(tonumber(skillTree[offCfg.SKILL_CAP_ID]) or 0))
	local effSkillLv = math.max(0, math.floor(tonumber(skillTree[offCfg.SKILL_EFFICIENCY_ID]) or 0))

	local capSec = math.min(
		offCfg.MAX_CAP_SECONDS,
		offCfg.BASE_CAP_SECONDS + (capSkillLv * offCfg.SKILL_CAP_STEP_SECONDS)
	)
	local eff = math.min(
		offCfg.MAX_EFFICIENCY,
		offCfg.BASE_EFFICIENCY + (effSkillLv * offCfg.SKILL_EFFICIENCY_STEP)
	)
	return capSec, eff
end

function EconomyLedgerService.ComputeOfflineProduction(
	record: any,
	now: number,
	deps: { EconomyConfigV05: any, ProgressionResolver: any, ProgressionConfigV05: any },
	context: {
		verifiedGamePasses: { [string]: boolean }?,
		gamePassEconomyMult: number?,
		onOfflineConstructionHook: ((any, number) -> any)?,
	}?,
	modifierHook: ((any, string, number) -> number)?
): {
	elapsedSeconds: number,
	capSeconds: number,
	efficiency: number,
	foodThresholdSeconds: number,
	accepted: { [string]: number },
	overflowLost: { [string]: number },
	excludedSources: { string },
	appliedGamePassMult: number,
	constructionHookResult: any?,
}
	local cfg = deps.EconomyConfigV05
	local ctx = context or {}
	local capSec, eff = EconomyLedgerService.GetOfflineCapAndEfficiency(record, cfg)
	local zeroAccepted = { Wood = 0, Stone = 0, Food = 0, Gold = 0, Iron = 0 }
	local zeroOverflow = { Wood = 0, Stone = 0, Food = 0, Gold = 0, Iron = 0 }

	if type(record) ~= "table" or type(record.kingdom) ~= "table" or not isNonNegNum(now) then
		return {
			elapsedSeconds = 0,
			capSeconds = capSec,
			efficiency = eff,
			foodThresholdSeconds = 0,
			accepted = zeroAccepted,
			overflowLost = zeroOverflow,
			excludedSources = {},
			appliedGamePassMult = 1.0,
			constructionHookResult = nil,
		}
	end

	local lastAt = tonumber(record.kingdom.lastAccountedAt) or 0
	if lastAt <= 0 or now <= lastAt then
		return {
			elapsedSeconds = 0,
			capSeconds = capSec,
			efficiency = eff,
			foodThresholdSeconds = 0,
			accepted = zeroAccepted,
			overflowLost = zeroOverflow,
			excludedSources = {},
			appliedGamePassMult = 1.0,
			constructionHookResult = nil,
		}
	end

	local elapsed = math.min(math.max(now - lastAt, 0), capSec)
	if elapsed < (cfg.OFFLINE.MIN_ACCOUNTABLE_SECONDS or 1) then
		return {
			elapsedSeconds = 0,
			capSeconds = capSec,
			efficiency = eff,
			foodThresholdSeconds = 0,
			accepted = zeroAccepted,
			overflowLost = zeroOverflow,
			excludedSources = {},
			appliedGamePassMult = 1.0,
			constructionHookResult = nil,
		}
	end

	local snap = if type(record.kingdom.offlineSnapshot) == "table" then record.kingdom.offlineSnapshot else {}
	-- Strictly read ONLY village rates; explicitly ignore externalCampRates, timedPotionBonus, kingAuraBonus, citadelBonus!
	local villageRates = if type(snap.villageRatesPerMin) == "table" then snap.villageRatesPerMin else {}
	local excludedSources = {}
	if type(snap.externalCampRatesPerMin) == "table" and next(snap.externalCampRatesPerMin) ~= nil then
		table.insert(excludedSources, "ExternalCamp")
	end
	if type(record.kingdom.activeBuffs) == "table" and #record.kingdom.activeBuffs > 0 then
		table.insert(excludedSources, "TimedPotion")
	end
	if snap.kingAuraMult ~= nil and snap.kingAuraMult ~= 1 then
		table.insert(excludedSources, "KingPositionalAura")
	end
	if snap.citadelBonusMult ~= nil and snap.citadelBonusMult ~= 1 then
		table.insert(excludedSources, "AncientCitadel")
	end

	-- Verified Economic Game Pass ONLY (R10-06; never trusts unverified client flags!)
	local gpMult = 1.0
	if type(ctx.verifiedGamePasses) == "table" and ctx.verifiedGamePasses.EconomicProductionPass == true then
		if isFiniteNumber(ctx.gamePassEconomyMult) and ctx.gamePassEconomyMult >= 1.0 and ctx.gamePassEconomyMult <= 2.5 then
			gpMult = ctx.gamePassEconomyMult
		else
			gpMult = 1.5
		end
	end

	-- Shared Food Penalty with U06 PiecewiseDeterministicSegment policy:
	-- Food itself is ALWAYS exempt (1.00x).
	-- If starting Food == 0: non-Food runs at 0.75x until Food reaches >= 1 (tFoodPositive), then 1.00x for the rest.
	local startFood = EconomyLedgerService.GetBalance(record, "Food")
	local foodRatePerMin = if isNonNegNum(villageRates.Food) then villageRates.Food else 0
	local effectiveFoodPerSec = (foodRatePerMin / 60) * eff * gpMult
	local tFoodPositive = 0
	if startFood <= 0 then
		if effectiveFoodPerSec > 0 then
			tFoodPositive = math.min(elapsed, math.ceil(1 / effectiveFoodPerSec))
		else
			tFoodPositive = elapsed -- stays at 0 Food for entire offline duration
		end
	end

	local accepted: { [string]: number } = {}
	local overflowLost: { [string]: number } = {}

	for _, resId in ipairs(NORMAL_RESOURCES) do
		local okAcc = EconomyLedgerService.CanAccessResource(record, resId, deps)
		local baseRatePerMin = if okAcc and isNonNegNum(villageRates[resId]) then villageRates[resId] else 0
		if baseRatePerMin > 0 then
			local perSec = (baseRatePerMin / 60) * eff * gpMult
			local rawGain = 0
			if resId == "Food" then
				rawGain = math.floor(perSec * elapsed)
			else
				local lowSpeed = EconomyLedgerService.EvaluateFoodWorkSpeed(0, resId, cfg, false)
				local normalSpeed = EconomyLedgerService.EvaluateFoodWorkSpeed(1, resId, cfg, false)
				local gainStarving = perSec * tFoodPositive * lowSpeed
				local gainNormal = perSec * (elapsed - tFoodPositive) * normalSpeed
				rawGain = math.floor(gainStarving + gainNormal)
			end
			local curBal = EconomyLedgerService.GetBalance(record, resId)
			local cap = EconomyLedgerService.GetCapacity(record, resId, deps, modifierHook)
			local freeSpace = math.max(0, cap - curBal)
			local acc = math.min(rawGain, freeSpace)
			accepted[resId] = acc
			overflowLost[resId] = math.max(0, rawGain - acc)
		else
			accepted[resId] = 0
			overflowLost[resId] = 0
		end
	end

	-- R6 Task F Critical Fix: Pass isolated deepCopy(record) to onOfflineConstructionHook!
	-- NEVER swallow hook errors and NEVER allow partial mutation of caller's record!
	local hookRes: any = nil
	if type(ctx.onOfflineConstructionHook) == "function" then
		local isolatedCopy = deepCopy(record)
		local okHook, resHook = pcall(ctx.onOfflineConstructionHook, isolatedCopy, elapsed, now)
		if not okHook then
			return {
				ok = false,
				error = "OfflineConstructionHookFailed: " .. tostring(resHook),
				elapsedSeconds = 0,
				capSeconds = capSec,
				efficiency = eff,
				foodThresholdSeconds = 0,
				accepted = zeroAccepted,
				overflowLost = zeroOverflow,
				excludedSources = excludedSources,
				appliedGamePassMult = gpMult,
				constructionHookResult = nil,
			}
		end
		if type(resHook) == "table" and resHook.ok == false then
			return {
				ok = false,
				error = "OfflineConstructionHookRejected: " .. tostring(resHook.error or "UnknownHookError"),
				elapsedSeconds = 0,
				capSeconds = capSec,
				efficiency = eff,
				foodThresholdSeconds = 0,
				accepted = zeroAccepted,
				overflowLost = zeroOverflow,
				excludedSources = excludedSources,
				appliedGamePassMult = gpMult,
				constructionHookResult = nil,
			}
		end
		hookRes = resHook
	end

	return {
		ok = true,
		error = nil,
		elapsedSeconds = elapsed,
		capSeconds = capSec,
		efficiency = eff,
		foodThresholdSeconds = tFoodPositive,
		accepted = accepted,
		overflowLost = overflowLost,
		excludedSources = excludedSources,
		appliedGamePassMult = gpMult,
		constructionHookResult = hookRes,
	}
end

-- Atomic offline production commit: updates gains + lastAccountedAt in ONE fenced UpdateAsync.
-- Guarantees the SAME offline period can NEVER be rewarded twice on rejoin or retry!
function EconomyLedgerService.CommitOfflineProduction(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		context: { [string]: any }?,
	},
	deps: { EconomyConfigV05: any, ProgressionResolver: any, ProgressionConfigV05: any },
	coordinator: any?,
	modifierHook: ((any, string, number) -> number)?
): any
	local okReq, reqErr = validateFenceRequest(req)
	if not okReq then
		return { status = "DefinitiveFailure", reason = reqErr }
	end

	local function execute(): any
		local key = getPlayerKey(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local dupRec: any = nil
		local calcResult: any = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				dupRec = nil
				calcResult = nil
				local okSess, sessErr = validateSessionOwnership(oldData, req)
				if not okSess then
					abortReason = sessErr
					return nil
				end
				local rec = deepCopy(oldData)
				local op = rec.operations

				local foundLedger, existing = findReceiptAcrossLedgers(op, req.operationId)
				if existing ~= nil then
					if foundLedger == "rewardReceipts" and existing.kind == "OfflineProduction" then
						isDup = true
						dupRec = rec
						return nil
					end
					abortReason = "OperationIdLedgerCollision: offline operationId başka işlemle çakışıyor"
					return nil
				end

				local okRevGen, rgErr = validateRevisionAndGeneration(oldData, req)
				if not okRevGen then
					abortReason = rgErr
					return nil
				end

				local lastAt = tonumber(rec.kingdom.lastAccountedAt) or 0
				if lastAt > 0 and req.now <= lastAt then
					-- Period already accounted for -> idempotent zero-gain no-op
					isDup = true
					dupRec = rec
					return nil
				end

				local calc = EconomyLedgerService.ComputeOfflineProduction(rec, req.now, deps, req.context, modifierHook)
				-- R6 Task F Critical Fix: If offline calculation or construction hook failed, abort WITHOUT advancing lastAccountedAt!
				if calc.ok == false then
					abortReason = tostring(calc.error or "OfflineCalculationFailed")
					return nil
				end

				-- Apply validated offline construction state atomically inside the SAME UpdateAsync commit!
				if type(calc.constructionHookResult) == "table"
					and calc.constructionHookResult.ok == true
					and type(calc.constructionHookResult.nextRecord) == "table"
					and type(calc.constructionHookResult.nextRecord.kingdom) == "table"
				then
					local nextK = calc.constructionHookResult.nextRecord.kingdom
					rec.kingdom.buildings = deepCopy(nextK.buildings)
					rec.kingdom.keepLevel = nextK.keepLevel
					rec.kingdom.constructionJobs = deepCopy(nextK.constructionJobs)
					rec.kingdom.workers = deepCopy(nextK.workers)
				end

				for _, resId in ipairs(NORMAL_RESOURCES) do
					local addAmt = calc.accepted[resId] or 0
					if addAmt > 0 then
						rec.kingdom.resources[resId] = EconomyLedgerService.GetBalance(rec, resId) + addAmt
					end
				end

				-- Advance lastAccountedAt atomically; activeBuffs.remainingOnlineSeconds is NEVER decremented!
				rec.kingdom.lastAccountedAt = req.now
				op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
				op.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "OfflineProduction",
					status = "Committed",
					source = "EconomyLedgerService",
					fingerprint = buildFingerprint("OfflineProduction", { from = lastAt, to = req.now }),
					committedAt = req.now,
					revision = op.saveRevision,
				}
				calcResult = calc
				return rec
			end)
		end)

		if isDup then
			return {
				status = "Committed",
				isDuplicate = true,
				offlineResult = {
					elapsedSeconds = 0,
					accepted = { Wood = 0, Stone = 0, Food = 0, Gold = 0, Iron = 0 },
					overflowLost = { Wood = 0, Stone = 0, Food = 0, Gold = 0, Iron = 0 },
				},
				newRevision = dupRec and dupRec.operations.saveRevision or req.expectedRevision,
				authoritativeRecord = dupRec,
			}
		end
		if abortReason ~= nil then
			return { status = "DefinitiveFailure", reason = abortReason }
		end
		if not ok or type(updated) ~= "table" then
			if coordinator then
				coordinator:SetUnknownState(req.userId, req.operationId, "DurableReward", tostring(updated))
			end
			return { status = "Unknown", reason = tostring(updated) }
		end
		return {
			status = "Committed",
			isDuplicate = false,
			offlineResult = calcResult,
			newRevision = updated.operations.saveRevision,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "DurableReward", req.operationId, execute)
	end
	return execute()
end

-- ============================================================================
-- Task I: Minimum Server-Authoritative Economy HUD Snapshot
-- ============================================================================

function EconomyLedgerService.BuildEconomyHudSnapshot(
	record: any,
	context: {
		ratesPerMin: { [string]: number }?,
		lastOverflowLost: { [string]: number }?,
		lastOfflineResult: any?,
	}?,
	deps: { EconomyConfigV05: any, ProgressionResolver: any, ProgressionConfigV05: any },
	modifierHook: ((any, string, number) -> number)?
): { [string]: any }
	local ctx = context or {}
	local rates = ctx.ratesPerMin or {}
	local overflows = ctx.lastOverflowLost or {}
	local resourcesList = {}

	for _, resId in ipairs(ALL_RESOURCES) do
		local bal = EconomyLedgerService.GetBalance(record, resId)
		local cap = EconomyLedgerService.GetCapacity(record, resId, deps, modifierHook)
		local acc = EconomyLedgerService.CanAccessResource(record, resId, deps)
		local fillRatio = if cap > 0 then math.min(1, bal / cap) else 0
		table.insert(resourcesList, {
			resourceId = resId,
			isPermanent = (resId == "Shard"),
			balance = bal,
			capacity = cap,
			fillRatio = fillRatio,
			isFull = cap > 0 and bal >= cap,
			ratePerMin = if resId == "Shard" then 0 else (tonumber(rates[resId]) or 0),
			lastOverflowLost = tonumber(overflows[resId]) or 0,
			accessible = acc,
		})
	end

	local pr = if type(record) == "table" and type(record.kingdom) == "table" and type(record.kingdom.pendingRewards) == "table"
		then record.kingdom.pendingRewards
		else { normal = {}, paid = {} }
	local normalQuotaUsed = 0
	local migCount = 0
	if type(pr.normal) == "table" then
		for _, entry in ipairs(pr.normal) do
			if type(entry) == "table" then
				if entry.category == "ProtectedMigrationCompensation" then
					migCount += 1
				else
					normalQuotaUsed += 1
				end
			end
		end
	end

	return {
		configVersion = deps.EconomyConfigV05.CONFIG_VERSION,
		provisionalBalance = deps.EconomyConfigV05.PROVISIONAL_UNAPPROVED == true,
		resources = resourcesList,
		pendingRewards = {
			normalQuotaUsed = normalQuotaUsed,
			normalQuotaCap = 50,
			migrationCompCount = migCount,
			paidCount = if type(pr.paid) == "table" then #pr.paid else 0,
			supportsPartialClaim = true,
		},
		foodStatus = EconomyLedgerService.EvaluateFoodStatus(record, deps.EconomyConfigV05),
		offlineSummary = ctx.lastOfflineResult,
	}
end

return EconomyLedgerService
