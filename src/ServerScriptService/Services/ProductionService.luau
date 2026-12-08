-- ServerScriptService/Services/ProductionService.luau
-- G7.2 Centralized Server-Authoritative Recipe Production Service (IronSmelter & future production buildings)
-- Single low-frequency loop (0.5s), atomic single input consume, single output grant, pause/resume, persistence & civ isolation

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local RecipeCatalog = require(Shared:WaitForChild("RecipeCatalog"))

local EconomyService = require(script.Parent.EconomyService)
local BuildingService = require(script.Parent.BuildingService)
local ModifierService = require(script.Parent.ModifierService)
local SkillService = require(script.Parent.SkillService)

local ProductionService = {}

export type ProductionJob = {
	buildingId: string,
	recipeId: string,
	jobId: string,
	state: string, -- "Idle" | "WaitingForInputs" | "Processing" | "OutputPending" | "Paused" | "Completed"
	remainingDuration: number,
	totalDuration: number,
	paused: boolean,
	inputsConsumed: boolean,
	outputPending: boolean,
	pendingOutputs: { [string]: number }?,
	autoRepeat: boolean,
	completedCount: number,
	jobSeq: number,
	lastDeliveredJobId: string?,
	lastDeliveredJobSeq: number,
	sourceCivRunId: string?,
	sourceCivGen: number,
}

local MAX_DELIVERED_JOB_IDS = 64 -- G9.2-D F04: Bounded FIFO dedup ring per player (prevents unbounded long-AFK memory growth)

local playerJobs: { [number]: { [string]: ProductionJob } } = {} -- userId -> buildingId -> job
local deliveredJobRings: { [number]: { map: { [string]: boolean }, queue: { string } } } = {} -- Bounded FIFO dedup ring
local frozenUsers: { [number]: boolean } = {}
local onStateChangedCallback: ((Player) -> ())? = nil
local ageProvider: ((Player) -> number)? = nil
local mergeCountProvider: ((Player) -> number)? = nil
local civContextProvider: ((Player) -> (string?, number))? = nil
local sessionValidator: ((number) -> boolean)? = nil
local studioDeliveryFault: ((Player, ProductionJob) -> boolean)? = nil
local loopStarted = false

function ProductionService.SetStudioDeliveryFaultForTest(fn: ((Player, ProductionJob) -> boolean)?)
	if RunService:IsStudio() then
		studioDeliveryFault = fn
	end
end

local function copyOutputMap(raw: any): { [string]: number }?
	if type(raw) ~= "table" then
		return nil
	end
	local out: { [string]: number } = {}
	local anyValid = false
	for resId, amt in pairs(raw) do
		if EconomyService.IsValidResource(resId) and type(amt) == "number" and amt == amt and amt ~= math.huge and amt > 0 then
			out[resId] = math.floor(amt)
			anyValid = true
		end
	end
	return if anyValid then out else nil
end

local function isJobDelivered(userId: number, job: ProductionJob): boolean
	if job.lastDeliveredJobId ~= nil and job.lastDeliveredJobId == job.jobId then
		return true
	end
	if type(job.jobSeq) == "number" and type(job.lastDeliveredJobSeq) == "number" and job.jobSeq > 0 and job.jobSeq <= job.lastDeliveredJobSeq then
		return true
	end
	local ring = deliveredJobRings[userId]
	return ring ~= nil and ring.map[job.jobId] == true
end

local function markJobDelivered(userId: number, job: ProductionJob)
	job.lastDeliveredJobId = job.jobId
	if type(job.jobSeq) == "number" and job.jobSeq > (job.lastDeliveredJobSeq or 0) then
		job.lastDeliveredJobSeq = job.jobSeq
	end
	local ring = deliveredJobRings[userId]
	if not ring then
		ring = { map = {}, queue = {} }
		deliveredJobRings[userId] = ring
	end
	if not ring.map[job.jobId] then
		ring.map[job.jobId] = true
		table.insert(ring.queue, job.jobId)
		while #ring.queue > MAX_DELIVERED_JOB_IDS do
			local oldest = table.remove(ring.queue, 1)
			if oldest then
				ring.map[oldest] = nil
			end
		end
	end
end

