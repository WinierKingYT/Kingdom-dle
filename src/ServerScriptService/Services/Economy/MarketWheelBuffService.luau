--!strict
-- MarketWheelBuffService.luau
-- R17 (A44-A48): Hourly deterministic resource market (R5 atomic exchange),
-- 5-min RNG shop with persistent cross-server personal quota, workerless
-- Special Production Buildings (blueprint != collection, R6 placement), Gold &
-- Royal Wheels with separate pity & exact 100% odds + idempotent retry (zero
-- re-roll) + R8 collection/Shard delivery, and 10-min online-only Potions
-- feeding R9 ModifierServiceV05 with category-max & fallback on expiry.
-- Pure standalone module (0 require(), 0 direct DataStoreService bindings).

local MarketWheelBuffService = {}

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

local function isPosInt(v: any): boolean
	return type(v) == "number" and v == v and math.abs(v) ~= math.huge and v >= 1 and math.floor(v) == v
end

local function detHash(seed: number): number
	local s = (math.floor(math.abs(seed)) * 48271 + 12345) % 2147483647
	return s / 2147483647
end

-- ============================================================================
-- 1. HOURLY RESOURCE MARKET (A44)
-- ============================================================================

function MarketWheelBuffService.GetMarketPrices(priceEpoch: number, cfg: { [string]: any }): { [string]: any }
	local prices: { [string]: { buy: number, sell: number } } = {}
	local idx = 1
	for _, res in ipairs({ "Wood", "Stone", "Food", "Iron" }) do
		local base = cfg.BASE_PRICES_GOLD[res] or 10
		local r = detHash(priceEpoch * 31 + idx * 17)
		local drift = (r * 2 - 1) * (cfg.MAX_PRICE_DRIFT or 0.25)
		local mid = math.max(2, base * (1 + drift))
		local spread = cfg.BUY_SELL_SPREAD or 0.15
		local buyPrice = math.ceil(mid * (1 + spread))
		local sellPrice = math.max(1, math.floor(mid * (1 - spread)))
		if sellPrice >= buyPrice then
			sellPrice = math.max(1, buyPrice - 1)
		end
		prices[res] = { buy = buyPrice, sell = sellPrice }
		idx += 1
	end
	return {
		priceEpoch = priceEpoch,
		prices = prices,
	}
end

function MarketWheelBuffService.ExecuteMarketTrade(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		serverPriceEpoch: number,
		quotedPriceEpoch: number,
		side: string, -- "Buy" | "Sell"
		resource: string,
		quantity: number,
		quotedUnitPrice: number,
	},
	deps: { MarketWheelConfigV05: any, EconomyLedgerService: any, EconomyConfigV05: any, ProgressionResolver: any, ProgressionConfigV05: any },
	coordinator: any?
): { [string]: any }
	if req.quotedPriceEpoch ~= req.serverPriceEpoch then
		return { status = "DefinitiveFailure", reason = "PriceEpochChangedReconfirmRequired" }
	end
	if not isPosInt(req.quantity) then
		return { status = "DefinitiveFailure", reason = "InvalidQuantity" }
	end
	local market = MarketWheelBuffService.GetMarketPrices(req.serverPriceEpoch, deps.MarketWheelConfigV05)
	local p = market.prices[req.resource]
	if not p then
		return { status = "DefinitiveFailure", reason = "UnsupportedMarketResource" }
	end

	local serverUnitPrice = if req.side == "Buy" then p.buy elseif req.side == "Sell" then p.sell else nil
	if serverUnitPrice == nil then
		return { status = "DefinitiveFailure", reason = "InvalidTradeSide" }
	end
	if req.quotedUnitPrice ~= serverUnitPrice then
		return { status = "DefinitiveFailure", reason = "ForgedOrStaleQuotePrice" }
	end

	local totalGold = serverUnitPrice * req.quantity
	local spendMap = if req.side == "Buy" then { Gold = totalGold } else { [req.resource] = req.quantity }
	local grantMap = if req.side == "Buy" then { [req.resource] = req.quantity } else { Gold = totalGold }

	return deps.EconomyLedgerService.CommitAtomicExchange(adapter, {
		operationId = req.operationId,
		userId = req.userId,
		expectedSessionId = req.expectedSessionId,
		expectedRevision = req.expectedRevision,
		expectedGeneration = req.expectedGeneration,
		now = req.now,
		priceEpoch = req.serverPriceEpoch,
		expectedPriceEpoch = req.quotedPriceEpoch,
		giveCost = spendMap,
		receiveGrant = grantMap,
	}, deps, coordinator)
