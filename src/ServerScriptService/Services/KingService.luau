-- ServerScriptService/Services/KingService.luau
-- Server-authoritative Playable King: 2.5D-scaled royal character, movement, and active gathering (V0.2 F4)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local GridMath = require(Shared:WaitForChild("GridMath"))

local PlotService = require(script.Parent.PlotService)
local EconomyService = require(script.Parent.EconomyService)
local RNGService = require(script.Parent.RNGService)
local NavigationService = require(script.Parent.NavigationService)
local CombatService = require(script.Parent.CombatService)
local ResourceService = require(script.Parent.ResourceService)

local KingService = {}

type KingRecord = {
	ownerUserId: number,
	plotId: number,
	plotOrigin: Vector3,
	hp: number,
	maxHp: number,
	pos: Vector3,
	spawnPos: Vector3,
	moveDir: Vector3,
	lastInputAt: number,
	lastGatherAt: number,
	lastAttackAt: number,
	model: Model,
}

local kings: { [number]: KingRecord } = {}
local onStateChangedCallback: ((Player) -> ())? = nil
local loopStarted = false

local KING_SPEED = 18
local INPUT_TIMEOUT = 1.5
local GATHER_RANGE = 11
local GATHER_COOLDOWN = 1.5
local GATHER_AMOUNTS = { Wood = 5, Stone = 4, Food = 5 }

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

