-- ServerScriptService/Services/TerritoryService.luau
-- G8.1 Server-Authoritative Strategic Open-World Territory Conquest & Civilization Bonuses
-- Runtime per-WorldRunId/CivilizationRunId ownership (never written to PersistentProfile, never blocks shared ResourceService access)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local CombatService = require(script.Parent.CombatService)
local PassiveIncomeService = require(script.Parent.PassiveIncomeService)
local PlayerStateService = require(script.Parent.PlayerStateService)
local WorldSessionService = require(script.Parent.WorldSessionService)

local TerritoryService = {}

export type TerritoryRecord = {
	TerritoryId: string,
	WorldRunId: string,
	TerritoryType: string,
	DisplayName: string,
	WorldPosition: Vector3,
	CaptureRadius: number,
	OwnerUserId: number?,
	OwnerName: string?,
	OwnerCivilizationRunId: string?,
	OwnerCivGen: number,
	CaptureState: string, -- "Neutral" | "Guarded" | "Capturing" | "Controlled" | "Contested"
	CaptureProgress: number,
	CapturingUserId: number?,
	CapturingCivRunId: string?,
	BonusDefinition: { stat: string, amount: number, label: string },
	GuardWaveDefinition: { { defId: string, offset: Vector3 } },
	AbandonmentTimer: number,
	PvEGuardMobIds: { string },
	order: number,
	model: Model?,
	bannerPart: Part?,
	statusLabel: TextLabel?,
}

local territories: { [string]: TerritoryRecord } = {}
local orderedIds: { string } = {}
local guardWaveSeq = 0
local loopStarted = false
local initialized = false

local sessionValidator: ((number) -> boolean)? = nil
local onStateChangedCallback: ((Player) -> ())? = nil
local studioTestPlayers: { [number]: any } = {}

function TerritoryService.SetSessionValidator(fn: ((number) -> boolean)?)
	sessionValidator = fn
end

function TerritoryService.RegisterTestPlayer(mockPlayer: any)
	if RunService:IsStudio() and type(mockPlayer) == "table" and type(mockPlayer.UserId) == "number" then
		studioTestPlayers[mockPlayer.UserId] = mockPlayer
	end
end

function TerritoryService.UnregisterTestPlayer(userId: number)
	if RunService:IsStudio() then
		studioTestPlayers[userId] = nil
	end
end

local function findPlayer(userId: number): any?
	local real = Players:GetPlayerByUserId(userId)
	if real then
		return real
	end
	if RunService:IsStudio() then
		return studioTestPlayers[userId]
	end
	return nil
end

local function isSessionValid(userId: number): boolean
	if sessionValidator then
		return sessionValidator(userId)
	end
	local p = findPlayer(userId)
	if not p then
		return false
	end
	return PlayerStateService.IsSessionActive(p)
		and PlayerStateService.IsInitialized(p)
		and not PlayerStateService.IsTransitionUnknown(p)
end

local function getCivContext(playerOrUid: any): (string?, number)
	local p = if type(playerOrUid) == "number" then findPlayer(playerOrUid) else playerOrUid
	if not p then
		return nil, 0
	end
	local meta = PlayerStateService.GetActiveCivilizationMeta(p)
	return meta and meta.civilizationRunId or nil, PlayerStateService.GetCivGeneration(p)
end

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

local function updateTerritoryVisual(t: TerritoryRecord)
	if t.bannerPart then
		if t.OwnerUserId then
			local def = Config.TERRITORIES[t.TerritoryId]
			t.bannerPart.Color = (def and def.BannerColor) or Color3.fromRGB(64, 178, 96)
		elseif t.CaptureState == "Contested" then
			t.bannerPart.Color = Color3.fromRGB(224, 142, 42)
		elseif t.CaptureState == "Capturing" then
			t.bannerPart.Color = Color3.fromRGB(72, 148, 232)
		else
			t.bannerPart.Color = Color3.fromRGB(148, 152, 162)
		end
	end
	if t.statusLabel then
		local ownerStr = if t.OwnerName then ("Sahip: " .. t.OwnerName) else "Tarafsız"
		local rules = Config.TERRITORY_RULES or {}
		local capDur = rules.CAPTURE_DURATION or 20
		local extra = ""
		if t.CaptureState == "Capturing" then
			extra = string.format(" (%.0f/%.0fsn)", t.CaptureProgress, capDur)
		elseif t.AbandonmentTimer > 0 then
			extra = string.format(" (Terk: %.0fsn)", math.max(0, (rules.ABANDONMENT_DURATION or 30) - t.AbandonmentTimer))
		end
		t.statusLabel.Text = string.format("%s · %s\n%s · %s%s", t.DisplayName, t.BonusDefinition.label, ownerStr, t.CaptureState, extra)
	end
