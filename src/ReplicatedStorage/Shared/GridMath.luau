-- ReplicatedStorage/Shared/GridMath.luau
-- Pure coordinate and footprint conversions between plot-local grid (1..GRID_SIZE) and world space

local Config = require(script.Parent.Config)

local GridMath = {}

function GridMath.cellKey(gx: number, gz: number): string
	return tostring(gx) .. "," .. tostring(gz)
end

function GridMath.isInsideGrid(gx: number, gz: number): boolean
	return gx >= 1 and gx <= Config.GRID_SIZE and gz >= 1 and gz <= Config.GRID_SIZE
end

function GridMath.isFootprintInside(gx: number, gz: number, sizeX: number, sizeZ: number): boolean
	return gx >= 1
		and gz >= 1
		and (gx + sizeX - 1) <= Config.GRID_SIZE
		and (gz + sizeZ - 1) <= Config.GRID_SIZE
end

function GridMath.gridToWorld(plotOrigin: Vector3, gx: number, gz: number, yOffset: number?): Vector3
	local half = Config.PLOT_SIZE * 0.5
	local x = plotOrigin.X - half + (gx - 0.5) * Config.CELL_SIZE
	local z = plotOrigin.Z - half + (gz - 0.5) * Config.CELL_SIZE
	return Vector3.new(x, plotOrigin.Y + (yOffset or 0), z)
end

function GridMath.footprintToWorld(
	plotOrigin: Vector3,
	gx: number,
	gz: number,
	sizeX: number,
	sizeZ: number,
	yOffset: number?
): Vector3
	local half = Config.PLOT_SIZE * 0.5
	local x = plotOrigin.X - half + (gx - 1 + sizeX * 0.5) * Config.CELL_SIZE
	local z = plotOrigin.Z - half + (gz - 1 + sizeZ * 0.5) * Config.CELL_SIZE
	return Vector3.new(x, plotOrigin.Y + (yOffset or 0), z)
end

function GridMath.worldToGrid(plotOrigin: Vector3, worldPos: Vector3): (number, number, boolean)
	local half = Config.PLOT_SIZE * 0.5
	local gx = math.floor((worldPos.X - (plotOrigin.X - half)) / Config.CELL_SIZE) + 1
	local gz = math.floor((worldPos.Z - (plotOrigin.Z - half)) / Config.CELL_SIZE) + 1
	return gx, gz, GridMath.isInsideGrid(gx, gz)
end

return GridMath
