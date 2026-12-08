-- ServerScriptService/Services/BuildingService.luau
-- Server-authoritative building placement, footprint validation, and population capacity

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ContentCatalog = require(Shared:WaitForChild("ContentCatalog"))
local GridMath = require(Shared:WaitForChild("GridMath"))

local PlotService = require(script.Parent.PlotService)
local EconomyService = require(script.Parent.EconomyService)
local NavigationService = require(script.Parent.NavigationService)
local ResourceService = require(script.Parent.ResourceService)
local ModifierService = require(script.Parent.ModifierService)
local UnitCommands = require(Shared:WaitForChild("UnitCommands"))

local BuildingService = {}

export type CampRecord = {
	id: string,
	definitionId: string,
	buildingVariantId: string?,
	level: number,
	ownerUserId: number,
	regionId: string,
	resourceType: string,
	worldPos: Vector3,
	anchorNx: number?,
	anchorNz: number?,
	dropoffPos: Vector3,
	workerCapacity: number,
	searchRadius: number,
	active: boolean, -- Strictly player manual active/paused toggle (W5 Section 8)
	threatState: string, -- "Safe" | "Threatened" | "UnderAttack" | "Recovering"
	recoverTimer: number,
	pendingPlacement: boolean?,
	navCells: { Vector3 },
	model: Model?,
}

export type DefenseRecord = {
	id: string,
	definitionId: string,
	buildingVariantId: string?,
	structureCategory: string,
	level: number,
	ownerUserId: number,
	regionId: string,
	worldPos: Vector3,
	anchorNx: number?,
	anchorNz: number?,
	pendingPlacement: boolean?,
	navCells: { Vector3 },
	model: Model?,
}

type BuildingRecord = {
	id: string,
	definitionId: string,
	buildingVariantId: string?,
	gx: number,
	gz: number,
	sizeX: number,
	sizeZ: number,
	level: number,
	model: Model?,
}

local hasContentProvider: ((Player, string) -> boolean)? = nil

export type ManagementHooks = {
	getCivRunId: ((Player) -> string?)?,
	isSessionValid: ((Player) -> (boolean, string?))?,
	getPopulationUsed: ((Player) -> number)?,
	getSoldierCount: ((Player) -> number)?,
	hasActiveOrPendingProduction: ((Player, string) -> boolean)?,
	removeProductionJob: ((Player, string) -> ())?,
	flushPassiveIncome: ((Player) -> ())?,
	onCampDemolished: ((Player, string) -> ())?,
	onDefenseDemolished: ((Player, string) -> ())?,
}

local managementHooks: ManagementHooks = {}
local demolishDedupRings: { [number]: { map: { [string]: boolean }, queue: { string } } } = {}
local MAX_DEMOLISH_DEDUP = 64

function BuildingService.SetHasContentProvider(fn: ((Player, string) -> boolean)?)
	hasContentProvider = fn
end

function BuildingService.SetManagementHooks(hooks: ManagementHooks)
	managementHooks = hooks or {}
end

local function isDuplicateDemolishRequest(userId: number, key: string): boolean
	local rec = demolishDedupRings[userId]
	return rec ~= nil and rec.map[key] == true
end

local function recordDemolishRequest(userId: number, key: string)
	local rec = demolishDedupRings[userId]
	if not rec then
		rec = { map = {}, queue = {} }
		demolishDedupRings[userId] = rec
	end
	if not rec.map[key] then
		rec.map[key] = true
		table.insert(rec.queue, key)
		while #rec.queue > MAX_DEMOLISH_DEDUP do
			local oldest = table.remove(rec.queue, 1)
			if oldest then
				rec.map[oldest] = nil
			end
		end
	end
end

local function resolveSavedBuildingVariant(definitionId: string, rawVariantId: any): string?
	if type(rawVariantId) == "string" and Config.RNG.BUILDING_VARIANTS then
		local vDef = Config.RNG.BUILDING_VARIANTS[rawVariantId]
		if vDef and vDef.baseType == definitionId and vDef.enabled ~= false then
			return vDef.id
		end
	end
	return ContentCatalog.GetDefaultBuildingVariant(definitionId)
end

local function validateBuildingVariantForPlace(player: Player, definitionId: string, variantId: any?): (boolean, string?, string?)
	if variantId == nil then
		return true, nil, ContentCatalog.GetDefaultBuildingVariant(definitionId)
	end
	if type(variantId) ~= "string" or variantId == "" then
		return false, "Geçersiz bina varyantı", nil
	end
	local vDef = Config.RNG.BUILDING_VARIANTS and Config.RNG.BUILDING_VARIANTS[variantId]
	if not vDef or vDef.enabled == false then
		return false, "Bilinmeyen veya devre dışı bina varyantı", nil
	end
	if vDef.baseType ~= definitionId then
		return false, "Bina varyantı seçilen bina türüyle uyuşmuyor", nil
	end
	if hasContentProvider and not hasContentProvider(player, variantId) then
		return false, "Bu bina varyantına sahip değilsin", nil
	end
	local uOk, uErr = BuildingService.CheckUnlockAccess(player, vDef)
	if not uOk then
		return false, uErr, nil
	end
	return true, nil, vDef.id
end

local playerBuildings: { [number]: { BuildingRecord } } = {}
local playerCamps: { [number]: { CampRecord } } = {}
local campsById: { [string]: CampRecord } = {}
local playerDefenses: { [number]: { DefenseRecord } } = {}
local defensesById: { [string]: DefenseRecord } = {}
local nextBuildingSeq = 0
local nextCampSeq = 0
local nextDefenseSeq = 0

local function makePart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		(part :: any)[k] = v
	end
	return part
end