end

local function spawnTerritoryVisual(t: TerritoryRecord)
	local worldFolder = workspace:FindFirstChild("World")
	if not worldFolder then
		return
	end
	local folder = worldFolder:FindFirstChild("Territories")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Territories"
		folder.Parent = worldFolder
	end
	local existing = folder:FindFirstChild(t.TerritoryId)
	if existing then
		existing:Destroy()
	end

	local model = Instance.new("Model")
	model.Name = t.TerritoryId
	model:SetAttribute("TerritoryId", t.TerritoryId)
	model:SetAttribute("TerritoryType", t.TerritoryType)

	local pos = t.WorldPosition
	-- Non-colliding ground capture zone indicator
	local zone = makePart({
		Name = "CaptureZone",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.25, t.CaptureRadius * 2, t.CaptureRadius * 2),
		CFrame = CFrame.new(pos.X, 0.12, pos.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(88, 96, 110),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.72,
		CanCollide = false,
		Parent = model,
	})

	-- Placeholder outpost monument post (small center pedestal; does not block paths or roads)
	local post = makePart({
		Name = "OutpostPost",
		Size = Vector3.new(2.2, 8, 2.2),
		Position = Vector3.new(pos.X, 4, pos.Z),
		Color = Color3.fromRGB(108, 102, 96),
		Material = Enum.Material.Brick,
		CanCollide = true,
		Parent = model,
	})

	local banner = makePart({
		Name = "OutpostBanner",
		Size = Vector3.new(0.6, 3.2, 4.4),
		Position = Vector3.new(pos.X + 1.5, 6.4, pos.Z),
		Color = Color3.fromRGB(148, 152, 162),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Parent = model,
	})

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(220, 42)
	bb.StudsOffset = Vector3.new(0, 6.2, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = 300
	bb.Parent = post

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(22, 28, 38)
	lbl.BackgroundTransparency = 0.18
	lbl.TextColor3 = Color3.fromRGB(240, 246, 255)
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 11
	lbl.TextWrapped = true
	lbl.Parent = bb
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = lbl

	model.PrimaryPart = zone
	model.Parent = folder
	t.model = model
	t.bannerPart = banner
	t.statusLabel = lbl
	updateTerritoryVisual(t)
end

local function clearPvEGuards(t: TerritoryRecord)
	for _, mobId in ipairs(t.PvEGuardMobIds) do
		CombatService.RemoveManagedMob(mobId)
	end
	t.PvEGuardMobIds = {}
end

local function spawnPvEGuardWave(t: TerritoryRecord)
	clearPvEGuards(t)
	guardWaveSeq += 1
	for idx, gSpec in ipairs(t.GuardWaveDefinition) do
		local mobId = string.format("TerrGuard_%s_%d_%d", t.TerritoryId, guardWaveSeq, idx)
		local pos = t.WorldPosition + (gSpec.offset or Vector3.zero)
		if CombatService.SpawnManagedMob(mobId, gSpec.defId, pos) then
			table.insert(t.PvEGuardMobIds, mobId)
		end
	end
end

local function countAlivePvEGuards(t: TerritoryRecord): number
	local alive = 0
	for _, mobId in ipairs(t.PvEGuardMobIds) do
		if CombatService.IsMobAlive(mobId) then
			alive += 1
		end
	end
	return alive
end

local function notifyAllPlayers()
	if not onStateChangedCallback then
		return
	end
	for _, p in ipairs(Players:GetPlayers()) do
		onStateChangedCallback(p)
	end
end

-- Release territory ownership cleanly to neutral, flushing passive Gold BEFORE bonus removal & refreshing soldier stats without free heal
local function releaseOwnershipToNeutral(t: TerritoryRecord, respawnGuards: boolean)
	local prevOwnerId = t.OwnerUserId
	local prevOwner = if prevOwnerId then findPlayer(prevOwnerId) else nil

	if prevOwner then
		PassiveIncomeService.FlushNow(prevOwner)
	end

	t.OwnerUserId = nil
	t.OwnerName = nil
	t.OwnerCivilizationRunId = nil
	t.OwnerCivGen = 0
	t.CaptureProgress = 0
	t.CapturingUserId = nil
	t.CapturingCivRunId = nil
	t.AbandonmentTimer = 0

	if prevOwnerId then
		CombatService.ClearTerritoryGuardsForPlayer(prevOwnerId, t.TerritoryId)
	end
	if prevOwner then
		CombatService.RefreshSoldierStats(prevOwner)
	end

	if respawnGuards then
		spawnPvEGuardWave(t)
		t.CaptureState = if countAlivePvEGuards(t) > 0 then "Guarded" else "Neutral"
	else
		t.CaptureState = "Neutral"
	end
	updateTerritoryVisual(t)
end

function TerritoryService.Init()
	if initialized then
		return
	end
	initialized = true
	local worldRunId = WorldSessionService.GetServerWorldRunId()
	territories = {}
	orderedIds = {}

	local list = {}
	for _, def in pairs(Config.TERRITORIES or {}) do
		table.insert(list, def)
	end
	table.sort(list, function(a, b)
		return (a.order or 99) < (b.order or 99)
	end)

	for _, def in ipairs(list) do
		local rec: TerritoryRecord = {
			TerritoryId = def.TerritoryId,
			WorldRunId = worldRunId,
			TerritoryType = def.TerritoryType,
			DisplayName = def.DisplayName,
			WorldPosition = def.WorldPosition,
			CaptureRadius = def.CaptureRadius or ((Config.TERRITORY_RULES and Config.TERRITORY_RULES.CAPTURE_RADIUS) or 18),
			OwnerUserId = nil,
			OwnerName = nil,
			OwnerCivilizationRunId = nil,
			OwnerCivGen = 0,
			CaptureState = "Guarded",
			CaptureProgress = 0,
			CapturingUserId = nil,
			CapturingCivRunId = nil,
			BonusDefinition = {
				stat = def.BonusDefinition.stat,
				amount = def.BonusDefinition.amount,
				label = def.BonusDefinition.label,
			},
			GuardWaveDefinition = def.GuardWaveDefinition or {},
			AbandonmentTimer = 0,
			PvEGuardMobIds = {},
			order = def.order or 99,
			model = nil,
			bannerPart = nil,
			statusLabel = nil,
		}
		territories[rec.TerritoryId] = rec
		table.insert(orderedIds, rec.TerritoryId)
		spawnTerritoryVisual(rec)
		spawnPvEGuardWave(rec)
		rec.CaptureState = if countAlivePvEGuards(rec) > 0 then "Guarded" else "Neutral"
		updateTerritoryVisual(rec)
	end
end

function TerritoryService.GetControlledCount(userId: number): number
	if not isSessionValid(userId) then
		return 0
	end
	local curCivId, curCivGen = getCivContext(userId)
	local count = 0
	for _, t in pairs(territories) do
		if t.OwnerUserId == userId
			and t.OwnerCivilizationRunId ~= nil
			and t.OwnerCivilizationRunId == curCivId
			and t.OwnerCivGen == curCivGen
		then
			count += 1
		end
	end
	return count
end

-- Aggregate bonuses cleanly ONCE per controlled territory (zero double-stacking; stops immediately on invalid/stale session)
function TerritoryService.GetPlayerTerritoryBonuses(player: Player): {
	woodGatherSpeed: number,
	miningGatherSpeed: number,
	passiveGoldBonus: number,
	soldierDamageBonus: number,
}
	local out = {
		woodGatherSpeed = 0,
		miningGatherSpeed = 0,
		passiveGoldBonus = 0,
		soldierDamageBonus = 0,
	}
	if not player or type(player.UserId) ~= "number" then
		return out
	end
	local uid = player.UserId
	if not isSessionValid(uid) then
		return out
	end
	local curCivId, curCivGen = getCivContext(player)
	if not curCivId then
		return out
	end

	local countedIds: { [string]: boolean } = {}
	for _, tid in ipairs(orderedIds) do
		local t = territories[tid]
		if t and not countedIds[tid]
			and t.OwnerUserId == uid
			and t.OwnerCivilizationRunId == curCivId
			and t.OwnerCivGen == curCivGen
		then
			countedIds[tid] = true
			local stat = t.BonusDefinition.stat
			local amt = tonumber(t.BonusDefinition.amount) or 0
			if amt > 0 and (out :: any)[stat] ~= nil then
				(out :: any)[stat] += amt
			end
		end
	end
	return out
end

function TerritoryService.GetTerritory(territoryId: string): TerritoryRecord?
	return territories[territoryId]
end

function TerritoryService.SendSoldiersToTerritory(player: Player, territoryId: any, soldierIds: { string }?): (boolean, string?, number)
	if not isSessionValid(player.UserId) then
		return false, "Aktif oturum gerekli", 0
	end
	if type(territoryId) ~= "string" then
		return false, "Geçersiz bölge kimliği", 0
	end
	local t = territories[territoryId]
	if not t then
		return false, "Bölge bulunamadı", 0
	end
	return CombatService.SendSoldiersToPoint(player, t.WorldPosition, soldierIds)
end

function TerritoryService.AssignGuardToTerritory(player: Player, territoryId: any, soldierId: any?): (boolean, string?)
	if not isSessionValid(player.UserId) then
		return false, "Aktif oturum gerekli"
	end
	if type(territoryId) ~= "string" then
		return false, "Geçersiz bölge kimliği"
	end
	local t = territories[territoryId]
	if not t then
		return false, "Bölge bulunamadı"
	end
	local curCivId, curCivGen = getCivContext(player)
	if t.OwnerUserId ~= player.UserId or t.OwnerCivilizationRunId ~= curCivId or t.OwnerCivGen ~= curCivGen then
		return false, "Yalnızca kontrol ettiğin bölgeye muhafız atayabilirsin"
	end
	local targetSoldierId = if type(soldierId) == "string" and soldierId ~= ""
		then soldierId
		else CombatService.PickUnassignedSoldierForTerritory(player)
	if not targetSoldierId then
		return false, "Bölge muhafızı olarak atanabilecek boşta asker yok"
	end
	local rules = Config.TERRITORY_RULES or {}
	local ok, err = CombatService.AssignSoldierToTerritory(player, targetSoldierId, t.TerritoryId, t.WorldPosition, rules.GUARD_RADIUS or 20)
	if ok then
		t.AbandonmentTimer = 0
		updateTerritoryVisual(t)
	end
	return ok, err
end

function TerritoryService.RecallGuardsFromTerritory(player: Player, territoryId: any, soldierId: any?): (boolean, string?)
	if not isSessionValid(player.UserId) then
		return false, "Aktif oturum gerekli"
	end
	if type(territoryId) ~= "string" then
		return false, "Geçersiz bölge kimliği"
	end
	local t = territories[territoryId]
	if not t then
		return false, "Bölge bulunamadı"
	end
	if type(soldierId) == "string" and soldierId ~= "" then
		return CombatService.UnassignSoldierFromTerritory(player, soldierId)
	end
	local count = CombatService.GetAssignedTerritoryGuardCount(player.UserId, t.TerritoryId)
	if count <= 0 then
		return false, "Bu bölgede atanmış muhafızın yok"
	end
	CombatService.ClearTerritoryGuardsForPlayer(player.UserId, t.TerritoryId)
	return true, nil
end

local function stepTerritory(t: TerritoryRecord, dt: number): boolean
	local rules = Config.TERRITORY_RULES or {}
	local minCapture = rules.MIN_CAPTURE_SOLDIERS or 2
	local capDuration = rules.CAPTURE_DURATION or 20
	local maxPerPlayer = rules.MAX_TERRITORIES_PER_PLAYER or 2
	local minGuards = rules.MIN_GUARD_SOLDIERS or 1
	local abandonDur = rules.ABANDONMENT_DURATION or 30
	local dirty = false

	-- Owned territory maintenance & abandonment checks
	if t.OwnerUserId ~= nil then
		local ownerId = t.OwnerUserId
		local curCivId, curCivGen = getCivContext(ownerId)
		if not isSessionValid(ownerId) or curCivId ~= t.OwnerCivilizationRunId or curCivGen ~= t.OwnerCivGen then
			releaseOwnershipToNeutral(t, true)
			return true
		end

		local guardCheckRadius = rules.GUARD_RADIUS or t.CaptureRadius
		local assignedGuards = CombatService.GetAssignedTerritoryGuardCount(ownerId, t.TerritoryId, t.WorldPosition, guardCheckRadius)
		local inRadius = CombatService.GetLivingSoldiersInRadius(t.WorldPosition, t.CaptureRadius)
		local otherEligible = false
		for uid, sIds in pairs(inRadius) do
			if uid ~= ownerId and #sIds >= minCapture then
				otherEligible = true
				break
			end
		end

		if assignedGuards < minGuards then
			t.AbandonmentTimer += dt
			dirty = true
			if t.AbandonmentTimer >= abandonDur then
				releaseOwnershipToNeutral(t, true)
				return true
			end
		else
			if t.AbandonmentTimer > 0 then
				t.AbandonmentTimer = 0
				dirty = true
			end
		end

		local nextState = if otherEligible then "Contested" else "Controlled"
		if t.CaptureState ~= nextState then
			t.CaptureState = nextState
			dirty = true
		end
		if dirty then
			updateTerritoryVisual(t)
		end
		return dirty
	end

	-- Unowned territory: PvE guard wave MUST be defeated before any capture can progress
	if countAlivePvEGuards(t) > 0 then
		if t.CaptureState ~= "Guarded" or t.CaptureProgress ~= 0 then
			t.CaptureState = "Guarded"
			t.CaptureProgress = 0
			t.CapturingUserId = nil
			t.CapturingCivRunId = nil
			updateTerritoryVisual(t)
			return true
		end
		return false
	end

	-- Scan living valid-session soldiers inside CaptureRadius
	local inRadius = CombatService.GetLivingSoldiersInRadius(t.WorldPosition, t.CaptureRadius)
	local eligibleUsers: { number } = {}
	for uid, sIds in pairs(inRadius) do
		if #sIds >= minCapture and isSessionValid(uid) then
			table.insert(eligibleUsers, uid)
		end
	end
	table.sort(eligibleUsers)

	if #eligibleUsers >= 2 then
		-- Multiple eligible armies present: Contested -> progress pauses cleanly (zero open-world PvP damage)
		if t.CaptureState ~= "Contested" then
			t.CaptureState = "Contested"
			updateTerritoryVisual(t)
			return true
		end
		return false
	elseif #eligibleUsers == 1 then
		local uid = eligibleUsers[1]
		local claimant = findPlayer(uid)
		local curCivId, curCivGen = getCivContext(uid)
		if not claimant or not curCivId then
			return false
		end
		-- Enforce max 2 territories per player on the server
		if TerritoryService.GetControlledCount(uid) >= maxPerPlayer then
			if t.CaptureState ~= "Neutral" or t.CaptureProgress ~= 0 then
				t.CaptureState = "Neutral"
				t.CaptureProgress = 0
				t.CapturingUserId = nil
				t.CapturingCivRunId = nil
				updateTerritoryVisual(t)
				return true
			end
			return false
		end

		if t.CapturingUserId ~= uid or t.CapturingCivRunId ~= curCivId then
			t.CapturingUserId = uid
			t.CapturingCivRunId = curCivId
			t.CaptureProgress = 0
		end
		-- Constant capture rate (1.0s/s regardless of soldier count above minimum — no speed scaling exploit)
		t.CaptureProgress = math.min(capDuration, t.CaptureProgress + dt)
		t.CaptureState = "Capturing"
		dirty = true

		if t.CaptureProgress >= capDuration then
			-- Final authoritative verification before transferring control
			if isSessionValid(uid) and TerritoryService.GetControlledCount(uid) < maxPerPlayer then
				PassiveIncomeService.FlushNow(claimant)
				t.OwnerUserId = uid
				t.OwnerName = claimant.DisplayName or claimant.Name or tostring(uid)
				t.OwnerCivilizationRunId = curCivId
				t.OwnerCivGen = curCivGen
				t.CaptureState = "Controlled"
				t.CaptureProgress = capDuration
				t.CapturingUserId = nil
				t.CapturingCivRunId = nil
				t.AbandonmentTimer = 0
				-- Auto-assign up to 1 unassigned capturing soldier inside radius as initial guard (mutually exclusive with camp guards)
				for _, sid in ipairs(inRadius[uid] or {}) do
					local gOk = CombatService.AssignSoldierToTerritory(claimant, sid, t.TerritoryId, t.WorldPosition, rules.GUARD_RADIUS or 20)
					if gOk then
						break
					end
				end
				CombatService.RefreshSoldierStats(claimant)
			end
		end
		updateTerritoryVisual(t)
		return dirty
	else
		-- Documented policy (PROGRESS_RESET_ON_LEAVE): leaving resets uncommitted capture progress cleanly to 0
		if t.CaptureState ~= "Neutral" or t.CaptureProgress > 0 or t.CapturingUserId ~= nil then
			t.CaptureState = "Neutral"
			t.CaptureProgress = 0
			t.CapturingUserId = nil
			t.CapturingCivRunId = nil
			updateTerritoryVisual(t)
			return true
		end
		return false
	end
end

function TerritoryService.StepForTest(dt: number)
	if not RunService:IsStudio() then
		return
	end
	local rem = math.max(0, dt)
	local slice = (Config.TERRITORY_RULES and Config.TERRITORY_RULES.TICK_INTERVAL) or 0.5
	while rem > 0 do
		local step = math.min(slice, rem)
		for _, tid in ipairs(orderedIds) do
			local t = territories[tid]
			if t then
				stepTerritory(t, step)
			end
		end
		rem -= step
	end
end

function TerritoryService.ClearPvEGuardsForTest(territoryId: string)
	if not RunService:IsStudio() then
		return
	end
	local t = territories[territoryId]
	if t then
		clearPvEGuards(t)
		if t.OwnerUserId == nil then
			t.CaptureState = "Neutral"
			updateTerritoryVisual(t)
		end
	end
end

function TerritoryService.ResetAllForTest()
	if not RunService:IsStudio() then
		return
	end
	for _, tid in ipairs(orderedIds) do
		local t = territories[tid]
		if t then
			releaseOwnershipToNeutral(t, true)
		end
	end
end

function TerritoryService.OnPlayerCivilizationChanged(player: Player)
	local uid = player.UserId
	local anyChanged = false
	for _, tid in ipairs(orderedIds) do
		local t = territories[tid]
		if t then
			if t.OwnerUserId == uid then
				releaseOwnershipToNeutral(t, true)
				anyChanged = true
			elseif t.CapturingUserId == uid then
				t.CapturingUserId = nil
				t.CapturingCivRunId = nil
				t.CaptureProgress = 0
				t.CaptureState = if countAlivePvEGuards(t) > 0 then "Guarded" else "Neutral"
				updateTerritoryVisual(t)
				anyChanged = true
			end
		end
	end
	if anyChanged then
		notifyAllPlayers()
	end
end

function TerritoryService.CleanupPlayer(player: Player)
	TerritoryService.OnPlayerCivilizationChanged(player)
end

function TerritoryService.GetSummary(player: Player)
	local rules = Config.TERRITORY_RULES or {}
	local list = {}
	for _, tid in ipairs(orderedIds) do
		local t = territories[tid]
		if t then
			local guardCheckRadius = rules.GUARD_RADIUS or t.CaptureRadius
			local ownGuards = if t.OwnerUserId then CombatService.GetAssignedTerritoryGuardCount(t.OwnerUserId, t.TerritoryId, t.WorldPosition, guardCheckRadius) else 0
			table.insert(list, {
				territoryId = t.TerritoryId,
				territoryType = t.TerritoryType,
				displayName = t.DisplayName,
				worldPosition = t.WorldPosition,
				captureRadius = t.CaptureRadius,
				ownerUserId = t.OwnerUserId,
				ownerName = t.OwnerName,
				isOwnedByMe = t.OwnerUserId == player.UserId,
				captureState = t.CaptureState,
				captureProgress = math.round(t.CaptureProgress * 10) / 10,
				captureDuration = rules.CAPTURE_DURATION or 20,
				alivePvEGuards = countAlivePvEGuards(t),
				assignedGuards = ownGuards,
				abandonmentRemaining = if t.AbandonmentTimer > 0
					then math.max(0, math.ceil((rules.ABANDONMENT_DURATION or 30) - t.AbandonmentTimer))
					else nil,
				bonus = t.BonusDefinition,
			})
		end
	end
	return {
		territories = list,
		controlledCount = TerritoryService.GetControlledCount(player.UserId),
		maxPerPlayer = rules.MAX_TERRITORIES_PER_PLAYER or 2,
		activeBonuses = TerritoryService.GetPlayerTerritoryBonuses(player),
	}
end

function TerritoryService.Start(onStateChanged: (Player) -> ())
	onStateChangedCallback = onStateChanged
	if not initialized then
		TerritoryService.Init()
	end
	if loopStarted then
		return
	end
	loopStarted = true
	local interval = (Config.TERRITORY_RULES and Config.TERRITORY_RULES.TICK_INTERVAL) or 0.5
	task.spawn(function()
		while true do
			task.wait(interval)
			local anyDirty = false
			for _, tid in ipairs(orderedIds) do
				local t = territories[tid]
				if t and stepTerritory(t, interval) then
					anyDirty = true
				end
			end
			if anyDirty then
				notifyAllPlayers()
			end
		end
	end)
end

return TerritoryService
