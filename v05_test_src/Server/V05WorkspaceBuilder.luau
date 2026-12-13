--!strict
-- V05WorkspaceBuilder.luau
-- R20-B (§5): Builds and incrementally syncs physical Roblox Workspace Part geometry
-- from V05GameRuntime world/kingdom state for the isolated Studio prototype.
-- Mounted ONLY by v05_test.project.json. Simple anchored Parts; zero art/animation/VFX.

local Workspace = game:GetService("Workspace")

local V05WorkspaceBuilder = {}

local CHUNK_SIZE = 32
local CELL_SIZE = 1.4

local BIOME_COLORS: { [string]: Color3 } = {
	Plain = Color3.fromRGB(118, 168, 92),
	Grassland = Color3.fromRGB(118, 168, 92),
	Forest = Color3.fromRGB(64, 118, 66),
	Quarry = Color3.fromRGB(134, 134, 140),
	Mountain = Color3.fromRGB(110, 108, 116),
	Highland = Color3.fromRGB(142, 132, 104),
	IronRidge = Color3.fromRGB(108, 116, 128),
	Citadel = Color3.fromRGB(172, 152, 94),
}

local RESOURCE_COLORS: { [string]: Color3 } = {
	Food = Color3.fromRGB(224, 192, 72),
	Wood = Color3.fromRGB(106, 74, 42),
	Stone = Color3.fromRGB(150, 154, 160),
	Iron = Color3.fromRGB(110, 132, 164),
	Gold = Color3.fromRGB(240, 200, 48),
}

local rootFolder: Folder? = nil
local tilesFolder: Folder? = nil
local roadsFolder: Folder? = nil
local villagesFolder: Folder? = nil
local nodesFolder: Folder? = nil
local unitsFolder: Folder? = nil

local tileParts: { [string]: Part } = {}
local nodeParts: { [string]: Part } = {}
local villageFolders: { [number]: Folder } = {}
local kingParts: { [number]: Part } = {}

local function parseChunkId(chunkId: string): (number, number)
	local xs, zs = string.match(chunkId, "^c_(%-?%d+)_(%-?%d+)$")
	if xs and zs then
		return tonumber(xs) or 0, tonumber(zs) or 0
	end
	return 0, 0
end

local function chunkToWorldPos(chunkId: string, y: number): Vector3
	local cx, cz = parseChunkId(chunkId)
	return Vector3.new(cx * CHUNK_SIZE, y, cz * CHUNK_SIZE)
end

