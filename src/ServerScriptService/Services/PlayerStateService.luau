-- ServerScriptService/Services/PlayerStateService.luau
-- Schema-versioned DataStore persistence (v2), migration, session protection, offline production with RNG bonus (G0)

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local EconomyService = require(script.Parent.EconomyService)
local BuildingService = require(script.Parent.BuildingService)
local UnitService = require(script.Parent.UnitService)
local PlotService = require(script.Parent.PlotService)
local RNGService = require(script.Parent.RNGService)
local CombatService = require(script.Parent.CombatService)
local SkillService = require(script.Parent.SkillService)

local PlayerStateService = {}

local SCHEMA_VERSION = 4
local dataStore = nil
pcall(function()
	dataStore = DataStoreService:GetDataStore("IdleKingdoms_V1")
end)

local playerAges: { [number]: number } = {}
local loadSucceeded: { [number]: boolean } = {}
local sessionIds: { [number]: string } = {}
local sessionRevisions: { [number]: number } = {}
local testSeededUsers: { [number]: boolean } = {}
local saveInProgress: { [number]: boolean } = {}
local SESSION_LOCK_TTL = 180 -- 3 min crash-recovery lease

local function getKey(userId: number): string
	return "player_" .. tostring(userId)
end

-- Migrate older schemas (v1 -> v2) safely without data loss
local function migrateSave(data: any): any
	if type(data) ~= "table" then
		return nil
	end
	local ver = tonumber(data.schemaVersion) or 1
	if ver < 2 then
		data.combat = data.combat or { campConquered = false, soldiers = {} }
		data.rng = data.rng or { collection = { Standard = true }, activeVariant = "Standard", shards = 0 }
		data.schemaVersion = 2
	end
	if ver < 3 then
		data.rng = data.rng or { collection = { Standard = true }, activeVariant = "Standard", shards = 0 }
		data.rng.collection = data.rng.collection or { Standard = true }
		data.rng.collection.WoodenSword = true
		data.rng.collection.LeatherArmor = true
		data.rng.equipped = data.rng.equipped or { Weapon = "WoodenSword", Armor = "LeatherArmor" }
		data.schemaVersion = 3
	end
	if ver < 4 then
		data.civilizationSkills = data.civilizationSkills or {}
		data.schemaVersion = 4
	end
	return data
end

local function computeOfflineGain(savedData: any): { seconds: number, Wood: number, Stone: number, Food: number }
	local zero = { seconds = 0, Wood = 0, Stone = 0, Food = 0 }
	if not savedData or type(savedData.lastSavedAt) ~= "number" or type(savedData.workers) ~= "table" then
		return zero
	end

	local elapsed = math.max(0, os.time() - savedData.lastSavedAt)
	if elapsed < 15 then
		return zero
	end

	local capped = math.min(elapsed, Config.OFFLINE.MAX_SECONDS)
	local minutes = capped / 60
	local eff = Config.OFFLINE.EFFICIENCY

	-- G0.4: Apply active Keep variant production multiplier to offline gains
	local activeVarId = savedData.rng and savedData.rng.activeVariant or "Standard"
	local varDef = Config.RNG.KEEP_VARIANTS[activeVarId] or Config.RNG.KEEP_VARIANTS.Standard
	local prodMult = varDef.modifiers.productionMult or 1.0

	local wood, stone, food = 0, 0, 0
	for _, w in ipairs(savedData.workers) do
		local resType = w.assignedResourceType
		if not resType and w.targetResourceId and Config.RESOURCE_NODES[w.targetResourceId] then
			resType = Config.RESOURCE_NODES[w.targetResourceId].resourceType
		end
		if resType then
			local isDepletable = (resType == "Wood" or resType == "Stone")
			if isDepletable and not Config.OFFLINE.ALLOW_DEPLETABLE then
				continue
			end
			local rate = Config.OFFLINE.RATES_PER_MIN[resType] or 0
			local gained = math.floor(minutes * rate * eff * prodMult)
			if resType == "Wood" then
				wood += gained
			elseif resType == "Stone" then
				stone += gained
			elseif resType == "Food" then
				food += gained
			end
		end
	end

	return { seconds = capped, Wood = wood, Stone = stone, Food = food }
end

function PlayerStateService.ComputeOfflineGain(savedData: any): { seconds: number, Wood: number, Stone: number, Food: number }
	return computeOfflineGain(savedData)
end

-- Mark a Studio test session so seeded test resources never overwrite real DataStore saves (G0.1)
function PlayerStateService.MarkTestSession(player: Player)
	testSeededUsers[player.UserId] = true
end

