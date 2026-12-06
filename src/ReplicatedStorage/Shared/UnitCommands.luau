-- ReplicatedStorage/Shared/UnitCommands.luau
-- Unified command vocabulary shared by Simple Control, Advanced RTS Control, and Automation (V0.2 F1)

local UnitCommands = {}

UnitCommands.Type = {
	Move = "Move",
	Gather = "Gather",
	Attack = "Attack",
	Stop = "Stop",
	Return = "Return",
	HoldPosition = "HoldPosition",
	ResumeAuto = "ResumeAuto",
}

UnitCommands.Source = {
	Manual = "Manual",
	Auto = "Auto",
}

local VALID_SET = {
	Move = true,
	Gather = true,
	Attack = true,
	Stop = true,
	Return = true,
	HoldPosition = true,
	ResumeAuto = true,
}

local Config = require(script.Parent.Config)

function UnitCommands.isValid(commandType: any): boolean
	return type(commandType) == "string" and VALID_SET[commandType] == true
end

function UnitCommands.isValidWorldPos(pos: any): boolean
	if typeof(pos) ~= "Vector3" then
		return false
	end
	local x, z = pos.X, pos.Z
	-- Reject NaN (x ~= x) and +/-math.huge
	if x ~= x or z ~= z or math.abs(x) == math.huge or math.abs(z) == math.huge then
		return false
	end
	local b = Config.CAMERA.PAN_BOUNDS
	return x >= b.MinX and x <= b.MaxX and z >= b.MinZ and z <= b.MaxZ
end

return UnitCommands
