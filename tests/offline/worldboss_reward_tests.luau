-- tests/offline/worldboss_reward_tests.luau
-- Offline regression tests for WorldBossService.ComputeProportionalRewards (R2.1-F04 syntax fix verification).
-- Loads the REAL production src/ServerScriptService/Services/WorldBossService.luau module in Lune Luau VM.
-- Usage: lune run tests/offline/worldboss_reward_tests.luau

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local passed = 0
local failed = 0

local function check(name: string, cond: boolean, detail: string?)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL [" .. name .. "]: " .. tostring(detail or "assertion failed"))
	end
end

local function loadWorldBossService()
	local path = "src/ServerScriptService/Services/WorldBossService.luau"
	local src = fs.readFile(path)
	local bytecode = luau.compile(src)

	local mockModules: { [any]: any } = {}
	local function makeToken(name: string)
		local t = { _name = name }
		mockModules[t] = {}
		return t
	end

	local sharedFolder = {
		WaitForChild = function(_self, name: string)
			return makeToken("Shared." .. name)
		end,
	}

	local mockServices: { [string]: any } = {
		HttpService = {},
		Players = { GetPlayers = function() return {} end, GetPlayerByUserId = function() return nil end },
		ReplicatedStorage = {
			WaitForChild = function(_self, name: string)
				if name == "Shared" then
					return sharedFolder
				end
				return makeToken(name)
			end,
		},
		RunService = { IsStudio = function() return true end },
	}

	local mockGame = {
		GetService = function(_self, name: string)
			return mockServices[name] or {}
		end,
	}

	local parentProxy = setmetatable({}, {
		__index = function(_t, key: string)
			return makeToken("Services." .. key)
		end,
	})

	local env: { [string]: any } = {
		game = mockGame,
		script = { Parent = parentProxy },
		require = function(mod: any)
			return mockModules[mod] or {}
		end,
		Vector3 = roblox.Vector3,
		CFrame = roblox.CFrame,
		Color3 = roblox.Color3,
		math = math,
		table = table,
		string = string,
		pairs = pairs,
		ipairs = ipairs,
		type = type,
		typeof = typeof,
		tonumber = tonumber,
		tostring = tostring,
		next = next,
		pcall = pcall,
		error = error,
		assert = assert,
		select = select,
		os = os,
		print = print,
	}

	local fn = luau.load(bytecode, { debugName = path, environment = env })
	return fn()
end

local WorldBossService = loadWorldBossService()
check("WB.ModuleLoaded", type(WorldBossService) == "table" and type(WorldBossService.ComputeProportionalRewards) == "function")

local pool = { Wood = 300, Stone = 200, Food = 150, Gold = 100, Shards = 30, XP = 200 }

-- 1. Zero total damage returns empty table
do
	local out = WorldBossService.ComputeProportionalRewards({}, 0, pool, 0.05)
	check("WB.ZeroTotalDamageEmpty", next(out) == nil)
end

-- 2. Single player 100% effective damage, 50% ActiveKingDamage -> full resources/shards, half XP
do
	local contribs = {
		[10] = { EffectiveDamage = 1000, ActiveKingDamage = 500 },
	}
	local out = WorldBossService.ComputeProportionalRewards(contribs, 1000, pool, 0.05)
	local s = out[10]
	check("WB.Solo.present", s ~= nil)
	check("WB.Solo.resources", s ~= nil and s.Wood == 300 and s.Stone == 200 and s.Food == 150 and s.Gold == 100 and s.Shards == 30)
	check("WB.Solo.kingOnlyXP", s ~= nil and s.XP == 100, "got " .. tostring(s and s.XP))
end

-- 3. Soldier-only damage -> 0 XP, still receives resource/shard share
do
	local contribs = {
		[20] = { EffectiveDamage = 500, ActiveKingDamage = 0 },
		[21] = { EffectiveDamage = 500, ActiveKingDamage = 500 },
	}
	local out = WorldBossService.ComputeProportionalRewards(contribs, 1000, pool, 0.05)
	check("WB.SoldierOnly.zeroXP", out[20] ~= nil and out[20].XP == 0 and out[20].Wood == 150 and out[20].Shards == 15)
	check("WB.KingPlayer.halfXP", out[21] ~= nil and out[21].XP == 100 and out[21].Wood == 150 and out[21].Shards == 15)
end

-- 4. Below minRatio (< 5%) excluded cleanly
do
	local contribs = {
		[1] = { EffectiveDamage = 960, ActiveKingDamage = 960 },
		[2] = { EffectiveDamage = 40, ActiveKingDamage = 40 }, -- 4% < 5%
	}
	local out = WorldBossService.ComputeProportionalRewards(contribs, 1000, pool, 0.05)
	check("WB.MinRatio.excludesBelow", out[2] == nil and out[1] ~= nil)
	check("WB.MinRatio.mainPlayerFloor", out[1] ~= nil and out[1].Wood == 288 and out[1].Shards == 28)
end

-- 5. Pool cap invariant when sum of contributions exceeds totalValidDamage or uneven thirds
do
	local contribs = {
		[301] = { EffectiveDamage = 1, ActiveKingDamage = 1 },
		[302] = { EffectiveDamage = 1, ActiveKingDamage = 1 },
		[303] = { EffectiveDamage = 1, ActiveKingDamage = 1 },
	}
	local out = WorldBossService.ComputeProportionalRewards(contribs, 3, pool, 0.05)
	local sumW, sumS, sumF, sumG, sumSh, sumXp = 0, 0, 0, 0, 0, 0
	for _, r in pairs(out) do
		sumW += r.Wood
		sumS += r.Stone
		sumF += r.Food
		sumG += r.Gold
		sumSh += r.Shards
		sumXp += r.XP
	end
	check("WB.PoolCap.threeWayNeverExceeds", sumW <= pool.Wood and sumS <= pool.Stone and sumF <= pool.Food and sumG <= pool.Gold and sumSh <= pool.Shards and sumXp <= pool.XP)
	check("WB.PoolCap.threeWayExactFloor", out[301].Gold == 33 and out[302].Gold == 33 and out[303].Gold == 33)

	-- Over-100% adversarial total (totalValidDamage < sum of EffectiveDamage) must still cap at pool via remAny[key] -= granted
	local overContribs = {
		[1] = { EffectiveDamage = 80, ActiveKingDamage = 80 },
		[2] = { EffectiveDamage = 80, ActiveKingDamage = 80 },
	}
	local overOut = WorldBossService.ComputeProportionalRewards(overContribs, 100, pool, 0.05)
	check("WB.PoolCap.adversarialClamped", overOut[1].Wood == 240 and overOut[2].Wood == 60 and (overOut[1].Wood + overOut[2].Wood) == pool.Wood)
	check("WB.PoolCap.adversarialShardsClamped", overOut[1].Shards == 24 and overOut[2].Shards == 6 and (overOut[1].Shards + overOut[2].Shards) == pool.Shards)
end

print(string.format("LUNE_WORLDBOSS_REWARD_TESTS: passed=%d failed=%d", passed, failed))
if failed > 0 then
	process.exit(1)
end
