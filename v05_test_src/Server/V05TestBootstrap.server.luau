--!strict
-- V05TestBootstrap.server.luau
-- R20-A (Görev E & I): Isolated Studio-only V0.5 prototype test bootstrap.
-- Mounted ONLY by v05_test.project.json (NEVER by active v7 default.project.json!).
-- Uses isolated DataStore namespace "IdleKingdoms_V05_IsolatedTest_V1".

local RunService = game:GetService("RunService")
if not RunService:IsStudio() then
	warn("[V05TestBootstrap] Aborted: V0.5 isolated test harness is STRICTLY Studio-only!")
	return
end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")

local TEST_DATASTORE_NAME = "IdleKingdoms_V05_IsolatedTest_V1"
local dsOk, testStore = pcall(function()
	return DataStoreService:GetDataStore(TEST_DATASTORE_NAME)
end)

-- Safe in-memory fallback when Studio API Services are disabled in local place
local memoryFallback: { [string]: any } = {}
local adapter: any = {}
function adapter:GetAsync(key: string)
	if dsOk and testStore then
		return testStore:GetAsync(key)
	end
	return memoryFallback[key]
end
function adapter:UpdateAsync(key: string, transformFn: (any) -> any?)
	if dsOk and testStore then
		return testStore:UpdateAsync(key, transformFn)
	end
	local nextVal = transformFn(memoryFallback[key])
	if nextVal ~= nil then
		memoryFallback[key] = nextVal
	end
	return memoryFallback[key]
end

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Services = ServerScriptService:WaitForChild("Services")
local V05RuntimeFolder = ServerScriptService:WaitForChild("V05Runtime")

local Persistence = Services:WaitForChild("Persistence")
local Progression = Services:WaitForChild("Progression")
local Economy = Services:WaitForChild("Economy")
local Construction = Services:WaitForChild("Construction")
local Village = Services:WaitForChild("Village")
local Collection = Services:WaitForChild("Collection")
local Modifiers = Services:WaitForChild("Modifiers")
local World = Services:WaitForChild("World")
local Territory = Services:WaitForChild("Territory")
local Combat = Services:WaitForChild("Combat")
local Defense = Services:WaitForChild("Defense")
local King = Services:WaitForChild("King")
local Dungeon = Services:WaitForChild("Dungeon")
local Arena = Services:WaitForChild("Arena")

local V05GameRuntime = require(V05RuntimeFolder:WaitForChild("V05GameRuntime"))

