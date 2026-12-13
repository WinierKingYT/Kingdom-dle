--!strict
-- WorldConfigV05.luau
-- R10: Dynamic world topology, chunk refresh policy, biomes, 3-stage fog of war,
-- and navigation parameters for V0.5 (isolated; U12 provisional balance).

local WorldConfigV05 = {}

WorldConfigV05.PROVISIONAL_UNAPPROVED = true
WorldConfigV05.ENABLED_IN_PRODUCTION = false
WorldConfigV05.SCHEMA_TARGET = 8

-- World dimensions and player topology
WorldConfigV05.MAX_PLAYERS = 8
WorldConfigV05.GRID_RADIUS = 4 -- -4..+4 => 9x9 = 81 chunks
WorldConfigV05.GRID_SIZE = 9
WorldConfigV05.CHUNK_COUNT = 81
WorldConfigV05.CHUNK_SIZE_STUDS = 128
WorldConfigV05.VILLAGE_RESERVE_SIZE = 20 -- 20x20 local grid reservation (R7 contract)
WorldConfigV05.SAFE_RING_RADIUS_CHUNKS = 1

WorldConfigV05.CENTER_CHUNK = { cx = 0, cz = 0 }

-- 12 deterministic edge spawn anchors (supports up to 8 concurrent players with buffer)
WorldConfigV05.SPAWN_ANCHORS = {
	{ anchorId = "Anchor_NW1", cx = -4, cz = -2 },
	{ anchorId = "Anchor_NE1", cx = 4, cz = -2 },
	{ anchorId = "Anchor_SW1", cx = -4, cz = 2 },
	{ anchorId = "Anchor_SE1", cx = 4, cz = 2 },
	{ anchorId = "Anchor_NW2", cx = -2, cz = -4 },
	{ anchorId = "Anchor_NE2", cx = 2, cz = -4 },
	{ anchorId = "Anchor_SW2", cx = -2, cz = 4 },
	{ anchorId = "Anchor_SE2", cx = 2, cz = 4 },
	{ anchorId = "Anchor_CornerNW", cx = -4, cz = -4 },
	{ anchorId = "Anchor_CornerNE", cx = 4, cz = -4 },
	{ anchorId = "Anchor_CornerSW", cx = -4, cz = 4 },
	{ anchorId = "Anchor_CornerSE", cx = 4, cz = 4 },
}

-- Biomes (7 total)
WorldConfigV05.BIOMES = {
	Plains = {
		id = "Plains",
		passable = true,
		moveCost = 1.0,
		defaultResource = "Food",
		nodeAmount = 300,
		respawnSeconds = 180,
	},
	Forest = {
		id = "Forest",
		passable = true,
		moveCost = 1.15,
		defaultResource = "Wood",
		nodeAmount = 400,
		respawnSeconds = 180,
	},
	Quarry = {
		id = "Quarry",
		passable = true,
		moveCost = 1.2,
		defaultResource = "Stone",
		nodeAmount = 350,
		respawnSeconds = 210,
	},
	IronHills = {
		id = "IronHills",
		passable = true,
		moveCost = 1.3,
		defaultResource = "Iron",
		nodeAmount = 250,
		respawnSeconds = 240,
		requiresIronAccess = true,
	},
	BanditWilds = {
		id = "BanditWilds",
		passable = true,
		moveCost = 1.25,
		defaultResource = "Gold",
		nodeAmount = 200,
		respawnSeconds = 240,
	},
	Ruins = {
		id = "Ruins",
		passable = true,
		moveCost = 1.2,
		defaultResource = "Gold",
		nodeAmount = 260,
		respawnSeconds = 300,
	},
	AncientCitadel = {
		id = "AncientCitadel",
		passable = true,
		moveCost = 1.0,
		defaultResource = "Gold",
		nodeAmount = 0,
		respawnSeconds = 0,
		permanentProtected = true,
	},
}

WorldConfigV05.REFRESH_BIOME_POOL = {
	"Plains",
	"Forest",
	"Quarry",
	"IronHills",
	"BanditWilds",
	"Ruins",
}

-- Static ring difficulty (ring = max(|cx|, |cz|))
WorldConfigV05.RING_DIFFICULTY = {
	[0] = 5, -- AncientCitadel center
	[1] = 4, -- Inner ring
	[2] = 3, -- Mid-inner ring
	[3] = 2, -- Mid-outer ring
	[4] = 1, -- Outer spawn ring
}

-- Chunk refresh policy (U12 provisional)
WorldConfigV05.REFRESH_INTERVAL_SEC = 600
WorldConfigV05.REFRESH_BATCH_RATIO = 0.20
WorldConfigV05.REFRESH_WARNING_SEC = 60
WorldConfigV05.OCCUPANCY_LOCK_SEC = 30

-- 3-stage Fog of War
WorldConfigV05.FOG_UNEXPLORED = 0
WorldConfigV05.FOG_EXPLORED = 1
WorldConfigV05.FOG_ACTIVE_VISION = 2

WorldConfigV05.DEFAULT_VISION_RADIUS_CHUNKS = 1
WorldConfigV05.KING_VISION_RADIUS_CHUNKS = 1
WorldConfigV05.SCOUT_TOWER_VISION_RADIUS_CHUNKS = 2

-- Navigation (A*)
WorldConfigV05.ROAD_COST_MULTIPLIER = 0.75
WorldConfigV05.BASE_STEP_COST = 1.0
WorldConfigV05.MAX_ASTAR_EXPANSIONS = 512

-- Event & R15 WorldBoss hook types
WorldConfigV05.EVENT_HOOK_TYPES = {
	ResourceSurge = true,
	BanditRaid = true,
	WorldBossR15 = true,
}

function WorldConfigV05.ChunkId(cx: number, cz: number): string
	return "c_" .. tostring(cx) .. "_" .. tostring(cz)
end

function WorldConfigV05.IsInBounds(cx: number, cz: number): boolean
	local r = WorldConfigV05.GRID_RADIUS
	return cx >= -r and cx <= r and cz >= -r and cz <= r
end

function WorldConfigV05.IsMainRoad(cx: number, cz: number): boolean
	return cx == 0 or cz == 0
end

function WorldConfigV05.GetRing(cx: number, cz: number): number
	local ax = math.abs(cx)
	local az = math.abs(cz)
	if ax >= az then
		return ax
	end
	return az
end

function WorldConfigV05.GetDifficultyForRing(ring: number): number
	return WorldConfigV05.RING_DIFFICULTY[ring] or 1
end

return WorldConfigV05
