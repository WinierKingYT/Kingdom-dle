-- ServerScriptService/Services/BuildingService.luau
-- Server-authoritative building placement, footprint validation, and population capacity

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GridMath = require(Shared:WaitForChild("GridMath"))

local PlotService = require(script.Parent.PlotService)
local EconomyService = require(script.Parent.EconomyService)

local BuildingService = {}

type BuildingRecord = {
	id: string,
	definitionId: string,
	gx: number,
	gz: number,
	sizeX: number,
	sizeZ: number,
	level: number,
	model: Model?,
}

local playerBuildings: { [number]: { BuildingRecord } } = {}
local nextBuildingSeq = 0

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
		roof.Color = if level >= 2 then Color3.fromRGB(58, 92, 168) else Color3.fromRGB(186, 78, 62)
	end
	local walls = model:FindFirstChild("Walls")
	if walls and walls:IsA("BasePart") then
		walls.Color = if level >= 2 then Color3.fromRGB(214, 218, 226) else Color3.fromRGB(230, 212, 184)
	end
end

local function placeInternal(player: Player, plotId: number, plotOrigin: Vector3, def: any, gx: number, gz: number, level: number?): boolean
	nextBuildingSeq += 1
	local buildingId = def.id .. "_" .. tostring(nextBuildingSeq)
	local lv = level or 1

	local occupied = PlotService.Occupy(plotId, gx, gz, def.sizeX, def.sizeZ, {
		kind = "Building",
		id = buildingId,
		label = def.name .. (if lv > 1 then (" Lv." .. tostring(lv)) else ""),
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
		else
			spawnedModel = spawnHouseModel(buildingsFolder, worldPos, buildingId)
			applyHouseLevelVisual(spawnedModel, lv)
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
			if def and def.buildable and type(b.gx) == "number" and type(b.gz) == "number" then
				placeInternal(player, plot.plotId, plot.origin, def, b.gx, b.gz, tonumber(b.level) or 1)
			end
		end
	else
		-- Spawn 1 free starting House at (5, 7) -> Keep (+2) + House (+2) = 4 starting capacity
		local houseDef = Config.BUILDINGS.House
		placeInternal(player, plot.plotId, plot.origin, houseDef, 5, 7)
	end
end

function BuildingService.SerializeBuildings(player: Player)
	local out = {}
	local list = playerBuildings[player.UserId] or {}
	for _, rec in ipairs(list) do
		table.insert(out, {
			definitionId = rec.definitionId,
			gx = rec.gx,
			gz = rec.gz,
			level = rec.level or 1,
		})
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
end

function BuildingService.GetPopulationCapacity(player: Player): number
	local cap = Config.BUILDINGS.Keep.populationBonus
	local list = playerBuildings[player.UserId]
	if list then
		for _, rec in ipairs(list) do
			local def = Config.BUILDINGS[rec.definitionId]
			if def then
				cap += def.populationBonus * (rec.level or 1)
			end
		end
	end
	return cap
end

function BuildingService.TryPlaceBuilding(player: Player, definitionId: any, gx: any, gz: any): (boolean, string?)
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

	local plot = PlotService.GetPlotForPlayer(player)
	if not plot then
		return false, "Plot bulunamadı"
	end

	local canPlace, reason = PlotService.CanPlace(plot.plotId, gx, gz, def.sizeX, def.sizeZ)
	if not canPlace then
		return false, reason or "Hücre uygun değil"
	end

	if not EconomyService.CanAfford(player, def.cost) then
		return false, "Yetersiz kaynak"
	end

	-- Atomic mutation (no yield between check and commit)
	if not EconomyService.TrySpend(player, def.cost) then
		return false, "Yetersiz kaynak"
	end

	local ok = placeInternal(player, plot.plotId, plot.origin, def, gx, gz)
	if not ok then
		-- Refund safety net
		EconomyService.AddResources(player, def.cost.Wood or 0, def.cost.Stone or 0)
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
	if not def or not def.upgradeCost or not def.maxLevel then
		return false, "Bu bina yükseltilemez"
	end
	if (target.level or 1) >= def.maxLevel then
		return false, "Bina zaten maksimum seviyede"
	end
	if not EconomyService.TrySpend(player, def.upgradeCost) then
		return false, "Yetersiz kaynak (60 Odun, 25 Taş)"
	end

	target.level = (target.level or 1) + 1
	applyHouseLevelVisual(target.model, target.level)

	local plot = PlotService.GetPlotForPlayer(player)
	if plot then
		local cell = PlotService.GetCellInfo(plot.plotId, target.gx, target.gz)
		if cell then
			cell.label = def.name .. " Lv." .. tostring(target.level)
		end
	end
	return true, nil
end

return BuildingService