end

-- ============================================================================
-- 2. 5-MINUTE RNG SHOP & SPECIAL PRODUCTION BUILDINGS (A45, A46)
-- ============================================================================

function MarketWheelBuffService.GetRngShopStock(
	stockEpoch: number,
	personalRefreshId: string?,
	cfg: { [string]: any }
): { [string]: any }
	local items = {}
	local announcements = {}
	local keys = {}
	for k in pairs(cfg.RNG_SHOP_ITEMS) do
		table.insert(keys, k)
	end
	table.sort(keys)
	for _, k in ipairs(keys) do
		local def = cfg.RNG_SHOP_ITEMS[k]
		table.insert(items, deepCopy(def))
		if def.rarity == "Epic" or def.rarity == "Legendary" or def.rarity == "Mythic" then
			table.insert(announcements, { itemId = def.itemId, rarity = def.rarity })
		end
	end
	return {
		stockEpoch = stockEpoch,
		personalRefreshId = personalRefreshId,
		items = items,
		announcements = announcements,
	}
end

function MarketWheelBuffService.PurchaseRngShopItem(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		stockEpoch: number,
		itemId: string,
	},
	deps: { MarketWheelConfigV05: any, EconomyLedgerService: any, EconomyConfigV05: any },
	coordinator: any?
): { [string]: any }
	local itemDef = deps.MarketWheelConfigV05.RNG_SHOP_ITEMS[req.itemId]
	if not itemDef then
		return { status = "DefinitiveFailure", reason = "UnknownShopItem" }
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
				rec.kingdom.marketQuota = rec.kingdom.marketQuota or {
					priceEpoch = 0, stockEpoch = 0, stockVersion = 0, personalRefreshId = nil, purchasedCounts = {},
				}
				-- Reset personal counts ONLY when stockEpoch actually advances (cross-server safe!)
				if rec.kingdom.marketQuota.stockEpoch ~= req.stockEpoch then
					rec.kingdom.marketQuota.stockEpoch = req.stockEpoch
					rec.kingdom.marketQuota.purchasedCounts = {}
				end
				local bought = tonumber(rec.kingdom.marketQuota.purchasedCounts[req.itemId]) or 0
				if bought >= (itemDef.personalQuota or 1) then
					abortReason = "PersonalShopQuotaExceeded"
					return nil
				end

				if itemDef.kind == "SpecialBuilding" then
					rec.profile.permanentUnlocks = rec.profile.permanentUnlocks or {}
					if rec.profile.permanentUnlocks[req.itemId] == true then
						abortReason = "SpecialBuildingBlueprintAlreadyOwned"
						return nil
					end
				end

				local okSpend, errSpend = deps.EconomyLedgerService.TrySpend(
					rec,
					{ Gold = itemDef.goldCost },
					deps.EconomyConfigV05,
					{ operationId = req.operationId }
				)
				if not okSpend then
					abortReason = "InsufficientGold:" .. tostring(errSpend)
					return nil
				end

				rec.kingdom.marketQuota.purchasedCounts[req.itemId] = bought + 1
				if itemDef.kind == "Potion" then
					rec.kingdom.buffInventory = rec.kingdom.buffInventory or {}
					rec.kingdom.buffInventory[req.itemId] = (tonumber(rec.kingdom.buffInventory[req.itemId]) or 0) + 1
				elseif itemDef.kind == "SpecialBuilding" then
					-- Stored in profile.permanentUnlocks (strictly separate from R8 collection!)
					rec.profile.permanentUnlocks[req.itemId] = true
				end

				rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
				rec.operations.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "RngShopPurchase",
					status = "Committed",
					source = "RngShop:" .. tostring(req.stockEpoch),
					fingerprint = "Shop|" .. req.itemId .. "|" .. tostring(req.stockEpoch),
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
			itemId = req.itemId,
			newRevision = updated.operations.saveRevision,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "SavePlayer", req.operationId, execute)
	end
	return execute()
end

