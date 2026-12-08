-- ServerScriptService/Services/PlotService.luau
-- Manages physical plots, 12x12 visual grid, placeholder village props, and player ownership

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GridMath = require(Shared:WaitForChild("GridMath"))
local NavigationService = require(script.Parent.NavigationService)

local PlotService = {}

export type CellEntry = {
	kind: string, -- "Building" | "Resource"
	id: string,
	label: string,
}

type PlotRecord = {
	plotId: number,
	origin: Vector3,
	model: Model,
	ownerUserId: number?,
	ownerName: string?,
	signLabel: TextLabel,
	occupiedCells: { [string]: CellEntry },
}

local plots: { PlotRecord } = {}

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

local function buildPlaceholderKeep(parent: Instance, origin: Vector3)
	-- Occupies center 2x2 cells (6..7, 6..7) visually as a stylized placeholder keep
	local keepPos = origin + Vector3.new(0, 0.5, 0)
	local model = Instance.new("Model")
	model.Name = "PlaceholderKeep"

	local base = makePart({
		Name = "KeepBase",
		Size = Vector3.new(Config.CELL_SIZE * 1.85, 6, Config.CELL_SIZE * 1.85),
		Position = keepPos + Vector3.new(0, 3, 0),
		Color = Color3.fromRGB(205, 196, 182),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	local roof = makePart({
		Name = "KeepRoof",
		Size = Vector3.new(Config.CELL_SIZE * 1.5, 3, Config.CELL_SIZE * 1.5),
		Position = base.Position + Vector3.new(0, 4.5, 0),
		Color = Color3.fromRGB(68, 120, 198),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	local flagPole = makePart({
		Name = "FlagPole",
		Size = Vector3.new(0.4, 4, 0.4),
		Position = roof.Position + Vector3.new(0, 3.5, 0),
		Color = Color3.fromRGB(115, 86, 56),
		Parent = model,
	})

	makePart({
		Name = "Banner",
		Size = Vector3.new(2.6, 1.4, 0.2),
		Position = flagPole.Position + Vector3.new(1.3, 1.0, 0),
		Color = Color3.fromRGB(224, 72, 72),
		Parent = model,
	})

	model.Parent = parent
end

local function buildPlaceholderTree(parent: Instance, pos: Vector3, name: string)
	local model = Instance.new("Model")
	model.Name = name
	makePart({
		Name = "Trunk",
		Size = Vector3.new(1.2, 3.6, 1.2),
		Position = pos + Vector3.new(0, 1.8, 0),
		Color = Color3.fromRGB(124, 83, 52),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	makePart({
		Name = "Canopy",
		Size = Vector3.new(4.2, 4.2, 4.2),
		Position = pos + Vector3.new(0, 5.2, 0),
		Color = Color3.fromRGB(64, 156, 76),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	model.Parent = parent
end

local function buildPlaceholderRock(parent: Instance, pos: Vector3, name: string)
	local model = Instance.new("Model")
	model.Name = name
	makePart({
		Name = "RockMain",
		Size = Vector3.new(3.8, 2.6, 3.4),
		Position = pos + Vector3.new(0, 1.3, 0),
		Color = Color3.fromRGB(134, 140, 148),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	model.Parent = parent
end

local function buildPlaceholderFarm(parent: Instance, pos: Vector3, name: string)
	local model = Instance.new("Model")
	model.Name = name
	makePart({
		Name = "Soil",
		Size = Vector3.new(Config.CELL_SIZE * 0.88, 0.35, Config.CELL_SIZE * 0.88),
		Position = pos + Vector3.new(0, 0.18, 0),
		Color = Color3.fromRGB(132, 92, 54),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	makePart({
		Name = "Wheat",
		Size = Vector3.new(Config.CELL_SIZE * 0.76, 1.1, Config.CELL_SIZE * 0.76),
		Position = pos + Vector3.new(0, 0.85, 0),
		Color = Color3.fromRGB(224, 194, 72),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	model.Parent = parent
end

local function buildPlotModel(plotId: number, origin: Vector3, parent: Instance): (Model, TextLabel)
	local model = Instance.new("Model")
	model.Name = "Plot_" .. tostring(plotId)
	model:SetAttribute("PlotId", plotId)
	model:SetAttribute("OwnerUserId", 0)
	model:SetAttribute("OwnerName", "")

	-- Plot ground pad
	local ground = makePart({
		Name = "PlotGround",
		Size = Vector3.new(Config.PLOT_SIZE, 1, Config.PLOT_SIZE),
		Position = origin,
		Color = Color3.fromRGB(118, 186, 98),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	ground:SetAttribute("PlotId", plotId)

	-- Subtle border trim
	local border = makePart({
		Name = "PlotBorder",
		Size = Vector3.new(Config.PLOT_SIZE + 2, 0.8, Config.PLOT_SIZE + 2),
		Position = origin + Vector3.new(0, -0.15, 0),
		Color = Color3.fromRGB(88, 146, 72),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Parent = model,
	})
	border.CastShadow = false

	-- Subtle 12x12 grid lines using thin non-colliding parts
	local gridFolder = Instance.new("Folder")
	gridFolder.Name = "GridLines"
	local half = Config.PLOT_SIZE * 0.5
	local lineY = origin.Y + 0.52
	for i = 0, Config.GRID_SIZE do
		local offset = -half + i * Config.CELL_SIZE
		local lineX = makePart({
			Name = "LineX_" .. i,
			Size = Vector3.new(Config.PLOT_SIZE, 0.04, 0.14),
			Position = Vector3.new(origin.X, lineY, origin.Z + offset),
			Color = Color3.fromRGB(96, 158, 78),
			Transparency = 0.45,
			CanCollide = false,
			CanQuery = false,
			Parent = gridFolder,
		})
		lineX.CastShadow = false

		local lineZ = makePart({
			Name = "LineZ_" .. i,
			Size = Vector3.new(0.14, 0.04, Config.PLOT_SIZE),
			Position = Vector3.new(origin.X + offset, lineY, origin.Z),
			Color = Color3.fromRGB(96, 158, 78),
			Transparency = 0.45,
			CanCollide = false,
			CanQuery = false,
			Parent = gridFolder,
		})
		lineZ.CastShadow = false
	end
	gridFolder.Parent = model

	-- Placeholder village props (Keep + 2 Trees + 2 Rocks)
	buildPlaceholderKeep(model, origin)
	buildPlaceholderTree(model, GridMath.gridToWorld(origin, 2, 2, 0.5), "PlaceholderTree_1")
	buildPlaceholderTree(model, GridMath.gridToWorld(origin, 3, 2, 0.5), "PlaceholderTree_2")
	buildPlaceholderRock(model, GridMath.gridToWorld(origin, 11, 2, 0.5), "PlaceholderRock_1")
	buildPlaceholderRock(model, GridMath.gridToWorld(origin, 11, 11, 0.5), "PlaceholderRock_2")
	buildPlaceholderFarm(model, GridMath.gridToWorld(origin, 2, 11, 0.5), "PlaceholderFarm_1")

	-- Floating owner sign
	local signAnchor = makePart({
		Name = "SignAnchor",
		Size = Vector3.new(1, 1, 1),
		Position = origin + Vector3.new(0, 15, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = model,
	})

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "OwnerBillboard"
	billboard.Size = UDim2.fromOffset(180, 36)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 350
	billboard.Parent = signAnchor

	local label = Instance.new("TextLabel")
	label.Name = "OwnerLabel"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(24, 30, 42)
	label.BackgroundTransparency = 0.25
	label.TextColor3 = Color3.fromRGB(245, 248, 255)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 15
	label.Text = "Plot #" .. plotId .. " · Boş Arazi"
	label.Parent = billboard

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = label

	local buildingsFolder = Instance.new("Folder")
	buildingsFolder.Name = "Buildings"
	buildingsFolder.Parent = model

	model.PrimaryPart = ground
	model.Parent = parent
	return model, label
end

function PlotService.Init()
	-- Clean existing World folder if re-initializing
	local existing = workspace:FindFirstChild("World")
	if existing then
		existing:Destroy()
	end

	-- Remove default SpawnLocation if present (avatar disabled)
	local spawnLoc = workspace:FindFirstChild("SpawnLocation")
	if spawnLoc then
		spawnLoc:Destroy()
	end

	-- Style default Baseplate as surrounding world meadow
	local baseplate = workspace:FindFirstChild("Baseplate")
	if baseplate and baseplate:IsA("BasePart") then
		baseplate.Size = Vector3.new(440, 2, 440)
		baseplate.Position = Vector3.new(0, -1.5, 0)
		baseplate.Color = Color3.fromRGB(82, 132, 74)
		baseplate.Material = Enum.Material.SmoothPlastic
		baseplate.Locked = true
	end

	local worldFolder = Instance.new("Folder")
	worldFolder.Name = "World"
	worldFolder.Parent = workspace

	-- Central reserve landmark (placeholder for future neutral camps / shared mines)
	local centerMarker = makePart({
		Name = "CentralReserve",
		Size = Vector3.new(26, 0.5, 26),
		Position = Vector3.new(0, -0.2, 0),
		Color = Color3.fromRGB(162, 148, 122),
		Material = Enum.Material.SmoothPlastic,
		CanQuery = false,
		Parent = worldFolder,
	})
	centerMarker.CastShadow = false

	-- Visual protected roads connecting villages, center, SharedForest & SharedQuarry (W2)
	local roadsFolder = Instance.new("Folder")
	roadsFolder.Name = "Roads"
	roadsFolder.Parent = worldFolder
	for idx, r in ipairs(Config.PROTECTED_ROADS) do
		local roadPart = makePart({
			Name = "Road_" .. tostring(idx),
			Size = Vector3.new(r.MaxX - r.MinX, 0.2, r.MaxZ - r.MinZ),
			Position = Vector3.new((r.MinX + r.MaxX) * 0.5, -0.35, (r.MinZ + r.MaxZ) * 0.5),
			Color = Color3.fromRGB(154, 138, 110),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CanQuery = false,
			Parent = roadsFolder,
		})
		roadPart.CastShadow = false
	end

	local plotsFolder = Instance.new("Folder")
	plotsFolder.Name = "Plots"
	plotsFolder.Parent = worldFolder

	plots = {}
	for plotId, origin in ipairs(Config.PLOT_ORIGINS) do
		local model, signLabel = buildPlotModel(plotId, origin, plotsFolder)
		local record: PlotRecord = {
			plotId = plotId,
			origin = origin,
			model = model,
			ownerUserId = nil,
			ownerName = nil,
			signLabel = signLabel,
			occupiedCells = {},
		}
		table.insert(plots, record)

		-- Register initial placeholder keep (2x2 at 6,6) and resource nodes (1x1)
		PlotService.Occupy(plotId, 6, 6, 2, 2, { kind = "Building", id = "Keep", label = "Ana Kale" })
		PlotService.Occupy(plotId, 2, 2, 1, 1, { kind = "Resource", id = "Tree_1", label = "Ağaç (Odun)" })
		PlotService.Occupy(plotId, 3, 2, 1, 1, { kind = "Resource", id = "Tree_2", label = "Ağaç (Odun)" })
		PlotService.Occupy(plotId, 11, 2, 1, 1, { kind = "Resource", id = "Rock_1", label = "Kaya (Taş)" })
		PlotService.Occupy(plotId, 11, 11, 1, 1, { kind = "Resource", id = "Rock_2", label = "Kaya (Taş)" })
		PlotService.Occupy(plotId, 2, 11, 1, 1, { kind = "Resource", id = "Farm_1", label = "Tarla (Gıda)" })
	end
end

local function toPlotDTO(record: PlotRecord)
	return {
		plotId = record.plotId,
		origin = record.origin,
		gridSize = Config.GRID_SIZE,
		cellSize = Config.CELL_SIZE,
		ownerUserId = record.ownerUserId or 0,
		ownerName = record.ownerName or "",
		occupiedCells = record.occupiedCells,
	}
end

function PlotService.CanPlace(plotId: number, gx: number, gz: number, sizeX: number, sizeZ: number): (boolean, string?)
	local record = plots[plotId]
	if not record then
		return false, "Geçersiz plot"
	end
	if not GridMath.isFootprintInside(gx, gz, sizeX, sizeZ) then
		return false, "Grid sınırları dışında"
	end
	for dx = 0, sizeX - 1 do
		for dz = 0, sizeZ - 1 do
			local key = GridMath.cellKey(gx + dx, gz + dz)
			if record.occupiedCells[key] ~= nil then
				return false, "Hücre dolu"
			end
		end
	end
	return true, nil
end

function PlotService.Occupy(plotId: number, gx: number, gz: number, sizeX: number, sizeZ: number, entry: CellEntry): boolean
	local ok = PlotService.CanPlace(plotId, gx, gz, sizeX, sizeZ)
	if not ok then
		return false
	end
	local record = plots[plotId]
	for dx = 0, sizeX - 1 do
		for dz = 0, sizeZ - 1 do
			record.occupiedCells[GridMath.cellKey(gx + dx, gz + dz)] = entry
			if entry.id ~= "Farm_1" then
				NavigationService.SetWorldObstacle(GridMath.gridToWorld(record.origin, gx + dx, gz + dz, 0.5), entry.id)
			end
		end
	end
	return true
end

function PlotService.Vacate(plotId: number, gx: number, gz: number, sizeX: number, sizeZ: number)
	local record = plots[plotId]
	if not record then
		return
	end
	for dx = 0, sizeX - 1 do
		for dz = 0, sizeZ - 1 do
			record.occupiedCells[GridMath.cellKey(gx + dx, gz + dz)] = nil
			NavigationService.ClearWorldObstacle(GridMath.gridToWorld(record.origin, gx + dx, gz + dz, 0.5))
		end
	end
end

-- G9.3-B: Atomic move validation & cell transition allowing overlap ONLY with the same buildingId's previous cells
function PlotService.CanMoveArea(
	plotId: number,
	buildingId: string,
	newGx: number,
	newGz: number,
	sizeX: number,
	sizeZ: number
): (boolean, string?)
	local record = plots[plotId]
	if not record then
		return false, "Geçersiz plot"
	end
	if not GridMath.isFootprintInside(newGx, newGz, sizeX, sizeZ) then
		return false, "Grid sınırları dışında"
	end
	for dx = 0, sizeX - 1 do
		for dz = 0, sizeZ - 1 do
			local cx, cz = newGx + dx, newGz + dz
			local key = GridMath.cellKey(cx, cz)
			local existing = record.occupiedCells[key]
			if existing ~= nil and existing.id ~= buildingId then
				return false, "Hedef hücre dolu"
			end
			local wPos = GridMath.gridToWorld(record.origin, cx, cz, 0.5)
			for _, road in ipairs(Config.PROTECTED_ROADS or {}) do
				if wPos.X >= road.MinX and wPos.X <= road.MaxX and wPos.Z >= road.MinZ and wPos.Z <= road.MaxZ then
					return false, "Korunan yol üzerine bina taşınamaz"
				end
			end
		end
	end
	return true, nil
end

function PlotService.MoveCells(
	plotId: number,
	buildingId: string,
	oldGx: number,
	oldGz: number,
	newGx: number,
	newGz: number,
	sizeX: number,
	sizeZ: number,
	entry: CellEntry
): (boolean, string?)
	local canMove, reason = PlotService.CanMoveArea(plotId, buildingId, newGx, newGz, sizeX, sizeZ)
	if not canMove then
		return false, reason
	end
	local record = plots[plotId]
	for dx = 0, sizeX - 1 do
		for dz = 0, sizeZ - 1 do
			local oldKey = GridMath.cellKey(oldGx + dx, oldGz + dz)
			if record.occupiedCells[oldKey] and record.occupiedCells[oldKey].id == buildingId then
				record.occupiedCells[oldKey] = nil
				NavigationService.ClearWorldObstacle(GridMath.gridToWorld(record.origin, oldGx + dx, oldGz + dz, 0.5))
			end
		end
	end
	for dx = 0, sizeX - 1 do
		for dz = 0, sizeZ - 1 do
			local cx, cz = newGx + dx, newGz + dz
			record.occupiedCells[GridMath.cellKey(cx, cz)] = entry
			NavigationService.SetWorldObstacle(GridMath.gridToWorld(record.origin, cx, cz, 0.5), entry.id)
		end
	end
	return true, nil
end

function PlotService.GetCellInfo(plotId: number, gx: number, gz: number): CellEntry?
	local record = plots[plotId]
	if not record then
		return nil
	end
	return record.occupiedCells[GridMath.cellKey(gx, gz)]
end

function PlotService.AssignPlot(player: Player)
	-- Return existing plot if already assigned
	for _, record in ipairs(plots) do
		if record.ownerUserId == player.UserId then
			return toPlotDTO(record)
		end
	end

	-- Assign first free plot
	for _, record in ipairs(plots) do
		if record.ownerUserId == nil then
			record.ownerUserId = player.UserId
			record.ownerName = player.DisplayName
			record.model:SetAttribute("OwnerUserId", player.UserId)
			record.model:SetAttribute("OwnerName", player.DisplayName)
			record.signLabel.Text = "Plot #" .. record.plotId .. " · " .. player.DisplayName
			if typeof(player) == "Instance" and player:IsA("Player") then
				player.ReplicationFocus = record.model.PrimaryPart
			end
			return toPlotDTO(record)
		end
	end

	return nil
end

function PlotService.GetBuildingsFolder(plotId: number): Folder?
	local record = plots[plotId]
	if not record then
		return nil
	end
	return record.model:FindFirstChild("Buildings") :: Folder?
end

function PlotService.ResetPlotBuildings(plotId: number)
	local record = plots[plotId]
	if not record then
		return
	end
	local buildingsFolder = record.model:FindFirstChild("Buildings")
	if buildingsFolder then
		buildingsFolder:ClearAllChildren()
	end
	-- Keep initial Keep + Resource cells; clear player-placed buildings
	for key, entry in pairs(record.occupiedCells) do
		if entry.kind == "Building" and entry.id ~= "Keep" then
			local parts = string.split(key, ",")
			local gx, gz = tonumber(parts[1]), tonumber(parts[2])
			if gx and gz then
				NavigationService.ClearWorldObstacle(GridMath.gridToWorld(record.origin, gx, gz, 0.5))
			end
			record.occupiedCells[key] = nil
		end
	end
end

function PlotService.ApplyKeepVariantVisual(plotId: number, bannerColor: Color3)
	local record = plots[plotId]
	if not record then
		return
	end
	local keep = record.model:FindFirstChild("PlaceholderKeep")
	if not keep then
		return
	end
	local banner = keep:FindFirstChild("Banner")
	if banner and banner:IsA("BasePart") then
		banner.Color = bannerColor
	end
end

function PlotService.ApplyKeepAgeVisual(plotId: number, age: number)
	local record = plots[plotId]
	if not record then
		return
	end
	local keep = record.model:FindFirstChild("PlaceholderKeep")
	if not keep then
		return
	end
	local roof = keep:FindFirstChild("KeepRoof")
	local base = keep:FindFirstChild("KeepBase")
	if age >= 2 then
		if roof and roof:IsA("BasePart") then
			roof.Color = Color3.fromRGB(218, 174, 48) -- Royal gold roof for Kingdom Age
		end
		if base and base:IsA("BasePart") then
			base.Color = Color3.fromRGB(168, 176, 188) -- Fortified stone walls
		end
	else
		if roof and roof:IsA("BasePart") then
			roof.Color = Color3.fromRGB(68, 120, 198)
		end
		if base and base:IsA("BasePart") then
			base.Color = Color3.fromRGB(205, 196, 182)
		end
	end
end

function PlotService.ReleasePlot(player: Player)
	for _, record in ipairs(plots) do
		if record.ownerUserId == player.UserId then
			PlotService.ResetPlotBuildings(record.plotId)
			PlotService.ApplyKeepAgeVisual(record.plotId, 1)
			record.ownerUserId = nil
			record.ownerName = nil
			record.model:SetAttribute("OwnerUserId", 0)
			record.model:SetAttribute("OwnerName", "")
			record.signLabel.Text = "Plot #" .. record.plotId .. " · Boş Arazi"
			break
		end
	end
end

function PlotService.GetPlotForPlayer(player: Player)
	for _, record in ipairs(plots) do
		if record.ownerUserId == player.UserId then
			return toPlotDTO(record)
		end
	end
	return nil
end

function PlotService.GetAllPlotsSummary()
	local summary = {}
	for _, record in ipairs(plots) do
		table.insert(summary, toPlotDTO(record))
	end
	return summary
end

return PlotService