function ProductionService.GetDeliveredHistoryCount(player: Player): number
	local ring = deliveredJobRings[player.UserId]
	return if ring then #ring.queue else 0
end

function ProductionService.SetAgeProvider(fn: ((Player) -> number)?)
	ageProvider = fn
end

function ProductionService.SetMergeCountProvider(fn: ((Player) -> number)?)
	mergeCountProvider = fn
end

function ProductionService.SetCivContextProvider(fn: ((Player) -> (string?, number))?)
	civContextProvider = fn
end

function ProductionService.SetSessionValidator(fn: ((number) -> boolean)?)
	sessionValidator = fn
end

function ProductionService.SetPlayerFrozen(player: Player, frozen: boolean)
	frozenUsers[player.UserId] = if frozen then true else nil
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

local function getCivContext(player: Player): (string?, number)
	if civContextProvider then
		return civContextProvider(player)
	end
	return nil, 0
end

local function checkRecipeAccess(player: Player, recipe: RecipeCatalog.RecipeDef): (boolean, string?)
	if type(recipe.RequiredAge) == "number" and recipe.RequiredAge > 1 then
		local age = if ageProvider then ageProvider(player) else 1
		if age < recipe.RequiredAge then
			return false, string.format("Bu tarif için Çağ %d gerekli (Mevcut: Çağ %d)", recipe.RequiredAge, age)
		end
	end
	if type(recipe.RequiredMerge) == "number" and recipe.RequiredMerge > 0 then
		local m = if mergeCountProvider then mergeCountProvider(player) else 0
		if m < recipe.RequiredMerge then
			return false, string.format("Bu tarif için Merge %d gerekli (Mevcut: %d)", recipe.RequiredMerge, m)
		end
	end
	if type(recipe.RequiredTechnology) == "table" and type(recipe.RequiredTechnology.id) == "string" then
		local minLv = tonumber(recipe.RequiredTechnology.minLevel) or 1
		local lv = SkillService.GetLevel(player, recipe.RequiredTechnology.id)
		if lv < minLv then
			return false, string.format("Teknoloji gerekli: %s Lv.%d", recipe.RequiredTechnology.id, minLv)
		end
	end
	return true, nil
end

function ProductionService.GetEffectiveDuration(player: Player, recipeId: string): number
	local recipe = RecipeCatalog.GetRecipe(recipeId)
	if not recipe then
		return 10.0
	end
	local lim = RecipeCatalog.PRODUCTION_LIMITS
	local maxBonus = (lim and lim.MAX_SPEED_BONUS) or 2.0
	local minDur = (lim and lim.MIN_DURATION_SEC) or 2.0
	local speedBonus = 0
	if recipe.RequiredBuilding == "IronSmelter" then
		speedBonus = ModifierService.GetSmeltingSpeedBonus(player)
	end
	speedBonus = math.clamp(speedBonus, 0, maxBonus)
	return math.max(minDur, math.round((recipe.Duration / (1 + speedBonus)) * 1000) / 1000)
end

-- Try starting a single production cycle on an idle/waiting job (consumes Inputs ONCE atomically)
local function tryBeginCycle(player: Player, job: ProductionJob, recipe: RecipeCatalog.RecipeDef): boolean
	if job.paused or job.inputsConsumed or job.outputPending then
		return false
	end
	local accOk = checkRecipeAccess(player, recipe)
	if not accOk then
		job.state = "WaitingForInputs"
		return false
	end
	if not EconomyService.TrySpend(player, recipe.Inputs) then
		job.state = "WaitingForInputs"
		return false
	end
	local dur = ProductionService.GetEffectiveDuration(player, recipe.RecipeId)
	local cid, cgen = getCivContext(player)
	job.jobSeq = (job.jobSeq or 0) + 1
	job.jobId = string.format("Job_%d_%s", job.jobSeq, HttpService:GenerateGUID(false))
	job.inputsConsumed = true
	job.outputPending = false
	job.pendingOutputs = nil
	job.totalDuration = dur
	job.remainingDuration = dur
	job.state = "Processing"
	job.sourceCivRunId = cid
	job.sourceCivGen = cgen
	return true
end

