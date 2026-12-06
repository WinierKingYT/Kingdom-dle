-- ServerScriptService/Services/PlayerStateService.luau
-- Schema-versioned DataStore persistence (v4), strict load-state & session-lock safety, Studio isolation (P1.1)

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local EconomyService = require(script.Parent.EconomyService)
local BuildingService = require(script.Parent.BuildingService)
local UnitService = require(script.Parent.UnitService)
local PlotService = require(script.Parent.PlotService)
local RNGService = require(script.Parent.RNGService)
local CombatService = require(script.Parent.CombatService)
local SkillService = require(script.Parent.SkillService)
local PassiveIncomeService = require(script.Parent.PassiveIncomeService)

local PlayerStateService = {}

local SCHEMA_VERSION = 6
-- P1.1: Isolate Studio test data from production player DataStore
local DATASTORE_NAME = if RunService:IsStudio() then "IdleKingdoms_Studio_V1" else "IdleKingdoms_V1"
local dataStore = nil
pcall(function()
	dataStore = DataStoreService:GetDataStore(DATASTORE_NAME)
end)

local playerAges: { [number]: number } = {}
local loadStatus: { [number]: string } = {} -- "Loading" | "Loaded" | "NewPlayer" | "LockConflict" | "LoadFailed" | "SessionLost" | "NoFreePlot"
local loadErrors: { [number]: string } = {}
local playerInitialized: { [number]: boolean } = {}
local sessionIds: { [number]: string } = {}
local sessionRevisions: { [number]: number } = {}
local testSeededUsers: { [number]: boolean } = {}
local saveInProgress: { [number]: boolean } = {}
local onSessionLostCallback: ((Player, string) -> ())? = nil
local SESSION_LOCK_TTL = 180 -- 3 min crash-recovery lease

local function getKey(userId: number): string
	return "player_" .. tostring(userId)
end

-- Migrate older schemas (v1 -> v4) safely without data loss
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
	if ver < 5 then
		-- P2: Safe migration adding Gold currency (default 0) & passiveIncome fractional state without resetting existing data
		if type(data.resources) == "table" and type(data.resources.Gold) ~= "number" then
			data.resources.Gold = 0
		end
		data.passiveIncome = data.passiveIncome or { fractionalGold = 0 }
		data.schemaVersion = 5
	end
	if ver < 6 then
		-- W5: Safe migration adding world defense structures list without resetting existing data
		data.defenses = data.defenses or {}
		data.schemaVersion = 6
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

function PlayerStateService.SetOnSessionLost(cb: (Player, string) -> ())
	onSessionLostCallback = cb
end

function PlayerStateService.GetDataStoreName(): string
	return DATASTORE_NAME
end

function PlayerStateService.IsSessionActive(player: Player): boolean
	local st = loadStatus[player.UserId]
	return st == "Loaded" or st == "NewPlayer"
end

function PlayerStateService.MarkInitialized(player: Player)
	playerInitialized[player.UserId] = true
end

function PlayerStateService.IsInitialized(player: Player): boolean
	return playerInitialized[player.UserId] == true
end

function PlayerStateService.GetLoadStatus(player: Player): (string, string?)
	return loadStatus[player.UserId] or "Unloaded", loadErrors[player.UserId]
end

-- Mark a Studio test session so seeded test resources never overwrite real/Studio DataStore saves (G0.1 / P1.1)
function PlayerStateService.MarkTestSession(player: Player)
	testSeededUsers[player.UserId] = true
end

