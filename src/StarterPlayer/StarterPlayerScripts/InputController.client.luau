-- StarterPlayer/StarterPlayerScripts/InputController.client.luau
-- Handles grid hover, cell selection, and S2 building placement preview (desktop + mobile)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GridMath = require(Shared:WaitForChild("GridMath"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local plotAssignedEvent = Remotes:WaitForChild("PlotAssigned") :: RemoteEvent
local stateUpdatedEvent = Remotes:WaitForChild("StateUpdated") :: RemoteEvent
local requestPlotInfoFunc = Remotes:WaitForChild("RequestPlotInfo") :: RemoteFunction
local requestStateFunc = Remotes:WaitForChild("RequestState") :: RemoteFunction
local placeBuildingFunc = Remotes:WaitForChild("PlaceBuilding") :: RemoteFunction
local placeWorldCampFunc = Remotes:WaitForChild("PlaceWorldCamp") :: RemoteFunction
local relocatePendingCampFunc = Remotes:WaitForChild("RelocatePendingCamp") :: RemoteFunction
local placeDefenseFunc = Remotes:WaitForChild("PlaceDefenseStructure") :: RemoteFunction
local relocatePendingDefenseFunc = Remotes:WaitForChild("RelocatePendingDefense") :: RemoteFunction
local assignWorkerFunc = Remotes:WaitForChild("AssignWorker") :: RemoteFunction
local assignGuardsToCampFunc = Remotes:WaitForChild("AssignGuardsToCamp") :: RemoteFunction
local issueUnitCommandFunc = Remotes:WaitForChild("IssueUnitCommand") :: RemoteFunction

local localPlayer = Players.LocalPlayer

local function ensureBindable(name: string): BindableEvent
	local inst = script.Parent:FindFirstChild(name)
	if not inst then
		inst = Instance.new("BindableEvent")
		inst.Name = name
		inst.Parent = script.Parent
	end
	return inst :: BindableEvent
end

local cellSelectedEvent = ensureBindable("CellSelectedEvent")
local buildModeEvent = ensureBindable("BuildModeEvent")
local feedbackEvent = ensureBindable("FeedbackEvent")
local controlModeEvent = ensureBindable("ControlModeEvent")
local campSelectedEvent = ensureBindable("CampSelectedEvent")
local defenseSelectedEvent = ensureBindable("DefenseSelectedEvent")

local plotOccupancy: { [number]: { [string]: any } } = {}
local currentResources = { Wood = 0, Stone = 0, Food = 0, Gold = 0 }
local currentCamps: { any } = {}
local activeBuildId: string? = nil
local selectedWorkerId: string? = nil
local controlMode = "Simple" -- "Simple" | "RTS"
local selectedUnitIds: { [string]: Model } = {}
local selectionBoxes: { [string]: SelectionBox } = {}
local isPlacing = false

-- RTS drag box UI
local rtsGui = Instance.new("ScreenGui")
rtsGui.Name = "RTSSelectionOverlay"
rtsGui.ResetOnSpawn = false
rtsGui.IgnoreGuiInset = false
rtsGui.Parent = localPlayer:WaitForChild("PlayerGui")

local boxFrame = Instance.new("Frame")
boxFrame.Name = "SelectionBoxFrame"
boxFrame.BackgroundColor3 = Color3.fromRGB(76, 217, 100)
boxFrame.BackgroundTransparency = 0.78
boxFrame.BorderColor3 = Color3.fromRGB(76, 217, 100)
boxFrame.BorderSizePixel = 2
boxFrame.Visible = false
boxFrame.Parent = rtsGui

local function clearRTSSelection()
	for id, sb in pairs(selectionBoxes) do
		sb:Destroy()
		selectionBoxes[id] = nil
	end
	table.clear(selectedUnitIds)
end

local function addUnitToRTSSelection(unitId: string, model: Model)
	if selectedUnitIds[unitId] then
		return
	end
	selectedUnitIds[unitId] = model
	local sb = Instance.new("SelectionBox")
	sb.Color3 = Color3.fromRGB(76, 217, 100)
	sb.LineThickness = 0.08
	sb.Adornee = model
	sb.Parent = model
	selectionBoxes[unitId] = sb
end

local function removeUnitFromRTSSelection(unitId: string)
	selectedUnitIds[unitId] = nil
	if selectionBoxes[unitId] then
		selectionBoxes[unitId]:Destroy()
		selectionBoxes[unitId] = nil
	end
end

local function getSelectedUnitIdList(): { string }
	local out = {}
	for id, model in pairs(selectedUnitIds) do
		if model.Parent then
			table.insert(out, id)
		else
			removeUnitFromRTSSelection(id)
		end
	end
	return out
end

controlModeEvent.Event:Connect(function(newMode: string)
	controlMode = newMode
	if controlMode ~= "RTS" then
		clearRTSSelection()
		boxFrame.Visible = false
	end
end)

local function cachePlotDTO(dto: any)
	if dto and dto.plotId and dto.occupiedCells then
		plotOccupancy[dto.plotId] = dto.occupiedCells
	end
end

local function applyState(state: any)
	if not state then
		return
	end
	if state.resources then
		currentResources = state.resources
	end
	if state.camps then
		currentCamps = state.camps
	end
	if state.plotId and state.occupiedCells then
		plotOccupancy[state.plotId] = state.occupiedCells
	end
end

task.spawn(function()
	local ok, info = pcall(function()
		return requestPlotInfoFunc:InvokeServer()
	end)
	if ok and info and info.allPlots then
		for _, dto in ipairs(info.allPlots) do
			cachePlotDTO(dto)
		end
	end
	local ok2, st = pcall(function()
		return requestStateFunc:InvokeServer()
	end)
	if ok2 and st then
		applyState(st)
	end
end)

plotAssignedEvent.OnClientEvent:Connect(cachePlotDTO)
stateUpdatedEvent.OnClientEvent:Connect(applyState)

-- Hover tile (normal mode)
local hoverTile = Instance.new("Part")
hoverTile.Name = "CellHoverHighlight"
hoverTile.Anchored = true
hoverTile.CanCollide = false
hoverTile.CanQuery = false
hoverTile.CastShadow = false
hoverTile.Material = Enum.Material.SmoothPlastic
hoverTile.Color = Color3.fromRGB(255, 255, 255)
hoverTile.Transparency = 0.72
hoverTile.Size = Vector3.new(Config.CELL_SIZE - 0.2, 0.08, Config.CELL_SIZE - 0.2)
hoverTile.Parent = nil

-- Selected cell highlight (normal mode)
local highlight = Instance.new("Part")
highlight.Name = "CellHighlight"
highlight.Anchored = true
highlight.CanCollide = false
highlight.CanQuery = false
highlight.CastShadow = false
highlight.Material = Enum.Material.Neon
highlight.Transparency = 0.45
highlight.Size = Vector3.new(Config.CELL_SIZE - 0.3, 0.12, Config.CELL_SIZE - 0.3)
highlight.Parent = nil

-- Ghost building preview (build mode)
local ghostPart = Instance.new("Part")
ghostPart.Name = "BuildGhostPreview"
ghostPart.Anchored = true
ghostPart.CanCollide = false
ghostPart.CanQuery = false
ghostPart.CastShadow = false
ghostPart.Material = Enum.Material.Neon
ghostPart.Transparency = 0.45
ghostPart.Size = Vector3.new(Config.CELL_SIZE * 0.82, 4.2, Config.CELL_SIZE * 0.82)
ghostPart.Parent = nil

-- W5 Tower attack range preview disc (visible before placing ArcherTower)
local rangePreviewPart = Instance.new("Part")
rangePreviewPart.Name = "TowerRangePreview"
rangePreviewPart.Shape = Enum.PartType.Cylinder
rangePreviewPart.Anchored = true
rangePreviewPart.CanCollide = false
rangePreviewPart.CanQuery = false
rangePreviewPart.CastShadow = false
rangePreviewPart.Material = Enum.Material.Neon
rangePreviewPart.Transparency = 0.78
rangePreviewPart.Size = Vector3.new(0.2, 48, 48)
rangePreviewPart.Parent = nil

local activeBuildVariantId: string? = nil

local function setBuildMode(defOrPayload: any)
	if type(defOrPayload) == "table" then
		activeBuildId = defOrPayload.defId
		activeBuildVariantId = defOrPayload.variantId
	else
		activeBuildId = defOrPayload
		activeBuildVariantId = nil
	end
	if activeBuildId then
		selectedWorkerId = nil
		hoverTile.Parent = nil
		highlight.Parent = nil
	else
		ghostPart.Parent = nil
		rangePreviewPart.Parent = nil
	end
end

buildModeEvent.Event:Connect(setBuildMode)

local pressStartPos: Vector2? = nil
local rmbStartPos: Vector2? = nil
local isBoxDragging = false
local TAP_MAX_DELTA = 10

local function getOwnUnitModels(): { { id: string, model: Model } }
	local units = {}
	local world = workspace:FindFirstChild("World")
	if not world then
		return units
	end
	local plots = world:FindFirstChild("Plots")
	if plots then
		for _, plotModel in ipairs(plots:GetChildren()) do
			if plotModel:GetAttribute("OwnerUserId") == localPlayer.UserId then
				local wf = plotModel:FindFirstChild("Workers")
				if wf then
					for _, m in ipairs(wf:GetChildren()) do
						local wid = m:GetAttribute("WorkerId")
						if m:IsA("Model") and type(wid) == "string" then
							table.insert(units, { id = wid, model = m })
						end
					end
				end
			end
		end
	end
	local soldiers = world:FindFirstChild("Soldiers")
	if soldiers then
		for _, m in ipairs(soldiers:GetChildren()) do
			if m:IsA("Model") and m:GetAttribute("OwnerUserId") == localPlayer.UserId then
				table.insert(units, { id = m.Name, model = m })
			end
		end
	end
	return units
end

local function selectUnitsInBox(p1: Vector2, p2: Vector2, additive: boolean)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	if not additive then
		clearRTSSelection()
	end
	local minX, maxX = math.min(p1.X, p2.X), math.max(p1.X, p2.X)
	local minY, maxY = math.min(p1.Y, p2.Y), math.max(p1.Y, p2.Y)
	local count = 0
	for _, entry in ipairs(getOwnUnitModels()) do
		if entry.model.PrimaryPart then
			local sp, onScreen = camera:WorldToScreenPoint(entry.model.PrimaryPart.Position)
			if onScreen and sp.X >= minX and sp.X <= maxX and sp.Y >= minY and sp.Y <= maxY then
				addUnitToRTSSelection(entry.id, entry.model)
				count += 1
			end
		end
	end
	local total = #getSelectedUnitIdList()
	if total > 0 then
		feedbackEvent:Fire({ ok = true, text = string.format("RTS: %d birim seçildi (Sağ tık ile emir ver)", total) })
	end
end

local raycastPlotCell: (Vector2) -> any

local function issueRTSContextCommand(screenPos: Vector2)
	local ids = getSelectedUnitIdList()
	if #ids == 0 then
		return
	end
	local camera = workspace.CurrentCamera
	local world = workspace:FindFirstChild("World")
	if not camera or not world then
		return
	end

	local ray = camera:ScreenPointToRay(screenPos.X, screenPos.Y)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { world, workspace:FindFirstChild("Baseplate") }
	local result = workspace:Raycast(ray.Origin, ray.Direction * 700, rp)
	if not result then
		return
	end

	-- 1. Right-click on EnemyCamp or Mob -> Attack with targetId (G2.1)
	local camp = world:FindFirstChild("EnemyCamp")
	if camp and result.Instance:IsDescendantOf(camp) then
		local ok, res = pcall(function() return issueUnitCommandFunc:InvokeServer(ids, "Attack", { targetId = "EnemyCamp" }) end)
		if ok and res then feedbackEvent:Fire({ ok = res.ok, text = if res.ok then "RTS: Kampa saldırı emri" else (res.reason or "Saldırı reddedildi") }) end
		return
	end

	local mobsFolder = world:FindFirstChild("Mobs")
	if mobsFolder and result.Instance:IsDescendantOf(mobsFolder) then
		local cur: Instance? = result.Instance
		local mobId: string? = nil
		while cur and cur ~= mobsFolder do
			if cur:IsA("Model") and cur:GetAttribute("MobId") then
				mobId = cur:GetAttribute("MobId") :: string
				break
			end
			cur = cur.Parent
		end
		if mobId then
			local ok, res = pcall(function() return issueUnitCommandFunc:InvokeServer(ids, "Attack", { targetId = mobId }) end)
			if ok and res then feedbackEvent:Fire({ ok = res.ok, text = if res.ok then ("RTS: " .. mobId .. " hedefine saldırı emri") else (res.reason or "Saldırı reddedildi") }) end
			return
		end
	end

	-- 2a. Right-click on Shared World Resource model -> Gather (W2)
	local sharedFolder = world:FindFirstChild("SharedRegions")
	if sharedFolder and result.Instance:IsDescendantOf(sharedFolder) then
		local cur: Instance? = result.Instance
		local resId: string? = nil
		while cur and cur ~= sharedFolder do
			if cur:IsA("Model") and cur:GetAttribute("ResourceId") then
				resId = cur:GetAttribute("ResourceId") :: string
				break
			end
			cur = cur.Parent
		end
		if resId then
			local ok, res = pcall(function() return issueUnitCommandFunc:InvokeServer(ids, "Gather", { resourceId = resId }) end)
			if ok and res then
				feedbackEvent:Fire({ ok = res.ok, text = if res.ok then "RTS: Ortak kaynak toplama emri" else (res.reason or "Toplama reddedildi") })
			end
			return
		end
	end

	-- 2b. Right-click on Resource cell -> Gather
	local hit = raycastPlotCell(screenPos)
	if hit and hit.isOwnPlot and hit.cellEntry and hit.cellEntry.kind == "Resource" then
		local ok, res = pcall(function() return issueUnitCommandFunc:InvokeServer(ids, "Gather", { resourceId = hit.cellEntry.id }) end)
		if ok and res then feedbackEvent:Fire({ ok = res.ok, text = if res.ok then ("RTS: " .. hit.cellEntry.label .. " toplama emri") else (res.reason or "Toplama reddedildi") }) end
		return
	end

	-- 2c. Right-click on own Production Camp with selected Soldiers -> Assign as Guards (W4 Section 13)
	local campsFolder = world:FindFirstChild("Camps")
	if campsFolder and result.Instance:IsDescendantOf(campsFolder) then
		local cur: Instance? = result.Instance
		local campId: string? = nil
		local campOwner: number? = nil
		while cur and cur ~= campsFolder do
			if cur:IsA("Model") and cur:GetAttribute("CampId") then
				campId = cur:GetAttribute("CampId") :: string
				campOwner = cur:GetAttribute("OwnerUserId") :: number?
				break
			end
			cur = cur.Parent
		end
		if campId then
			if campOwner ~= localPlayer.UserId then
				feedbackEvent:Fire({ ok = false, text = "Başka oyuncunun kampına muhafız atayamazsın" })
				return
			end
			local soldierIds = {}
			for _, uid in ipairs(ids) do
				if string.sub(uid, 1, 8) == "Soldier_" then
					table.insert(soldierIds, uid)
				end
			end
			if #soldierIds > 0 then
				local ok, res = pcall(function() return assignGuardsToCampFunc:InvokeServer(soldierIds, campId) end)
				if ok and res then
					feedbackEvent:Fire({
						ok = res.ok,
						text = if res.ok then string.format("RTS: %d asker kampa muhafız atandı", res.applied or #soldierIds) else (res.reason or "Muhafız atanamadı"),
					})
				end
				return
			end
		end
	end

	-- 3. Right-click on ground -> Move
	local ok, res = pcall(function() return issueUnitCommandFunc:InvokeServer(ids, "Move", { position = result.Position }) end)
	if ok and res then feedbackEvent:Fire({ ok = res.ok, text = if res.ok then "RTS: Hareket emri verildi" else (res.reason or "Hareket reddedildi") }) end
end

raycastPlotCell = function(screenPos: Vector2)
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end

	local worldFolder = workspace:FindFirstChild("World")
	local plotsFolder = worldFolder and worldFolder:FindFirstChild("Plots")
	if not plotsFolder then
		return nil
	end

	local ray = camera:ScreenPointToRay(screenPos.X, screenPos.Y)
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Include
	rayParams.FilterDescendantsInstances = { plotsFolder }

	local result = workspace:Raycast(ray.Origin, ray.Direction * 600, rayParams)
	if not result or not result.Instance then
		return nil
	end

	local current: Instance? = result.Instance
	local plotModel: Model? = nil
	while current and current ~= plotsFolder do
		if current:IsA("Model") and current:GetAttribute("PlotId") ~= nil then
			plotModel = current
			break
		end
		current = current.Parent
	end

	if not plotModel or not plotModel.PrimaryPart then
		return nil
	end

	local plotId = plotModel:GetAttribute("PlotId") :: number
	local ownerUserId = (plotModel:GetAttribute("OwnerUserId") or 0) :: number
	local ownerName = (plotModel:GetAttribute("OwnerName") or "") :: string
	local origin = plotModel.PrimaryPart.Position

	local gx, gz, inside = GridMath.worldToGrid(origin, result.Position)
	if not inside then
		return nil
	end

	local occMap = plotOccupancy[plotId]
	local cellEntry = occMap and occMap[GridMath.cellKey(gx, gz)] or nil

	return {
		plotId = plotId,
		origin = origin,
		gx = gx,
		gz = gz,
		isOwnPlot = (ownerUserId == localPlayer.UserId),
		ownerName = ownerName,
		cellEntry = cellEntry,
	}
end

local function canPreviewPlace(hit: any, def: any): (boolean, string?)
	if not hit.isOwnPlot then
		return false, "Sadece kendi plot'una inşa edebilirsin"
	end
	if not GridMath.isFootprintInside(hit.gx, hit.gz, def.sizeX, def.sizeZ) then
		return false, "Grid sınırları dışında"
	end
	local occMap = plotOccupancy[hit.plotId] or {}
	for dx = 0, def.sizeX - 1 do
		for dz = 0, def.sizeZ - 1 do
			if occMap[GridMath.cellKey(hit.gx + dx, hit.gz + dz)] ~= nil then
				return false, "Hücre dolu"
			end
		end
	end
	if (currentResources.Wood or 0) < (def.cost.Wood or 0)
		or (currentResources.Stone or 0) < (def.cost.Stone or 0)
		or (currentResources.Gold or 0) < (def.cost.Gold or 0)
	then
		return false, "Yetersiz kaynak"
	end
	return true, nil
end

local function updateGhostAt(screenPos: Vector2)
	local def = activeBuildId and Config.BUILDINGS[activeBuildId] or nil
	if not def then
		ghostPart.Parent = nil
		rangePreviewPart.Parent = nil
		return
	end

	-- W5: World structure placement & range preview (ArcherTower / Camps)
	if def.worldPlacement then
		local camera = workspace.CurrentCamera
		local baseplate = workspace:FindFirstChild("Baseplate")
		if not camera or not baseplate then
			ghostPart.Parent = nil
			rangePreviewPart.Parent = nil
			return
		end
		local ray = camera:ScreenPointToRay(screenPos.X, screenPos.Y)
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Include
		rp.FilterDescendantsInstances = { baseplate, workspace:FindFirstChild("World") }
		local r = workspace:Raycast(ray.Origin, ray.Direction * 700, rp)
		if not r then
			ghostPart.Parent = nil
			rangePreviewPart.Parent = nil
			return
		end
		local pos = Vector3.new(r.Position.X, 0.5, r.Position.Z)
		local inAllowedRegion: string? = nil
		for regId, rDef in pairs(Config.REGIONS) do
			local b = rDef.WorldBounds
			if pos.X >= b.MinX and pos.X <= b.MaxX and pos.Z >= b.MinZ and pos.Z <= b.MaxZ and def.allowedRegions and def.allowedRegions[regId] then
				inAllowedRegion = regId
				break
			end
		end
		local nearCampOk = true
		if def.structureCategory == "DefenseStructure" and type(def.maxDistanceFromOwnCamp) == "number" then
			nearCampOk = false
			for _, c in ipairs(currentCamps) do
				if not c.pendingPlacement and c.regionId == inAllowedRegion and typeof(c.worldPos) == "Vector3" then
					if (c.worldPos - pos).Magnitude <= def.maxDistanceFromOwnCamp then
						nearCampOk = true
						break
					end
				end
			end
		end
		local vDef = activeBuildVariantId and Config.RNG.BUILDING_VARIANTS and Config.RNG.BUILDING_VARIANTS[activeBuildVariantId]
		local validVDef = if vDef and vDef.baseType == def.id then vDef else nil
		local costMult = (validVDef and validVDef.costMultiplier) or 1.0
		local needWood = if (def.cost.Wood or 0) > 0 then math.max(1, math.round(def.cost.Wood * costMult)) else 0
		local needStone = if (def.cost.Stone or 0) > 0 then math.max(1, math.round(def.cost.Stone * costMult)) else 0
		local needGold = if (def.cost.Gold or 0) > 0 then math.max(1, math.round(def.cost.Gold * costMult)) else 0
		local affordOk = (currentResources.Wood or 0) >= needWood
			and (currentResources.Stone or 0) >= needStone
			and (currentResources.Gold or 0) >= needGold
		local previewOk = (inAllowedRegion ~= nil) and nearCampOk and affordOk
		local col = if previewOk then Color3.fromRGB(76, 217, 100) else Color3.fromRGB(235, 76, 76)

		ghostPart.Size = Vector3.new(Config.CELL_SIZE * (def.sizeX or 1) * 0.85, if def.structureCategory == "DefenseStructure" then 7.5 else 4.2, Config.CELL_SIZE * (def.sizeZ or 1) * 0.85)
		ghostPart.Color = col
		ghostPart.Position = pos + Vector3.new(0, ghostPart.Size.Y * 0.5, 0)
		ghostPart.Parent = workspace

		if def.towerRange and def.towerRange > 0 then
			-- M2.2 Section 17: Show the selected tower variant's real effective attack range
			local rangeBonus = (validVDef and validVDef.modifiers and validVDef.modifiers.rangeBonus) or 0
			local effectiveRange = math.max(4, math.round(def.towerRange * math.clamp(1 + rangeBonus, 0.5, 2.5) * 10) / 10)
			local diam = effectiveRange * 2
			rangePreviewPart.Size = Vector3.new(0.2, diam, diam)
			rangePreviewPart.Color = col
			rangePreviewPart.CFrame = CFrame.new(pos.X, 0.25, pos.Z) * CFrame.Angles(0, 0, math.rad(90))
			rangePreviewPart.Parent = workspace
		else
			rangePreviewPart.Parent = nil
		end
		return
	end

	rangePreviewPart.Parent = nil
	local hit = raycastPlotCell(screenPos)
	if not hit then
		ghostPart.Parent = nil
		return
	end

	local ok = canPreviewPlace(hit, def)
	ghostPart.Size = Vector3.new(Config.CELL_SIZE * def.sizeX * 0.85, 4.2, Config.CELL_SIZE * def.sizeZ * 0.85)
	ghostPart.Color = if ok then Color3.fromRGB(76, 217, 100) else Color3.fromRGB(235, 76, 76)
	ghostPart.Position = GridMath.footprintToWorld(hit.origin, hit.gx, hit.gz, def.sizeX, def.sizeZ, 2.6)
	ghostPart.Parent = workspace
end

local function tryPlaceAt(screenPos: Vector2)
	if isPlacing or not activeBuildId then
		return
	end
	local def = Config.BUILDINGS[activeBuildId]
	if not def then
		return
	end

	local hit = raycastPlotCell(screenPos)
	if not hit then
		feedbackEvent:Fire({ ok = false, text = "Bir plot hücresine tıkla" })
		return
	end

	local previewOk, previewReason = canPreviewPlace(hit, def)
	if not previewOk then
		feedbackEvent:Fire({ ok = false, text = previewReason or "Buraya inşa edilemez" })
		return
	end

	isPlacing = true
	local ok, res = pcall(function()
		return placeBuildingFunc:InvokeServer(activeBuildId, hit.gx, hit.gz, activeBuildVariantId)
	end)
	isPlacing = false

	if not ok or not res then
		feedbackEvent:Fire({ ok = false, text = "Sunucu hatası" })
		return
	end

	if res.state then
		applyState(res.state)
	end
	if res.ok then
		feedbackEvent:Fire({ ok = true, text = def.name .. " inşa edildi! (+2 Nüfus)" })
		updateGhostAt(screenPos)
	else
		feedbackEvent:Fire({ ok = false, text = res.reason or "İnşa reddedildi" })
	end
end

local function trySelectWorkerAt(screenPos: Vector2): boolean
	local camera = workspace.CurrentCamera
	local worldFolder = workspace:FindFirstChild("World")
	local plotsFolder = worldFolder and worldFolder:FindFirstChild("Plots")
	if not camera or not plotsFolder then
		return false
	end

	local ray = camera:ScreenPointToRay(screenPos.X, screenPos.Y)
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Include
	rayParams.FilterDescendantsInstances = { plotsFolder }

	local result = workspace:Raycast(ray.Origin, ray.Direction * 600, rayParams)
	if not result or not result.Instance then
		return false
	end

	local current: Instance? = result.Instance
	while current and current ~= plotsFolder do
		if current:IsA("Model") and current:GetAttribute("WorkerId") ~= nil then
			local ownerId = current:GetAttribute("OwnerUserId")
			if ownerId == localPlayer.UserId then
				selectedWorkerId = current:GetAttribute("WorkerId") :: string
				feedbackEvent:Fire({ ok = true, text = "İşçi seçildi! Atamak için bir Ağaç veya Kaya'ya tıkla" })
				return true
			else
				feedbackEvent:Fire({ ok = false, text = "Başka oyuncunun işçisini yönetemezsin" })
				return true
			end
		end
		current = current.Parent
	end
	return false
end

local function trySelectCampAt(screenPos: Vector2): boolean
	local camera = workspace.CurrentCamera
	local world = workspace:FindFirstChild("World")
	local campsFolder = world and world:FindFirstChild("Camps")
	if not camera or not campsFolder then
		return false
	end
	local ray = camera:ScreenPointToRay(screenPos.X, screenPos.Y)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { campsFolder }
	local res = workspace:Raycast(ray.Origin, ray.Direction * 700, rp)
	if not res or not res.Instance then
		return false
	end
	local cur: Instance? = res.Instance
	while cur and cur ~= campsFolder do
		if cur:IsA("Model") and cur:GetAttribute("CampId") then
			if cur:GetAttribute("OwnerUserId") == localPlayer.UserId then
				campSelectedEvent:Fire(cur:GetAttribute("CampId"))
			else
				feedbackEvent:Fire({ ok = false, text = "Başka oyuncunun kampını yönetemezsin" })
			end
			return true
		end
		cur = cur.Parent
	end
	return false
end

local function trySelectDefenseAt(screenPos: Vector2): boolean
	local camera = workspace.CurrentCamera
	local world = workspace:FindFirstChild("World")
	local defFolder = world and world:FindFirstChild("Defenses")
	if not camera or not defFolder then
		return false
	end
	local ray = camera:ScreenPointToRay(screenPos.X, screenPos.Y)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { defFolder }
	local res = workspace:Raycast(ray.Origin, ray.Direction * 700, rp)
	if not res or not res.Instance then
		return false
	end
	local cur: Instance? = res.Instance
	while cur and cur ~= defFolder do
		if cur:IsA("Model") and cur:GetAttribute("DefenseId") then
			if cur:GetAttribute("OwnerUserId") == localPlayer.UserId then
				defenseSelectedEvent:Fire(cur:GetAttribute("DefenseId"))
			else
				feedbackEvent:Fire({ ok = false, text = "Başka oyuncunun kulesini yönetemezsin" })
			end
			return true
		end
		cur = cur.Parent
	end
	return false
end

local function trySelectAtScreenPos(screenPos: Vector2)
	-- P1.1: Relocate a saved pendingPlacement camp safely in-place
	if activeBuildId and string.sub(activeBuildId, 1, 13) == "RelocateCamp:" then
		local campId = string.sub(activeBuildId, 14)
		local camera = workspace.CurrentCamera
		local baseplate = workspace:FindFirstChild("Baseplate")
		if camera and baseplate then
			local ray = camera:ScreenPointToRay(screenPos.X, screenPos.Y)
			local rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Include
			rp.FilterDescendantsInstances = { baseplate, workspace:FindFirstChild("World") }
			local r = workspace:Raycast(ray.Origin, ray.Direction * 700, rp)
			if r then
				local ok, res = pcall(function() return relocatePendingCampFunc:InvokeServer(campId, r.Position) end)
				feedbackEvent:Fire({
					ok = ok and res and res.ok,
					text = if ok and res and res.ok then "Bekleyen kamp yerleştirildi!" else ((res and res.reason) or "Kamp yerleştirilemedi"),
				})
				if ok and res and res.ok then
					setBuildMode(nil)
				end
			end
		end
		return
	end

	-- W5: Relocate a saved pendingPlacement DefenseStructure safely in-place
	if activeBuildId and string.sub(activeBuildId, 1, 16) == "RelocateDefense:" then
		local defId = string.sub(activeBuildId, 17)
		local camera = workspace.CurrentCamera
		local baseplate = workspace:FindFirstChild("Baseplate")
		if camera and baseplate then
			local ray = camera:ScreenPointToRay(screenPos.X, screenPos.Y)
			local rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Include
			rp.FilterDescendantsInstances = { baseplate, workspace:FindFirstChild("World") }
			local r = workspace:Raycast(ray.Origin, ray.Direction * 700, rp)
			if r then
				local ok, res = pcall(function() return relocatePendingDefenseFunc:InvokeServer(defId, r.Position) end)
				feedbackEvent:Fire({
					ok = ok and res and res.ok,
					text = if ok and res and res.ok then "Bekleyen kule yerleştirildi!" else ((res and res.reason) or "Kule yerleştirilemedi"),
				})
				if ok and res and res.ok then
					setBuildMode(nil)
				end
			end
		end
		return
	end

	-- W3/W5: World structure placement (ProductionCamps & DefenseStructures)
	if activeBuildId and Config.BUILDINGS[activeBuildId] and Config.BUILDINGS[activeBuildId].worldPlacement then
		local camera = workspace.CurrentCamera
		local baseplate = workspace:FindFirstChild("Baseplate")
		if camera and baseplate then
			local ray = camera:ScreenPointToRay(screenPos.X, screenPos.Y)
			local rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Include
			rp.FilterDescendantsInstances = { baseplate, workspace:FindFirstChild("World") }
			local r = workspace:Raycast(ray.Origin, ray.Direction * 700, rp)
			if r then
				local defId = activeBuildId
				local def = Config.BUILDINGS[defId]
				local ok, res
				if def.structureCategory == "DefenseStructure" then
					ok, res = pcall(function() return placeDefenseFunc:InvokeServer(defId, r.Position, activeBuildVariantId) end)
				else
					ok, res = pcall(function() return placeWorldCampFunc:InvokeServer(defId, r.Position, activeBuildVariantId) end)
				end
				feedbackEvent:Fire({
					ok = ok and res and res.ok,
					text = if ok and res and res.ok then (def.name .. " kuruldu!") else ((res and res.reason) or "Yapı kurulamadı"),
				})
				if ok and res and res.ok then
					setBuildMode(nil)
				end
			end
		end
		return
	end

	if trySelectCampAt(screenPos) then
		defenseSelectedEvent:Fire(nil)
		return
	end
	if trySelectDefenseAt(screenPos) then
		campSelectedEvent:Fire(nil)
		return
	end
	defenseSelectedEvent:Fire(nil)
	if trySelectWorkerAt(screenPos) then
		return
	end

	local hit = raycastPlotCell(screenPos)
	if not hit then
		selectedWorkerId = nil
		highlight.Parent = nil
		cellSelectedEvent:Fire(nil)
		return
	end

	-- If a worker is selected and player clicks a resource on their own plot, assign!
	if selectedWorkerId and hit.isOwnPlot and hit.cellEntry and hit.cellEntry.kind == "Resource" then
		local wid = selectedWorkerId
		selectedWorkerId = nil
		local ok, res = pcall(function()
			return assignWorkerFunc:InvokeServer(wid, hit.cellEntry.id)
		end)
		if ok and res and res.ok then
			feedbackEvent:Fire({ ok = true, text = "İşçi " .. hit.cellEntry.label .. " görevine atandı!" })
		else
			feedbackEvent:Fire({ ok = false, text = (res and res.reason) or "Atama başarısız" })
		end
		return
	end

	selectedWorkerId = nil

	if not hit.isOwnPlot then
		highlight.Color = Color3.fromRGB(255, 179, 64)
	elseif hit.cellEntry ~= nil then
		highlight.Color = Color3.fromRGB(80, 170, 255)
	else
		highlight.Color = Color3.fromRGB(76, 217, 100)
	end

	highlight.Position = GridMath.gridToWorld(hit.origin, hit.gx, hit.gz, 0.58)
	highlight.Parent = workspace

	cellSelectedEvent:Fire({
		plotId = hit.plotId,
		gx = hit.gx,
		gz = hit.gz,
		isOwnPlot = hit.isOwnPlot,
		ownerName = hit.ownerName,
		cellStatus = if hit.cellEntry then hit.cellEntry.label else "Boş",
		cellKind = if hit.cellEntry then hit.cellEntry.kind else nil,
		cellId = if hit.cellEntry then hit.cellEntry.id else nil,
	})
end

UserInputService.InputChanged:Connect(function(input, gameProcessed)
	if gameProcessed then
		hoverTile.Parent = nil
		ghostPart.Parent = nil
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseMovement then
		local pos = Vector2.new(input.Position.X, input.Position.Y)
		if controlMode == "RTS" and not activeBuildId and pressStartPos then
			local delta = (pos - pressStartPos).Magnitude
			if delta > TAP_MAX_DELTA then
				isBoxDragging = true
				local minX = math.min(pressStartPos.X, pos.X)
				local minY = math.min(pressStartPos.Y, pos.Y)
				boxFrame.Position = UDim2.fromOffset(minX, minY)
				boxFrame.Size = UDim2.fromOffset(math.abs(pos.X - pressStartPos.X), math.abs(pos.Y - pressStartPos.Y))
				boxFrame.Visible = true
				return
			end
		end
		if activeBuildId then
			hoverTile.Parent = nil
			updateGhostAt(pos)
		else
			ghostPart.Parent = nil
			local hit = raycastPlotCell(pos)
			if hit then
				hoverTile.Position = GridMath.gridToWorld(hit.origin, hit.gx, hit.gz, 0.55)
				hoverTile.Parent = workspace
			else
				hoverTile.Parent = nil
			end
		end
	end
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	if input.KeyCode == Enum.KeyCode.Escape then
		if activeBuildId then buildModeEvent:Fire(nil) end
		if controlMode == "RTS" then clearRTSSelection() end
		return
	end
	if input.KeyCode == Enum.KeyCode.X and controlMode == "RTS" then
		local ids = getSelectedUnitIdList()
		if #ids > 0 then
			pcall(function() issueUnitCommandFunc:InvokeServer(ids, "Stop", nil) end)
			feedbackEvent:Fire({ ok = true, text = "RTS: Dur emri verildi" })
		end
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton2 and controlMode == "RTS" and not activeBuildId then
		rmbStartPos = Vector2.new(input.Position.X, input.Position.Y)
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
	then
		pressStartPos = Vector2.new(input.Position.X, input.Position.Y)
		isBoxDragging = false
	end
end)

UserInputService.InputEnded:Connect(function(input, gameProcessed)
	if input.UserInputType == Enum.UserInputType.MouseButton2 and rmbStartPos then
		local endPos = Vector2.new(input.Position.X, input.Position.Y)
		local dist = (endPos - rmbStartPos).Magnitude
		rmbStartPos = nil
		if not gameProcessed and dist <= TAP_MAX_DELTA and controlMode == "RTS" and not activeBuildId then
			issueRTSContextCommand(endPos)
		end
		return
	end
	if gameProcessed or not pressStartPos then
		pressStartPos = nil
		isBoxDragging = false
		boxFrame.Visible = false
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
	then
		local startPos = pressStartPos
		local endPos = Vector2.new(input.Position.X, input.Position.Y)
		local wasBox = isBoxDragging
		pressStartPos = nil
		isBoxDragging = false
		boxFrame.Visible = false
		if wasBox and controlMode == "RTS" and not activeBuildId then
			local shift = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
			selectUnitsInBox(startPos, endPos, shift)
			return
		end
		if (endPos - startPos).Magnitude <= TAP_MAX_DELTA then
			if activeBuildId then
				if string.sub(activeBuildId, 1, 13) == "RelocateCamp:"
					or string.sub(activeBuildId, 1, 16) == "RelocateDefense:"
					or (Config.BUILDINGS[activeBuildId] and Config.BUILDINGS[activeBuildId].worldPlacement)
				then
					trySelectAtScreenPos(endPos)
				else
					tryPlaceAt(endPos)
				end
			elseif controlMode == "RTS" then
				local shift = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
				selectUnitsInBox(endPos - Vector2.new(18, 18), endPos + Vector2.new(18, 18), shift)
			else
				trySelectAtScreenPos(endPos)
			end
		end
	end
end)