-- G8.0 Verified output delivery: NEVER mark Completed, increment completedCount, or start next cycle unless AddResources succeeds.
-- On failure: transitions/stays OutputPending without losing outputs or re-consuming inputs; idempotent by jobId.
local function tryDeliverJobOutput(player: Player, job: ProductionJob, recipe: RecipeCatalog.RecipeDef): boolean
	local userId = player.UserId
	local outputs = copyOutputMap(job.pendingOutputs) or copyOutputMap(recipe.Outputs)
	if not outputs then
		return false
	end

	-- Duplicate delivery protection: if this exact jobId/seq was already credited, never double-grant
	if isJobDelivered(userId, job) then
		job.inputsConsumed = false
		job.outputPending = false
		job.pendingOutputs = nil
		job.state = if job.paused then "Paused" else "Idle"
		return false
	end

	local addOk = false
	if RunService:IsStudio() and studioDeliveryFault and studioDeliveryFault(player, job) then
		addOk = false
	else
		addOk = EconomyService.AddResources(player, outputs)
	end

	if not addOk then
		-- Preserve finished output safely in OutputPending; never lose outputs, never re-consume inputs, never start next cycle
		job.inputsConsumed = false
		job.outputPending = true
		job.pendingOutputs = outputs
		job.remainingDuration = 0
		job.state = "OutputPending"
		return false
	end

	markJobDelivered(userId, job)
	job.inputsConsumed = false
	job.outputPending = false
	job.pendingOutputs = nil
	job.remainingDuration = 0
	job.completedCount += 1
	job.state = "Completed"

	if job.paused then
		job.state = "Paused"
	elseif job.autoRepeat then
		tryBeginCycle(player, job, recipe)
	else
		job.state = "Idle"
	end
	return true
end

function ProductionService.InitPlayer(player: Player, savedJobs: { any }?)
	local userId = player.UserId
	frozenUsers[userId] = nil
	deliveredJobRings[userId] = { map = {}, queue = {} }
	local map: { [string]: ProductionJob } = {}
	playerJobs[userId] = map

	local cid, cgen = getCivContext(player)
	if type(savedJobs) ~= "table" then
		return
	end

	-- Match persisted production jobs to existing physical buildings (by buildingId or index fallback after reload)
	local buildingsByDef: { [string]: { string } } = {}
	local assignedByDef: { [string]: number } = {}
	for _, entry in ipairs(savedJobs) do
		if type(entry) ~= "table" then
			continue
		end
		local recipe = RecipeCatalog.GetRecipe(entry.recipeId)
		if not recipe then
			continue
		end
		local targetBId = if type(entry.buildingId) == "string" and BuildingService.GetPlayerBuildingById(player, entry.buildingId)
			then entry.buildingId
			else nil
		if not targetBId then
			local defId = recipe.RequiredBuilding
			if not buildingsByDef[defId] then
				buildingsByDef[defId] = {}
				for _, b in ipairs(BuildingService.GetPlayerBuildingsByDef(player, defId)) do
					table.insert(buildingsByDef[defId], b.id)
				end
			end
			local nextIdx = (assignedByDef[defId] or 0) + 1
			targetBId = buildingsByDef[defId][nextIdx]
			assignedByDef[defId] = nextIdx
		end
		if not targetBId or map[targetBId] then
			continue
		end
		local inputsConsumed = entry.inputsConsumed == true
		local outputPending = entry.outputPending == true or entry.state == "OutputPending"
		local pendingOutputs = if outputPending then (copyOutputMap(entry.pendingOutputs) or copyOutputMap(recipe.Outputs)) else nil
		if outputPending and not pendingOutputs then
			outputPending = false
		end
		local paused = entry.paused == true
		local totalDur = math.max(1, tonumber(entry.totalDuration) or recipe.Duration)
		local remDur = if outputPending then 0 else math.clamp(tonumber(entry.remainingDuration) or totalDur, 0, totalDur)
		local restoredState = if outputPending
			then "OutputPending"
			elseif paused then "Paused"
			elseif inputsConsumed then "Processing"
			elseif entry.state == "Idle" then "Idle"
			else "WaitingForInputs"

		-- Never re-consume already-consumed inputs, preserve OutputPending safely, and never simulate offline processed production (G7.2 / G8.0)
		map[targetBId] = {
			buildingId = targetBId,
			recipeId = recipe.RecipeId,
			jobId = if type(entry.jobId) == "string" and entry.jobId ~= "" then entry.jobId else ("Job_" .. HttpService:GenerateGUID(false)),
			state = restoredState,
			remainingDuration = remDur,
			totalDuration = totalDur,
			paused = paused,
			inputsConsumed = if outputPending then false else inputsConsumed,
			outputPending = outputPending,
			pendingOutputs = pendingOutputs,
			autoRepeat = if entry.autoRepeat == nil then recipe.AutoRepeat else (entry.autoRepeat == true),
			completedCount = math.max(0, math.floor(tonumber(entry.completedCount) or 0)),
			jobSeq = math.max(1, math.floor(tonumber(entry.jobSeq) or (tonumber(entry.completedCount) or 0) + 1)),
			lastDeliveredJobId = if type(entry.lastDeliveredJobId) == "string" then entry.lastDeliveredJobId else nil,
			lastDeliveredJobSeq = math.max(0, math.floor(tonumber(entry.lastDeliveredJobSeq) or tonumber(entry.completedCount) or 0)),
			sourceCivRunId = cid,
			sourceCivGen = cgen,
		}
	end
