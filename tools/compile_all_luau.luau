-- tools/compile_all_luau.luau
-- Runs real Luau bytecode compilation (@lune/luau) across every .luau file under the target directory (default: "src").
-- Usage: lune run tools/compile_all_luau.luau [dir]

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local root = process.args[1] or "src"
local total = 0
local failed = 0

local function walk(dir: string)
	local entries = fs.readDir(dir)
	table.sort(entries)
	for _, entry in ipairs(entries) do
		local full = dir .. "/" .. entry
		if fs.isDir(full) then
			walk(full)
		elseif string.sub(entry, -5) == ".luau" then
			total += 1
			local src = fs.readFile(full)
			local ok, err = pcall(function()
				luau.compile(src)
			end)
			if not ok then
				failed += 1
				print("COMPILE_FAIL: " .. full .. " -> " .. tostring(err))
			end
		end
	end
end

walk(root)
print(string.format("LUAU_BYTECODE_COMPILE: total=%d passed=%d failed=%d", total, total - failed, failed))
if total == 0 then
	print("COMPILE_FAIL: zero .luau files found under " .. root)
	process.exit(1)
end
if failed > 0 then
	process.exit(1)
end
