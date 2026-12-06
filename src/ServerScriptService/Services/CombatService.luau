-- ServerScriptService/Services/CombatService.luau
-- Server-authoritative PvE combat: soldiers, neutral bandit camp, and one-time conquest loot (S5)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local UnitCommands = require(Shared:WaitForChild("UnitCommands"))
local PlotService = require(script.Parent.PlotService)
local EconomyService = require(script.Parent.EconomyService)
local BuildingService = require(script.Parent.BuildingService)
local RNGService = require(script.Parent.RNGService)
local NavigationService = require(script.Parent.NavigationService)

local CombatService = {}

type SoldierRecord = {
	id: string,
	unitType: string, -- "Infantry" | "Archer"
	squadId: number,
	ownerUserId: number,
	hp: number,
	maxHp: number,
	damage: number,
	range: number,
	moveSpeed: number,
	attackInterval: number,
	state: string, -- "Idle" | "Marching" | "Fighting" | "MovingToPoint" | "ReturningHome" | "Holding"
	activeOrder: string,
	orderSource: string,
	autoEnabled: boolean,
	moveTargetPos: Vector3?,
	path: { Vector3 }?,
	pathIndex: number,
	pathNavVersion: number,
	attackTimer: number,
	pos: Vector3,
	homePos: Vector3,
	model: Model,
}

local playerSoldiers: { [number]: { SoldierRecord } } = {}
local campHpByUser: { [number]: number } = {}
local campConqueredByUser: { [number]: boolean } = {}
local campAttackTimerByUser: { [number]: number } = {}
local nextSoldierSeq = 0
local onStateChangedCallback: ((Player) -> ())? = nil
local loopStarted = false

local function makePart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		(part :: any)[k] = v
	end
	return part
end

function CombatService.Init()
	local worldFolder = workspace:FindFirstChild("World")
	if not worldFolder then
		return
	end
	local existing = worldFolder:FindFirstChild("EnemyCamp")
	if existing then
		existing:Destroy()
	end

	local camp = Instance.new("Model")
	camp.Name = "EnemyCamp"
	local pos = Config.ENEMY_CAMP.POSITION

	local tent = makePart({
		Name = "BanditTent",
		Size = Vector3.new(9, 5.5, 9),
		Position = pos + Vector3.new(0, 2.75, 0),
		Color = Color3.fromRGB(162, 42, 42),
		Material = Enum.Material.SmoothPlastic,
		Parent = camp,
	})

	makePart({
		Name = "Tower",
		Size = Vector3.new(3.5, 9, 3.5),
		Position = pos + Vector3.new(-6, 4.5, -5),
		Color = Color3.fromRGB(96, 68, 48),
		Material = Enum.Material.SmoothPlastic,
		Parent = camp,
	})

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(170, 34)
	billboard.StudsOffset = Vector3.new(0, 6.5, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 320
	billboard.Parent = tent

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(96, 22, 22)
	lbl.BackgroundTransparency = 0.15
	lbl.TextColor3 = Color3.fromRGB(255, 236, 236)
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 14
	lbl.Text = "Haydut Kampı (PvE)"
	lbl.Parent = billboard
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 8)
	c.Parent = lbl

	camp.PrimaryPart = tent
	camp.Parent = worldFolder
end