local function spawnKingModel(player: Player, pos: Vector3): Model
	local world = workspace:FindFirstChild("World")
	local folder = world and world:FindFirstChild("Kings")
	if world and not folder then
		folder = Instance.new("Folder")
		folder.Name = "Kings"
		folder.Parent = world
	end

	local model = Instance.new("Model")
	model.Name = "King_" .. tostring(player.UserId)
	model:SetAttribute("OwnerUserId", player.UserId)

	local body = makePart({
		Name = "Robe",
		Size = Vector3.new(2.0, 2.6, 1.6),
		Position = pos + Vector3.new(0, 1.3, 0),
		Color = Color3.fromRGB(118, 48, 178), -- Royal purple
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	local head = makePart({
		Name = "Head",
		Size = Vector3.new(1.4, 1.4, 1.4),
		Position = body.Position + Vector3.new(0, 2.0, 0),
		Color = Color3.fromRGB(246, 214, 180),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	makePart({
		Name = "Crown",
		Size = Vector3.new(1.5, 0.55, 1.5),
		Position = head.Position + Vector3.new(0, 0.9, 0),
		Color = Color3.fromRGB(242, 198, 48), -- Golden crown
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(130, 24)
	billboard.StudsOffset = Vector3.new(0, 2.8, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 260
	billboard.Parent = head

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(68, 28, 108)
	lbl.BackgroundTransparency = 0.2
	lbl.TextColor3 = Color3.fromRGB(255, 238, 172)
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 11
	lbl.Text = "Kral " .. player.DisplayName
	lbl.Parent = billboard
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 6)
	c.Parent = lbl

	model.PrimaryPart = body
	model.Parent = folder or workspace
	return model
end

local function stepKings(dt: number)
	local b = Config.CAMERA.PAN_BOUNDS
	local now = os.clock()
	for _, k in pairs(kings) do
		if k.moveDir.Magnitude > 0.05 then
			-- Auto-stop King if client movement input times out (G0.3)
			if (now - k.lastInputAt) > INPUT_TIMEOUT then
				k.moveDir = Vector3.zero
				continue
			end
			local nextPos = k.pos + k.moveDir * (KING_SPEED * dt)
			local clamped = Vector3.new(
				math.clamp(nextPos.X, b.MinX, b.MaxX),
				0.5,
				math.clamp(nextPos.Z, b.MinZ, b.MaxZ)
			)
			-- G1 King obstacle collision with smooth X/Z axis sliding (zero per-frame A*)
			if NavigationService.IsWalkableWorldPos(clamped) then
				k.pos = clamped
			else
				local slideX = Vector3.new(clamped.X, 0.5, k.pos.Z)
				local slideZ = Vector3.new(k.pos.X, 0.5, clamped.Z)
				if NavigationService.IsWalkableWorldPos(slideX) then
					k.pos = slideX
				elseif NavigationService.IsWalkableWorldPos(slideZ) then
					k.pos = slideZ
				end
			end
			local bob = math.abs(math.sin(os.clock() * 12)) * 0.25
			local p = k.pos + Vector3.new(0, 1.3 + bob, 0)
			k.model:PivotTo(CFrame.lookAt(p, p + Vector3.new(k.moveDir.X, 0, k.moveDir.Z)))
		end
	end
end

function KingService.Start(onStateChanged: (Player) -> ())
	onStateChangedCallback = onStateChanged
	if not loopStarted then
		loopStarted = true
		RunService.Heartbeat:Connect(stepKings)
	end
end

function KingService.InitPlayer(player: Player)
	local plot = PlotService.GetPlotForPlayer(player)
	if not plot then
		return
	end
	local spawnPos = plot.origin + Vector3.new(-6, 0.5, 10)
	local model = spawnKingModel(player, spawnPos)
	kings[player.UserId] = {
		ownerUserId = player.UserId,
		plotId = plot.plotId,
		plotOrigin = plot.origin,
		hp = Config.KING_COMBAT.MAX_HP,
		maxHp = Config.KING_COMBAT.MAX_HP,
		pos = spawnPos,
		spawnPos = spawnPos,
		moveDir = Vector3.zero,
		lastInputAt = 0,
		lastGatherAt = 0,
		lastAttackAt = 0,
		model = model,
	}
	KingService.ApplyKingVariantVisual(player)
end

function KingService.IsKingInSafeVillage(player: Player): boolean
	local k = kings[player.UserId]
	if not k then
		return true -- No active King entity (e.g., headless mock test without King spawned)
	end
	if ResourceService.IsInsideAnyPlot(k.pos) then
		return true
	end
	return (k.pos - k.plotOrigin).Magnitude <= 42
end

function KingService.ApplyKingVariantVisual(player: Player)
	local k = kings[player.UserId]
	if not k or not k.model then
		return
	end
	local kingId = RNGService.GetActiveKing(player)
	local def = Config.RNG.KINGS[kingId] or Config.RNG.KINGS.VillageKing
	local vis = def and def.visualRef
	local robe = k.model:FindFirstChild("Robe")
	if robe and robe:IsA("BasePart") and vis and vis.robeColor then
		robe.Color = vis.robeColor
	end
	local crown = k.model:FindFirstChild("Crown")
	if crown and crown:IsA("BasePart") and vis and vis.crownColor then
		crown.Color = vis.crownColor
	end
	local head = k.model:FindFirstChild("Head")
	local bb = head and head:FindFirstChildOfClass("BillboardGui")
	local lbl = bb and bb:FindFirstChildOfClass("TextLabel")
	if lbl and def then
		lbl.Text = string.format("%s · %s", def.displayName or def.name, player.DisplayName)
	end
end

function KingService.GetPosition(userId: number): Vector3?
	local k = kings[userId]
	return k and k.pos or nil
end

function KingService.RefreshStats(player: Player)
	local k = kings[player.UserId]
	if not k then
		return
	end
	local mods = RNGService.GetModifiers(player)
	k.maxHp = mods.kingMaxHp
	-- Never heal on armor or King variant swap (prevents infinite heal exploit — G4-T09 / G5-T13)
	k.hp = math.min(k.hp, k.maxHp)
	KingService.ApplyKingVariantVisual(player)
end

function KingService.GetHealth(player: Player): (number, number)
	local k = kings[player.UserId]
	if not k then
		return 0, Config.KING_COMBAT.MAX_HP
	end
	return k.hp, k.maxHp
end

function KingService.DamageKing(userId: number, amount: number)
	local k = kings[userId]
	if not k or amount <= 0 then
		return
	end
	local p = game:GetService("Players"):GetPlayerByUserId(userId)
	local def = if p then RNGService.GetModifiers(p).kingDefense else 0
	local effectiveDmg = math.max(1, amount - def)
	k.hp = math.max(0, k.hp - effectiveDmg)
	if k.hp <= 0 then
		-- Safe respawn at own village with ZERO permanent loss (G2-T12 / G4-T12)
		k.hp = k.maxHp
		k.pos = k.spawnPos
		k.moveDir = Vector3.zero
		k.model:PivotTo(CFrame.new(k.pos + Vector3.new(0, 1.3, 0)))
	end
	if p and onStateChangedCallback then
		onStateChangedCallback(p)
	end
end

function KingService.TryAttackNearest(player: Player): (boolean, string?, { mobId: string, killed: boolean }?)
	local k = kings[player.UserId]
	if not k then
		return false, "Kral bulunamadı", nil
	end
	local mods = RNGService.GetModifiers(player)
	local now = os.clock()
	if (now - k.lastAttackAt) < mods.kingAttackInterval then
		return false, "Saldırı bekleme süresinde", nil
	end
	local mobId = CombatService.FindNearestAliveMob(k.pos, Config.KING_COMBAT.ATTACK_RANGE)
	if not mobId then
		return false, "Menzilde düşman yok (Slime'a yaklaş)", nil
	end
	k.lastAttackAt = now
	local ok, reason, killed = CombatService.DamageMob(player, mobId, mods.kingDamage, {
		kind = "King",
		userId = player.UserId,
		pos = k.pos,
	})
	if not ok then
		return false, reason, nil
	end
	return true, nil, { mobId = mobId, killed = killed }
end

function KingService.CleanupPlayer(player: Player)
	local k = kings[player.UserId]
	if k and k.model then
		k.model:Destroy()
	end
	kings[player.UserId] = nil
end

function KingService.SetMoveInput(player: Player, dirX: any, dirZ: any)
	local k = kings[player.UserId]
	if not k or type(dirX) ~= "number" or type(dirZ) ~= "number" then
		return
	end
	if dirX ~= dirX or dirZ ~= dirZ or math.abs(dirX) == math.huge or math.abs(dirZ) == math.huge then
		k.moveDir = Vector3.zero
		return
	end
	k.lastInputAt = os.clock()
	local v = Vector3.new(math.clamp(dirX, -1, 1), 0, math.clamp(dirZ, -1, 1))
	k.moveDir = if v.Magnitude > 1 then v.Unit else v
end

function KingService.TryGatherNearest(player: Player): (boolean, string?, { resourceType: string, amount: number }?)
	local k = kings[player.UserId]
	if not k then
		return false, "Kral bulunamadı", nil
	end
	local now = os.clock()
	if (now - k.lastGatherAt) < GATHER_COOLDOWN then
		return false, "Toplama bekleme süresinde", nil
	end

	local nearestNode = ResourceService.FindNearestActive(k.plotId, nil, k.pos, GATHER_RANGE)
	if not nearestNode or not ResourceService.CanPlayerAccess(player, nearestNode) then
		return false, "Yakında erişilebilir aktif kaynak yok", nil
	end

	local baseAmt = GATHER_AMOUNTS[nearestNode.resourceType] or 4
	local actual = ResourceService.Consume(nearestNode.id, baseAmt)
	if actual <= 0 then
		return false, "Kaynak tükendi", nil
	end

	k.lastGatherAt = now
	local mult = RNGService.GetModifiers(player).productionMult
	local finalAmt = math.max(1, math.round(actual * mult))

	if nearestNode.resourceType == "Wood" then
		EconomyService.AddResources(player, finalAmt, 0, 0)
	elseif nearestNode.resourceType == "Stone" then
		EconomyService.AddResources(player, 0, finalAmt, 0)
	elseif nearestNode.resourceType == "Food" then
		EconomyService.AddResources(player, 0, 0, finalAmt)
	end

	if onStateChangedCallback then
		onStateChangedCallback(player)
	end
	return true, nil, { resourceType = nearestNode.resourceType, amount = finalAmt }
end

return KingService