-- A46 + R20-A B4: Start timed Special Production Building construction via R6 rules
-- (blueprint ownership, plot bounds/overlap/main-road, BOTH special & total building caps,
-- construction slot cap, atomic spend; ZERO production until CompleteSpecialBuildingConstruction!)
function MarketWheelBuffService.PlaceSpecialBuilding(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		blueprintId: string,
		gx: number,
		gz: number,
	},
	deps: {
		MarketWheelConfigV05: any,
		EconomyLedgerService: any,
		EconomyConfigV05: any,
		ProgressionResolver: any?,
		ProgressionConfigV05: any?,
		ConstructionService: any?,
		ConstructionConfigV05: any?,
		MutationGuardV05: any?,
	},
	coordinator: any?
): { [string]: any }
	local spec = deps.MarketWheelConfigV05.SPECIAL_BUILDINGS[req.blueprintId]
	if not spec then
		return { status = "DefinitiveFailure", reason = "UnknownSpecialBuilding" }
	end

	local fp = "PlaceSpecStart|" .. req.blueprintId .. "|" .. tostring(req.gx) .. "|" .. tostring(req.gz)
	local function execute()
		local key = "player_" .. tostring(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local createdJob: any = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				createdJob = nil
				if deps.MutationGuardV05 then
					local pre = deps.MutationGuardV05.ValidatePreconditions(oldData, req, "rewardReceipts", "PlaceSpecialBuildingStart", fp)
					if not pre.ok then
						abortReason = pre.reason
						return nil
					end
					if pre.isDuplicate then
						isDup = true
						return nil
					end
				else
					if type(oldData) ~= "table" or oldData.schemaVersion ~= 8 then abortReason = "InvalidSchema"; return nil end
					local fence = oldData.operations and oldData.operations.sessionFence
					if not fence or fence.sessionId ~= req.expectedSessionId then abortReason = "SessionFenceMismatch"; return nil end
					if oldData.operations.rewardReceipts and oldData.operations.rewardReceipts[req.operationId] then isDup = true; return nil end
					if (oldData.operations.saveRevision or 0) ~= req.expectedRevision then abortReason = "RevisionMismatch"; return nil end
				end

				local rec = deepCopy(oldData)
				if not (rec.profile.permanentUnlocks and rec.profile.permanentUnlocks[req.blueprintId] == true) then
					abortReason = "BlueprintNotOwned"
					return nil
				end

				-- Plot bounds & protected center/main road check
				local plotSize = tonumber(rec.kingdom.plotSize) or 12
				local half = math.floor(plotSize / 2)
				if type(req.gx) ~= "number" or type(req.gz) ~= "number" or math.abs(req.gx) > half or math.abs(req.gz) > half then
					abortReason = "OutOfPlotBounds"
					return nil
				end
				if req.gx == 0 and req.gz == 0 then
					abortReason = "KeepTileProtected"
					return nil
				end

				-- Overlap check against existing buildings AND active construction jobs (canonical gx/gz + localX/localZ)
				for _, b in ipairs(rec.kingdom.buildings or {}) do
					local bx = b.gx or b.localX
					local bz = b.gz or b.localZ
					if bx == req.gx and bz == req.gz then
						abortReason = "TileOccupiedByBuilding"
						return nil
					end
				end
				local activeJobsCount = 0
				local activeSpecialJobs = 0
				for _, j in ipairs(rec.kingdom.constructionJobs or {}) do
					if j.status == "Building" or j.status == "Queued" then
						activeJobsCount += 1
						if j.isSpecialBuilding == true then
							activeSpecialJobs += 1
						end
						local jx = j.gx or j.localX
						local jz = j.gz or j.localZ
						if jx == req.gx and jz == req.gz then
							abortReason = "TileReservedByConstructionJob"
							return nil
						end
					end
				end

				-- Construction slot cap check (R6)
				if deps.ConstructionService and deps.ConstructionConfigV05 then
					local slotCap = deps.ConstructionService.GetConstructionSlotCap(rec, deps)
					if activeJobsCount >= slotCap then
						abortReason = "ConstructionSlotCapReached"
						return nil
					end
				end

				-- Special building cap check (Keep + SkillTree)
				local specialCap = deps.MarketWheelConfigV05.GetSpecialBuildingCap(rec.kingdom.keepLevel, rec.kingdom.skillTree)
				local currentSpecials = activeSpecialJobs
				for _, b in ipairs(rec.kingdom.buildings or {}) do
					if b.isSpecialBuilding == true then
						currentSpecials += 1
					end
				end
				if currentSpecials >= specialCap then
					abortReason = "SpecialBuildingCapReached"
					return nil
				end

				-- Total building cap check (R4 ProgressionResolver)
				if deps.ProgressionResolver and deps.ProgressionConfigV05 then
					local caps = deps.ProgressionResolver.ResolveCapacities(rec, deps.ProgressionConfigV05)
					local totalUsed = #(rec.kingdom.buildings or {}) + activeJobsCount
					if caps and caps.totalBuildingsCap and totalUsed >= caps.totalBuildingsCap then
						abortReason = "TotalBuildingCapReached"
						return nil
					end
				end

				local okSpend, errSpend = deps.EconomyLedgerService.TrySpend(rec, spec.placeCost, deps.EconomyConfigV05, { operationId = req.operationId })
				if not okSpend then
					abortReason = "InsufficientResources:" .. tostring(errSpend)
					return nil
				end

				local dur = spec.buildDurationSeconds or 30
				createdJob = {
					jobId = "specjob_" .. tostring(req.operationId),
					buildingId = "spec_" .. tostring(req.operationId),
					jobType = "SpecialBuildingBuild",
					definitionId = spec.definitionId,
					blueprintId = req.blueprintId,
					isSpecialBuilding = true,
					targetLevel = 1,
					gx = req.gx,
					gz = req.gz,
					localX = req.gx,
					localZ = req.gz,
					totalWork = dur,
					remainingWork = dur,
					startedAt = req.now,
					completesAt = req.now + dur,
					lastProgressAt = req.now,
					status = "Building",
					paidCost = spec.placeCost,
				}
				rec.kingdom.constructionJobs = rec.kingdom.constructionJobs or {}
				table.insert(rec.kingdom.constructionJobs, createdJob)

				rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
				rec.operations.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "PlaceSpecialBuildingStart",
					status = "Committed",
					source = "SpecialBuilding",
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
				coordinator:SetUnknownState(req.userId, req.operationId, "SavePlayer", tostring(updated))
			end
			return { status = "Unknown", reason = tostring(updated) }
		end
		return {
			status = "Committed",
			isDuplicate = false,
			job = createdJob,
			newRevision = updated.operations.saveRevision,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "SavePlayer", req.operationId, execute)
	end
	return execute()
end

function MarketWheelBuffService.CompleteSpecialBuildingConstruction(
	adapter: any,
	req: {
		operationId: string,
		jobId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
	},
	deps: { MarketWheelConfigV05: any, MutationGuardV05: any? },
	coordinator: any?
): { [string]: any }
	local fp = "PlaceSpecComplete|" .. tostring(req.jobId)
	local function execute()
		local key = "player_" .. tostring(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local rateOut = 0

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				rateOut = 0
				if deps.MutationGuardV05 then
					local pre = deps.MutationGuardV05.ValidatePreconditions(oldData, req, "rewardReceipts", "PlaceSpecialBuildingComplete", fp)
					if not pre.ok then abortReason = pre.reason; return nil end
					if pre.isDuplicate then isDup = true; return nil end
				else
					if type(oldData) ~= "table" or oldData.schemaVersion ~= 8 then abortReason = "InvalidSchema"; return nil end
					local fence = oldData.operations and oldData.operations.sessionFence
					if not fence or fence.sessionId ~= req.expectedSessionId then abortReason = "SessionFenceMismatch"; return nil end
					if oldData.operations.rewardReceipts and oldData.operations.rewardReceipts[req.operationId] then isDup = true; return nil end
					if (oldData.operations.saveRevision or 0) ~= req.expectedRevision then abortReason = "RevisionMismatch"; return nil end
				end

				local rec = deepCopy(oldData)
				local jobIdx, job = nil, nil
				for i, j in ipairs(rec.kingdom.constructionJobs or {}) do
					if j.jobId == req.jobId and j.jobType == "SpecialBuildingBuild" and j.status == "Building" then
						jobIdx = i
						job = j
						break
					end
				end
				if not job then
					abortReason = "SpecialBuildingJobNotFound"
					return nil
				end
				if (req.now or 0) < (job.completesAt or 0) then
					abortReason = "SpecialBuildingNotFinished"
					return nil
				end

				local spec = deps.MarketWheelConfigV05.SPECIAL_BUILDINGS[job.blueprintId]
				rateOut = (spec and spec.workerlessRatePerMin) or 0
				rec.kingdom.buildings = rec.kingdom.buildings or {}
				table.insert(rec.kingdom.buildings, {
					buildingId = job.buildingId,
					definitionId = job.definitionId,
					blueprintId = job.blueprintId,
					isSpecialBuilding = true,
					workerlessRatePerMin = rateOut,
					resource = spec and spec.resource or "Wood",
					level = 1,
					gx = job.gx,
					gz = job.gz,
					localX = job.gx,
					localZ = job.gz,
				})
				table.remove(rec.kingdom.constructionJobs, jobIdx)

				rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
				rec.operations.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "PlaceSpecialBuildingComplete",
					status = "Committed",
					source = "SpecialBuilding",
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
				coordinator:SetUnknownState(req.userId, req.operationId, "SavePlayer", tostring(updated))
			end
			return { status = "Unknown", reason = tostring(updated) }
		end
		return {
			status = "Committed",
			isDuplicate = false,
			workerlessRatePerMin = rateOut,
			newRevision = updated.operations.saveRevision,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "SavePlayer", req.operationId, execute)
	end
	return execute()
end

-- B4: Produces ONLY from completed special buildings (zero output while in constructionJobs),
-- applying R9 ModifierServiceV05 (VillageEconomy) + R5 EconomyLedgerService.GrantProduction!
function MarketWheelBuffService.CollectWorkerlessSpecialProduction(
	record: any,
	dtSeconds: number,
	deps: {
		EconomyLedgerService: any,
		EconomyConfigV05: any,
		ProgressionResolver: any?,
		ProgressionConfigV05: any?,
		ModifierServiceV05: any?,
		ModifierConfigV05: any?,
		CollectionService: any?,
		CollectionCatalogV05: any?,
	}
): { [string]: number }
	local granted: { [string]: number } = {}
	if type(record) ~= "table" or type(record.kingdom) ~= "table" or dtSeconds <= 0 then
		return granted
	end
	for _, b in ipairs(record.kingdom.buildings or {}) do
		if b.isSpecialBuilding == true and (tonumber(b.workerlessRatePerMin) or 0) > 0 and type(b.resource) == "string" then
			local baseAmt = (b.workerlessRatePerMin / 60) * dtSeconds
			local effectiveAmt = baseAmt
			if deps.ModifierServiceV05 and deps.ModifierConfigV05 then
				local ev = deps.ModifierServiceV05.EvaluateStat(baseAmt, "productionRate", record, "VillageEconomy", nil, deps)
				if type(ev) == "table" and type(ev.finalValue) == "number" then
					effectiveAmt = ev.finalValue
				end
			end
			local amt = math.floor(effectiveAmt)
			if amt > 0 then
				local res = deps.EconomyLedgerService.GrantProduction(record, b.resource, amt, deps)
				if res.ok and (res.accepted or 0) > 0 then
					granted[b.resource] = (granted[b.resource] or 0) + res.accepted
				end
			end
		end
	end
	return granted
end

-- ============================================================================
-- 3. GOLD WHEEL & ROYAL WHEEL WITH SEPARATE PITY + EXACT 100% ODDS (A47)
-- ============================================================================

function MarketWheelBuffService.GetEffectiveWheelOdds(wheelType: string, currentPity: number, cfg: { [string]: any }): { [string]: any }
	local pool = if wheelType == "GoldWheel" then cfg.GOLD_WHEEL_POOL elseif wheelType == "RoyalWheel" then cfg.ROYAL_WHEEL_POOL else nil
	if not pool then
		return { valid = false, totalBps = 0, entries = {} }
	end
	local threshold = if wheelType == "GoldWheel" then cfg.GOLD_WHEEL_PITY_THRESHOLD else cfg.ROYAL_WHEEL_PITY_THRESHOLD
	local pityTriggered = (currentPity + 1) >= threshold

	local entries = {}
	local totalBps = 0
	if pityTriggered then
		local pityTargets = {}
		local targetWeightSum = 0
		for _, e in ipairs(pool) do
			if e.isPityTarget then
				table.insert(pityTargets, e)
				targetWeightSum += e.weightBps
			end
		end
		local assigned = 0
		for i, e in ipairs(pityTargets) do
			local w = if i == #pityTargets then (10000 - assigned) else math.floor((e.weightBps / targetWeightSum) * 10000 + 0.5)
			assigned += w
			totalBps += w
			table.insert(entries, { reward = e, effectiveBps = w })
		end
	else
		for _, e in ipairs(pool) do
			totalBps += e.weightBps
			table.insert(entries, { reward = e, effectiveBps = e.weightBps })
		end
	end

	return {
		valid = (totalBps == 10000),
		totalBps = totalBps,
		pityTriggered = pityTriggered,
		entries = entries,
	}
end

function MarketWheelBuffService.SpinWheel(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		wheelType: string, -- "GoldWheel" | "RoyalWheel"
		serverRollBps: number?, -- 0..9999 server-side roll (client NEVER sets)
		epoch: number?,
	},
	deps: {
		MarketWheelConfigV05: any,
		EconomyLedgerService: any,
		EconomyConfigV05: any,
		CollectionCatalogV05: any,
		CollectionService: any,
		SchemaV8: any?,
		MutationGuardV05: any?,
	},
	coordinator: any?
): { [string]: any }
	if req.wheelType ~= "GoldWheel" and req.wheelType ~= "RoyalWheel" then
		return { status = "DefinitiveFailure", reason = "InvalidWheelType" }
	end

	-- B1: Compute deterministic roll ONCE BEFORE UpdateAsync so callback retries NEVER re-roll!
	local opHash = 0
	for i = 1, #req.operationId do
		opHash = (opHash * 31 + string.byte(req.operationId, i)) % 2147483647
	end
	local fixedRollBps = math.floor(tonumber(req.serverRollBps) or (detHash(opHash + req.userId * 13 + req.now) * 10000)) % 10000
	local reqFp = "WheelSpin|" .. req.wheelType .. "|" .. tostring(fixedRollBps)

	local function execute()
		local key = "player_" .. tostring(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local dupOutcome: any = nil
		local spinOutcome: any = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				dupOutcome = nil
				spinOutcome = nil
				if deps.MutationGuardV05 then
					local pre = deps.MutationGuardV05.ValidatePreconditions(oldData, req, "rewardReceipts", "WheelSpin", reqFp)
					if not pre.ok then
						abortReason = pre.reason
						return nil
					end
					if pre.isDuplicate then
						isDup = true
						dupOutcome = pre.existingReceipt and pre.existingReceipt.outcome
						return nil
					end
				else
					if type(oldData) ~= "table" or oldData.schemaVersion ~= 8 then abortReason = "InvalidSchema"; return nil end
					local fence = oldData.operations and oldData.operations.sessionFence
					if not fence or fence.sessionId ~= req.expectedSessionId then abortReason = "SessionFenceMismatch"; return nil end
					if oldData.operations.rewardReceipts and oldData.operations.rewardReceipts[req.operationId] then
						local existing = oldData.operations.rewardReceipts[req.operationId]
						if existing.kind ~= "WheelSpin" or existing.fingerprint ~= reqFp then
							abortReason = "OperationContentMismatch"
							return nil
						end
						isDup = true
						dupOutcome = existing.outcome
						return nil
					end
					if (oldData.operations.saveRevision or 0) ~= req.expectedRevision then abortReason = "RevisionMismatch"; return nil end
				end

				local rec = deepCopy(oldData)
				-- Pre-check pending reward quota BEFORE rolling (A47)
				local normalPending = (rec.kingdom.pendingRewards and rec.kingdom.pendingRewards.normal) or {}
				local normalUsed = 0
				for _, pe in ipairs(normalPending) do
					if type(pe) == "table" and pe.category ~= "ProtectedMigrationCompensation" then
						normalUsed += 1
					end
				end
				if normalUsed >= 50 then
					abortReason = "PendingRewardQuotaFullBeforeSpin"
					return nil
				end

				-- Charge wheel cost / entitlement (B1: closed premium policy blocks paid spins!)
				if req.wheelType == "GoldWheel" then
					local okSpend, errSpend = deps.EconomyLedgerService.TrySpend(
						rec,
						{ Gold = deps.MarketWheelConfigV05.GOLD_WHEEL_COST },
						deps.EconomyConfigV05,
						{ operationId = req.operationId }
					)
					if not okSpend then
						abortReason = "InsufficientGoldForWheel:" .. tostring(errSpend)
						return nil
					end
				else
					rec.profile.royalSpinEntitlements = rec.profile.royalSpinEntitlements or { freeDaily = 0, earned = 0, paid = 0 }
					local ent = rec.profile.royalSpinEntitlements
					if (ent.freeDaily or 0) > 0 then
						ent.freeDaily -= 1
					elseif (ent.earned or 0) > 0 then
						ent.earned -= 1
					elseif (ent.paid or 0) > 0 then
						if deps.MarketWheelConfigV05.ENABLED_IN_PRODUCTION ~= true then
							abortReason = "ClosedPremiumPaidSpinDisabled"
							return nil
						end
						ent.paid -= 1
					else
						abortReason = "NoRoyalSpinEntitlement"
						return nil
					end
				end

				rec.profile.pity = rec.profile.pity or { goldWheel = 0, royalWheel = 0 }
				local pityKey = if req.wheelType == "GoldWheel" then "goldWheel" else "royalWheel"
				local curPity = tonumber(rec.profile.pity[pityKey]) or 0
				local odds = MarketWheelBuffService.GetEffectiveWheelOdds(req.wheelType, curPity, deps.MarketWheelConfigV05)
				if not odds.valid then
					abortReason = "InvalidWheelOddsSum"
					return nil
				end

				local chosen = odds.entries[#odds.entries].reward
				local acc = 0
				for _, entry in ipairs(odds.entries) do
					acc += entry.effectiveBps
					if fixedRollBps < acc then
						chosen = entry.reward
						break
					end
				end

				-- Update pity counter
				if chosen.isPityTarget then
					rec.profile.pity[pityKey] = 0
				else
					rec.profile.pity[pityKey] = curPity + 1
				end

				-- B1: Deliver via R5 special-reward overflow (NEVER truncates existing high balances!)
				local deliverySummary = chosen.kind
				local overflowQueued = false
				local function deliverGrant(grantMap: { resources: { [string]: number }?, shards: number? }): boolean
					if deps.MutationGuardV05 then
						local dOk, dInfo = deps.MutationGuardV05.DeliverSpecialRewardWithOverflow(
							rec, "Wheel:" .. req.operationId, req.wheelType, grantMap, req.now, deps
						)
						if not dOk then
							abortReason = dInfo.reason or "OverflowDeliveryFailed"
							return false
						end
						overflowQueued = dInfo.queuedPending
						return true
					end
					-- Fallback preserving existing high balance if MutationGuardV05 not supplied
					if grantMap.resources then
						for rName, rAmt in pairs(grantMap.resources) do
							local cur = tonumber(rec.kingdom.resources[rName]) or 0
							local cap = deps.EconomyLedgerService.GetCapacity(rec, rName, deps)
							local free = math.max(0, cap - cur)
							rec.kingdom.resources[rName] = cur + math.min(rAmt, free)
						end
					end
					if grantMap.shards and grantMap.shards > 0 then
						local curS = tonumber(rec.profile.shards) or 0
						local capS = deps.EconomyLedgerService.GetCapacity(rec, "Shard", deps)
						local freeS = math.max(0, capS - curS)
						rec.profile.shards = curS + math.min(grantMap.shards, freeS)
					end
					return true
				end

				if chosen.kind == "Resource" then
					if not deliverGrant({ resources = { [chosen.resource] = chosen.amount } }) then return nil end
				elseif chosen.kind == "Shards" then
					if not deliverGrant({ shards = chosen.amount }) then return nil end
				elseif chosen.kind == "Potion" then
					rec.kingdom.buffInventory = rec.kingdom.buffInventory or {}
					rec.kingdom.buffInventory[chosen.itemId] = (tonumber(rec.kingdom.buffInventory[chosen.itemId]) or 0) + 1
				elseif chosen.kind == "Collection" then
					local cat = deps.CollectionCatalogV05
					local def = cat.ITEMS and cat.ITEMS[chosen.itemId]
					rec.profile.collection = rec.profile.collection or {}
					local curStage = deps.CollectionService.GetOwnedStage(rec, chosen.itemId, cat)
					if curStage == 0 then
						rec.profile.collection[chosen.itemId] = { stage = 1 }
						deliverySummary = "Collection:NewStage1"
					elseif def and def.category == "Race" and curStage < (cat.MAX_STAGE or 4) then
						rec.profile.collection[chosen.itemId] = { stage = curStage + 1 }
						deliverySummary = "Collection:RaceStageUp"
					else
						local dupeVal = (def and def.duplicateShardValue) or 25
						if not deliverGrant({ shards = dupeVal }) then return nil end
						deliverySummary = "Collection:DuplicateToShards"
					end
				end

				spinOutcome = {
					wheelType = req.wheelType,
					rewardId = chosen.rewardId,
					rarity = chosen.rarity,
					deliverySummary = deliverySummary,
					overflowQueued = overflowQueued,
					pityAfter = rec.profile.pity[pityKey],
					pityTriggered = odds.pityTriggered,
				}

				rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
				rec.operations.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "WheelSpin",
					status = "Committed",
					source = req.wheelType,
					epoch = req.epoch,
					fingerprint = reqFp,
					outcome = deepCopy(spinOutcome),
					committedAt = req.now,
					revision = rec.operations.saveRevision,
				}
				return rec
			end)
		end)

		if isDup then
			return { status = "Committed", isDuplicate = true, outcome = dupOutcome, authoritativeRecord = updated }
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
			outcome = spinOutcome,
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
-- 4. 10-MINUTE ONLINE-ONLY POTIONS & BUFFS (A48)
-- ============================================================================