end

function ProductionService.Serialize(player: Player): { any }
	local out = {}
	for _, job in pairs(playerJobs[player.UserId] or {}) do
		table.insert(out, {
			buildingId = job.buildingId,
			recipeId = job.recipeId,
			jobId = job.jobId,
			state = job.state,
			remainingDuration = math.round(job.remainingDuration * 1000) / 1000,
			totalDuration = job.totalDuration,
			paused = job.paused == true,
			inputsConsumed = job.inputsConsumed == true,
			outputPending = job.outputPending == true,
			pendingOutputs = if job.outputPending then copyOutputMap(job.pendingOutputs) else nil,
			autoRepeat = job.autoRepeat == true,
			completedCount = job.completedCount or 0,
			jobSeq = job.jobSeq or 0,
			lastDeliveredJobId = job.lastDeliveredJobId,
			lastDeliveredJobSeq = job.lastDeliveredJobSeq or 0,
		})
	end
	return out
end

function ProductionService.CleanupPlayer(player: Player)
	playerJobs[player.UserId] = nil
	deliveredJobRings[player.UserId] = nil
	frozenUsers[player.UserId] = nil
end

-- G9.3-A / G9.3-B: Block building demolition or moving while inputs are consumed (active cycle) or finished output is OutputPending
function ProductionService.HasActiveOrPendingJob(player: Player, buildingId: any): boolean
	if type(buildingId) ~= "string" then
		return false
	end
	local map = playerJobs[player.UserId]
	local job = map and map[buildingId] or nil
	if not job then
		return false
	end
	return job.inputsConsumed == true
		or job.outputPending == true
		or job.state == "Processing"
		or job.state == "OutputPending"
end

function ProductionService.RemoveJobForBuilding(player: Player, buildingId: any)
	if type(buildingId) ~= "string" then
		return
	end
	local map = playerJobs[player.UserId]
	if map then
		map[buildingId] = nil
	end
end

