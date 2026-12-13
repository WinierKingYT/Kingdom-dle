--!strict
-- V05CameraController.client.luau
-- R20-B (§5): Minimum playable 2.5D angled RTS camera for isolated V0.5 Studio prototype.
-- WASD / Arrow pan, mouse wheel zoom, Space centers on player's village Keep.

local RunService = game:GetService("RunService")
if not RunService:IsStudio() then
	return
end

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local localPlayer = Players.LocalPlayer
local focus = Vector3.new(0, 0, 0)
local height = 72
local MIN_HEIGHT = 34
local MAX_HEIGHT = 140
local PAN_SPEED = 64

local function centerOnVillage()
	local worldFolder = Workspace:FindFirstChild("V05World")
	if not worldFolder then
		return
	end
	local villages = worldFolder:FindFirstChild("Villages")
	if not villages then
		return
	end
	local myVillage = villages:FindFirstChild("Village_" .. tostring(localPlayer.UserId))
	if not myVillage then
		return
	end
	local keep = myVillage:FindFirstChild("Keep") :: BasePart?
	if keep then
		focus = Vector3.new(keep.Position.X, 0, keep.Position.Z)
	end
end

UserInputService.InputChanged:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseWheel then
		height = math.clamp(height - input.Position.Z * 8, MIN_HEIGHT, MAX_HEIGHT)
	end
end)

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if input.KeyCode == Enum.KeyCode.Space then
		centerOnVillage()
	end
end)

task.delay(1, centerOnVillage)

RunService.RenderStepped:Connect(function(dt: number)
	local cam = Workspace.CurrentCamera
	if not cam then
		return
	end
	cam.CameraType = Enum.CameraType.Scriptable

	local dx = 0
	local dz = 0
	if UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.Up) then
		dz -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Down) then
		dz += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then
		dx -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then
		dx += 1
	end

	if dx ~= 0 or dz ~= 0 then
		local step = Vector3.new(dx, 0, dz).Unit * PAN_SPEED * dt
		focus = Vector3.new(math.clamp(focus.X + step.X, -150, 150), 0, math.clamp(focus.Z + step.Z, -150, 150))
	end

	local camPos = focus + Vector3.new(0, height, height * 0.68)
	cam.CFrame = CFrame.lookAt(camPos, focus)
end)