local function spawnHouseModel(parent: Instance, worldPos: Vector3, buildingId: string): Model
	local model = Instance.new("Model")
	model.Name = buildingId

	local walls = makePart({
		Name = "Walls",
		Size = Vector3.new(Config.CELL_SIZE * 0.78, 3.6, Config.CELL_SIZE * 0.78),
		Position = worldPos + Vector3.new(0, 1.8, 0),
		Color = Color3.fromRGB(230, 212, 184),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	makePart({
		Name = "Roof",
		Size = Vector3.new(Config.CELL_SIZE * 0.88, 1.6, Config.CELL_SIZE * 0.88),
		Position = walls.Position + Vector3.new(0, 2.5, 0),
		Color = Color3.fromRGB(186, 78, 62),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	makePart({
		Name = "Door",
		Size = Vector3.new(1.1, 1.9, 0.2),
		Position = walls.Position + Vector3.new(0, -0.85, Config.CELL_SIZE * 0.39),
		Color = Color3.fromRGB(110, 72, 42),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	model.PrimaryPart = walls
	model.Parent = parent
	return model
end

local function spawnBarracksModel(parent: Instance, worldPos: Vector3, buildingId: string): Model
	local model = Instance.new("Model")
	model.Name = buildingId

	local walls = makePart({
		Name = "Walls",
		Size = Vector3.new(Config.CELL_SIZE * 0.84, 4.0, Config.CELL_SIZE * 0.84),
		Position = worldPos + Vector3.new(0, 2.0, 0),
		Color = Color3.fromRGB(116, 122, 134),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	makePart({
		Name = "Roof",
		Size = Vector3.new(Config.CELL_SIZE * 0.9, 1.4, Config.CELL_SIZE * 0.9),
		Position = walls.Position + Vector3.new(0, 2.7, 0),
		Color = Color3.fromRGB(168, 44, 44),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	model.PrimaryPart = walls
	model.Parent = parent
	return model
end

local function applyHouseLevelVisual(model: Model?, level: number)
	if not model then
		return
	end
	local roof = model:FindFirstChild("Roof")
	if roof and roof:IsA("BasePart") then
		if level >= 3 then
			roof.Color = Color3.fromRGB(212, 166, 48) -- Royal Gold Lv.3
		elseif level >= 2 then
			roof.Color = Color3.fromRGB(58, 92, 168) -- Stone Blue Lv.2
		else
			roof.Color = Color3.fromRGB(186, 78, 62) -- Terracotta Lv.1
		end
	end
	local walls = model:FindFirstChild("Walls")
	if walls and walls:IsA("BasePart") then
		if level >= 3 then
			walls.Color = Color3.fromRGB(238, 232, 214)
		elseif level >= 2 then
			walls.Color = Color3.fromRGB(214, 218, 226)
		else
			walls.Color = Color3.fromRGB(230, 212, 184)
		end
	end
end

local function applyBuildingVariantVisual(model: Model?, buildingVariantId: string?)
	if not model or type(buildingVariantId) ~= "string" then
		return
	end
	model:SetAttribute("BuildingVariantId", buildingVariantId)
	local vDef = Config.RNG.BUILDING_VARIANTS and Config.RNG.BUILDING_VARIANTS[buildingVariantId]
	if vDef and vDef.visualRef and vDef.visualRef.roofTint and buildingVariantId ~= "StandardHouse" then
		local roof = model:FindFirstChild("Roof") or model:FindFirstChild("CampRoof")
		if roof and roof:IsA("BasePart") then
			roof.Color = vDef.visualRef.roofTint
		end
	end
end

local function spawnStableModel(parentFolder: Instance, worldPos: Vector3, buildingId: string): Model
	local model = Instance.new("Model")
	model.Name = buildingId

	local base = makePart({
		Name = "Base",
		Size = Vector3.new(10.2, 4.0, 10.2),
		Position = worldPos + Vector3.new(0, 2.0, 0),
		Color = Color3.fromRGB(152, 104, 62),
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	makePart({
		Name = "Roof",
		Size = Vector3.new(11.0, 1.8, 11.0),
		Position = base.Position + Vector3.new(0, 2.9, 0),
		Color = Color3.fromRGB(168, 122, 46),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	makePart({
		Name = "ArchGate",
		Size = Vector3.new(4.2, 3.0, 0.8),
		Position = base.Position + Vector3.new(0, -0.4, 5.1),
		Color = Color3.fromRGB(78, 52, 30),
		Material = Enum.Material.Wood,
		Parent = model,
	})

	model.PrimaryPart = base
	model.Parent = parentFolder
	return model
end

local function spawnArcheryRangeModel(parentFolder: Instance, worldPos: Vector3, buildingId: string): Model
	local model = Instance.new("Model")
	model.Name = buildingId

	local base = makePart({
		Name = "Base",
		Size = Vector3.new(10.2, 3.8, 10.2),
		Position = worldPos + Vector3.new(0, 1.9, 0),
		Color = Color3.fromRGB(134, 96, 58),
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	makePart({
		Name = "Roof",
		Size = Vector3.new(11.0, 1.6, 11.0),
		Position = base.Position + Vector3.new(0, 2.7, 0),
		Color = Color3.fromRGB(54, 138, 82),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	makePart({
		Name = "TargetBoard",
		Size = Vector3.new(2.8, 2.8, 0.5),
		Position = base.Position + Vector3.new(0, 0.2, 5.2),
		Color = Color3.fromRGB(224, 66, 54),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	model.PrimaryPart = base
	model.Parent = parentFolder
	return model
end

local function spawnMageAcademyModel(parentFolder: Instance, worldPos: Vector3, buildingId: string): Model
	local model = Instance.new("Model")
	model.Name = buildingId

	local base = makePart({
		Name = "Base",
		Size = Vector3.new(10.2, 4.4, 10.2),
		Position = worldPos + Vector3.new(0, 2.2, 0),
		Color = Color3.fromRGB(92, 84, 118),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	makePart({
		Name = "Roof",
		Size = Vector3.new(10.8, 2.2, 10.8),
		Position = base.Position + Vector3.new(0, 3.3, 0),
		Color = Color3.fromRGB(116, 62, 186),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	makePart({
		Name = "ArcaneOrb",
		Size = Vector3.new(2.2, 2.2, 2.2),
		Position = base.Position + Vector3.new(0, 5.4, 0),
		Color = Color3.fromRGB(162, 114, 255),
		Material = Enum.Material.Neon,
		Parent = model,
	})

	model.PrimaryPart = base
	model.Parent = parentFolder
	return model
end

local function spawnMarketModel(parentFolder: Instance, worldPos: Vector3, buildingId: string): Model
	local model = Instance.new("Model")
	model.Name = buildingId

	local base = makePart({
		Name = "Base",
		Size = Vector3.new(10.0, 3.2, 10.0),
		Position = worldPos + Vector3.new(0, 1.6, 0),
		Color = Color3.fromRGB(168, 134, 88),
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	makePart({
		Name = "Roof",
		Size = Vector3.new(11.0, 1.4, 11.0),
		Position = base.Position + Vector3.new(0, 2.3, 0),
		Color = Color3.fromRGB(198, 152, 42),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	model.PrimaryPart = base
	model.Parent = parentFolder
	return model
end

local function spawnIronSmelterModel(parentFolder: Instance, worldPos: Vector3, buildingId: string): Model
	local model = Instance.new("Model")
	model.Name = buildingId

	local base = makePart({
		Name = "FurnaceBase",
		Size = Vector3.new(9.6, 4.0, 9.6),
		Position = worldPos + Vector3.new(0, 2.0, 0),
		Color = Color3.fromRGB(78, 76, 82),
		Material = Enum.Material.Slate,
		Parent = model,
	})
	makePart({
		Name = "Chimney",
		Size = Vector3.new(2.8, 4.6, 2.8),
		Position = base.Position + Vector3.new(-2.2, 3.8, -2.2),
		Color = Color3.fromRGB(62, 60, 66),
		Material = Enum.Material.Brick,
		Parent = model,
	})
	makePart({
		Name = "ForgeGlow",
		Size = Vector3.new(3.2, 1.8, 0.5),
		Position = base.Position + Vector3.new(0, -0.5, 4.7),
		Color = Color3.fromRGB(242, 116, 38),
		Material = Enum.Material.Neon,
		Parent = model,
	})

	model.PrimaryPart = base
	model.Parent = parentFolder
	return model
end

local function placeInternal(player: Player, plotId: number, plotOrigin: Vector3, def: any, gx: number, gz: number, level: number?, buildingVariantId: string?): boolean
	nextBuildingSeq += 1
	local buildingId = def.id .. "_" .. tostring(nextBuildingSeq)
	local lv = level or 1
	local varId = resolveSavedBuildingVariant(def.id, buildingVariantId)
	local vDef = varId and Config.RNG.BUILDING_VARIANTS and Config.RNG.BUILDING_VARIANTS[varId]
	local baseLabel = if vDef and varId ~= "StandardHouse" then (vDef.displayName or def.name) else def.name

	local occupied = PlotService.Occupy(plotId, gx, gz, def.sizeX, def.sizeZ, {
		kind = "Building",
		id = buildingId,
		label = baseLabel .. (if lv > 1 then (" Lv." .. tostring(lv)) else ""),
	})
	if not occupied then
		return false
	end

	local spawnedModel: Model? = nil
	local buildingsFolder = PlotService.GetBuildingsFolder(plotId)
	if buildingsFolder then
		local worldPos = GridMath.footprintToWorld(plotOrigin, gx, gz, def.sizeX, def.sizeZ, 0.5)
		if def.id == "Barracks" then
			spawnedModel = spawnBarracksModel(buildingsFolder, worldPos, buildingId)
		elseif def.id == "Stable" then
			spawnedModel = spawnStableModel(buildingsFolder, worldPos, buildingId)
		elseif def.id == "ArcheryRange" then
			spawnedModel = spawnArcheryRangeModel(buildingsFolder, worldPos, buildingId)
		elseif def.id == "MageAcademy" then
			spawnedModel = spawnMageAcademyModel(buildingsFolder, worldPos, buildingId)
		elseif def.id == "Market" then
			spawnedModel = spawnMarketModel(buildingsFolder, worldPos, buildingId)
		elseif def.id == "IronSmelter" then
			spawnedModel = spawnIronSmelterModel(buildingsFolder, worldPos, buildingId)
		else
			spawnedModel = spawnHouseModel(buildingsFolder, worldPos, buildingId)
			applyHouseLevelVisual(spawnedModel, lv)
			applyBuildingVariantVisual(spawnedModel, varId)
		end
	end

	local list = playerBuildings[player.UserId]
	if not list then
		list = {}
		playerBuildings[player.UserId] = list
	end
	table.insert(list, {
		id = buildingId,
		definitionId = def.id,
		buildingVariantId = varId,
		gx = gx,
		gz = gz,
		sizeX = def.sizeX,
		sizeZ = def.sizeZ,
		level = lv,
		model = spawnedModel,
	})
	return true
end

function BuildingService.InitPlayer(player: Player, savedBuildings: { any }?)
	playerBuildings[player.UserId] = {}
	local plot = PlotService.GetPlotForPlayer(player)
	if not plot then
		return
	end

	if savedBuildings and #savedBuildings > 0 then
		for _, b in ipairs(savedBuildings) do
			local def = b.definitionId and Config.BUILDINGS[b.definitionId]
			if def and def.buildable and not def.worldPlacement and type(b.gx) == "number" and type(b.gz) == "number" then
				placeInternal(player, plot.plotId, plot.origin, def, b.gx, b.gz, tonumber(b.level) or 1, b.buildingVariantId)
			end
		end
	else
		-- Spawn 1 free starting StandardHouse at (5, 7) -> Keep (+2) + House (+2) = 4 starting capacity
		local houseDef = Config.BUILDINGS.House
		placeInternal(player, plot.plotId, plot.origin, houseDef, 5, 7, 1, "StandardHouse")
	end
end

function BuildingService.SerializeBuildings(player: Player)
	local out = {}
	local list = playerBuildings[player.UserId] or {}
	for _, rec in ipairs(list) do
		table.insert(out, {
			definitionId = rec.definitionId,
			buildingVariantId = rec.buildingVariantId,
			gx = rec.gx,
			gz = rec.gz,
			level = rec.level or 1,
		})
	end
	return out
end

-- P2 / G5.4: Read-only list of genuinely built, owned village buildings (never camps or empty slots)
function BuildingService.GetVillageBuildings(player: Player): { { id: string, definitionId: string, buildingVariantId: string?, level: number, gx: number, gz: number } }
	local out = {}
	for _, rec in ipairs(playerBuildings[player.UserId] or {}) do
		table.insert(out, {
			id = rec.id,
			definitionId = rec.definitionId,
			buildingVariantId = rec.buildingVariantId,
			level = rec.level or 1,
			gx = rec.gx,
			gz = rec.gz,
		})
	end
	return out
end

function BuildingService.GetBuildingDetails(player: Player): { [string]: any }
	local out: { [string]: any } = {}
	local mult = ModifierService.GetGoldIncomeMultiplier(player)
	local taxUnlocked = ModifierService.IsTaxationUnlocked(player)
	for _, rec in ipairs(playerBuildings[player.UserId] or {}) do
		local def = Config.BUILDINGS[rec.definitionId]
		if def then
			local lv = rec.level or 1
			local maxLv = def.maxLevel or 1
			local nextLv = lv + 1
			local nextCost = if lv < maxLv then ((def.upgradeCosts and def.upgradeCosts[nextLv]) or def.upgradeCost) else nil
			local curBaseGold = ModifierService.GetBuildingPassiveGoldRate(rec.definitionId, lv, rec.buildingVariantId)
			local nextBaseGold = if lv < maxLv then ModifierService.GetBuildingPassiveGoldRate(rec.definitionId, nextLv, rec.buildingVariantId) else curBaseGold
			local vDef = rec.buildingVariantId and Config.RNG.BUILDING_VARIANTS and Config.RNG.BUILDING_VARIANTS[rec.buildingVariantId]
			out[rec.id] = {
				id = rec.id,
				definitionId = rec.definitionId,
				buildingVariantId = rec.buildingVariantId,
				variantName = if vDef then (vDef.displayName or vDef.name) else nil,
				name = if vDef and rec.buildingVariantId ~= "StandardHouse" then (vDef.displayName or def.name) else def.name,
				level = lv,
				maxLevel = maxLv,
				populationBonus = ModifierService.GetBuildingPopulationBonus(rec.definitionId, lv, rec.buildingVariantId),
				nextUpgradeCost = nextCost,
				currentBaseGoldPerMin = curBaseGold,
				nextBaseGoldPerMin = nextBaseGold,
				currentGoldPerMin = if taxUnlocked then curBaseGold * mult else 0,
				nextGoldPerMin = if taxUnlocked then nextBaseGold * mult else 0,
			}
		end
	end
	return out
end

function BuildingService.GetHouseCount(player: Player): number
	local count = 0
	local list = playerBuildings[player.UserId] or {}
	for _, rec in ipairs(list) do
		if rec.definitionId == "House" then
			count += 1
		end
	end
	return count
end

function BuildingService.HasBuilding(player: Player, definitionId: string): boolean
	local list = playerBuildings[player.UserId] or {}
	for _, rec in ipairs(list) do
		if rec.definitionId == definitionId then
			return true
		end
	end
	return false
end

function BuildingService.GetArmyCapacity(player: Player): number
	local cap = 0
	local list = playerBuildings[player.UserId] or {}
	for _, rec in ipairs(list) do
		local def = Config.BUILDINGS[rec.definitionId]
		if def and def.armyCapacityBonus then
			cap += def.armyCapacityBonus
		end
	end
	return cap
end

function BuildingService.CleanupPlayer(player: Player)
	playerBuildings[player.UserId] = nil
	local camps = playerCamps[player.UserId]
	if camps then
		for _, c in ipairs(camps) do
			if c.model then
				c.model:Destroy()
				c.model = nil
			end
			for _, cellPos in ipairs(c.navCells) do
				NavigationService.ClearWorldObstacle(cellPos)
			end
			campsById[c.id] = nil
		end
	end
	playerCamps[player.UserId] = nil
	local defs = playerDefenses[player.UserId]
	if defs then
		for _, d in ipairs(defs) do
			if d.model then
				d.model:Destroy()
				d.model = nil
			end
			for _, cellPos in ipairs(d.navCells) do
				NavigationService.ClearWorldObstacle(cellPos)
			end
			defensesById[d.id] = nil
		end
	end
	playerDefenses[player.UserId] = nil
	demolishDedupRings[player.UserId] = nil
end

-- Data-driven building limit check via unified ModifierService (P1)
function BuildingService.GetBuildingLimit(player: Player, definitionId: string): number?
	return ModifierService.GetBuildingLimit(player, definitionId)
end

function BuildingService.GetBuildingCount(player: Player, definitionId: string): number
	local count = 0
	for _, rec in ipairs(playerBuildings[player.UserId] or {}) do
		if rec.definitionId == definitionId then
			count += 1
		end
	end
	for _, c in ipairs(playerCamps[player.UserId] or {}) do
		if c.definitionId == definitionId then
			count += 1
		end
	end
	for _, d in ipairs(playerDefenses[player.UserId] or {}) do
		if d.definitionId == definitionId then
			count += 1
		end
	end
	return count
end

local function spawnCampModel(camp: CampRecord, def: any): Model
	local world = workspace:FindFirstChild("World")
	local folder = world and world:FindFirstChild("Camps")
	if world and not folder then
		folder = Instance.new("Folder")
		folder.Name = "Camps"
		folder.Parent = world
	end

	local model = Instance.new("Model")
	model.Name = camp.id
	model:SetAttribute("CampId", camp.id)
	model:SetAttribute("OwnerUserId", camp.ownerUserId)
	model:SetAttribute("RegionId", camp.regionId)
	model:SetAttribute("DefId", camp.definitionId)

	local isLumber = camp.definitionId == "LumberCamp"
	local base = makePart({
		Name = "CampBase",
		Size = Vector3.new(10, 3.2, 10),
		Position = camp.worldPos + Vector3.new(0, 1.6, 0),
		Color = if isLumber then Color3.fromRGB(142, 96, 56) else Color3.fromRGB(110, 118, 128),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	local vDef = camp.buildingVariantId and Config.RNG.BUILDING_VARIANTS and Config.RNG.BUILDING_VARIANTS[camp.buildingVariantId]
	local roofColor = (vDef and vDef.visualRef and vDef.visualRef.roofTint)
		or (if isLumber then Color3.fromRGB(56, 134, 68) else Color3.fromRGB(74, 104, 152))
	makePart({
		Name = "CampRoof",
		Size = Vector3.new(10.8, 1.4, 10.8),
		Position = base.Position + Vector3.new(0, 2.3, 0),
		Color = roofColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(160, 26)
	bb.StudsOffset = Vector3.new(0, 4.5, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 260
	bb.Parent = base
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(22, 30, 42)
	lbl.BackgroundTransparency = 0.2
	lbl.TextColor3 = Color3.fromRGB(245, 248, 255)
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 11
	local campLabelName = if vDef and camp.buildingVariantId ~= "StandardLumberCamp" and camp.buildingVariantId ~= "StandardMiningCamp"
		then (vDef.displayName or def.name)
		else def.name
	lbl.Text = campLabelName .. " Lv." .. tostring(camp.level)
	lbl.Parent = bb
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = lbl

	model:SetAttribute("BuildingVariantId", camp.buildingVariantId or "")
	model.PrimaryPart = base
	model.Parent = folder or workspace
	return model
end

local function findRegionForPos(pos: Vector3): string?
	for regId, rDef in pairs(Config.REGIONS) do
		local b = rDef.WorldBounds
		if pos.X >= b.MinX and pos.X <= b.MaxX and pos.Z >= b.MinZ and pos.Z <= b.MaxZ then
			return regId
		end
	end
	return nil
end

-- W4.1: Generalized data-driven world footprint validator (supports any sizeX x sizeZ, drift-free center->anchor inverse, dropoff reachability & existing camp access protection)
local function doesCellBlockExistingCampDropoff(cx: number, cz: number): boolean
	for _, camp in pairs(campsById) do
		if not camp.pendingPlacement and camp.dropoffPos then
			local dx, dz = NavigationService.WorldToNav(camp.dropoffPos)
			if dx == cx and dz == cz then
				return true
			end
		end
	end
	return false
end

local function validateWorldFootprint(
	worldPos: Vector3,
	regionId: string,
	sizeX: number,
	sizeZ: number,
	needDropoff: boolean,
	forcedAnchorNx: number?,
	forcedAnchorNz: number?
): (boolean, { Vector3 }?, Vector3?, string?, number?, number?)
	local rDef = Config.REGIONS[regionId]
	if not rDef then
		return false, nil, nil, "Geçersiz bölge", nil, nil
	end
	local b = rDef.WorldBounds
	local cell = Config.CELL_SIZE
	-- Exact inverse of center = (nx + (sizeX - 1)/2) * cell so save -> reload has ZERO drift (W4.1 Section 5)
	local nx = forcedAnchorNx or math.floor(worldPos.X / cell - (sizeX - 1) * 0.5 + 0.5)
	local nz = forcedAnchorNz or math.floor(worldPos.Z / cell - (sizeZ - 1) * 0.5 + 0.5)

	local cells: { Vector3 } = {}
	local footprintSet: { [string]: boolean } = {}
	for dx = 0, sizeX - 1 do
		for dz = 0, sizeZ - 1 do
			local cx, cz = nx + dx, nz + dz
			local wp = NavigationService.NavToWorld(cx, cz, 0.5)
			if wp.X < b.MinX or wp.X > b.MaxX or wp.Z < b.MinZ or wp.Z > b.MaxZ then
				return false, nil, nil, "Yapı bölge sınırları dışında", nil, nil
			end
			if not NavigationService.IsWalkableNav(cx, cz) then
				return false, nil, nil, "Alan dolu (bina veya kaynak çakışması)", nil, nil
			end
			if ResourceService.IsOnProtectedRoad(wp) then
				return false, nil, nil, "Korunan yol üzerine yapı kurulamaz", nil, nil
			end
			if ResourceService.IsInsideAnyPlot(wp) then
				return false, nil, nil, "Ana köy içine dış dünya yapısı kurulamaz", nil, nil
			end
			if doesCellBlockExistingCampDropoff(cx, cz) then
				return false, nil, nil, "Mevcut kampın teslimat erişimi kapatılamaz", nil, nil
			end
			footprintSet[tostring(cx) .. "," .. tostring(cz)] = true
			table.insert(cells, wp)
		end
	end

	local dropoff: Vector3? = nil
	if needDropoff then
		-- Region approach reference point on the protected center road toward this region
		local approachRef = Vector3.new(if (b.MinX + b.MaxX) * 0.5 < 0 then -102 else 102, 0.5, 0)
		local candidateAdj: { { number } } = {}
		for dx = -1, sizeX do
			for dz = -1, sizeZ do
				if dx == -1 or dx == sizeX or dz == -1 or dz == sizeZ then
					if not ((dx == -1 or dx == sizeX) and (dz == -1 or dz == sizeZ)) then
						table.insert(candidateAdj, { dx, dz })
					end
				end
			end
		end
		for _, off in ipairs(candidateAdj) do
			local ax, az = nx + off[1], nz + off[2]
			if NavigationService.IsWalkableNav(ax, az) then
				local candPos = NavigationService.NavToWorld(ax, az, 0.5)
				if not ResourceService.IsInsideAnyPlot(candPos) then
					-- Verify actual reachability from region road approach (W4.1 Section 5)
					local _, okReach = NavigationService.ComputePath(approachRef, candPos)
					if okReach then
						dropoff = candPos
						break
					end
				end
			end
		end
		if not dropoff then
			return false, nil, nil, "Erişilebilir teslimat noktası bulunamadı", nil, nil
		end
	end

	return true, cells, dropoff, nil, nx, nz
end

local function createCampInternal(
	player: Player,
	def: any,
	regionId: string,
	cells: { Vector3 },
	dropoff: Vector3,
	forcedId: string?,
	level: number?,
	active: boolean?,
	anchorNx: number?,
	anchorNz: number?,
	buildingVariantId: string?
): CampRecord
	local sumX, sumZ = 0, 0
	for _, c in ipairs(cells) do
		sumX += c.X
		sumZ += c.Z
	end
	local centerPos = Vector3.new(sumX / #cells, 0.5, sumZ / #cells)
	local campId = forcedId
	if not campId then
		nextCampSeq += 1
		campId = def.id .. "_" .. tostring(player.UserId) .. "_" .. tostring(nextCampSeq)
	end
	for _, c in ipairs(cells) do
		NavigationService.SetWorldObstacle(c, campId)
	end

	local resolvedVarId = resolveSavedBuildingVariant(def.id, buildingVariantId)
	local camp: CampRecord = {
		id = campId,
		definitionId = def.id,
		buildingVariantId = resolvedVarId,
		level = level or 1,
		ownerUserId = player.UserId,
		regionId = regionId,
		resourceType = def.resourceType,
		worldPos = centerPos,
		anchorNx = anchorNx,
		anchorNz = anchorNz,
		dropoffPos = dropoff,
		workerCapacity = ModifierService.GetCampWorkerCapacity(def.id, resolvedVarId),
		searchRadius = def.searchRadius or 30,
		active = if active == nil then true else active,
		threatState = "Safe",
		recoverTimer = 0,
		navCells = cells,
		model = nil,
	}
	camp.model = spawnCampModel(camp, def)

	local list = playerCamps[player.UserId] or {}
	playerCamps[player.UserId] = list
	table.insert(list, camp)
	campsById[campId] = camp
	return camp
end

function BuildingService.TryPlaceWorldCamp(player: Player, definitionId: any, worldPos: any, variantId: any?): (boolean, string?, CampRecord?)
	if type(definitionId) ~= "string" or not UnitCommands.isValidWorldPos(worldPos) then
		return false, "Geçersiz kamp parametresi", nil
	end
	local def = Config.BUILDINGS[definitionId]
	if not def or not def.worldPlacement or def.structureCategory == "DefenseStructure" then
		return false, "Bu yapı üretim kampı olarak kurulamaz", nil
	end

	local unlockOk, unlockReason = BuildingService.CheckUnlockAccess(player, def)
	if not unlockOk then
		return false, unlockReason, nil
	end

	local varOk, varErr, chosenVarId = validateBuildingVariantForPlace(player, definitionId, variantId)
	if not varOk then
		return false, varErr, nil
	end

	local regionId = findRegionForPos(worldPos)
	local rDef = regionId and Config.REGIONS[regionId] or nil
	if not regionId or not rDef or not (def.allowedRegions and def.allowedRegions[regionId]) or not (rDef.BuildingPermissions and rDef.BuildingPermissions[definitionId]) then
		return false, "Bu kamp yalnızca izinli üretim bölgesine kurulabilir", nil
	end

	-- Enforce data-driven building limit (W3-T06)
	local limit = BuildingService.GetBuildingLimit(player, definitionId)
	local list = playerCamps[player.UserId] or {}
	local curCount = 0
	for _, c in ipairs(list) do
		if c.definitionId == definitionId then
			curCount += 1
		end
	end
	if limit and curCount >= limit then
		return false, string.format("%s sınırına ulaşıldı (%d/%d)", def.name, curCount, limit), nil
	end

	local okFoot, cells, dropoff, reason, anchorNx, anchorNz = validateWorldFootprint(worldPos, regionId, def.sizeX or 2, def.sizeZ or 2, true, nil, nil)
	if not okFoot or not cells or not dropoff then
		return false, reason or "Konum uygun değil", nil
	end

	local scaledCost = ModifierService.GetBuildingBuildCost(definitionId, chosenVarId)
	if not EconomyService.TrySpend(player, scaledCost) then
		return false, "Yetersiz kaynak", nil
	end

	local camp = createCampInternal(player, def, regionId, cells, dropoff, nil, 1, true, anchorNx, anchorNz, chosenVarId)
	return true, nil, camp
end

function BuildingService.GetCamp(campId: any): CampRecord?
	if type(campId) ~= "string" then
		return nil
	end
	return campsById[campId]
end

function BuildingService.GetPlayerCamps(player: Player): { CampRecord }
	return playerCamps[player.UserId] or {}
end

function BuildingService.GetAllActiveCamps(): { CampRecord }
	local out = {}
	for _, camp in pairs(campsById) do
		if not camp.pendingPlacement then
			table.insert(out, camp)
		end
	end
	return out
end

function BuildingService.GetPlacedCampCount(player: Player): number
	local count = 0
	for _, c in ipairs(playerCamps[player.UserId] or {}) do
		if not c.pendingPlacement then
			count += 1
		end
	end
	return count
end

function BuildingService.GetPlacedCampCountByType(player: Player, definitionId: string): number
	local count = 0
	for _, c in ipairs(playerCamps[player.UserId] or {}) do
		if not c.pendingPlacement and c.definitionId == definitionId then
			count += 1
		end
	end
	return count
end

function BuildingService.IsCampProductionBlockedByThreat(camp: CampRecord?): boolean
	if not camp then
		return false
	end
	return camp.threatState == "UnderAttack" or camp.threatState == "Recovering"
end

local mergeCountProvider: ((Player) -> number)? = nil
local ageProvider: ((Player) -> number)? = nil

function BuildingService.SetMergeCountProvider(fn: ((Player) -> number)?)
	mergeCountProvider = fn
end

function BuildingService.SetAgeProvider(fn: ((Player) -> number)?)
	ageProvider = fn
end

function BuildingService.GetBuildingCountAtMinLevel(player: Player, definitionId: string, minLevel: number?): number
	local minLv = tonumber(minLevel) or 1
	local count = 0
	for _, b in ipairs(playerBuildings[player.UserId] or {}) do
		if b.definitionId == definitionId and (b.level or 1) >= minLv then
			count += 1
		end
	end
	return count
end

function BuildingService.GetPlayerBuildingsByDef(player: Player, definitionId: string): { { id: string, definitionId: string, level: number, gx: number, gz: number } }
	local out = {}
	for _, b in ipairs(playerBuildings[player.UserId] or {}) do
		if b.definitionId == definitionId then
			table.insert(out, { id = b.id, definitionId = b.definitionId, level = b.level or 1, gx = b.gx, gz = b.gz })
		end
	end
	return out
end

function BuildingService.GetPlayerBuildingById(player: Player, buildingId: string): { id: string, definitionId: string, level: number }?
	for _, b in ipairs(playerBuildings[player.UserId] or {}) do
		if b.id == buildingId then
			return { id = b.id, definitionId = b.definitionId, level = b.level or 1 }
		end
	end
	return nil
end

-- W5 / W6.1 / M1 / G7.0 Unified server-side unlock check (enforces BOTH MinAge AND MinMerge when defined)
function BuildingService.CheckUnlockAccess(player: Player, def: any): (boolean, string?)
	local req = def and def.unlockRequirements
	if type(req) ~= "table" then
		return true, nil
	end
	if type(req.minAge) == "number" and req.minAge > 1 then
		local curAge = if ageProvider then ageProvider(player) else 1
		if curAge < req.minAge then
			return false, string.format("Bu içerik için Çağ %d gerekli (Mevcut: Çağ %d)", req.minAge, curAge)
		end
	end
	if type(req.minMerge) == "number" and req.minMerge > 0 then
		local mergeCount = if mergeCountProvider then mergeCountProvider(player) else 0
		if mergeCount < req.minMerge then
			if RunService:IsStudio() and Config.PROTOTYPE_ACCESS and Config.PROTOTYPE_ACCESS.STUDIO_TEST_UNLOCK_BYPASS == true then
				return true, nil
			end
			if def.id == "ArcherTower" and Config.PROTOTYPE_ACCESS and Config.PROTOTYPE_ACCESS.ALLOW_ARCHER_TOWER == true then
				return true, nil
			end
			return false, string.format("Bu içerik için Merge %d gerekli (Mevcut: %d)", req.minMerge, mergeCount)
		end
	end
	return true, nil
end

local function spawnDefenseModel(rec: DefenseRecord, def: any): Model
	local world = workspace:FindFirstChild("World")
	local folder = world and world:FindFirstChild("Defenses")
	if world and not folder then
		folder = Instance.new("Folder")
		folder.Name = "Defenses"
		folder.Parent = world
	end

	local model = Instance.new("Model")
	model.Name = rec.id
	model:SetAttribute("DefenseId", rec.id)
	model:SetAttribute("OwnerUserId", rec.ownerUserId)
	model:SetAttribute("RegionId", rec.regionId)
	model:SetAttribute("DefId", rec.definitionId)
	model:SetAttribute("BuildingVariantId", rec.buildingVariantId or "")

	local isMageTower = (rec.definitionId == "MageTower")
	local vDef = rec.buildingVariantId and Config.RNG.BUILDING_VARIANTS and Config.RNG.BUILDING_VARIANTS[rec.buildingVariantId]
	local defaultRoof = if isMageTower then Color3.fromRGB(124, 68, 204) else Color3.fromRGB(64, 138, 92)
	local roofColor = (vDef and vDef.visualRef and vDef.visualRef.roofTint) or defaultRoof
	local isStandardTower = (rec.buildingVariantId == "StandardArcherTower" or rec.buildingVariantId == "StandardMageTower")
	local towerLabelName = if vDef and not isStandardTower then (vDef.displayName or def.name) else def.name

	local base = makePart({
		Name = "TowerBase",
		Size = Vector3.new(4.4, 7.5, 4.4),
		Position = rec.worldPos + Vector3.new(0, 3.75, 0),
		Color = if isMageTower then Color3.fromRGB(98, 92, 126) else Color3.fromRGB(132, 138, 148),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	makePart({
		Name = "TowerTop",
		Size = Vector3.new(5.4, 1.4, 5.4),
		Position = base.Position + Vector3.new(0, 4.45, 0),
		Color = if isMageTower then Color3.fromRGB(78, 58, 124) else Color3.fromRGB(154, 102, 58),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	makePart({
		Name = "TowerRoof",
		Size = Vector3.new(4.6, 1.6, 4.6),
		Position = base.Position + Vector3.new(0, 5.95, 0),
		Color = roofColor,
		Material = if isMageTower then Enum.Material.Neon else Enum.Material.SmoothPlastic,
		Parent = model,
	})

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(155, 24)
	bb.StudsOffset = Vector3.new(0, 6.8, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 260
	bb.Parent = base
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(24, 34, 48)
	lbl.BackgroundTransparency = 0.2
	lbl.TextColor3 = Color3.fromRGB(235, 248, 235)
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 11
	lbl.Text = towerLabelName .. " Lv." .. tostring(rec.level)
	lbl.Parent = bb
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = lbl

	model.PrimaryPart = base
	model.Parent = folder or workspace
	return model
end

local function createDefenseInternal(
	player: Player,
	def: any,
	regionId: string,
	cells: { Vector3 },
	forcedId: string?,
	level: number?,
	anchorNx: number?,
	anchorNz: number?,
	buildingVariantId: string?
): DefenseRecord
	local sumX, sumZ = 0, 0
	for _, c in ipairs(cells) do
		sumX += c.X
		sumZ += c.Z
	end
	local centerPos = Vector3.new(sumX / #cells, 0.5, sumZ / #cells)
	local defId = forcedId
	if not defId then
		nextDefenseSeq += 1
		defId = def.id .. "_" .. tostring(player.UserId) .. "_" .. tostring(nextDefenseSeq)
	end
	for _, c in ipairs(cells) do
		NavigationService.SetWorldObstacle(c, defId)
	end

	local resolvedVarId = resolveSavedBuildingVariant(def.id, buildingVariantId)
	local rec: DefenseRecord = {
		id = defId,
		definitionId = def.id,
		buildingVariantId = resolvedVarId,
		structureCategory = def.structureCategory or "DefenseStructure",
		level = level or 1,
		ownerUserId = player.UserId,
		regionId = regionId,
		worldPos = centerPos,
		anchorNx = anchorNx,
		anchorNz = anchorNz,
		pendingPlacement = nil,
		navCells = cells,
		model = nil,
	}
	rec.model = spawnDefenseModel(rec, def)

	local list = playerDefenses[player.UserId] or {}
	playerDefenses[player.UserId] = list
	table.insert(list, rec)
	defensesById[defId] = rec
	return rec
end

local function hasNearbyOwnCamp(player: Player, regionId: string, worldPos: Vector3, maxDist: number): boolean
	for _, c in ipairs(playerCamps[player.UserId] or {}) do
		if not c.pendingPlacement and c.regionId == regionId then
			if (c.worldPos - worldPos).Magnitude <= maxDist then
				return true
			end
		end
	end
	return false
end

function BuildingService.TryPlaceDefenseStructure(player: Player, definitionId: any, worldPos: any, variantId: any?): (boolean, string?, DefenseRecord?)
	if type(definitionId) ~= "string" or not UnitCommands.isValidWorldPos(worldPos) then
		return false, "Geçersiz savunma yapısı parametresi", nil
	end
	local def = Config.BUILDINGS[definitionId]
	if not def or not def.worldPlacement or def.structureCategory ~= "DefenseStructure" then
		return false, "Bu yapı savunma kulesi olarak kurulamaz", nil
	end

	local accessOk, accessErr = BuildingService.CheckUnlockAccess(player, def)
	if not accessOk then
		return false, accessErr, nil
	end

	local varOk, varErr, chosenVarId = validateBuildingVariantForPlace(player, definitionId, variantId)
	if not varOk then
		return false, varErr, nil
	end

	local regionId = findRegionForPos(worldPos)
	local rDef = regionId and Config.REGIONS[regionId] or nil
	if not regionId or not rDef or not (def.allowedRegions and def.allowedRegions[regionId]) or not (rDef.BuildingPermissions and rDef.BuildingPermissions[definitionId]) then
		return false, "Bu kule yalnızca izinli açık dünya bölgelerine kurulabilir", nil
	end

	if type(def.maxDistanceFromOwnCamp) == "number" then
		if not hasNearbyOwnCamp(player, regionId, worldPos, def.maxDistanceFromOwnCamp) then
			return false, string.format("Kule kendi üretim kampının %d stud yakınına kurulmalıdır", def.maxDistanceFromOwnCamp), nil
		end
	end

	-- Shared ArcherTower building capacity across all variants (M2.2 Section 14)
	local limit = ModifierService.GetTowerCapacity(player, definitionId)
	local curCount = BuildingService.GetBuildingCount(player, definitionId)
	if limit and curCount >= limit then
		return false, string.format("%s sınırına ulaşıldı (%d/%d)", def.name, curCount, limit), nil
	end

	local okFoot, cells, _, reason, anchorNx, anchorNz = validateWorldFootprint(worldPos, regionId, def.sizeX or 1, def.sizeZ or 1, false, nil, nil)
	if not okFoot or not cells then
		return false, reason or "Konum uygun değil", nil
	end

	local scaledCost = ModifierService.GetBuildingBuildCost(definitionId, chosenVarId)
	if not EconomyService.TrySpend(player, scaledCost) then
		return false, "Yetersiz kaynak", nil
	end

	local rec = createDefenseInternal(player, def, regionId, cells, nil, 1, anchorNx, anchorNz, chosenVarId)
	return true, nil, rec
end

function BuildingService.TryRelocatePendingDefense(player: Player, defenseId: any, worldPos: any): (boolean, string?, DefenseRecord?)
	if type(defenseId) ~= "string" or not UnitCommands.isValidWorldPos(worldPos) then
		return false, "Geçersiz yeniden yerleştirme parametresi", nil
	end
	local rec = defensesById[defenseId]
	if not rec or rec.ownerUserId ~= player.UserId then
		return false, "Bu kule sana ait değil", nil
	end
	if not rec.pendingPlacement then
		return false, "Bu kule zaten yerleştirilmiş", nil
	end
	local def = Config.BUILDINGS[rec.definitionId]
	if not def or def.structureCategory ~= "DefenseStructure" then
		return false, "Geçersiz kule tanımı", nil
	end
	local regionId = findRegionForPos(worldPos)
	local rDef = regionId and Config.REGIONS[regionId] or nil
	if not regionId or not rDef or regionId ~= rec.regionId or not (def.allowedRegions and def.allowedRegions[regionId]) or not (rDef.BuildingPermissions and rDef.BuildingPermissions[rec.definitionId]) then
		return false, "Kule yalnızca kendi izinli bölgesine yerleştirilebilir", nil
	end

	local okFoot, cells, _, reason, anchorNx, anchorNz = validateWorldFootprint(worldPos, regionId, def.sizeX or 1, def.sizeZ or 1, false, nil, nil)
	if not okFoot or not cells then
		return false, reason or "Konum uygun değil", nil
	end

	local sumX, sumZ = 0, 0
	for _, c in ipairs(cells) do
		sumX += c.X
		sumZ += c.Z
	end
	for _, c in ipairs(cells) do
		NavigationService.SetWorldObstacle(c, rec.id)
	end
	rec.worldPos = Vector3.new(sumX / #cells, 0.5, sumZ / #cells)
	rec.anchorNx = anchorNx
	rec.anchorNz = anchorNz
	rec.navCells = cells
	rec.pendingPlacement = nil
	rec.model = spawnDefenseModel(rec, def)
	return true, nil, rec
end

function BuildingService.GetDefense(defenseId: any): DefenseRecord?
	if type(defenseId) ~= "string" then
		return nil
	end
	return defensesById[defenseId]
end

function BuildingService.GetPlayerDefenses(player: Player): { DefenseRecord }
	return playerDefenses[player.UserId] or {}
end

function BuildingService.GetAllActiveDefenses(): { DefenseRecord }
	local out = {}
	for _, rec in pairs(defensesById) do
		if not rec.pendingPlacement then
			table.insert(out, rec)
		end
	end
	return out
end

function BuildingService.GetPlacedDefenseCountByType(player: Player, definitionId: string): number
	local count = 0
	for _, rec in ipairs(playerDefenses[player.UserId] or {}) do
		if not rec.pendingPlacement and rec.definitionId == definitionId then
			count += 1
		end
	end
	return count
end

function BuildingService.GetNearbyOwnTowersCount(player: Player, regionId: string, centerPos: Vector3, radius: number): number
	local count = 0
	for _, rec in ipairs(playerDefenses[player.UserId] or {}) do
		if not rec.pendingPlacement and rec.regionId == regionId then
			if (rec.worldPos - centerPos).Magnitude <= radius then
				count += 1
			end
		end
	end
	return count
end

function BuildingService.SerializeDefenses(player: Player)
	local out = {}
	for _, d in ipairs(playerDefenses[player.UserId] or {}) do
		table.insert(out, {
			id = d.id,
			definitionId = d.definitionId,
			buildingVariantId = d.buildingVariantId,
			level = d.level,
			regionId = d.regionId,
			x = d.worldPos.X,
			z = d.worldPos.Z,
			anchorNx = d.anchorNx,
			anchorNz = d.anchorNz,
			pendingPlacement = d.pendingPlacement == true,
		})
	end
	return out
end

function BuildingService.InitDefenses(player: Player, savedDefenses: { any }?)
	playerDefenses[player.UserId] = {}
	if type(savedDefenses) ~= "table" then
		return
	end
	for _, sd in ipairs(savedDefenses) do
		local def = type(sd.definitionId) == "string" and Config.BUILDINGS[sd.definitionId]
		local regId = type(sd.regionId) == "string" and sd.regionId
		if def and def.structureCategory == "DefenseStructure" and regId and Config.REGIONS[regId] then
			if type(sd.id) == "string" then
				local suffix = tonumber(string.match(sd.id, "_(%d+)$"))
				if suffix and suffix >= nextDefenseSeq then
					nextDefenseSeq = suffix + 1
				end
			end
			local sx, sz = def.sizeX or 1, def.sizeZ or 1
			local targetPos = Vector3.new(tonumber(sd.x) or 0, 0.5, tonumber(sd.z) or 0)
			local savedNx = tonumber(sd.anchorNx)
			local savedNz = tonumber(sd.anchorNz)
			local okFoot, cells, _, _, anchorNx, anchorNz = validateWorldFootprint(targetPos, regId, sx, sz, false, savedNx, savedNz)
			if not okFoot then
				local b = Config.REGIONS[regId].WorldBounds
				for _ = 1, 40 do
					local rx = math.random(b.MinX + 6, b.MaxX - 6)
					local rz = math.random(b.MinZ + 6, b.MaxZ - 6)
					okFoot, cells, _, _, anchorNx, anchorNz = validateWorldFootprint(Vector3.new(rx, 0.5, rz), regId, sx, sz, false, nil, nil)
					if okFoot then
						break
					end
				end
			end
			local savedVarId = resolveSavedBuildingVariant(def.id, sd.buildingVariantId)
			if okFoot and cells then
				createDefenseInternal(player, def, regId, cells, sd.id, tonumber(sd.level) or 1, anchorNx, anchorNz, savedVarId)
			else
				-- Preserve saved tower & its buildingVariantId safely as pendingPlacement (never delete or duplicate — W5-T19 / M2.2)
				nextDefenseSeq += 1
				local defId = if type(sd.id) == "string" then sd.id else (def.id .. "_" .. tostring(player.UserId) .. "_" .. tostring(nextDefenseSeq))
				local pendingDef: DefenseRecord = {
					id = defId,
					definitionId = def.id,
					buildingVariantId = savedVarId,
					structureCategory = def.structureCategory,
					level = tonumber(sd.level) or 1,
					ownerUserId = player.UserId,
					regionId = regId,
					worldPos = targetPos,
					anchorNx = savedNx,
					anchorNz = savedNz,
					pendingPlacement = true,
					navCells = {},
					model = nil,
				}
				table.insert(playerDefenses[player.UserId], pendingDef)
				defensesById[defId] = pendingDef
			end
		end
	end
end

function BuildingService.ToggleCampActive(player: Player, campId: any): (boolean, string?, boolean?)
	local camp = BuildingService.GetCamp(campId)
	if not camp then
		return false, "Kamp bulunamadı", nil
	end
	if camp.ownerUserId ~= player.UserId then
		return false, "Bu kamp sana ait değil", nil
	end
	if camp.pendingPlacement then
		return false, "Bekleyen kamp yerleştirilmeden etkinleştirilemez", false
	end
	camp.active = not camp.active
	return true, nil, camp.active
end

-- P1.1: Safely relocate an existing pendingPlacement camp in-place (never creates a free duplicate)
function BuildingService.TryRelocatePendingCamp(player: Player, campId: any, worldPos: any): (boolean, string?, CampRecord?)
	if type(campId) ~= "string" or not UnitCommands.isValidWorldPos(worldPos) then
		return false, "Geçersiz yeniden yerleştirme parametresi", nil
	end
	local camp = BuildingService.GetCamp(campId)
	if not camp or camp.ownerUserId ~= player.UserId then
		return false, "Bu kamp sana ait değil", nil
	end
	if not camp.pendingPlacement then
		return false, "Bu kamp zaten yerleştirilmiş", nil
	end
	local def = Config.BUILDINGS[camp.definitionId]
	if not def or not def.worldPlacement then
		return false, "Geçersiz kamp tanımı", nil
	end
	local regionId = findRegionForPos(worldPos)
	local rDef = regionId and Config.REGIONS[regionId] or nil
	if not regionId or not rDef or regionId ~= camp.regionId or not (def.allowedRegions and def.allowedRegions[regionId]) or not (rDef.BuildingPermissions and rDef.BuildingPermissions[camp.definitionId]) then
		return false, "Kamp yalnızca kendi izinli üretim bölgesine yerleştirilebilir", nil
	end

	local okFoot, cells, dropoff, reason, anchorNx, anchorNz = validateWorldFootprint(worldPos, regionId, def.sizeX or 2, def.sizeZ or 2, true, nil, nil)
	if not okFoot or not cells or not dropoff then
		return false, reason or "Konum uygun değil", nil
	end

	local sumX, sumZ = 0, 0
	for _, c in ipairs(cells) do
		sumX += c.X
		sumZ += c.Z
	end
	local centerPos = Vector3.new(sumX / #cells, 0.5, sumZ / #cells)
	for _, c in ipairs(cells) do
		NavigationService.SetWorldObstacle(c, camp.id)
	end

	camp.worldPos = centerPos
	camp.anchorNx = anchorNx
	camp.anchorNz = anchorNz
	camp.dropoffPos = dropoff
	camp.navCells = cells
	camp.pendingPlacement = nil
	camp.active = true
	camp.model = spawnCampModel(camp, def)
	return true, nil, camp
end

function BuildingService.SerializeCamps(player: Player)
	local out = {}
	for _, c in ipairs(playerCamps[player.UserId] or {}) do
		table.insert(out, {
			id = c.id,
			definitionId = c.definitionId,
			buildingVariantId = c.buildingVariantId,
			level = c.level,
			regionId = c.regionId,
			x = c.worldPos.X,
			z = c.worldPos.Z,
			anchorNx = c.anchorNx,
			anchorNz = c.anchorNz,
			active = if c.pendingPlacement then false else c.active,
			pendingPlacement = c.pendingPlacement == true,
		})
	end
	return out
end

-- Restore saved camps; exact drift-free footprint reload, fallback or pendingPlacement (W3.1 / W4.1)
function BuildingService.InitCamps(player: Player, savedCamps: { any }?)
	playerCamps[player.UserId] = {}
	if type(savedCamps) ~= "table" then
		return
	end
	for _, sc in ipairs(savedCamps) do
		local def = type(sc.definitionId) == "string" and Config.BUILDINGS[sc.definitionId]
		local regId = type(sc.regionId) == "string" and sc.regionId
		if def and def.worldPlacement and regId and Config.REGIONS[regId] then
			if type(sc.id) == "string" then
				local suffix = tonumber(string.match(sc.id, "_(%d+)$"))
				if suffix and suffix >= nextCampSeq then
					nextCampSeq = suffix + 1
				end
			end
			local sx, sz = def.sizeX or 2, def.sizeZ or 2
			local targetPos = Vector3.new(tonumber(sc.x) or 0, 0.5, tonumber(sc.z) or 0)
			local savedAnchorNx = tonumber(sc.anchorNx)
			local savedAnchorNz = tonumber(sc.anchorNz)
			local okFoot, cells, dropoff, _, anchorNx, anchorNz = validateWorldFootprint(targetPos, regId, sx, sz, true, savedAnchorNx, savedAnchorNz)
			if not okFoot then
				local b = Config.REGIONS[regId].WorldBounds
				for _ = 1, 40 do
					local rx = math.random(b.MinX + 6, b.MaxX - 6)
					local rz = math.random(b.MinZ + 6, b.MaxZ - 6)
					okFoot, cells, dropoff, _, anchorNx, anchorNz = validateWorldFootprint(Vector3.new(rx, 0.5, rz), regId, sx, sz, true, nil, nil)
					if okFoot then
						break
					end
				end
			end
			local savedVarId = resolveSavedBuildingVariant(def.id, sc.buildingVariantId)
			if okFoot and cells and dropoff then
				createCampInternal(player, def, regId, cells, dropoff, sc.id, tonumber(sc.level) or 1, sc.active ~= false, anchorNx, anchorNz, savedVarId)
			else
				-- Never silently delete saved camp or lose its buildingVariantId: preserve in pendingPlacement (W3.1 / G5.4)
				local campId = if type(sc.id) == "string" then sc.id else (def.id .. "_" .. tostring(player.UserId) .. "_" .. tostring(nextCampSeq + 1))
				local pendingCamp: CampRecord = {
					id = campId,
					definitionId = def.id,
					buildingVariantId = savedVarId,
					level = tonumber(sc.level) or 1,
					ownerUserId = player.UserId,
					regionId = regId,
					resourceType = def.resourceType,
					worldPos = targetPos,
					dropoffPos = targetPos,
					workerCapacity = ModifierService.GetCampWorkerCapacity(def.id, savedVarId),
					searchRadius = def.searchRadius or 30,
					active = false,
					threatState = "Safe",
					recoverTimer = 0,
					pendingPlacement = true,
					navCells = {},
					model = nil,
				}
				table.insert(playerCamps[player.UserId], pendingCamp)
				campsById[campId] = pendingCamp
			end
		end
	end
end

function BuildingService.GetPopulationCapacity(player: Player): number
	local cap = Config.BUILDINGS.Keep.populationBonus
	local list = playerBuildings[player.UserId]
	if list then
		for _, rec in ipairs(list) do
			cap += ModifierService.GetBuildingPopulationBonus(rec.definitionId, rec.level or 1, rec.buildingVariantId)
		end
	end
	return cap
end

function BuildingService.TryPlaceBuilding(player: Player, definitionId: any, gx: any, gz: any, variantId: any?): (boolean, string?)
	if type(definitionId) ~= "string" or type(gx) ~= "number" or type(gz) ~= "number" then
		return false, "Geçersiz parametre"
	end
	if gx ~= math.floor(gx) or gz ~= math.floor(gz) then
		return false, "Geçersiz koordinat"
	end

	local def = Config.BUILDINGS[definitionId]
	if not def or not def.buildable then
		return false, "Bu yapı inşa edilemez"
	end
	-- P1.1: Separate village vs open-world building permissions on server
	if def.worldPlacement then
		return false, "Bu yapı yalnızca açık dünya bölgelerine kurulabilir"
	end

	local varOk, varErr, chosenVarId = validateBuildingVariantForPlace(player, definitionId, variantId)
	if not varOk then
		return false, varErr
	end

	-- M1 Section 12: Enforce unified server unlock requirements on village buildings (e.g., Stable requires Merge 1)
	local unlockOk, unlockReason = BuildingService.CheckUnlockAccess(player, def)
	if not unlockOk then
		return false, unlockReason
	end

	-- Enforce data-driven building limit shared across all variants of same base type (P1-T11 / G5.4-B05)
	local limit = BuildingService.GetBuildingLimit(player, definitionId)
	if limit then
		local curCount = BuildingService.GetBuildingCount(player, definitionId)
		if curCount >= limit then
			return false, string.format("%s sınırına ulaşıldı (%d/%d)", def.name, curCount, limit)
		end
	end

	local plot = PlotService.GetPlotForPlayer(player)
	if not plot then
		return false, "Plot bulunamadı"
	end

	local canPlace, reason = PlotService.CanPlace(plot.plotId, gx, gz, def.sizeX, def.sizeZ)
	if not canPlace then
		return false, reason or "Hücre uygun değil"
	end

	local scaledCost = ModifierService.GetBuildingBuildCost(definitionId, chosenVarId)
	if not EconomyService.CanAfford(player, scaledCost) then
		return false, "Yetersiz kaynak"
	end

	-- Atomic mutation (no yield between check and commit)
	if not EconomyService.TrySpend(player, scaledCost) then
		return false, "Yetersiz kaynak"
	end

	local ok = placeInternal(player, plot.plotId, plot.origin, def, gx, gz, 1, chosenVarId)
	if not ok then
		-- Refund safety net
		EconomyService.AddResources(player, scaledCost)
		return false, "Yerleştirme başarısız"
	end

	return true, nil
end

function BuildingService.TryUpgradeBuilding(player: Player, buildingId: any): (boolean, string?)
	if type(buildingId) ~= "string" then
		return false, "Geçersiz bina"
	end
	local list = playerBuildings[player.UserId]
	if not list then
		return false, "Bina bulunamadı"
	end

	local target: BuildingRecord? = nil
	for _, rec in ipairs(list) do
		if rec.id == buildingId then
			target = rec
			break
		end
	end
	if not target then
		return false, "Bu bina sana ait değil"
	end

	local def = Config.BUILDINGS[target.definitionId]
	if not def or not def.maxLevel or (not def.upgradeCost and not def.upgradeCosts) then
		return false, "Bu bina yükseltilemez"
	end
	local curLv = target.level or 1
	if curLv >= def.maxLevel then
		return false, "Bina zaten maksimum seviyede"
	end
	local nextLv = curLv + 1
	local cost = (def.upgradeCosts and def.upgradeCosts[nextLv]) or def.upgradeCost
	if not cost then
		return false, "Yükseltme maliyeti tanımlı değil"
	end
	if not EconomyService.TrySpend(player, cost) then
		local parts = {}
		if (cost.Wood or 0) > 0 then table.insert(parts, tostring(cost.Wood) .. " Odun") end
		if (cost.Stone or 0) > 0 then table.insert(parts, tostring(cost.Stone) .. " Taş") end
		if (cost.Food or 0) > 0 then table.insert(parts, tostring(cost.Food) .. " Gıda") end
		if (cost.Gold or 0) > 0 then table.insert(parts, tostring(cost.Gold) .. " Altın") end
		return false, "Yetersiz kaynak (" .. table.concat(parts, ", ") .. ")"
	end

	target.level = nextLv
	applyHouseLevelVisual(target.model, target.level)
	applyBuildingVariantVisual(target.model, target.buildingVariantId)

	local plot = PlotService.GetPlotForPlayer(player)
	if plot then
		local cell = PlotService.GetCellInfo(plot.plotId, target.gx, target.gz)
		if cell then
			local vDef = target.buildingVariantId and Config.RNG.BUILDING_VARIANTS and Config.RNG.BUILDING_VARIANTS[target.buildingVariantId]
			local lblBase = if vDef and target.buildingVariantId ~= "StandardHouse" then (vDef.displayName or def.name) else def.name
			cell.label = lblBase .. " Lv." .. tostring(target.level)
		end
	end
	return true, nil
end

-- G9.3-A: Server-authoritative demolition for village buildings, open-world camps & defense towers
-- Strictly forbids Keep, grants ZERO resource refund, enforces pop/army/production guards, explicit confirmation, requestId & civ binding, and preserves permanent variant collection
function BuildingService.TryDemolishBuilding(
	player: Player,
	targetId: any,
	confirmed: any,
	requestId: any,
	expectedSourceCivId: any?
): (boolean, string?, any?)
	if managementHooks.isSessionValid then
		local sOk, sErr = managementHooks.isSessionValid(player)
		if not sOk then
			return false, sErr or "Geçersiz veya kilitli oyuncu oturumu", nil
		end
	end
	if EconomyService.IsLocked(player) then
		return false, "Oturum kilitli; bina yıkılamaz", nil
	end
	if confirmed ~= true then
		return false, "Bina yıkımı için açık onay gerekli", nil
	end
	if type(targetId) ~= "string" or targetId == "" or #targetId > 96 then
		return false, "Geçersiz yapı kimliği", nil
	end
	if targetId == "Keep" or string.sub(targetId, 1, 5) == "Keep_" then
		return false, "Ana Kale (Keep) yıkılamaz", nil
	end
	if type(requestId) ~= "string" or requestId == "" or #requestId > 64 then
		return false, "Geçerli işlem kimliği (requestId) zorunludur", nil
	end

	local activeCivId = if managementHooks.getCivRunId then managementHooks.getCivRunId(player) else nil
	if expectedSourceCivId ~= nil and activeCivId ~= nil and expectedSourceCivId ~= activeCivId then
		return false, "Eski medeniyete ait yıkım isteği reddedildi", nil
	end

	local uid = player.UserId
	local dedupKey = (activeCivId or "civ") .. ":" .. requestId
	if isDuplicateDemolishRequest(uid, dedupKey) then
		return false, "Mükerrer yıkım isteği reddedildi", { duplicate = true }
	end

	-- 1. Check personal village buildings
	local vList = playerBuildings[uid]
	if vList then
		for idx, rec in ipairs(vList) do
			if rec.id == targetId then
				if rec.definitionId == "Keep" then
					return false, "Ana Kale (Keep) yıkılamaz", nil
				end
				local def = Config.BUILDINGS[rec.definitionId]
				if not def then
					return false, "Bilinmeyen bina tanımı", nil
				end

				-- House population cap safety check
				local popLoss = ModifierService.GetBuildingPopulationBonus(rec.definitionId, rec.level or 1, rec.buildingVariantId)
				if popLoss > 0 and managementHooks.getPopulationUsed then
					local popUsed = managementHooks.getPopulationUsed(player)
					local newPopCap = BuildingService.GetPopulationCapacity(player) - popLoss
					if popUsed > newPopCap then
						return false, string.format(
							"Bu ev yıkılırsa nüfus kapasitesi mevcut işçilerin altına düşer (%d/%d); önce işçi azalt",
							popUsed,
							newPopCap
						), nil
					end
				end

				-- Military building army capacity safety check
				if def.armyCapacityBonus and def.armyCapacityBonus > 0 and managementHooks.getSoldierCount then
					local soldierCount = managementHooks.getSoldierCount(player)
					local newArmyCap = BuildingService.GetArmyCapacity(player) - def.armyCapacityBonus
					if soldierCount > newArmyCap then
						return false, string.format(
							"Bu askeri bina yıkılırsa ordu kapasitesi mevcut askerlerin altına düşer (%d/%d); önce asker terhis et",
							soldierCount,
							newArmyCap
						), nil
					end
				end

				-- Production building active/OutputPending safety check (IronSmelter etc.)
				if managementHooks.hasActiveOrPendingProduction and managementHooks.hasActiveOrPendingProduction(player, rec.id) then
					return false, "Aktif üretimi veya teslim bekleyen çıktısı olan bina yıkılamaz", nil
				end

				-- Flush passive Gold BEFORE removing House so accrued Gold at old rate is preserved cleanly
				if rec.definitionId == "House" and managementHooks.flushPassiveIncome then
					managementHooks.flushPassiveIncome(player)
				end

				local plot = PlotService.GetPlotForPlayer(player)
				if plot then
					PlotService.Vacate(plot.plotId, rec.gx, rec.gz, rec.sizeX, rec.sizeZ)
				end
				if rec.model then
					rec.model:Destroy()
					rec.model = nil
				end
				table.remove(vList, idx)
				if managementHooks.removeProductionJob then
					managementHooks.removeProductionJob(player, rec.id)
				end
				recordDemolishRequest(uid, dedupKey)
				return true, nil, {
					kind = "VillageBuilding",
					id = rec.id,
					definitionId = rec.definitionId,
					refund = 0,
				}
			end
		end
	end

	-- 2. Check open-world resource camps (placed or pendingPlacement)
	local cList = playerCamps[uid]
	if cList then
		for idx, camp in ipairs(cList) do
			if camp.id == targetId then
				if camp.ownerUserId ~= uid then
					return false, "Bu kamp sana ait değil", nil
				end
				for _, cellPos in ipairs(camp.navCells) do
					NavigationService.ClearWorldObstacle(cellPos)
				end
				camp.navCells = {}
				if camp.model then
					camp.model:Destroy()
					camp.model = nil
				end
				table.remove(cList, idx)
				campsById[camp.id] = nil
				if managementHooks.onCampDemolished then
					managementHooks.onCampDemolished(player, camp.id)
				end
				recordDemolishRequest(uid, dedupKey)
				return true, nil, {
					kind = "Camp",
					id = camp.id,
					definitionId = camp.definitionId,
					refund = 0,
				}
			end
		end
	end

	-- 3. Check open-world defense towers (placed or pendingPlacement)
	local dList = playerDefenses[uid]
	if dList then
		for idx, dRec in ipairs(dList) do
			if dRec.id == targetId then
				if dRec.ownerUserId ~= uid then
					return false, "Bu savunma kulesi sana ait değil", nil
				end
				for _, cellPos in ipairs(dRec.navCells) do
					NavigationService.ClearWorldObstacle(cellPos)
				end
				dRec.navCells = {}
				if dRec.model then
					dRec.model:Destroy()
					dRec.model = nil
				end
				table.remove(dList, idx)
				defensesById[dRec.id] = nil
				if managementHooks.onDefenseDemolished then
					managementHooks.onDefenseDemolished(player, dRec.id)
				end
				recordDemolishRequest(uid, dedupKey)
				return true, nil, {
					kind = "Defense",
					id = dRec.id,
					definitionId = dRec.definitionId,
					refund = 0,
				}
			end
		end
	end

	return false, "Bu yapı sana ait değil veya bulunamadı", nil
end

-- G9.3-B: Server-authoritative atomic village building moving (normal village buildings only; preserves id, variant, level, owner; 0 cost/refund)
function BuildingService.TryMoveBuilding(
	player: Player,
	buildingId: any,
	newGx: any,
	newGz: any,
	expectedSourceCivId: any?
): (boolean, string?, any?)
	if managementHooks.isSessionValid then
		local sOk, sErr = managementHooks.isSessionValid(player)
		if not sOk then
			return false, sErr or "Geçersiz veya kilitli oyuncu oturumu", nil
		end
	end
	if EconomyService.IsLocked(player) then
		return false, "Oturum kilitli; bina taşınamaz", nil
	end
	if type(buildingId) ~= "string" or buildingId == "" or #buildingId > 96 then
		return false, "Geçersiz bina kimliği", nil
	end
	if buildingId == "Keep" or string.sub(buildingId, 1, 5) == "Keep_" then
		return false, "Ana Kale (Keep) taşınamaz", nil
	end
	if campsById[buildingId] ~= nil or defensesById[buildingId] ~= nil then
		return false, "Açık dünya kampları ve savunma kuleleri köy içi taşıma ile taşınamaz", nil
	end
	if type(newGx) ~= "number" or type(newGz) ~= "number" or newGx ~= newGx or newGz ~= newGz
		or math.abs(newGx) == math.huge or math.abs(newGz) == math.huge
		or newGx ~= math.floor(newGx) or newGz ~= math.floor(newGz)
	then
		return false, "Geçersiz hedef ızgara koordinatı", nil
	end

	local activeCivId = if managementHooks.getCivRunId then managementHooks.getCivRunId(player) else nil
	if expectedSourceCivId ~= nil and activeCivId ~= nil and expectedSourceCivId ~= activeCivId then
		return false, "Eski medeniyete ait taşıma isteği reddedildi", nil
	end

	local plot = PlotService.GetPlotForPlayer(player)
	if not plot then
		return false, "Plot bulunamadı", nil
	end

	local vList = playerBuildings[player.UserId]
	local rec: BuildingRecord? = nil
	if vList then
		for _, item in ipairs(vList) do
			if item.id == buildingId then
				rec = item
				break
			end
		end
	end
	if not rec then
		return false, "Bu bina sana ait değil veya köy binası değil", nil
	end
	if rec.definitionId == "Keep" then
		return false, "Ana Kale (Keep) taşınamaz", nil
	end
	local def = Config.BUILDINGS[rec.definitionId]
	if not def or def.worldPlacement then
		return false, "Bu yapı taşınamaz", nil
	end
	if rec.gx == newGx and rec.gz == newGz then
		return false, "Bina zaten bu konumda", nil
	end
	if managementHooks.hasActiveOrPendingProduction and managementHooks.hasActiveOrPendingProduction(player, rec.id) then
		return false, "Aktif üretimi veya teslim bekleyen çıktısı olan bina taşınamaz", nil
	end

	local oldGx, oldGz = rec.gx, rec.gz
	local lv = rec.level or 1
	local vDef = rec.buildingVariantId and Config.RNG.BUILDING_VARIANTS and Config.RNG.BUILDING_VARIANTS[rec.buildingVariantId]
	local baseLabel = if vDef and rec.buildingVariantId ~= "StandardHouse" then (vDef.displayName or def.name) else def.name
	local entry = {
		kind = "Building",
		id = rec.id,
		label = baseLabel .. (if lv > 1 then (" Lv." .. tostring(lv)) else ""),
	}

	local moved, moveErr = PlotService.MoveCells(plot.plotId, rec.id, oldGx, oldGz, newGx, newGz, rec.sizeX, rec.sizeZ, entry)
	if not moved then
		return false, moveErr or "Hedef konum uygun değil", nil
	end

	rec.gx = newGx
	rec.gz = newGz
	if rec.model then
		local oldWorldPos = GridMath.footprintToWorld(plot.origin, oldGx, oldGz, rec.sizeX, rec.sizeZ, 0.5)
		local newWorldPos = GridMath.footprintToWorld(plot.origin, newGx, newGz, rec.sizeX, rec.sizeZ, 0.5)
		rec.model:PivotTo(rec.model:GetPivot() + (newWorldPos - oldWorldPos))
	end

	return true, nil, {
		id = rec.id,
		definitionId = rec.definitionId,
		buildingVariantId = rec.buildingVariantId,
		level = lv,
		oldGx = oldGx,
		oldGz = oldGz,
		gx = newGx,
		gz = newGz,
		cost = 0,
	}
end

return BuildingService