function ProductionService.StartJob(player: Player, buildingId: any, recipeId: any?): (boolean, string?, any?)
	if not isSessionValid(player.UserId) then
		return false, "Oturum üretim için uygun değil", nil
	end
	if type(buildingId) ~= "string" or buildingId == "" then
		return false, "Geçersiz üretim binası kimliği", nil
	end
	local bRec = BuildingService.GetPlayerBuildingById(player, buildingId)
	if not bRec then
		return false, "Bu üretim binası sana ait değil", nil
	end
	local bDef = Config.BUILDINGS[bRec.definitionId]
	local targetRecipeId = if type(recipeId) == "string" and recipeId ~= "" then recipeId else (bDef and bDef.defaultRecipeId)
	local recipe = RecipeCatalog.GetRecipe(targetRecipeId)
	if not recipe then
		return false, "Geçersiz üretim tarifi", nil
	end
	if recipe.RequiredBuilding ~= bRec.definitionId then
		return false, "Bu tarif seçilen binada üretilemez", nil
	end
	local accOk, accErr = checkRecipeAccess(player, recipe)
	if not accOk then
		return false, accErr, nil
	end

	local map = playerJobs[player.UserId]
	if not map then
		map = {}
		playerJobs[player.UserId] = map
	end

	local existing = map[buildingId]
	if existing then
		-- Pending finished output must be delivered first without double-consuming inputs (G8.0)
		if existing.outputPending then
			existing.paused = false
			existing.autoRepeat = recipe.AutoRepeat
			local existingRecipe = RecipeCatalog.GetRecipe(existing.recipeId) or recipe
			tryDeliverJobOutput(player, existing, existingRecipe)
			return true, nil, ProductionService.GetSummary(player)
		end
		-- Restarting while already processing or paused with consumed inputs MUST NOT double-consume or grant free output (G7.2 Section 14)
		if existing.inputsConsumed then
			existing.paused = false
			existing.state = "Processing"
			existing.autoRepeat = recipe.AutoRepeat
			return true, nil, ProductionService.GetSummary(player)
		end
		existing.recipeId = recipe.RecipeId
		existing.paused = false
		existing.autoRepeat = recipe.AutoRepeat
		if not tryBeginCycle(player, existing, recipe) then
			return false, "Üretim başlatmak için yetersiz girdi kaynağı", ProductionService.GetSummary(player)
		end
		return true, nil, ProductionService.GetSummary(player)
	end

	local cid, cgen = getCivContext(player)
	local job: ProductionJob = {
		buildingId = buildingId,
		recipeId = recipe.RecipeId,
		jobId = "Job_" .. HttpService:GenerateGUID(false),
		state = "Idle",
		remainingDuration = recipe.Duration,
		totalDuration = recipe.Duration,
		paused = false,
		inputsConsumed = false,
		outputPending = false,
		pendingOutputs = nil,
		autoRepeat = recipe.AutoRepeat,
		completedCount = 0,
		jobSeq = 0,
		lastDeliveredJobId = nil,
		lastDeliveredJobSeq = 0,
		sourceCivRunId = cid,
		sourceCivGen = cgen,
	}
	map[buildingId] = job

	if not tryBeginCycle(player, job, recipe) then
		return false, "Üretim başlatmak için yetersiz girdi kaynağı", ProductionService.GetSummary(player)
	end
	return true, nil, ProductionService.GetSummary(player)
end

function ProductionService.PauseJob(player: Player, buildingId: any): (boolean, string?, any?)
	if not isSessionValid(player.UserId) then
		return false, "Oturum üretim için uygun değil", nil
	end
	local map = playerJobs[player.UserId]
	local job = if map and type(buildingId) == "string" then map[buildingId] else nil
	if not job then
		return false, "Bu binada aktif üretim kaydı yok", nil
	end
	job.paused = true
	if not job.outputPending then
		job.state = "Paused"
	end
	return true, nil, ProductionService.GetSummary(player)
end

function ProductionService.ResumeJob(player: Player, buildingId: any): (boolean, string?, any?)
	if not isSessionValid(player.UserId) then
		return false, "Oturum üretim için uygun değil", nil
	end
	local map = playerJobs[player.UserId]
	local job = if map and type(buildingId) == "string" then map[buildingId] else nil
	if not job then
		return false, "Bu binada üretim kaydı yok", nil
	end
	local recipe = RecipeCatalog.GetRecipe(job.recipeId)
	if not recipe then
		return false, "Geçersiz tarif", nil
	end
	job.paused = false
	if job.outputPending then
		tryDeliverJobOutput(player, job, recipe)
		return true, nil, ProductionService.GetSummary(player)
	end
	if job.inputsConsumed then
		-- Preserved progress resumes cleanly without re-consuming inputs
		job.state = "Processing"
		return true, nil, ProductionService.GetSummary(player)
	end
	if not tryBeginCycle(player, job, recipe) then
		job.state = "WaitingForInputs"
	end
	return true, nil, ProductionService.GetSummary(player)
end

