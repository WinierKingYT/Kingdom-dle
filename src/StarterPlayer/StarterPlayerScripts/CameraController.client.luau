-- StarterPlayer/StarterPlayerScripts/CameraController.client.luau
-- Isometric 2.5D Scriptable camera with desktop + touch pan, zoom, and focus-on-plot

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local plotAssignedEvent = Remotes:WaitForChild("PlotAssigned") :: RemoteEvent
local requestPlotInfoFunc = Remotes:WaitForChild("RequestPlotInfo") :: RemoteFunction
local kingMoveEvent = Remotes:WaitForChild("KingMoveInput") :: RemoteEvent

local CAM_CFG = Config.CAMERA
local localPlayer = Players.LocalPlayer

local kingModeEventInst = script.Parent:FindFirstChild("KingModeEvent")
if not kingModeEventInst then
	kingModeEventInst = Instance.new("BindableEvent")
	kingModeEventInst.Name = "KingModeEvent"
	kingModeEventInst.Parent = script.Parent
end
local kingModeEvent = kingModeEventInst :: BindableEvent

local kingModeActive = false
local lastSentDir = Vector3.zero
local lastSentAt = 0
kingModeEvent.Event:Connect(function(active: boolean)
	kingModeActive = active
	if not active and lastSentDir.Magnitude > 0 then
		lastSentDir = Vector3.zero
		kingMoveEvent:FireServer(0, 0)
	end
end)

-- Local event bus for HUD -> Camera focus requests
local focusEventInst = script.Parent:FindFirstChild("FocusPlotEvent")
if not focusEventInst then
	focusEventInst = Instance.new("BindableEvent")
	focusEventInst.Name = "FocusPlotEvent"
	focusEventInst.Parent = script.Parent
end
local focusEvent = focusEventInst :: BindableEvent

local camera = workspace.CurrentCamera
local ownPlotOrigin = Vector3.new(0, 0, 0)
local targetPos = Vector3.new(0, 0, 0)
local currentPos = Vector3.new(0, 0, 0)
local targetDist = CAM_CFG.DEFAULT_DISTANCE
local currentDist = CAM_CFG.DEFAULT_DISTANCE

-- Precompute isometric basis vectors from yaw & pitch
local yawRad = math.rad(CAM_CFG.YAW_DEG)
local pitchRad = math.rad(CAM_CFG.PITCH_DEG)
local baseRotation = CFrame.Angles(0, yawRad, 0) * CFrame.Angles(-pitchRad, 0, 0)
local cameraOffsetDir = -baseRotation.LookVector -- points from target toward camera
local flatRight = Vector3.new(baseRotation.RightVector.X, 0, baseRotation.RightVector.Z).Unit
local flatForward = Vector3.new(baseRotation.LookVector.X, 0, baseRotation.LookVector.Z).Unit

local function clampTarget(pos: Vector3): Vector3
	local b = CAM_CFG.PAN_BOUNDS
	return Vector3.new(
		math.clamp(pos.X, b.MinX, b.MaxX),
		0,
		math.clamp(pos.Z, b.MinZ, b.MaxZ)
	)
end

local function focusOwnPlot(instant: boolean?)
	targetPos = clampTarget(ownPlotOrigin)
	targetDist = CAM_CFG.DEFAULT_DISTANCE
	if instant then
		currentPos = targetPos
		currentDist = targetDist
	end
end

local hasInitialFocus = false

local function applyPlotData(plotData: any)
	if plotData and plotData.origin then
		ownPlotOrigin = plotData.origin
		if not hasInitialFocus then
			hasInitialFocus = true
			focusOwnPlot(true)
			if workspace.CurrentCamera then
				workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
				workspace.CurrentCamera.FieldOfView = CAM_CFG.FOV
				workspace.CurrentCamera.CFrame = CFrame.lookAt(currentPos + cameraOffsetDir * currentDist, currentPos)
			end
		end
	end
end

-- Request initial plot assignment (handles race condition where PlotAssigned fired early)
task.spawn(function()
	local ok, info = pcall(function()
		return requestPlotInfoFunc:InvokeServer()
	end)
	if ok and info and info.myPlot then
		applyPlotData(info.myPlot)
	end
end)

plotAssignedEvent.OnClientEvent:Connect(function(plotData)
	applyPlotData(plotData)
end)

focusEvent.Event:Connect(function(customOrigin: Vector3?)
	if typeof(customOrigin) == "Vector3" then
		if customOrigin.X > 250 then
			targetPos = Vector3.new(customOrigin.X, 0, customOrigin.Z)
		else
			targetPos = clampTarget(customOrigin)
		end
		targetDist = CAM_CFG.DEFAULT_DISTANCE
	else
		focusOwnPlot(false)
	end
end)

