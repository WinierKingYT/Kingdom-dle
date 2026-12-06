-- ServerScriptService/Services/NavigationService.luau
-- Shared World-Grid A* navigation, dynamic obstacles, and waypoint following for all units (G1)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local NavigationService = {}

local CELL = Config.CELL_SIZE -- 6 studs
local MIN_N = math.floor(Config.WORLD_BOUNDS.MinX / CELL) -- -30 (-180 studs)
local MAX_N = math.floor(Config.WORLD_BOUNDS.MaxX / CELL) -- +30 (+180 studs)
local MAX_ITERATIONS = 1600

local obstacles: { [string]: string } = {}
local navVersion = 1
local pathsComputed = 0
local pathsFailed = 0

function NavigationService.ResetMetrics()
	pathsComputed = 0
	pathsFailed = 0
end

function NavigationService.GetMetrics(): { pathsComputed: number, pathsFailed: number }
	return { pathsComputed = pathsComputed, pathsFailed = pathsFailed }
end

local function navKey(nx: number, nz: number): string
	return tostring(nx) .. "," .. tostring(nz)
end

local function inBounds(nx: number, nz: number): boolean
	return nx >= MIN_N and nx <= MAX_N and nz >= MIN_N and nz <= MAX_N
end

local SAFE_PLOT_HALF = Config.PLOT_SIZE * 0.5 + 3

local function isInsideAnySafePlotNav(nx: number, nz: number): boolean
	local wx = nx * CELL
	local wz = nz * CELL
	for _, origin in ipairs(Config.PLOT_ORIGINS) do
		if math.abs(wx - origin.X) <= SAFE_PLOT_HALF and math.abs(wz - origin.Z) <= SAFE_PLOT_HALF then
			return true
		end
	end
	return false
end

local function isWalkableFor(nx: number, nz: number, avoidSafePlots: boolean?): boolean
	if not inBounds(nx, nz) then
		return false
	end
	if obstacles[navKey(nx, nz)] ~= nil then
		return false
	end
	if avoidSafePlots and isInsideAnySafePlotNav(nx, nz) then
		return false
	end
	return true
end

function NavigationService.WorldToNav(pos: Vector3): (number, number)
	return math.floor(pos.X / CELL + 0.5), math.floor(pos.Z / CELL + 0.5)
end

function NavigationService.NavToWorld(nx: number, nz: number, y: number?): Vector3
	return Vector3.new(nx * CELL, y or 0.5, nz * CELL)
end

function NavigationService.GetVersion(): number
	return navVersion
end

function NavigationService.IsWalkableNav(nx: number, nz: number): boolean
	if not inBounds(nx, nz) then
		return false
	end
	return obstacles[navKey(nx, nz)] == nil
end

function NavigationService.IsWalkableWorldPos(worldPos: Vector3): boolean
	local nx, nz = NavigationService.WorldToNav(worldPos)
	return NavigationService.IsWalkableNav(nx, nz)
end

function NavigationService.SetWorldObstacle(worldPos: Vector3, obstacleId: string)
	local nx, nz = NavigationService.WorldToNav(worldPos)
	if not inBounds(nx, nz) then
		return
	end
	local k = navKey(nx, nz)
	if obstacles[k] ~= obstacleId then
		obstacles[k] = obstacleId
		navVersion += 1
	end
end

function NavigationService.ClearWorldObstacle(worldPos: Vector3)
	local nx, nz = NavigationService.WorldToNav(worldPos)
	local k = navKey(nx, nz)
	if obstacles[k] ~= nil then
		obstacles[k] = nil
		navVersion += 1
	end
end

function NavigationService.FindNearestWalkable(worldPos: Vector3, maxRadius: number?, avoidSafePlots: boolean?): Vector3?
	local cx, cz = NavigationService.WorldToNav(worldPos)
	if isWalkableFor(cx, cz, avoidSafePlots) then
		return NavigationService.NavToWorld(cx, cz, 0.5)
	end

	local radius = maxRadius or 3
	local bestPos: Vector3? = nil
	local bestDistSq = math.huge

	for r = 1, radius do
		for dx = -r, r do
			for dz = -r, r do
				if math.abs(dx) == r or math.abs(dz) == r then
					local nx, nz = cx + dx, cz + dz
					if isWalkableFor(nx, nz, avoidSafePlots) then
						local wp = NavigationService.NavToWorld(nx, nz, 0.5)
						local dSq = (wp.X - worldPos.X) ^ 2 + (wp.Z - worldPos.Z) ^ 2
						if dSq < bestDistSq then
							bestDistSq = dSq
							bestPos = wp
						end
					end
				end
			end
		end
		if bestPos then
			return bestPos
		end
	end
	return nil
end

local DIRS = {
	{ 1, 0, 1.0 },
	{ -1, 0, 1.0 },
	{ 0, 1, 1.0 },
	{ 0, -1, 1.0 },
	{ 1, 1, 1.414 },
	{ 1, -1, 1.414 },
	{ -1, 1, 1.414 },
	{ -1, -1, 1.414 },
}