function PlayerStateService.LoadPlayer(player: Player): (any?, any?)
	local userId = player.UserId
	playerAges[userId] = 1
	loadSucceeded[userId] = false
	testSeededUsers[userId] = nil
	sessionIds[userId] = HttpService:GenerateGUID(false)

	if not dataStore then
		return nil, nil
	end

	local mySession = sessionIds[userId]
	local now = os.time()
	local loadedData: any = nil
	local lockConflict = false

	local ok, err = pcall(function()
		dataStore:UpdateAsync(getKey(userId), function(oldData)
			if type(oldData) == "table" and oldData.sessionId and oldData.sessionId ~= mySession then
				if (oldData.sessionLockExpiresAt or 0) > now then
					lockConflict = true
					return nil -- Another live session owns this player's save
				end
			end
			local migrated = migrateSave(oldData)
			local nextRev = (type(migrated) == "table" and tonumber(migrated.saveRevision) or 0) + 1
			sessionRevisions[userId] = nextRev
			if type(migrated) == "table" then
				-- Clone minimal fields and claim lock atomically
				loadedData = migrated
				migrated.sessionId = mySession
				migrated.sessionLockExpiresAt = now + SESSION_LOCK_TTL
				migrated.saveRevision = nextRev
				return migrated
			else
				return {
					schemaVersion = SCHEMA_VERSION,
					sessionId = mySession,
					sessionLockExpiresAt = now + SESSION_LOCK_TTL,
					saveRevision = nextRev,
					lastSavedAt = now,
				}
			end
		end)
	end)

	if not ok or lockConflict then
		warn("[IdleKingdoms] DataStore load/lock failed for", player.Name, err or "session lock conflict")
		loadSucceeded[userId] = false
		return nil, nil
	end

	loadSucceeded[userId] = true
	if type(loadedData) ~= "table" then
		return nil, nil
	end

	playerAges[userId] = math.clamp(tonumber(loadedData.age) or 1, 1, #Config.AGES)
	local offlineGain = computeOfflineGain(loadedData)
	return loadedData, offlineGain
end

function PlayerStateService.SavePlayer(player: Player, releaseLock: boolean?)
	local userId = player.UserId
	if not dataStore or not loadSucceeded[userId] then
		return
	end
	if testSeededUsers[userId] then
		return
	end
	-- Wait briefly on exit save instead of silently skipping (G2.1)
	if saveInProgress[userId] then
		if not releaseLock then
			return
		end
		local waited = 0
		while saveInProgress[userId] and waited < 3 do
			task.wait(0.1)
			waited += 0.1
		end
	end
	saveInProgress[userId] = true

	local workersSummary = UnitService.GetWorkersSummary(player)
	local savedWorkers = {}
	for _, w in ipairs(workersSummary) do
		table.insert(savedWorkers, {
			assignedResourceType = w.assignedResourceType or w.resourceType,
			assignedRegionId = w.assignedRegionId,
			assignedCampId = w.assignedCampId,
			targetResourceId = w.targetResourceId,
		})
	end

	local mySession = sessionIds[userId]
	local myRev = sessionRevisions[userId] or 1
	local now = os.time()
	local resSnap = EconomyService.GetResources(player)
	local payload = {
		schemaVersion = SCHEMA_VERSION,
		sessionId = if releaseLock then nil else mySession,
		sessionLockExpiresAt = if releaseLock then 0 else (now + SESSION_LOCK_TTL),
		saveRevision = myRev,
		lastSavedAt = now,
		age = playerAges[userId] or 1,
		resources = { Wood = resSnap.Wood, Stone = resSnap.Stone, Food = resSnap.Food },
		buildings = BuildingService.SerializeBuildings(player),
		camps = BuildingService.SerializeCamps(player),
		civilizationSkills = SkillService.Serialize(player),
		workers = savedWorkers,
		rng = RNGService.Serialize(player),
		combat = CombatService.Serialize(player),
	}

	local ok, err = pcall(function()
		dataStore:UpdateAsync(getKey(userId), function(oldData)
			-- Stale session cannot overwrite a newer revision even after newer session closed (G2.1)
			if type(oldData) == "table" and (tonumber(oldData.saveRevision) or 0) > myRev then
				return nil
			end
			return payload
		end)
	end)
	saveInProgress[userId] = nil
	if not ok then
		warn("[IdleKingdoms] DataStore save failed for", player.Name, err)
	end
end

function PlayerStateService.GetAge(player: Player): number
	return playerAges[player.UserId] or 1
end

function PlayerStateService.CleanupPlayer(player: Player)
	playerAges[player.UserId] = nil
	loadSucceeded[player.UserId] = nil
	sessionIds[player.UserId] = nil
	sessionRevisions[player.UserId] = nil
	testSeededUsers[player.UserId] = nil
	saveInProgress[player.UserId] = nil
end

function PlayerStateService.TryAdvanceAge(player: Player): (boolean, string?)
	local currentAge = PlayerStateService.GetAge(player)
	local nextAgeDef = Config.AGES[currentAge + 1]
	if not nextAgeDef then
		return false, "Zaten son çağdasın"
	end

	local houseCount = BuildingService.GetHouseCount(player)
	if houseCount < (nextAgeDef.minHouses or 0) then
		return false, string.format("En az %d Ev gerekli (Mevcut: %d)", nextAgeDef.minHouses, houseCount)
	end

	if not EconomyService.TrySpend(player, nextAgeDef.cost) then
		return false, "Çağ atlamak için yetersiz kaynak"
	end

	playerAges[player.UserId] = nextAgeDef.id
	local plot = PlotService.GetPlotForPlayer(player)
	if plot then
		PlotService.ApplyKeepAgeVisual(plot.plotId, nextAgeDef.id)
	end
	return true, nil
end

return PlayerStateService