-- Mouse & Touch drag state
local isDragging = false
local lastDragPos = Vector2.new(0, 0)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end

	if input.UserInputType == Enum.UserInputType.MouseButton2
		or input.UserInputType == Enum.UserInputType.MouseButton3
		or input.UserInputType == Enum.UserInputType.Touch
	then
		isDragging = true
		lastDragPos = Vector2.new(input.Position.X, input.Position.Y)
	elseif input.KeyCode == Enum.KeyCode.H or input.KeyCode == Enum.KeyCode.Space then
		focusOwnPlot(false)
	end
end)

UserInputService.InputChanged:Connect(function(input, gameProcessed)
	if input.UserInputType == Enum.UserInputType.MouseWheel and not gameProcessed then
		targetDist = math.clamp(
			targetDist - input.Position.Z * CAM_CFG.ZOOM_STEP,
			CAM_CFG.MIN_DISTANCE,
			CAM_CFG.MAX_DISTANCE
		)
	elseif isDragging and (
		input.UserInputType == Enum.UserInputType.MouseMovement
		or input.UserInputType == Enum.UserInputType.Touch
	) then
		local pos = Vector2.new(input.Position.X, input.Position.Y)
		local delta = pos - lastDragPos
		lastDragPos = pos

		-- Scale pan sensitivity with current zoom distance
		local scale = (currentDist / CAM_CFG.DEFAULT_DISTANCE) * 0.14
		targetPos = clampTarget(
			targetPos - flatRight * (delta.X * scale) + flatForward * (delta.Y * scale)
		)
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2
		or input.UserInputType == Enum.UserInputType.MouseButton3
		or input.UserInputType == Enum.UserInputType.Touch
	then
		isDragging = false
	end
end)

-- Mobile pinch-to-zoom
local pinchStartDist: number? = nil
UserInputService.TouchPinch:Connect(function(_, scale, _, state, gameProcessed)
	if gameProcessed then
		return
	end
	if state == Enum.UserInputState.Begin then
		pinchStartDist = targetDist
	elseif state == Enum.UserInputState.Change and pinchStartDist and scale > 0.01 then
		targetDist = math.clamp(pinchStartDist / scale, CAM_CFG.MIN_DISTANCE, CAM_CFG.MAX_DISTANCE)
	elseif state == Enum.UserInputState.End then
		pinchStartDist = nil
	end
end)

-- Main camera loop
RunService:BindToRenderStep("IdleKingdomsCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
	camera = workspace.CurrentCamera
	if not camera then
		return
	end

	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end
	if math.abs(camera.FieldOfView - CAM_CFG.FOV) > 0.1 then
		camera.FieldOfView = CAM_CFG.FOV
	end

	-- Keyboard panning (WASD / Arrow keys)
	local moveX = 0
	local moveZ = 0
	if UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.Up) then
		moveZ += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Down) then
		moveZ -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then
		moveX += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then
		moveX -= 1
	end

	if kingModeActive then
		-- WASD moves Playable King; camera smoothly follows King (refresh heartbeat every 0.5s for G0.3 timeout)
		local dir = if (moveX ~= 0 or moveZ ~= 0) then (flatRight * moveX + flatForward * moveZ).Unit else Vector3.zero
		local now = os.clock()
		if (dir - lastSentDir).Magnitude > 0.05 or (dir.Magnitude > 0.05 and (now - lastSentAt) > 0.5) then
			lastSentDir = dir
			lastSentAt = now
			kingMoveEvent:FireServer(dir.X, dir.Z)
		end
		local world = workspace:FindFirstChild("World")
		local kingsFolder = world and world:FindFirstChild("Kings")
		local myKing = kingsFolder and kingsFolder:FindFirstChild("King_" .. tostring(localPlayer.UserId))
		if myKing and myKing:IsA("Model") and myKing.PrimaryPart then
			local kp = myKing.PrimaryPart.Position
			-- G6.1: Follow King inside isolated Encounter arenas (X > 250) without clamping back to open-world [-180, 180]
			if kp.X > 250 then
				targetPos = Vector3.new(kp.X, 0, kp.Z)
			else
				targetPos = clampTarget(Vector3.new(kp.X, 0, kp.Z))
			end
		end
	elseif moveX ~= 0 or moveZ ~= 0 then
		local dir = (flatRight * moveX + flatForward * moveZ).Unit
		targetPos = clampTarget(targetPos + dir * CAM_CFG.PAN_SPEED * dt)
	end

	local alpha = 1 - math.exp(-CAM_CFG.SMOOTHNESS * dt)
	currentPos = currentPos:Lerp(targetPos, alpha)
	currentDist = currentDist + (targetDist - currentDist) * alpha

	local camPos = currentPos + cameraOffsetDir * currentDist
	camera.CFrame = CFrame.lookAt(camPos, currentPos)
end)