-- Step one player's jobs by dt (shared by centralized loop & Studio deterministic StepForTest)
local function stepPlayerJobs(player: Player, dt: number): boolean
	local userId = player.UserId
	if not isSessionValid(userId) then
		return false
	end
	local map = playerJobs[userId]
	if not map then
		return false
	end
	local curCivId, curCivGen = getCivContext(player)
	local dirty = false

	for bId, job in pairs(map) do
		if not BuildingService.GetPlayerBuildingById(player, bId) then
			map[bId] = nil
			dirty = true
			continue
		end
		-- Stale civilization callback protection (G7.2 / G8.0): old-civ jobs NEVER deliver outputs or produce in a new civilization
		if curCivId ~= nil and (job.sourceCivRunId == nil or job.sourceCivRunId ~= curCivId or job.sourceCivGen ~= curCivGen) then
			map[bId] = nil
			dirty = true
			continue
		end
		local recipe = RecipeCatalog.GetRecipe(job.recipeId)
		if not recipe then
			continue
		end

		if job.outputPending or job.state == "OutputPending" then
			-- Retry verified output delivery before any new cycle can begin
			if tryDeliverJobOutput(player, job, recipe) then
				dirty = true
			end
			continue
		end
		if job.paused then
			job.state = "Paused"
			continue
		end

		if job.state == "Processing" and job.inputsConsumed then
			job.remainingDuration -= dt
			if job.remainingDuration <= 0 then
				-- G8.0 Verified output delivery (AddResources failure transitions to OutputPending without losing output)
				if tryDeliverJobOutput(player, job, recipe) then
					dirty = true
				elseif job.outputPending then
					dirty = true
				end
			end
		elseif job.state == "WaitingForInputs" and not job.inputsConsumed then
			if tryBeginCycle(player, job, recipe) then
				dirty = true
			end
		end
	end
	return dirty
end

-- Studio-only deterministic step helper for automated tests (respects civ context & session checks)
function ProductionService.StepForTest(player: Player, dt: number)
	if not RunService:IsStudio() then
		return
	end
	local remaining = math.max(0, dt)
	local stepSize = 0.5
	while remaining > 0 do
		local slice = math.min(stepSize, remaining)
		stepPlayerJobs(player, slice)
		remaining -= slice
	end
end

function ProductionService.Start(onStateChanged: (Player) -> ())
	onStateChangedCallback = onStateChanged
	if loopStarted then
		return
	end
	loopStarted = true
	local interval = (RecipeCatalog.PRODUCTION_LIMITS and RecipeCatalog.PRODUCTION_LIMITS.TICK_INTERVAL) or 0.5
	task.spawn(function()
		while true do
			task.wait(interval)
			for _, p in ipairs(Players:GetPlayers()) do
				if stepPlayerJobs(p, interval) and onStateChangedCallback then
					onStateChangedCallback(p)
				end
			end
		end
	end)
end

function ProductionService.GetSummary(player: Player)
	local map = playerJobs[player.UserId] or {}
	local buildings = {}
	for _, b in ipairs(BuildingService.GetPlayerBuildingsByDef(player, "IronSmelter")) do
		local job = map[b.id]
		local recipe = RecipeCatalog.GetRecipe(if job then job.recipeId else "SmeltIron")
		local effDur = ProductionService.GetEffectiveDuration(player, if job then job.recipeId else "SmeltIron")
		table.insert(buildings, {
			buildingId = b.id,
			definitionId = b.definitionId,
			recipeId = if job then job.recipeId else "SmeltIron",
			recipeName = if recipe then recipe.DisplayName else "Demir Eritme",
			inputs = if recipe then recipe.Inputs else {},
			outputs = if recipe then recipe.Outputs else {},
			state = if job then job.state else "Idle",
			paused = if job then job.paused else false,
			inputsConsumed = if job then job.inputsConsumed else false,
			outputPending = if job then job.outputPending == true else false,
			pendingOutputs = if job and job.outputPending then copyOutputMap(job.pendingOutputs) else nil,
			remainingDuration = if job then math.round(math.max(0, job.remainingDuration) * 10) / 10 else effDur,
			totalDuration = if job then job.totalDuration else effDur,
			effectiveDuration = effDur,
			completedCount = if job then job.completedCount else 0,
		})
	end
	return {
		buildings = buildings,
		smelterCount = #buildings,
		smelterCap = BuildingService.GetBuildingLimit(player, "IronSmelter") or 2,
		smeltingSpeedBonusPct = math.round(ModifierService.GetSmeltingSpeedBonus(player) * 100),
	}
end

return ProductionService