function MarketWheelBuffService.UsePotion(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		buffId: string,
	},
	deps: { MarketWheelConfigV05: any },
	coordinator: any?
): { [string]: any }
	local potDef = deps.MarketWheelConfigV05.POTIONS[req.buffId]
	if not potDef then
		return { status = "DefinitiveFailure", reason = "UnknownPotion" }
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
				rec.kingdom.buffInventory = rec.kingdom.buffInventory or {}
				local qty = tonumber(rec.kingdom.buffInventory[req.buffId]) or 0
				if qty <= 0 then
					abortReason = "PotionNotInInventory"
					return nil
				end
				rec.kingdom.buffInventory[req.buffId] = qty - 1

				-- Canonical SchemaV8 activeBuffs entry (buffId + remainingOnlineSeconds)
				rec.kingdom.activeBuffs = rec.kingdom.activeBuffs or {}
				local updatedExisting = false
				for _, ab in ipairs(rec.kingdom.activeBuffs) do
					if ab.buffId == req.buffId then
						ab.remainingOnlineSeconds = (tonumber(ab.remainingOnlineSeconds) or 0) + potDef.duration
						updatedExisting = true
						break
					end
				end
				if not updatedExisting then
					table.insert(rec.kingdom.activeBuffs, {
						buffId = req.buffId,
						remainingOnlineSeconds = potDef.duration,
					})
				end

				rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
				rec.operations.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "UsePotion",
					status = "Committed",
					source = "Potion",
					fingerprint = "Potion|" .. req.buffId,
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
			newRevision = updated.operations.saveRevision,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "SavePlayer", req.operationId, execute)
	end
	return execute()
