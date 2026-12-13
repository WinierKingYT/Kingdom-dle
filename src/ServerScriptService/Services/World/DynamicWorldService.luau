--!strict
-- DynamicWorldService.luau
-- R10: Deterministic 9x9 dynamic world generation, 8-player village allocation
-- with 20x20 plot reserve integration, chunk refresh with protection & connectivity
-- rollback, A* pathfinding with navigationVersion staleness detection, resource
-- nodes, world event / R15 boss hooks, and 3-stage Fog of War anti-info-leak.
-- Pure standalone module (0 require(), 0 direct DataStoreService bindings).

local DynamicWorldService = {}

export type WorldDeps = {
	WorldConfig: { [string]: any },
	plotReservationRegistry: any?,
}

local function makeRng(seed: number): () -> number
	local state = math.floor(math.abs(seed)) % 2147483647
	if state == 0 then
		state = 123456789
	end
	return function(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
end

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function copyShallow(t: { [string]: any }): { [string]: any }
	local out: { [string]: any } = {}
	for k, v in pairs(t) do
		out[k] = v
	end
	return out
end

local function buildNodesForChunk(cfg: any, chunkId: string, biomeName: string, generation: number): { any }
	local biome = cfg.BIOMES[biomeName]
	if not biome or (biome.nodeAmount or 0) <= 0 then
		return {}
	end
	return {
		{
			nodeId = chunkId .. "_n1_g" .. tostring(generation),
			resourceType = biome.defaultResource,
			remaining = biome.nodeAmount,
			maxAmount = biome.nodeAmount,
			respawnSeconds = biome.respawnSeconds or 180,
			respawnAt = nil,
			depleted = false,
			requiresIronAccess = biome.requiresIronAccess == true,
		},
	}
end

local function selectInitialBiome(cfg: any, cx: number, cz: number, ring: number, rng: () -> number): string
	if cx == 0 and cz == 0 then
		return "AncientCitadel"
	end
	if ring == 1 then
		local r = rng()
		if r < 0.4 then
			return "Ruins"
		elseif r < 0.75 then
			return "IronHills"
		end
		return "BanditWilds"
	elseif ring == 2 then
		local r = rng()
		if r < 0.35 then
			return "IronHills"
		elseif r < 0.65 then
			return "BanditWilds"
		elseif r < 0.85 then
			return "Quarry"
		end
		return "Forest"
	end
	local pool = { "Plains", "Forest", "Quarry", "BanditWilds" }
	local idx = math.floor(rng() * #pool) + 1
	if idx > #pool then
		idx = #pool
	end
	return pool[idx]
end

local function getNeighbors(cfg: any, cx: number, cz: number): { { cx: number, cz: number, chunkId: string } }
	local dirs = {
		{ 1, 0 },
		{ -1, 0 },
		{ 0, 1 },
		{ 0, -1 },
	}
	local out = {}
	for _, d in ipairs(dirs) do
		local nx = cx + d[1]
		local nz = cz + d[2]
		if cfg.IsInBounds(nx, nz) then
			table.insert(out, {
				cx = nx,
				cz = nz,
				chunkId = cfg.ChunkId(nx, nz),
			})
		end
	end
	table.sort(out, function(a, b)
		return a.chunkId < b.chunkId
	end)
	return out
end

function DynamicWorldService.CreateWorld(worldRunId: string, seed: number, deps: WorldDeps): (boolean, any)
	if type(worldRunId) ~= "string" or worldRunId == "" then
		return false, { code = "InvalidWorldRunId" }
	end
	if not isFiniteNumber(seed) then
		return false, { code = "InvalidSeed" }
	end
	if type(deps) ~= "table" or type(deps.WorldConfig) ~= "table" then
		return false, { code = "MissingWorldConfig" }
	end

	local cfg = deps.WorldConfig
	local rng = makeRng(seed)
	local chunks: { [string]: any } = {}
	local chunkOrder: { string } = {}
	local r = cfg.GRID_RADIUS

	for cx = -r, r do
		for cz = -r, r do
			local chunkId = cfg.ChunkId(cx, cz)
			local ring = cfg.GetRing(cx, cz)
			local isCitadel = (cx == cfg.CENTER_CHUNK.cx and cz == cfg.CENTER_CHUNK.cz)
			local isMainRoad = cfg.IsMainRoad(cx, cz)
			local biomeName = selectInitialBiome(cfg, cx, cz, ring, rng)
			local chunk = {
				chunkId = chunkId,
				cx = cx,
				cz = cz,
				ring = ring,
				biome = biomeName,
				difficultyTier = cfg.GetDifficultyForRing(ring),
				isCitadel = isCitadel,
				isMainRoad = isMainRoad,
				isProtected = isCitadel,
				isPassable = true,
				generation = 1,
				villageOwnerUserId = nil,
				ownerUserId = nil,
				hasExternalBuilding = false,
				inActiveCombat = false,
				lastOccupiedAt = -1e9,
				pendingRefreshAt = nil,
				pendingRefreshBiome = nil,
				activeEvent = nil,
				nodes = buildNodesForChunk(cfg, chunkId, biomeName, 1),
			}
			chunks[chunkId] = chunk
			table.insert(chunkOrder, chunkId)
		end
	end
	table.sort(chunkOrder)

	local world = {
		worldRunId = worldRunId,
		seed = seed,
		cfg = cfg,
		deps = deps,
		rng = rng,
		chunks = chunks,
		chunkOrder = chunkOrder,
		navigationVersion = 1,
		refreshEpoch = 0,
		players = {}, -- [userId] = { userId, anchorId, villageChunkId, fog = {}, exploredSnapshots = {}, plotReservation }
		usedAnchors = {}, -- [anchorId] = userId
		nextEventId = 1,
	}

	return true, world
end

function DynamicWorldService.GetChunk(world: any, chunkId: string): any?
	if type(world) ~= "table" or type(chunkId) ~= "string" then
		return nil
	end
	return world.chunks[chunkId]
end

local function ensureNearbyForestAndQuarry(world: any, villageChunk: any)
	local cfg = world.cfg
	local neighbors = getNeighbors(cfg, villageChunk.cx, villageChunk.cz)
	local hasForest = false
	local hasQuarry = false
	local candidates = {}

	for _, nb in ipairs(neighbors) do
		local c = world.chunks[nb.chunkId]
		if c and not c.isCitadel and c.villageOwnerUserId == nil then
			if c.biome == "Forest" then
				hasForest = true
			elseif c.biome == "Quarry" then
				hasQuarry = true
			else
				table.insert(candidates, c)
			end
		end
	end

	local idx = 1
	if not hasForest and candidates[idx] then
		local c = candidates[idx]
		c.biome = "Forest"
		c.nodes = buildNodesForChunk(cfg, c.chunkId, "Forest", c.generation)
		idx += 1
	end
	if not hasQuarry and candidates[idx] then
		local c = candidates[idx]
		c.biome = "Quarry"
		c.nodes = buildNodesForChunk(cfg, c.chunkId, "Quarry", c.generation)
	end
end

function DynamicWorldService.UpdatePlayerVision(
	world: any,
	userId: number,
	observerChunkIds: { string }?,
	visionRadius: number?
): (boolean, any)
	local pState = world.players[userId]
	if not pState then
		return false, { code = "PlayerNotAllocated" }
	end

	local cfg = world.cfg
	local fog = pState.fog
	local exploredSnapshots = pState.exploredSnapshots
	local radius = visionRadius or cfg.DEFAULT_VISION_RADIUS_CHUNKS

	-- Downgrade ActiveVision -> Explored (never back to Unexplored)
	for cid, state in pairs(fog) do
		if state == cfg.FOG_ACTIVE_VISION then
			fog[cid] = cfg.FOG_EXPLORED
		end
	end

	-- Collect all vision sources: player village + owned territories + provided observers
	local sources: { string } = {}
	if pState.villageChunkId then
		table.insert(sources, pState.villageChunkId)
	end
	for _, cid in ipairs(world.chunkOrder) do
		local c = world.chunks[cid]
		if c.ownerUserId == userId then
			table.insert(sources, cid)
		end
	end
	if type(observerChunkIds) == "table" then
		for _, cid in ipairs(observerChunkIds) do
			if world.chunks[cid] then
				table.insert(sources, cid)
			end
		end
	end

	for _, srcCid in ipairs(sources) do
		local src = world.chunks[srcCid]
		if src then
			for dx = -radius, radius do
				for dz = -radius, radius do
					local nx = src.cx + dx
					local nz = src.cz + dz
					if cfg.IsInBounds(nx, nz) then
						local ncid = cfg.ChunkId(nx, nz)
						local nc = world.chunks[ncid]
						fog[ncid] = cfg.FOG_ACTIVE_VISION
						exploredSnapshots[ncid] = {
							chunkId = nc.chunkId,
							cx = nc.cx,
							cz = nc.cz,
							ring = nc.ring,
							biome = nc.biome,
							difficultyTier = nc.difficultyTier,
							isMainRoad = nc.isMainRoad,
							isCitadel = nc.isCitadel,
							lastSeenGeneration = nc.generation,
						}
					end
				end
			end
		end
	end

	return true, { activeCount = #sources }
end

function DynamicWorldService.AllocatePlayerVillage(world: any, userId: number, now: number): (boolean, any)
	if type(userId) ~= "number" or userId <= 0 then
		return false, { code = "InvalidUserId" }
	end
	if world.players[userId] then
		local existing = world.players[userId]
		return true, {
			idempotent = true,
			anchorId = existing.anchorId,
			villageChunkId = existing.villageChunkId,
			chunk = world.chunks[existing.villageChunkId],
			plotReservation = existing.plotReservation,
		}
	end

	local activeCount = 0
	for _ in pairs(world.players) do
		activeCount += 1
	end
	if activeCount >= world.cfg.MAX_PLAYERS then
		return false, { code = "WorldFull" }
	end

	local chosenAnchor = nil
	for _, anchor in ipairs(world.cfg.SPAWN_ANCHORS) do
		if world.usedAnchors[anchor.anchorId] == nil then
			local cid = world.cfg.ChunkId(anchor.cx, anchor.cz)
			local c = world.chunks[cid]
			if c and c.villageOwnerUserId == nil and c.ownerUserId == nil then
				chosenAnchor = anchor
				break
			end
		end
	end
	if not chosenAnchor then
		return false, { code = "NoFreeSpawnAnchor" }
	end

	local villageChunkId = world.cfg.ChunkId(chosenAnchor.cx, chosenAnchor.cz)
	local villageChunk = world.chunks[villageChunkId]

	-- Optional R7 plot reservation registry integration (20x20 maximum reserve)
	local plotReservation = nil
	local registry = world.deps and world.deps.plotReservationRegistry
	if registry and type(registry.ReservePlot) == "function" then
		local worldOriginX = chosenAnchor.cx * world.cfg.CHUNK_SIZE_STUDS
		local worldOriginZ = chosenAnchor.cz * world.cfg.CHUNK_SIZE_STUDS
		local rOk, rRes = registry.ReservePlot(userId, worldOriginX, worldOriginZ, world.cfg.VILLAGE_RESERVE_SIZE)
		if not rOk then
			return false, { code = "PlotReservationFailed", detail = rRes }
		end
		plotReservation = rRes
	end

	villageChunk.villageOwnerUserId = userId
	villageChunk.isProtected = true
	villageChunk.biome = "Plains"
	villageChunk.lastOccupiedAt = now or 0
	villageChunk.nodes = buildNodesForChunk(world.cfg, villageChunkId, "Plains", villageChunk.generation)

	ensureNearbyForestAndQuarry(world, villageChunk)

	world.usedAnchors[chosenAnchor.anchorId] = userId
	world.players[userId] = {
		userId = userId,
		anchorId = chosenAnchor.anchorId,
		villageChunkId = villageChunkId,
		fog = {},
		exploredSnapshots = {},
		plotReservation = plotReservation,
	}

	DynamicWorldService.UpdatePlayerVision(world, userId, { villageChunkId }, world.cfg.DEFAULT_VISION_RADIUS_CHUNKS)

	return true, {
		idempotent = false,
		anchorId = chosenAnchor.anchorId,
		villageChunkId = villageChunkId,
		chunk = villageChunk,
		plotReservation = plotReservation,
	}
end

function DynamicWorldService.ReleasePlayerVillage(world: any, userId: number): (boolean, any)
	local pState = world.players[userId]
	if not pState then
		return false, { code = "PlayerNotAllocated" }
	end
	local villageChunk = world.chunks[pState.villageChunkId]
	if villageChunk then
		villageChunk.villageOwnerUserId = nil
		villageChunk.isProtected = villageChunk.isCitadel
	end
	local registry = world.deps and world.deps.plotReservationRegistry
	if registry and type(registry.ReleasePlot) == "function" then
		registry.ReleasePlot(userId)
	end
	world.usedAnchors[pState.anchorId] = nil
	world.players[userId] = nil
	return true, { released = true }
end

function DynamicWorldService.TouchChunkOccupancy(world: any, chunkId: string, now: number): boolean
	local chunk = world.chunks[chunkId]
	if not chunk or not isFiniteNumber(now) then
		return false
	end
	chunk.lastOccupiedAt = now
	return true
end

function DynamicWorldService.IsChunkProtectedFromRefresh(world: any, chunk: any, now: number): (boolean, string?)
	if not chunk then
		return true, "MissingChunk"
	end
	if chunk.isCitadel then
		return true, "AncientCitadel"
	end
	if chunk.villageOwnerUserId ~= nil then
		return true, "PlayerVillage"
	end
	if chunk.isProtected then
		return true, "ProtectedChunk"
	end
	if chunk.ownerUserId ~= nil then
		return true, "ConqueredTerritory"
	end
	if chunk.hasExternalBuilding then
		return true, "ExternalBuilding"
	end
	if chunk.inActiveCombat then
		return true, "ActiveCombat"
	end
	if chunk.activeEvent ~= nil then
		return true, "ActiveWorldEvent"
	end
	if isFiniteNumber(now) and (now - (chunk.lastOccupiedAt or -1e9)) < world.cfg.OCCUPANCY_LOCK_SEC then
		return true, "RecentOccupancy"
	end
	return false, nil
end

function DynamicWorldService.IsConnectedToCitadel(world: any, startChunkId: string): boolean
	local cfg = world.cfg
	local targetId = cfg.ChunkId(cfg.CENTER_CHUNK.cx, cfg.CENTER_CHUNK.cz)
	local startChunk = world.chunks[startChunkId]
	local targetChunk = world.chunks[targetId]
	if not startChunk or not targetChunk or not startChunk.isPassable or not targetChunk.isPassable then
		return false
	end
	if startChunkId == targetId then
		return true
	end

	local visited: { [string]: boolean } = { [startChunkId] = true }
	local queue: { string } = { startChunkId }
	local head = 1

	while head <= #queue do
		local cid = queue[head]
		head += 1
		local c = world.chunks[cid]
		local neighbors = getNeighbors(cfg, c.cx, c.cz)
		for _, nb in ipairs(neighbors) do
			if nb.chunkId == targetId then
				return true
			end
			local nc = world.chunks[nb.chunkId]
			if nc and nc.isPassable and not visited[nb.chunkId] then
				visited[nb.chunkId] = true
				table.insert(queue, nb.chunkId)
			end
		end
	end
	return false
end

local function verifyGlobalConnectivity(world: any): boolean
	local cfg = world.cfg
	local r = cfg.GRID_RADIUS
	local roadEndpoints = {
		cfg.ChunkId(0, -r),
		cfg.ChunkId(0, r),
		cfg.ChunkId(-r, 0),
		cfg.ChunkId(r, 0),
	}
	for _, cid in ipairs(roadEndpoints) do
		if not DynamicWorldService.IsConnectedToCitadel(world, cid) then
			return false
		end
	end
	for _, pState in pairs(world.players) do
		if pState.villageChunkId and not DynamicWorldService.IsConnectedToCitadel(world, pState.villageChunkId) then
			return false
		end
	end
	return true
end

function DynamicWorldService.WarnChunkRefresh(world: any, now: number): (boolean, any)
	if not isFiniteNumber(now) then
		return false, { code = "InvalidTime" }
	end
	local eligible: { any } = {}
	for _, cid in ipairs(world.chunkOrder) do
		local c = world.chunks[cid]
		local protected = DynamicWorldService.IsChunkProtectedFromRefresh(world, c, now)
		if not protected then
			table.insert(eligible, c)
		end
	end

	local count = #eligible
	if count == 0 then
		return true, { warnedChunkIds = {}, eligibleCount = 0 }
	end

	local batchSize = math.floor(count * world.cfg.REFRESH_BATCH_RATIO + 0.5)
	if batchSize < 1 then
		batchSize = 1
	end
	if batchSize > count then
		batchSize = count
	end

	-- Deterministic selection using world.rng without mutating chunkOrder
	local pool = {}
	for i = 1, count do
		pool[i] = eligible[i]
	end

	local warnedChunkIds: { string } = {}
	local biomePool = world.cfg.REFRESH_BIOME_POOL
	local refreshAt = now + world.cfg.REFRESH_WARNING_SEC

	for _ = 1, batchSize do
		local pickIdx = math.floor(world.rng() * #pool) + 1
		if pickIdx > #pool then
			pickIdx = #pool
		end
		local chosen = table.remove(pool, pickIdx)
		local bIdx = math.floor(world.rng() * #biomePool) + 1
		if bIdx > #biomePool then
			bIdx = #biomePool
		end
		chosen.pendingRefreshAt = refreshAt
		chosen.pendingRefreshBiome = biomePool[bIdx]
		table.insert(warnedChunkIds, chosen.chunkId)
	end

	table.sort(warnedChunkIds)
	return true, {
		warnedChunkIds = warnedChunkIds,
		eligibleCount = count,
		refreshAt = refreshAt,
	}
end

function DynamicWorldService.ApplyChunkRefreshBatch(
	world: any,
	now: number,
	opts: { simulateBlockingChunkId: string? }?
): (boolean, any)
	if not isFiniteNumber(now) then
		return false, { code = "InvalidTime" }
	end

	local refreshedChunkIds: { string } = {}
	local skippedProtectedIds: { string } = {}
	local rolledBackIds: { string } = {}
	local simulateBlockingChunkId = opts and opts.simulateBlockingChunkId

	for _, cid in ipairs(world.chunkOrder) do
		local c = world.chunks[cid]
		if c.pendingRefreshAt ~= nil and c.pendingRefreshAt <= now then
			local protected, _reason = DynamicWorldService.IsChunkProtectedFromRefresh(world, c, now)
			if protected then
				c.pendingRefreshAt = nil
				c.pendingRefreshBiome = nil
				table.insert(skippedProtectedIds, cid)
			else
				local prevBiome = c.biome
				local prevPassable = c.isPassable
				local prevNodes = c.nodes
				local prevGen = c.generation

				local nextBiome = c.pendingRefreshBiome or "Plains"
				c.biome = nextBiome
				-- Main roads must always remain passable
				if simulateBlockingChunkId == cid and not c.isMainRoad then
					c.isPassable = false
				else
					c.isPassable = true
				end
				c.generation = prevGen + 1
				c.nodes = buildNodesForChunk(world.cfg, cid, nextBiome, c.generation)
				c.pendingRefreshAt = nil
				c.pendingRefreshBiome = nil

				if not verifyGlobalConnectivity(world) then
					-- Roll back chunk refresh that broke connectivity
					c.biome = prevBiome
					c.isPassable = prevPassable
					c.nodes = prevNodes
					c.generation = prevGen
					table.insert(rolledBackIds, cid)
				else
					table.insert(refreshedChunkIds, cid)
				end
			end
		end
	end

	if #refreshedChunkIds > 0 then
		world.navigationVersion += 1
		world.refreshEpoch += 1
	end

	return true, {
		refreshedChunkIds = refreshedChunkIds,
		skippedProtectedIds = skippedProtectedIds,
		rolledBackIds = rolledBackIds,
		navigationVersion = world.navigationVersion,
		refreshEpoch = world.refreshEpoch,
	}
end

function DynamicWorldService.FindPathAStar(
	world: any,
	startChunkId: string,
	goalChunkId: string,
	opts: { maxExpansions: number? }?
): (boolean, any)
	local startChunk = world.chunks[startChunkId]
	local goalChunk = world.chunks[goalChunkId]
	if not startChunk or not goalChunk then
		return false, { code = "InvalidChunkId" }
	end
	if not startChunk.isPassable or not goalChunk.isPassable then
		return false, { code = "BlockedEndpoint" }
	end

	local cfg = world.cfg
	local maxExpansions = (opts and opts.maxExpansions) or cfg.MAX_ASTAR_EXPANSIONS

	local function heuristic(c: any): number
		return (math.abs(c.cx - goalChunk.cx) + math.abs(c.cz - goalChunk.cz)) * cfg.ROAD_COST_MULTIPLIER
	end

	local openSet: { string } = { startChunkId }
	local inOpen: { [string]: boolean } = { [startChunkId] = true }
	local closed: { [string]: boolean } = {}
	local cameFrom: { [string]: string } = {}
	local gScore: { [string]: number } = { [startChunkId] = 0 }
	local fScore: { [string]: number } = { [startChunkId] = heuristic(startChunk) }

	local expansions = 0
	while #openSet > 0 do
		expansions += 1
		if expansions > maxExpansions then
			return false, { code = "ExpansionLimitExceeded" }
		end

		-- Pick lowest fScore (deterministic tie-break by chunkId)
		local bestIdx = 1
		local bestId = openSet[1]
		local bestF = fScore[bestId] or math.huge
		for i = 2, #openSet do
			local cid = openSet[i]
			local cf = fScore[cid] or math.huge
			if cf < bestF or (cf == bestF and cid < bestId) then
				bestIdx = i
				bestId = cid
				bestF = cf
			end
		end

		table.remove(openSet, bestIdx)
		inOpen[bestId] = nil

		if bestId == goalChunkId then
			local path: { string } = {}
			local chunkGenerations: { [string]: number } = {}
			local cur: string? = bestId
			while cur ~= nil do
				table.insert(path, 1, cur)
				chunkGenerations[cur] = world.chunks[cur].generation
				cur = cameFrom[cur]
			end
			return true, {
				worldRunId = world.worldRunId,
				navigationVersion = world.navigationVersion,
				chunks = path,
				chunkGenerations = chunkGenerations,
				totalCost = gScore[bestId],
				expansions = expansions,
			}
		end

		closed[bestId] = true
		local curChunk = world.chunks[bestId]
		local neighbors = getNeighbors(cfg, curChunk.cx, curChunk.cz)

		for _, nb in ipairs(neighbors) do
			if not closed[nb.chunkId] then
				local nc = world.chunks[nb.chunkId]
				if nc and nc.isPassable then
					local biomeDef = cfg.BIOMES[nc.biome]
					local stepCost = (biomeDef and biomeDef.moveCost) or cfg.BASE_STEP_COST
					if nc.isMainRoad then
						stepCost = stepCost * cfg.ROAD_COST_MULTIPLIER
					end
					local tentativeG = (gScore[bestId] or math.huge) + stepCost
					if tentativeG < (gScore[nb.chunkId] or math.huge) then
						cameFrom[nb.chunkId] = bestId
						gScore[nb.chunkId] = tentativeG
						fScore[nb.chunkId] = tentativeG + heuristic(nc)
						if not inOpen[nb.chunkId] then
							table.insert(openSet, nb.chunkId)
							inOpen[nb.chunkId] = true
						end
					end
				end
			end
		end
	end

	return false, { code = "NoPathFound" }
end

function DynamicWorldService.ValidatePathResult(world: any, pathResult: any): (boolean, string?)
	if type(pathResult) ~= "table" or type(pathResult.chunks) ~= "table" then
		return false, "InvalidPath"
	end
	if pathResult.worldRunId ~= world.worldRunId then
		return false, "StaleWorldRunId"
	end
	if pathResult.navigationVersion ~= world.navigationVersion then
		return false, "StaleNavigationVersion"
	end
	for _, cid in ipairs(pathResult.chunks) do
		local c = world.chunks[cid]
		if not c or not c.isPassable then
			return false, "ChunkBlocked"
		end
		if pathResult.chunkGenerations and pathResult.chunkGenerations[cid] ~= c.generation then
			return false, "StaleChunkGeneration"
		end
	end
	return true, nil
end

function DynamicWorldService.HarvestResourceNode(
	world: any,
	userId: number,
	chunkId: string,
	nodeId: string,
	amount: number,
	now: number,
	opts: { expectedChunkGeneration: number?, ownershipChecker: ((any, number) -> (boolean, string?))? }?
): (boolean, any)
	if not isFiniteNumber(amount) or amount <= 0 then
		return false, { code = "InvalidHarvestAmount" }
	end
	local chunk = world.chunks[chunkId]
	if not chunk then
		return false, { code = "ChunkNotFound" }
	end
	if opts and opts.expectedChunkGeneration ~= nil and chunk.generation ~= opts.expectedChunkGeneration then
		return false, { code = "StaleChunkGeneration" }
	end
	if opts and type(opts.ownershipChecker) == "function" then
		local allowed, reason = opts.ownershipChecker(chunk, userId)
		if not allowed then
			return false, { code = reason or "TerritoryOwnershipDenied" }
		end
	end

	local targetNode = nil
	for _, n in ipairs(chunk.nodes) do
		if n.nodeId == nodeId then
			targetNode = n
			break
		end
	end
	if not targetNode then
		return false, { code = "NodeNotFound" }
	end
	if targetNode.depleted or targetNode.remaining <= 0 then
		return false, { code = "NodeDepleted" }
	end

	local harvested = math.min(math.floor(amount), targetNode.remaining)
	targetNode.remaining -= harvested
	if targetNode.remaining <= 0 then
		targetNode.remaining = 0
		targetNode.depleted = true
		targetNode.respawnAt = (now or 0) + (targetNode.respawnSeconds or 180)
	end
	chunk.lastOccupiedAt = now or chunk.lastOccupiedAt

	return true, {
		harvested = harvested,
		resourceType = targetNode.resourceType,
		remaining = targetNode.remaining,
		depleted = targetNode.depleted,
		chunkGeneration = chunk.generation,
	}
end

function DynamicWorldService.RespawnDepletedNodes(world: any, now: number): number
	local respawned = 0
	for _, cid in ipairs(world.chunkOrder) do
		local c = world.chunks[cid]
		for _, n in ipairs(c.nodes) do
			if n.depleted and n.respawnAt ~= nil and n.respawnAt <= now then
				n.depleted = false
				n.remaining = n.maxAmount
				n.respawnAt = nil
				respawned += 1
			end
		end
	end
	return respawned
end

function DynamicWorldService.TriggerWorldEventHook(
	world: any,
	chunkId: string,
	eventType: string,
	eventData: { [string]: any }?,
	now: number
): (boolean, any)
	if not world.cfg.EVENT_HOOK_TYPES[eventType] then
		return false, { code = "InvalidEventType" }
	end
	local chunk = world.chunks[chunkId]
	if not chunk then
		return false, { code = "ChunkNotFound" }
	end
	if chunk.activeEvent ~= nil then
		return false, { code = "ChunkEventAlreadyActive" }
	end
	local eventId = "evt_" .. tostring(world.nextEventId)
	world.nextEventId += 1
	chunk.activeEvent = {
		eventId = eventId,
		eventType = eventType,
		startedAt = now or 0,
		data = eventData and copyShallow(eventData) or {},
	}
	return true, chunk.activeEvent
end

function DynamicWorldService.ClearWorldEventHook(world: any, chunkId: string): boolean
	local chunk = world.chunks[chunkId]
	if not chunk or chunk.activeEvent == nil then
		return false
	end
	chunk.activeEvent = nil
	return true
end

function DynamicWorldService.GetChunkSnapshotForPlayer(world: any, userId: number, chunkId: string): (boolean, any)
	local pState = world.players[userId]
	if not pState then
		return false, { code = "PlayerNotAllocated" }
	end
	local chunk = world.chunks[chunkId]
	if not chunk then
		return false, { code = "ChunkNotFound" }
	end

	local cfg = world.cfg
	local fogState = pState.fog[chunkId] or cfg.FOG_UNEXPLORED

	-- Stage 0: Unexplored => ZERO leak of biome, owner, nodes, events, or combat
	if fogState == cfg.FOG_UNEXPLORED then
		return true, {
			chunkId = chunk.chunkId,
			cx = chunk.cx,
			cz = chunk.cz,
			fogState = cfg.FOG_UNEXPLORED,
		}
	end

	-- Stage 1: Explored => Static last-known snapshot only; ZERO live owner/node/combat/event leak
	if fogState == cfg.FOG_EXPLORED then
		local snap = pState.exploredSnapshots[chunkId]
		return true, {
			chunkId = chunk.chunkId,
			cx = chunk.cx,
			cz = chunk.cz,
			fogState = cfg.FOG_EXPLORED,
			ring = snap and snap.ring or chunk.ring,
			biome = snap and snap.biome or chunk.biome,
			difficultyTier = snap and snap.difficultyTier or chunk.difficultyTier,
			isMainRoad = snap and snap.isMainRoad or chunk.isMainRoad,
			isCitadel = snap and snap.isCitadel or chunk.isCitadel,
			lastSeenGeneration = snap and snap.lastSeenGeneration or 1,
		}
	end

	-- Stage 2: ActiveVision => Full live chunk state
	local nodesCopy = {}
	for i, n in ipairs(chunk.nodes) do
		nodesCopy[i] = copyShallow(n)
	end
	return true, {
		chunkId = chunk.chunkId,
		cx = chunk.cx,
		cz = chunk.cz,
		fogState = cfg.FOG_ACTIVE_VISION,
		ring = chunk.ring,
		biome = chunk.biome,
		difficultyTier = chunk.difficultyTier,
		isMainRoad = chunk.isMainRoad,
		isCitadel = chunk.isCitadel,
		generation = chunk.generation,
		ownerUserId = chunk.ownerUserId,
		villageOwnerUserId = chunk.villageOwnerUserId,
		hasExternalBuilding = chunk.hasExternalBuilding,
		inActiveCombat = chunk.inActiveCombat,
		pendingRefreshAt = chunk.pendingRefreshAt,
		activeEvent = chunk.activeEvent and copyShallow(chunk.activeEvent) or nil,
		nodes = nodesCopy,
	}
end

function DynamicWorldService.BuildWorldHudSnapshot(world: any, userId: number): { [string]: any }
	local pState = world.players[userId]
	local exploredCount = 0
	local activeVisionCount = 0
	if pState then
		for _, st in pairs(pState.fog) do
			if st == world.cfg.FOG_EXPLORED then
				exploredCount += 1
			elseif st == world.cfg.FOG_ACTIVE_VISION then
				activeVisionCount += 1
				exploredCount += 1
			end
		end
	end
	return {
		worldRunId = world.worldRunId,
		totalChunks = #world.chunkOrder,
		navigationVersion = world.navigationVersion,
		refreshEpoch = world.refreshEpoch,
		villageChunkId = pState and pState.villageChunkId or nil,
		exploredChunks = exploredCount,
		activeVisionChunks = activeVisionCount,
	}
end

return DynamicWorldService