function PlayerStateService.LoadPlayer(player: Player, maxRetries: number?): (string, any?, any?, string?)
	local userId = player.UserId
	playerAges[userId] = 1
	loadStatus[userId] = "Loading"
	loadErrors[userId] = nil
	playerInitialized[userId] = nil
	testSeededUsers[userId] = nil
	sessionIds[userId] = HttpService:GenerateGUID(false)

	if not dataStore then
		loadStatus[userId] = "LoadFailed"
		loadErrors[userId] = "DataStore erişilemiyor"
		return "LoadFailed", nil, nil, loadErrors[userId]
	end

	local mySession = sessionIds[userId]
	local retries = if type(maxRetries) == "number" then math.max(0, math.floor(maxRetries)) else 2
	local loadedData: any = nil
	local hadExisting = false
	local lockConflict = false
	local lastErr: string? = nil

	for attempt = 0, retries do
		loadedData = nil
		hadExisting = false
		lockConflict = false
		local now = os.time()

		local ok, result = pcall(function()
			return dataStore:UpdateAsync(getKey(userId), function(oldData)
				if type(oldData) == "table" and oldData.sessionId and oldData.sessionId ~= mySession then
					if (tonumber(oldData.sessionLockExpiresAt) or 0) > now then
						lockConflict = true
						return nil -- Another live session owns this player's save
					end
				end
				local migrated = migrateSave(oldData)
				local nextRev = (type(migrated) == "table" and tonumber(migrated.saveRevision) or 0) + 1
				sessionRevisions[userId] = nextRev
				if type(migrated) == "table" and (migrated.resources ~= nil or migrated.buildings ~= nil or migrated.age ~= nil) then
					hadExisting = true
					loadedData = migrated
					migrated.sessionId = mySession
					migrated.sessionLockExpiresAt = now + SESSION_LOCK_TTL
					migrated.saveRevision = nextRev
					return migrated
				else
					hadExisting = false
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

		if ok and not lockConflict and result ~= nil then
			if hadExisting and type(loadedData) == "table" then
				loadStatus[userId] = "Loaded"
				playerAges[userId] = math.clamp(tonumber(loadedData.age) or 1, 1, #Config.AGES)
				local offlineGain = computeOfflineGain(loadedData)
				return "Loaded", loadedData, offlineGain, nil
			else
				loadStatus[userId] = "NewPlayer"
				return "NewPlayer", nil, nil, nil
			end
		end

		lastErr = if lockConflict then "Kayıt başka bir aktif oturum tarafından kilitli" else tostring(result or "Veri yükleme başarısız")
		if attempt < retries then
			task.wait(1.0)
		end
	end

	local finalStatus = if lockConflict then "LockConflict" else "LoadFailed"
	loadStatus[userId] = finalStatus
	loadErrors[userId] = lastErr
	warn("[IdleKingdoms] DataStore load/lock failed for", player.Name, finalStatus, lastErr)
	return finalStatus, nil, nil, lastErr
end

-- P2.1: Safely release ONLY the DataStore session lock without touching any saved progression data
function PlayerStateService.ReleaseSessionLockOnly(player: Player): (boolean, string?)
	local userId = player.UserId
	if not dataStore then
		return false, "DataStore erişilemiyor"
	end
	local mySession = sessionIds[userId]
	local myRev = sessionRevisions[userId]
	if not mySession or not myRev then
		return false, "Bırakılacak aktif oturum kilidi yok"
	end
	if saveInProgress[userId] then
		local waited = 0
		while saveInProgress[userId] and waited < 5 do
			task.wait(0.1)
			waited += 0.1
		end
		if saveInProgress[userId] then
			return false, "Devam eden kayıt zaman aşımına uğradı"
		end
	end

	saveInProgress[userId] = true
	local abortedByConflict = false
	local ok, result = pcall(function()
		return dataStore:UpdateAsync(getKey(userId), function(oldData)
			if type(oldData) ~= "table" then
				return nil
			end
			local oldRev = tonumber(oldData.saveRevision) or 0
			if oldRev > myRev or oldData.sessionId ~= mySession then
				abortedByConflict = true
				return nil
			end
			oldData.sessionId = nil
			oldData.sessionLockExpiresAt = 0
			return oldData
		end)
	end)
	saveInProgress[userId] = nil

	if abortedByConflict then
		return false, "Oturum sahipliği uyuşmuyor; kilit bırakılmadı"
	end
	if not ok or result == nil then
		local errMsg = tostring(result or "Kilit bırakma UpdateAsync başarısız")
		warn("[IdleKingdoms] ReleaseSessionLockOnly failed for", player.Name, errMsg)
		return false, errMsg
	end
	return true, nil
end

function PlayerStateService.SavePlayer(player: Player, releaseLock: boolean?): (boolean, string?)
	local userId = player.UserId
	if not dataStore then
		return false, "DataStore erişilemiyor"
	end
	if not PlayerStateService.IsSessionActive(player) then
		return false, "Aktif kayıt oturumu yok"
	end
	-- P2.1: Never write a progression snapshot for a player whose gameplay services were not fully initialized
	if not playerInitialized[userId] then
		return false, "Oyuncu servisleri başlatılmadığı için ilerleme kaydı engellendi"
	end
	if testSeededUsers[userId] then
		if releaseLock then
			PlayerStateService.ReleaseSessionLockOnly(player)
		end
		return false, "Test oturumu kaydedilmez"
	end

	-- Serialize overlapping autosave vs exit save (P1.1)
	if saveInProgress[userId] then
		if not releaseLock then
			return false, "Kayıt işlemi zaten devam ediyor"
		end
		local waited = 0
		while saveInProgress[userId] and waited < 5 do
			task.wait(0.1)
			waited += 0.1
		end
		if saveInProgress[userId] then
			return false, "Önceki kayıt zaman aşımına uğradı"
		end
	end

	-- Re-verify session after any wait
	if not PlayerStateService.IsSessionActive(player) then
		return false, "Oturum sahipliği kaybedildi"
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
	-- P2: Flush accrued passive gold up to save moment before snapshotting wallet & fractional remainder
	PassiveIncomeService.FlushNow(player)
	local resSnap = EconomyService.GetResources(player)
	local payload = {
		schemaVersion = SCHEMA_VERSION,
		sessionId = if releaseLock then nil else mySession,
		sessionLockExpiresAt = if releaseLock then 0 else (now + SESSION_LOCK_TTL),
		saveRevision = myRev,
		lastSavedAt = now,
		age = playerAges[userId] or 1,
		resources = { Wood = resSnap.Wood, Stone = resSnap.Stone, Food = resSnap.Food, Gold = resSnap.Gold },
		passiveIncome = PassiveIncomeService.Serialize(player),
		buildings = BuildingService.SerializeBuildings(player),
		camps = BuildingService.SerializeCamps(player),
		defenses = BuildingService.SerializeDefenses(player),
		civilizationSkills = SkillService.Serialize(player),
		workers = savedWorkers,
		rng = RNGService.Serialize(player),
		combat = CombatService.Serialize(player),
	}

	local abortedByConflict = false
	local ok, result = pcall(function()
		return dataStore:UpdateAsync(getKey(userId), function(oldData)
			-- Stale session cannot overwrite a newer revision or active foreign lock (G2.1 / P1.1)
			if type(oldData) == "table" then
				local oldRev = tonumber(oldData.saveRevision) or 0
				if oldRev > myRev then
					abortedByConflict = true
					return nil
				end
				if oldData.sessionId and oldData.sessionId ~= mySession and (tonumber(oldData.sessionLockExpiresAt) or 0) > now then
					abortedByConflict = true
					return nil
				end
			end
			return payload
		end)
	end)
	saveInProgress[userId] = nil

	if abortedByConflict then
		loadStatus[userId] = "SessionLost"
		loadErrors[userId] = "Oturum sahipliği kaybedildi"
		EconomyService.LockPlayer(player)
		warn("[IdleKingdoms] Session ownership lost during save for", player.Name)
		if onSessionLostCallback then
			onSessionLostCallback(player, loadErrors[userId])
		end
		return false, loadErrors[userId]
	end

	if not ok or result == nil then
		local errMsg = tostring(result or "UpdateAsync boş döndü")
		warn("[IdleKingdoms] DataStore save failed for", player.Name, errMsg)
		return false, errMsg
	end

	return true, nil
end

function PlayerStateService.GetAge(player: Player): number
	return playerAges[player.UserId] or 1
end

function PlayerStateService.CleanupPlayer(player: Player)
	playerAges[player.UserId] = nil
	loadStatus[player.UserId] = nil
	loadErrors[player.UserId] = nil
	playerInitialized[player.UserId] = nil
	sessionIds[player.UserId] = nil
	sessionRevisions[player.UserId] = nil
	testSeededUsers[player.UserId] = nil
	saveInProgress[player.UserId] = nil
end

function PlayerStateService.TryAdvanceAge(player: Player): (boolean, string?)
	if not PlayerStateService.IsSessionActive(player) then
		return false, "Kayıt oturumu aktif değil"
	end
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