local function spawnSoldierModel(ownerUserId: number, soldierId: string, pos: Vector3, armorColor: Color3): Model
	local worldFolder = workspace:FindFirstChild("World")
	local folder = worldFolder and worldFolder:FindFirstChild("Soldiers")
	if worldFolder and not folder then
		folder = Instance.new("Folder")
		folder.Name = "Soldiers"
		folder.Parent = worldFolder
	end

	local model = Instance.new("Model")
	model.Name = soldierId
	model:SetAttribute("OwnerUserId", ownerUserId)

	local body = makePart({
		Name = "Armor",
		Size = Vector3.new(2.0, 2.6, 1.5),
		Position = pos + Vector3.new(0, 1.3, 0),
		Color = armorColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	makePart({
		Name = "Helmet",
		Size = Vector3.new(1.4, 1.4, 1.4),
		Position = body.Position + Vector3.new(0, 2.0, 0),
		Color = Color3.fromRGB(178, 186, 198),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	model.PrimaryPart = body
	model.Parent = folder or workspace
	return model
end

local function assignSoldierPath(s: SoldierRecord, goalPos: Vector3): boolean
	local path, ok = NavigationService.ComputePath(s.pos, goalPos)
	if ok and path then
		s.path = path
		s.pathIndex = 1
		s.pathNavVersion = NavigationService.GetVersion()
		return true
	end
	s.path = nil
	s.pathIndex = 1
	return false
end

local function stepSoldierMove(s: SoldierRecord, goalPos: Vector3, dt: number): (boolean, boolean)
	local curVer = NavigationService.GetVersion()
	if not s.path then
		if not assignSoldierPath(s, goalPos) then
			return false, true
		end
	elseif s.pathNavVersion ~= curVer then
		if NavigationService.IsPathBlocked(s.path, s.pathIndex) then
			if not assignSoldierPath(s, goalPos) then
				return false, true
			end
		else
			s.pathNavVersion = curVer
		end
	end
	local newPos, nextIdx, dir, arrived = NavigationService.FollowPath(s.pos, s.path :: { Vector3 }, s.pathIndex, s.moveSpeed, dt)
	s.pos = newPos
	s.pathIndex = nextIdx
	local bob = math.abs(math.sin(os.clock() * 11)) * 0.25
	local p = s.pos + Vector3.new(0, 1.3 + bob, 0)
	if dir.Magnitude > 0.05 then
		s.model:PivotTo(CFrame.lookAt(p, p + Vector3.new(dir.X, 0, dir.Z)))
	else
		s.model:PivotTo(CFrame.new(p))
	end
	return arrived, false
end

local function stepCombat(dt: number)
	local campPos = Config.ENEMY_CAMP.POSITION

	for userId, list in pairs(playerSoldiers) do
		local player = Players:GetPlayerByUserId(userId)
		if not player or #list == 0 then
			continue
		end

		local dirty = false
		local anyFighting = false

		for i = #list, 1, -1 do
			local s = list[i]
			if s.state == "Marching" then
				local toCamp = campPos - s.pos
				if toCamp.Magnitude <= s.range then
					s.path = nil
					s.state = "Fighting"
					s.attackTimer = 0.2
					anyFighting = true
				else
					local _, blocked = stepSoldierMove(s, campPos, dt)
					if blocked then
						s.state = "Idle"
						s.path = nil
						dirty = true
					end
				end
			elseif s.state == "Fighting" then
				anyFighting = true
				s.attackTimer -= dt
				if s.attackTimer <= 0 then
					s.attackTimer = s.attackInterval
					campHpByUser[userId] = math.max(0, (campHpByUser[userId] or Config.ENEMY_CAMP.MAX_HP) - s.damage)
					dirty = true
				end
			elseif s.state == "MovingToPoint" and s.moveTargetPos then
				local arrived, blocked = stepSoldierMove(s, s.moveTargetPos, dt)
				if arrived or blocked then
					s.moveTargetPos = nil
					s.path = nil
					s.state = "Idle"
					dirty = true
				end
			elseif s.state == "ReturningHome" then
				local arrived, blocked = stepSoldierMove(s, s.homePos, dt)
				if arrived or blocked then
					s.path = nil
					s.state = "Idle"
					dirty = true
				end
			end
		end

		-- Camp retaliation against first fighting soldier
		if anyFighting and (campHpByUser[userId] or 0) > 0 then
			campAttackTimerByUser[userId] = (campAttackTimerByUser[userId] or Config.ENEMY_CAMP.ATTACK_INTERVAL) - dt
			if campAttackTimerByUser[userId] <= 0 then
				campAttackTimerByUser[userId] = Config.ENEMY_CAMP.ATTACK_INTERVAL
				for i, s in ipairs(list) do
					if s.state == "Fighting" then
						s.hp -= Config.ENEMY_CAMP.DAMAGE
						if s.hp <= 0 then
							s.model:Destroy()
							table.remove(list, i)
							dirty = true
						end
						break
					end
				end
			end
		end

		-- Check conquest victory (one-time reward!)
		if not campConqueredByUser[userId] and (campHpByUser[userId] or Config.ENEMY_CAMP.MAX_HP) <= 0 then
			campConqueredByUser[userId] = true
			local reward = Config.ENEMY_CAMP.REWARD
			EconomyService.AddResources(player, reward.Wood, reward.Stone, reward.Food)
			RNGService.AddShards(player, 25) -- F5: conquest loot grants RNG shards!
			for _, s in ipairs(list) do
				s.state = "Idle"
				s.pos = s.homePos
				s.model:PivotTo(CFrame.new(s.pos + Vector3.new(0, 1.3, 0)))
			end
			dirty = true
		end

		if dirty and onStateChangedCallback then
			onStateChangedCallback(player)
		end
	end
end

function CombatService.Start(onStateChanged: (Player) -> ())
	onStateChangedCallback = onStateChanged
	if not loopStarted then
		loopStarted = true
		RunService.Heartbeat:Connect(stepCombat)
	end
end

function CombatService.InitPlayer(player: Player, savedCombat: any?)
	playerSoldiers[player.UserId] = {}
	campHpByUser[player.UserId] = Config.ENEMY_CAMP.MAX_HP
	campConqueredByUser[player.UserId] = false
	campAttackTimerByUser[player.UserId] = Config.ENEMY_CAMP.ATTACK_INTERVAL

	if type(savedCombat) == "table" then
		if savedCombat.campConquered == true then
			campConqueredByUser[player.UserId] = true
			campHpByUser[player.UserId] = 0
		end
		if type(savedCombat.soldiers) == "table" then
			local plot = PlotService.GetPlotForPlayer(player)
			if plot then
				for _, sData in ipairs(savedCombat.soldiers) do
					local typeKey = if type(sData.unitType) == "string" and Config.SOLDIER_TYPES[sData.unitType] then sData.unitType else "Infantry"
					local def = Config.SOLDIER_TYPES[typeKey]
					local list = playerSoldiers[player.UserId]
					nextSoldierSeq += 1
					local sid = "Soldier_" .. tostring(nextSoldierSeq)
					local angle = (#list) * 0.8
					local homePos = plot.origin + Vector3.new(math.cos(angle) * 5, 0.5, -10 + math.sin(angle) * 3)
					local model = spawnSoldierModel(player.UserId, sid, homePos, def.armorColor)
					table.insert(list, {
						id = sid,
						unitType = def.id,
						squadId = tonumber(sData.squadId) or def.defaultSquad,
						ownerUserId = player.UserId,
						hp = def.maxHp,
						maxHp = def.maxHp,
						damage = def.damage,
						range = def.range,
						moveSpeed = def.moveSpeed,
						attackInterval = def.attackInterval,
						state = "Idle",
						activeOrder = "Stop",
						orderSource = UnitCommands.Source.Auto,
						autoEnabled = true,
						moveTargetPos = nil,
						attackTimer = 0,
						pos = homePos,
						homePos = homePos,
						model = model,
					})
				end
			end
		end
	end
end

function CombatService.Serialize(player: Player)
	local list = playerSoldiers[player.UserId] or {}
	local savedSoldiers = {}
	for _, s in ipairs(list) do
		table.insert(savedSoldiers, {
			unitType = s.unitType,
			squadId = s.squadId,
		})
	end
	return {
		campConquered = campConqueredByUser[player.UserId] == true,
		soldiers = savedSoldiers,
	}
end

function CombatService.CleanupPlayer(player: Player)
	local list = playerSoldiers[player.UserId]
	if list then
		for _, s in ipairs(list) do
			if s.model then
				s.model:Destroy()
			end
		end
	end
	playerSoldiers[player.UserId] = nil
	campHpByUser[player.UserId] = nil
	campConqueredByUser[player.UserId] = nil
	campAttackTimerByUser[player.UserId] = nil
end

function CombatService.GetSummary(player: Player)
	local list = playerSoldiers[player.UserId] or {}
	local soldiers = {}
	local infCount, archCount = 0, 0
	for _, s in ipairs(list) do
		if s.unitType == "Archer" then archCount += 1 else infCount += 1 end
		table.insert(soldiers, {
			id = s.id,
			unitType = s.unitType,
			squadId = s.squadId,
			state = s.state,
			hp = s.hp,
			maxHp = s.maxHp,
			activeOrder = s.activeOrder,
			orderSource = s.orderSource,
			autoEnabled = s.autoEnabled,
		})
	end
	return {
		soldierCount = #list,
		armyCap = BuildingService.GetArmyCapacity(player),
		infantryCount = infCount,
		archerCount = archCount,
		soldiers = soldiers,
		campHp = campHpByUser[player.UserId] or Config.ENEMY_CAMP.MAX_HP,
		campMaxHp = Config.ENEMY_CAMP.MAX_HP,
		campConquered = campConqueredByUser[player.UserId] == true,
	}
end

function CombatService.TrainSoldier(player: Player, unitType: any?): (boolean, string?)
	if not BuildingService.HasBuilding(player, "Barracks") then
		return false, "Önce Kışla inşa etmelisin"
	end
	local list = playerSoldiers[player.UserId] or {}
	local armyCap = BuildingService.GetArmyCapacity(player)
	if #list >= armyCap then
		return false, string.format("Asker kapasitesi dolu (%d/%d — Yeni Kışla inşa et)", #list, armyCap)
	end
	local typeKey = if type(unitType) == "string" and Config.SOLDIER_TYPES[unitType] then unitType else "Infantry"
	local def = Config.SOLDIER_TYPES[typeKey]

	local mult = RNGService.GetModifiers(player).soldierCostMult
	local scaledCost = {
		Wood = math.max(1, math.round((def.cost.Wood or 0) * mult)),
		Stone = 0,
		Food = math.max(1, math.round((def.cost.Food or 0) * mult)),
	}
	if not EconomyService.TrySpend(player, scaledCost) then
		return false, string.format("Yetersiz kaynak (%d Odun, %d Gıda)", scaledCost.Wood, scaledCost.Food)
	end

	local plot = PlotService.GetPlotForPlayer(player)
	if not plot then
		return false, "Plot bulunamadı"
	end

	local list = playerSoldiers[player.UserId]
	if not list then
		list = {}
		playerSoldiers[player.UserId] = list
	end

	nextSoldierSeq += 1
	local sid = "Soldier_" .. tostring(nextSoldierSeq)
	local angle = (#list) * 0.8
	local homePos = plot.origin + Vector3.new(math.cos(angle) * 5, 0.5, -10 + math.sin(angle) * 3)
	local model = spawnSoldierModel(player.UserId, sid, homePos, def.armorColor)

	table.insert(list, {
		id = sid,
		unitType = def.id,
		squadId = def.defaultSquad,
		ownerUserId = player.UserId,
		hp = def.maxHp,
		maxHp = def.maxHp,
		damage = def.damage,
		range = def.range,
		moveSpeed = def.moveSpeed,
		attackInterval = def.attackInterval,
		state = "Idle",
		activeOrder = "Stop",
		orderSource = UnitCommands.Source.Auto,
		autoEnabled = true,
		moveTargetPos = nil,
		path = nil,
		pathIndex = 1,
		pathNavVersion = 0,
		attackTimer = 0,
		pos = homePos,
		homePos = homePos,
		model = model,
	})
	return true, nil
end

function CombatService.IssueSquadCommand(player: Player, squadId: any, commandType: string, payload: any?): (boolean, string?, number)
	if type(squadId) ~= "number" then
		return false, "Geçersiz birlik", 0
	end
	local list = playerSoldiers[player.UserId]
	if not list then
		return false, "Asker yok", 0
	end
	local applied = 0
	for _, s in ipairs(list) do
		if s.squadId == squadId then
			local ok = CombatService.IssueCommand(player, s.id, commandType, payload, UnitCommands.Source.Manual)
			if ok then applied += 1 end
		end
	end
	return applied > 0, if applied > 0 then nil else "Birlikte asker yok", applied
end

function CombatService.IssueCommand(
	player: Player,
	soldierId: any,
	commandType: string,
	payload: any?,
	source: string?
): (boolean, string?)
	if type(soldierId) ~= "string" then
		return false, "Geçersiz birim kimliği"
	end
	local list = playerSoldiers[player.UserId]
	if not list then
		return false, "Asker bulunamadı"
	end

	local soldier: SoldierRecord? = nil
	for _, s in ipairs(list) do
		if s.id == soldierId then
			soldier = s
			break
		end
	end
	if not soldier then
		return false, "Bu asker sana ait değil"
	end

	local cmdSource = source or UnitCommands.Source.Manual
	if cmdSource == UnitCommands.Source.Auto and not soldier.autoEnabled then
		return false, "Manuel emir devam ediyor"
	end

	if commandType == UnitCommands.Type.ResumeAuto then
		soldier.autoEnabled = true
		soldier.orderSource = UnitCommands.Source.Auto
		return true, nil
	elseif commandType == UnitCommands.Type.Stop or commandType == UnitCommands.Type.HoldPosition then
		soldier.moveTargetPos = nil
		soldier.path = nil
		soldier.pathIndex = 1
		soldier.activeOrder = commandType
		soldier.orderSource = cmdSource
		soldier.autoEnabled = (cmdSource == UnitCommands.Source.Auto)
		soldier.state = if commandType == UnitCommands.Type.HoldPosition then "Holding" else "Idle"
		return true, nil
	elseif commandType == UnitCommands.Type.Return then
		local path, ok = NavigationService.ComputePath(soldier.pos, soldier.homePos)
		if not ok or not path then
			return false, "Köye dönüş yolu kapalı"
		end
		soldier.moveTargetPos = nil
		soldier.path = path
		soldier.pathIndex = 1
		soldier.pathNavVersion = NavigationService.GetVersion()
		soldier.activeOrder = commandType
		soldier.orderSource = cmdSource
		soldier.autoEnabled = (cmdSource == UnitCommands.Source.Auto)
		soldier.state = "ReturningHome"
		return true, nil
	elseif commandType == UnitCommands.Type.Move then
		local pos = payload and payload.position
		if not UnitCommands.isValidWorldPos(pos) then
			return false, "Geçersiz veya sınır dışı hedef konum"
		end
		local goal = Vector3.new(pos.X, 0.5, pos.Z)
		local path, ok = NavigationService.ComputePath(soldier.pos, goal)
		if not ok or not path then
			return false, "Hedefe ulaşılamıyor"
		end
		soldier.moveTargetPos = goal
		soldier.path = path
		soldier.pathIndex = 1
		soldier.pathNavVersion = NavigationService.GetVersion()
		soldier.activeOrder = commandType
		soldier.orderSource = cmdSource
		soldier.autoEnabled = (cmdSource == UnitCommands.Source.Auto)
		soldier.state = "MovingToPoint"
		return true, nil
	elseif commandType == UnitCommands.Type.Attack then
		if campConqueredByUser[player.UserId] then
			return false, "Haydut Kampı zaten fethedildi"
		end
		local path, ok = NavigationService.ComputePath(soldier.pos, Config.ENEMY_CAMP.POSITION)
		if not ok or not path then
			return false, "Kampa giden yol kapalı"
		end
		soldier.moveTargetPos = nil
		soldier.path = path
		soldier.pathIndex = 1
		soldier.pathNavVersion = NavigationService.GetVersion()
		soldier.activeOrder = commandType
		soldier.orderSource = cmdSource
		soldier.autoEnabled = (cmdSource == UnitCommands.Source.Auto)
		soldier.state = "Marching"
		return true, nil
	elseif commandType == UnitCommands.Type.Gather then
		return false, "Askerler kaynak toplayamaz"
	end

	return false, "Desteklenmeyen emir"
end

function CombatService.AttackCamp(player: Player): (boolean, string?)
	if campConqueredByUser[player.UserId] then
		return false, "Haydut Kampı zaten fethedildi"
	end
	local list = playerSoldiers[player.UserId]
	if not list or #list == 0 then
		return false, "Saldırmak için en az 1 asker eğitmelisin"
	end

	local applied = 0
	for _, s in ipairs(list) do
		local ok = CombatService.IssueCommand(player, s.id, UnitCommands.Type.Attack, nil, UnitCommands.Source.Manual)
		if ok then
			applied += 1
		end
	end
	if applied == 0 then
		return false, "Hiçbir askere saldırı emri verilemedi"
	end
	return true, nil
end

return CombatService