-- 8-directional A* with corner-cutting prevention, bounded node budget & optional safe-plot avoidance (W4.1)
function NavigationService.ComputePath(startPos: Vector3, goalPos: Vector3, avoidSafePlots: boolean?): ({ Vector3 }?, boolean)
	pathsComputed += 1
	local sx, sz = NavigationService.WorldToNav(startPos)
	if not isWalkableFor(sx, sz, avoidSafePlots) then
		local snapped = NavigationService.FindNearestWalkable(startPos, 2, avoidSafePlots)
		if not snapped then
			pathsFailed += 1
			return nil, false
		end
		sx, sz = NavigationService.WorldToNav(snapped)
	end

	local gx, gz = NavigationService.WorldToNav(goalPos)
	if not isWalkableFor(gx, gz, avoidSafePlots) then
		local snapped = NavigationService.FindNearestWalkable(goalPos, 3, avoidSafePlots)
		if not snapped then
			pathsFailed += 1
			return nil, false
		end
		gx, gz = NavigationService.WorldToNav(snapped)
	end

	if sx == gx and sz == gz then
		return { NavigationService.NavToWorld(gx, gz, 0.5) }, true
	end

	local startKey = navKey(sx, sz)
	local goalKey = navKey(gx, gz)

	local openList: { { x: number, z: number, k: string, f: number } } = {}
	local gScore: { [string]: number } = { [startKey] = 0 }
	local cameFrom: { [string]: { x: number, z: number, k: string } } = {}
	local closed: { [string]: boolean } = {}

	local function heuristic(x: number, z: number): number
		local dx = math.abs(x - gx)
		local dz = math.abs(z - gz)
		return math.max(dx, dz) + 0.414 * math.min(dx, dz)
	end

	table.insert(openList, { x = sx, z = sz, k = startKey, f = heuristic(sx, sz) })

	local iters = 0
	while #openList > 0 and iters < MAX_ITERATIONS do
		iters += 1
		-- Pop lowest f-score node
		local bestIdx = 1
		local bestF = openList[1].f
		for i = 2, #openList do
			if openList[i].f < bestF then
				bestF = openList[i].f
				bestIdx = i
			end
		end
		local curr = openList[bestIdx]
		openList[bestIdx] = openList[#openList]
		openList[#openList] = nil

		if curr.k == goalKey then
			-- Reconstruct path
			local rev: { Vector3 } = {}
			local node: { x: number, z: number, k: string }? = curr
			while node and node.k ~= startKey do
				table.insert(rev, NavigationService.NavToWorld(node.x, node.z, 0.5))
				node = cameFrom[node.k]
			end
			local path: { Vector3 } = {}
			for i = #rev, 1, -1 do
				table.insert(path, rev[i])
			end
			return path, true
		end

		if closed[curr.k] then
			continue
		end
		closed[curr.k] = true

		local currG = gScore[curr.k] or math.huge
		for _, d in ipairs(DIRS) do
			local nx, nz = curr.x + d[1], curr.z + d[2]
			if not isWalkableFor(nx, nz, avoidSafePlots) then
				continue
			end
			-- Prevent diagonal corner-cutting through adjacent obstacles
			if d[1] ~= 0 and d[2] ~= 0 then
				if not isWalkableFor(curr.x + d[1], curr.z, avoidSafePlots)
					or not isWalkableFor(curr.x, curr.z + d[2], avoidSafePlots)
				then
					continue
				end
			end

			local nk = navKey(nx, nz)
			if closed[nk] then
				continue
			end
			local tentativeG = currG + d[3]
			if tentativeG < (gScore[nk] or math.huge) then
				gScore[nk] = tentativeG
				cameFrom[nk] = curr
				table.insert(openList, { x = nx, z = nz, k = nk, f = tentativeG + heuristic(nx, nz) })
			end
		end
	end

	pathsFailed += 1
	return nil, false
end

function NavigationService.IsPathBlocked(path: { Vector3 }?, fromIndex: number): boolean
	if not path then
		return false
	end
	local startIdx = math.max(1, fromIndex)
	for i = startIdx, #path do
		if not NavigationService.IsWalkableWorldPos(path[i]) then
			return true
		end
		-- Check diagonal corner-cutting between consecutive waypoints
		if i > startIdx then
			local x1, z1 = NavigationService.WorldToNav(path[i - 1])
			local x2, z2 = NavigationService.WorldToNav(path[i])
			if x1 ~= x2 and z1 ~= z2 then
				if not NavigationService.IsWalkableNav(x1, z2) or not NavigationService.IsWalkableNav(x2, z1) then
					return true
				end
			end
		end
	end
	return false
end

-- Shared waypoint follower for Workers, Soldiers, and future NPCs
function NavigationService.FollowPath(
	currentPos: Vector3,
	path: { Vector3 },
	pathIndex: number,
	speed: number,
	dt: number
): (Vector3, number, Vector3, boolean)
	if not path or pathIndex > #path then
		return currentPos, pathIndex, Vector3.zero, true
	end

	local wp = path[pathIndex]
	local delta = Vector3.new(wp.X - currentPos.X, 0, wp.Z - currentPos.Z)
	local dist = delta.Magnitude
	-- Clamp max step per tick to prevent tunneling through obstacles on lag spikes
	local step = math.min(speed * dt, CELL * 0.85)

	if dist <= step + 0.35 then
		local nextPos = Vector3.new(wp.X, currentPos.Y, wp.Z)
		local nextIdx = pathIndex + 1
		local dir = if dist > 0.01 then delta.Unit else Vector3.zero
		return nextPos, nextIdx, dir, (nextIdx > #path)
	else
		local dir = delta.Unit
		return currentPos + dir * step, pathIndex, dir, false
	end
end

return NavigationService