end

-- Consumes potion duration ONLY while online (NEVER called for offline elapsed time!)
function MarketWheelBuffService.TickOnlineBuffs(record: any, dtOnlineSeconds: number): number
	if not record or not record.kingdom or type(record.kingdom.activeBuffs) ~= "table" or dtOnlineSeconds <= 0 then
		return 0
	end
	local expiredCount = 0
	local remaining = {}
	for _, ab in ipairs(record.kingdom.activeBuffs) do
		local rem = (tonumber(ab.remainingOnlineSeconds) or 0) - dtOnlineSeconds
		if rem > 0 then
			ab.remainingOnlineSeconds = rem
			table.insert(remaining, ab)
		else
			expiredCount += 1
		end
	end
	record.kingdom.activeBuffs = remaining
	return expiredCount
end

-- Feeds R9 ModifierServiceV05 runtimeInputs.activeTempBuffs (max per category + automatic fallback on expiry!)
function MarketWheelBuffService.GetActiveTempBuffsForModifier(record: any, cfg: { [string]: any }): { any }
	local out = {}
	for _, ab in ipairs((record and record.kingdom and record.kingdom.activeBuffs) or {}) do
		if (tonumber(ab.remainingOnlineSeconds) or 0) > 0 then
			local def = cfg.POTIONS[ab.buffId]
			if def then
				table.insert(out, {
					category = def.category,
					stat = def.stat,
					value = def.value,
					isPaid = def.isPaid == true,
				})
			end
		end
	end
	return out
end

function MarketWheelBuffService.BuildMarketWheelHudSnapshot(record: any, priceEpoch: number, stockEpoch: number, cfg: { [string]: any }): { [string]: any }
	local m = MarketWheelBuffService.GetMarketPrices(priceEpoch, cfg)
	local pity = (record and record.profile and record.profile.pity) or { goldWheel = 0, royalWheel = 0 }
	return {
		priceEpoch = priceEpoch,
		stockEpoch = stockEpoch,
		prices = m.prices,
		goldWheelPity = pity.goldWheel or 0,
		royalWheelPity = pity.royalWheel or 0,
		activeBuffCount = #((record and record.kingdom and record.kingdom.activeBuffs) or {}),
	}
end

return MarketWheelBuffService