local function makePart(name: string, size: Vector3, pos: Vector3, color: Color3, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	p.Size = size
	p.Position = pos
	p.Color = color
	p.Parent = parent
	return p
end

function V05WorkspaceBuilder.ChunkToWorldPosition(chunkId: string, y: number?): Vector3
	return chunkToWorldPos(chunkId, y or 2)
end

function V05WorkspaceBuilder.CheckLineOfSight(fromPos: Vector3, toPos: Vector3, ignoreList: { Instance }?): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local excludes: { Instance } = {}
	if ignoreList then
		for _, inst in ipairs(ignoreList) do
			table.insert(excludes, inst)
		end
	end
	if unitsFolder then
		table.insert(excludes, unitsFolder)
	end
	params.FilterDescendantsInstances = excludes
	local dir = toPos - fromPos
	if dir.Magnitude < 0.05 then
		return true
	end
	local result = Workspace:Raycast(fromPos, dir, params)
	return result == nil
end

function V05WorkspaceBuilder.Init(runtime: any)
	local existing = Workspace:FindFirstChild("V05World")
	if existing then
		existing:Destroy()
	end

	local root = Instance.new("Folder")
	root.Name = "V05World"
	root.Parent = Workspace
	rootFolder = root

	local tf = Instance.new("Folder")
	tf.Name = "TerrainTiles"
	tf.Parent = root
	tilesFolder = tf

	local rf = Instance.new("Folder")
	rf.Name = "MainRoads"
	rf.Parent = root
	roadsFolder = rf

	local vf = Instance.new("Folder")
	vf.Name = "Villages"
	vf.Parent = root
	villagesFolder = vf

	local nf = Instance.new("Folder")
	nf.Name = "ResourceNodes"
	nf.Parent = root
	nodesFolder = nf

	local uf = Instance.new("Folder")
	uf.Name = "Units"
	uf.Parent = root
	unitsFolder = uf

	tileParts = {}
	nodeParts = {}
	villageFolders = {}
	kingParts = {}

	-- Build 9x9 biome chunks
	local world = runtime.world
	if world and type(world.chunks) == "table" then
		for chunkId, chunk in pairs(world.chunks) do
			local cx, cz = parseChunkId(chunkId)
			local biome = tostring(chunk.biome or "Plain")
			local color = BIOME_COLORS[biome] or Color3.fromRGB(118, 168, 92)
			if chunk.isCitadel or chunkId == "c_0_0" then
				color = BIOME_COLORS.Citadel
			end
			local tile = makePart(
				chunkId,
				Vector3.new(CHUNK_SIZE - 0.5, 2, CHUNK_SIZE - 0.5),
				Vector3.new(cx * CHUNK_SIZE, -1, cz * CHUNK_SIZE),
				color,
				tf
			)
			tile:SetAttribute("ChunkId", chunkId)
			tile:SetAttribute("Biome", biome)
			tileParts[chunkId] = tile
		end
	end

	-- Main N/S and E/W roads through Ancient Citadel (0, 0)
	local span = CHUNK_SIZE * 9
	local nsRoad = makePart("MainRoad_NS", Vector3.new(5, 0.2, span), Vector3.new(0, 0.1, 0), Color3.fromRGB(168, 156, 134), rf)
	nsRoad.CanCollide = false
	local ewRoad = makePart("MainRoad_EW", Vector3.new(span, 0.2, 5), Vector3.new(0, 0.12, 0), Color3.fromRGB(168, 156, 134), rf)
	ewRoad.CanCollide = false

	-- Ancient Citadel landmark at (0, 0)
	local citadel = makePart("AncientCitadel", Vector3.new(14, 12, 14), Vector3.new(0, 6, 0), Color3.fromRGB(205, 178, 98), root)
	citadel:SetAttribute("Landmark", "AncientCitadel")

	V05WorkspaceBuilder.SyncWorldVisuals(runtime)
end

local function syncVillage(userId: number, pState: any)
	if not villagesFolder then
		return
	end
	local record = pState.record
	if type(record) ~= "table" or type(record.kingdom) ~= "table" then
		return
	end
	local villageChunkId = tostring(pState.villageChunkId or "c_0_0")
	local center = chunkToWorldPos(villageChunkId, 0)

	local vf = villageFolders[userId]
	if not vf then
		vf = Instance.new("Folder")
		vf.Name = "Village_" .. tostring(userId)
		vf.Parent = villagesFolder
		villageFolders[userId] = vf
	end

	local gridSize = tonumber(record.kingdom.plotSize) or 12
	local padSpan = gridSize * CELL_SIZE

	local pad = vf:FindFirstChild("PlotPad") :: Part?
	if not pad then
		pad = makePart("PlotPad", Vector3.new(padSpan, 0.3, padSpan), center + Vector3.new(0, 0.15, 0), Color3.fromRGB(132, 182, 114), vf)
		pad.CanCollide = false
	else
		pad.Size = Vector3.new(padSpan, 0.3, padSpan)
		pad.Position = center + Vector3.new(0, 0.15, 0)
	end

	local keepLevel = tonumber(record.kingdom.keepLevel) or 1
	local keepHeight = 4 + math.min(16, keepLevel * 0.7)
	local keepPart = vf:FindFirstChild("Keep") :: Part?
	if not keepPart then
		keepPart = makePart("Keep", Vector3.new(5, keepHeight, 5), center + Vector3.new(0, keepHeight * 0.5, 0), Color3.fromRGB(186, 190, 202), vf)
	else
		keepPart.Size = Vector3.new(5, keepHeight, 5)
		keepPart.Position = center + Vector3.new(0, keepHeight * 0.5, 0)
	end
	keepPart:SetAttribute("KeepLevel", keepLevel)

	-- Wall perimeter markers when wallLevel >= 1
	local wallLevel = if type(record.kingdom.wall) == "table" then (tonumber(record.kingdom.wall.level) or 0) else 0
	local wallPart = vf:FindFirstChild("WallGate") :: Part?
	if wallLevel > 0 then
		if not wallPart then
			wallPart = makePart(
				"WallGate",
				Vector3.new(padSpan * 0.6, 2.5, 1.2),
				center + Vector3.new(0, 1.25, padSpan * 0.5),
				Color3.fromRGB(140, 144, 152),
				vf
			)
		else
			wallPart.Size = Vector3.new(padSpan * 0.6, 2.5, 1.2)
			wallPart.Position = center + Vector3.new(0, 1.25, padSpan * 0.5)
		end
	elseif wallPart then
		wallPart:Destroy()
	end

	-- Sync buildings
	local seenBuildings: { [string]: boolean } = {}
	if type(record.kingdom.buildings) == "table" then
		for idx, b in ipairs(record.kingdom.buildings) do
			if type(b) == "table" then
				local bKey = "B_" .. tostring(b.buildingId or idx)
				seenBuildings[bKey] = true
				local gx = tonumber(b.x) or 0
				local gz = tonumber(b.z) or 0
				local bHeight = 2.2 + math.min(6, (tonumber(b.level) or 1) * 0.4)
				local bPos = center + Vector3.new((gx - gridSize * 0.5) * CELL_SIZE, bHeight * 0.5, (gz - gridSize * 0.5) * CELL_SIZE)
				local bp = vf:FindFirstChild(bKey) :: Part?
				if not bp then
					bp = makePart(bKey, Vector3.new(2.4, bHeight, 2.4), bPos, Color3.fromRGB(162, 126, 86), vf)
				else
					bp.Size = Vector3.new(2.4, bHeight, 2.4)
					bp.Position = bPos
				end
				bp:SetAttribute("BuildingType", tostring(b.buildingType or "Unknown"))
			end
		end
	end
	for _, child in ipairs(vf:GetChildren()) do
		if string.sub(child.Name, 1, 2) == "B_" and not seenBuildings[child.Name] then
			child:Destroy()
		end
	end

	-- King marker at kingChunkId
	if unitsFolder then
		local kingPos = chunkToWorldPos(tostring(pState.kingChunkId or villageChunkId), 2.5) + Vector3.new(3, 0, 3)
		local kp = kingParts[userId]
		if not kp then
			kp = makePart("King_" .. tostring(userId), Vector3.new(2, 4, 2), kingPos, Color3.fromRGB(245, 206, 66), unitsFolder)
			kp.Material = Enum.Material.Neon
			kingParts[userId] = kp
		else
			kp.Position = kingPos
		end
	end
end

function V05WorkspaceBuilder.SyncWorldVisuals(runtime: any)
	if not rootFolder or not nodesFolder then
		return
	end

	-- Sync resource nodes
	local world = runtime.world
	if world and type(world.resourceNodes) == "table" then
		for nodeId, node in pairs(world.resourceNodes) do
			if type(node) == "table" then
				local p = nodeParts[nodeId]
				local resType = tostring(node.resource or "Wood")
				local color = RESOURCE_COLORS[resType] or Color3.fromRGB(160, 160, 160)
				if not p then
					local basePos = chunkToWorldPos(tostring(node.chunkId or "c_0_0"), 1.2)
					local hash = (#nodeId * 7) % 13 - 6
					p = makePart(
						"Node_" .. nodeId,
						Vector3.new(2.2, 2.2, 2.2),
						basePos + Vector3.new(hash * 1.4, 0, ((#nodeId * 5) % 11 - 5) * 1.4),
						color,
						nodesFolder
					)
					p:SetAttribute("NodeId", nodeId)
					p:SetAttribute("Resource", resType)
					nodeParts[nodeId] = p
				end
				local rem = tonumber(node.remaining) or 0
				p.Transparency = if rem <= 0 then 0.75 else 0
			end
		end
	end

	-- Sync owned territory chunk tinting
	if runtime.territories and type(runtime.territories.chunks) == "table" then
		for chunkId, ownerInfo in pairs(runtime.territories.chunks) do
			local tile = tileParts[chunkId]
			if tile and type(ownerInfo) == "table" and ownerInfo.ownerUserId ~= nil then
				tile:SetAttribute("OwnerUserId", ownerInfo.ownerUserId)
			end
		end
	end

	-- Sync connected players' villages & Kings
	if type(runtime.players) == "table" then
		for userId, pState in pairs(runtime.players) do
			syncVillage(userId, pState)
		end
	end
end

return V05WorkspaceBuilder