local deps = {
	SchemaV8 = require(Persistence:WaitForChild("SchemaV8")),
	SchemaV8Migration = require(Persistence:WaitForChild("SchemaV8Migration")),
	DurableSettlement = require(Persistence:WaitForChild("DurableSettlement")),
	SessionFenceRejoin = require(Persistence:WaitForChild("SessionFenceRejoin")),
	MutationGuardV05 = require(Persistence:WaitForChild("MutationGuardV05")),
	ProgressionConfigV05 = require(Shared:WaitForChild("ProgressionConfigV05")),
	ProgressionResolver = require(Progression:WaitForChild("ProgressionResolver")),
	KingdomMergeService = require(Progression:WaitForChild("KingdomMergeService")),
	EconomyConfigV05 = require(Shared:WaitForChild("EconomyConfigV05")),
	EconomyLedgerService = require(Economy:WaitForChild("EconomyLedgerService")),
	ConstructionConfigV05 = require(Shared:WaitForChild("ConstructionConfigV05")),
	ConstructionService = require(Construction:WaitForChild("ConstructionService")),
	VillageConfigV05 = require(Shared:WaitForChild("VillageConfigV05")),
	VillageNpcService = require(Village:WaitForChild("VillageNpcService")),
	CollectionCatalogV05 = require(Shared:WaitForChild("CollectionCatalogV05")),
	CollectionService = require(Collection:WaitForChild("CollectionService")),
	ModifierConfigV05 = require(Shared:WaitForChild("ModifierConfigV05")),
	ModifierServiceV05 = require(Modifiers:WaitForChild("ModifierServiceV05")),
	WorldConfigV05 = require(Shared:WaitForChild("WorldConfigV05")),
	DynamicWorldService = require(World:WaitForChild("DynamicWorldService")),
	TerritoryConfigV05 = require(Shared:WaitForChild("TerritoryConfigV05")),
	TerritoryConquestService = require(Territory:WaitForChild("TerritoryConquestService")),
	CombatConfigV05 = require(Shared:WaitForChild("CombatConfigV05")),
	ArmyCombatServiceV05 = require(Combat:WaitForChild("ArmyCombatServiceV05")),
	DefenseConfigV05 = require(Shared:WaitForChild("DefenseConfigV05")),
	DefenseRaidService = require(Defense:WaitForChild("DefenseRaidService")),
	KingConfigV05 = require(Shared:WaitForChild("KingConfigV05")),
	KingServiceV05 = require(King:WaitForChild("KingServiceV05")),
	WorldEventsConfigV05 = require(Shared:WaitForChild("WorldEventsConfigV05")),
	WorldEventsService = require(World:WaitForChild("WorldEventsService")),
	DungeonConfigV05 = require(Shared:WaitForChild("DungeonConfigV05")),
	DungeonService = require(Dungeon:WaitForChild("DungeonService")),
	MarketWheelConfigV05 = require(Shared:WaitForChild("MarketWheelConfigV05")),
	MarketWheelBuffService = require(Economy:WaitForChild("MarketWheelBuffService")),
	ProgressionMetaConfigV05 = require(Shared:WaitForChild("ProgressionMetaConfigV05")),
	ProgressionMetaService = require(Progression:WaitForChild("ProgressionMetaService")),
	ArenaConfigV05 = require(Shared:WaitForChild("ArenaConfigV05")),
	ArenaDuelServiceV05 = require(Arena:WaitForChild("ArenaDuelServiceV05")),
}

local worldRunId = "V05_STUDIO_" .. HttpService:GenerateGUID(false)
local okRt, runtime = V05GameRuntime.CreateRuntime({
	worldRunId = worldRunId,
	worldSeed = 20261214,
	adapter = adapter,
	deps = deps,
	now = os.time(),
})
if not okRt then
	error("[V05TestBootstrap] Failed to initialize V05GameRuntime")
end

-- Create isolated V0.5 test remotes (separate from active v7 Remotes!)
local remotesFolder = Instance.new("Folder")
remotesFolder.Name = "V05TestRemotes"
remotesFolder.Parent = ReplicatedStorage

local dispatchRemote = Instance.new("RemoteFunction")
dispatchRemote.Name = "DispatchAction"
dispatchRemote.Parent = remotesFolder

local snapshotRemote = Instance.new("RemoteEvent")
snapshotRemote.Name = "SnapshotUpdated"
snapshotRemote.Parent = remotesFolder

local function pushSnapshot(player: Player)
	local snap = runtime:BuildClientSnapshot(player.UserId, os.time())
	if snap then
		snapshotRemote:FireClient(player, snap)
	end
end

dispatchRemote.OnServerInvoke = function(player: Player, actionName: string, payload: any)
	if type(actionName) ~= "string" then
		return { ok = false, reason = "InvalidActionName" }
	end
	local ok, res = runtime:DispatchAction(player.UserId, actionName, if type(payload) == "table" then payload else {}, os.time())
	pushSnapshot(player)
	return { ok = ok, result = res }
end

Players.PlayerAdded:Connect(function(player: Player)
	local okJ = runtime:JoinPlayer(player.UserId, os.time())
	if okJ then
		pushSnapshot(player)
	end
end)

Players.PlayerRemoving:Connect(function(player: Player)
	runtime:DisconnectPlayer(player.UserId, os.time())
end)

-- 1 Hz server tick loop for online potions, workerless production, node respawns, rejoin expiry
task.spawn(function()
	while true do
		task.wait(1)
		runtime:Tick(1, os.time())
		for _, p in ipairs(Players:GetPlayers()) do
			pushSnapshot(p)
		end
	end
end)

print("[V05TestBootstrap] Isolated Studio V0.5 Runtime ready | worldRunId=" .. worldRunId .. " | ds=" .. TEST_DATASTORE_NAME)
