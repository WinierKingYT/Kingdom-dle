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

function UnitCommands.isValid(commandType: any): boolean
	return type(commandType) == "string" and VALID_SET[commandType] == true
end

return UnitCommands
