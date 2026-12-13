--!strict
-- Theme.luau
-- R21 Crownwood visual material helpers, Color3 converters, and Turkish number/time formatters.
-- Pure Luau safe (works in both Roblox Client and offline Lune VM tests).

local Theme = {}

function Theme.HexToRGB(hex: string): (number, number, number)
	local clean = string.gsub(hex, "^#", "")
	local r = tonumber(string.sub(clean, 1, 2), 16) or 255
	local g = tonumber(string.sub(clean, 3, 4), 16) or 255
	local b = tonumber(string.sub(clean, 5, 6), 16) or 255
	return r, g, b
end

function Theme.Color(hex: string): any
	local r, g, b = Theme.HexToRGB(hex)
	if Color3 ~= nil and type(Color3.fromRGB) == "function" then
		return Color3.fromRGB(r, g, b)
	end
	return { R = r / 255, G = g / 255, B = b / 255, Hex = hex }
end

function Theme.FormatNumber(n: number?): string
	local v = tonumber(n) or 0
	if v ~= v or math.abs(v) == math.huge then
		return "0"
	end
	local absV = math.abs(v)
	local sign = if v < 0 then "-" else ""
	if absV >= 1_000_000_000 then
		return string.format("%s%.2fB", sign, absV / 1_000_000_000)
	elseif absV >= 1_000_000 then
		return string.format("%s%.2fM", sign, absV / 1_000_000)
	elseif absV >= 10_000 then
		return string.format("%s%.1fK", sign, absV / 1_000)
	else
		return string.format("%s%d", sign, math.floor(absV + 0.5))
	end
end

function Theme.FormatDuration(seconds: number?): string
	local s = math.max(0, math.floor(tonumber(seconds) or 0))
	if s < 60 then
		return string.format("%dsn", s)
	elseif s < 3600 then
		local m = math.floor(s / 60)
		local rem = s % 60
		return if rem > 0 then string.format("%ddk %dsn", m, rem) else string.format("%ddk", m)
	else
		local h = math.floor(s / 3600)
		local m = math.floor((s % 3600) / 60)
		return if m > 0 then string.format("%dsa %ddk", h, m) else string.format("%dsa", h)
	end
end

function Theme.FormatRatePerMin(rate: number?): string
	local v = tonumber(rate) or 0
	if math.abs(v) < 0.05 then
		return "+0/dk"
	end
	local sign = if v >= 0 then "+" else ""
	if math.abs(v) >= 10 then
		return string.format("%s%d/dk", sign, math.floor(v + 0.5))
	end
	return string.format("%s%.1f/dk", sign, v)
end

-- Material presets for layered panels & buttons
Theme.MATERIALS = {
	WalnutMain = { bg = "#30231D", bg2 = "#231914", border = "#C5A05F", text = "#F5EBD8", assetId = "panel_wood_main" },
	ParchmentInner = { bg = "#E7D7B6", bg2 = "#CFC09C", border = "#654632", text = "#2B1F19", assetId = "panel_parchment_inner" },
	ForgedIron = { bg = "#343B41", bg2 = "#262C31", border = "#525C66", text = "#F5EBD8", assetId = "panel_iron_dark" },
	RoyalBanner = { bg = "#34566A", bg2 = "#253F4F", border = "#C5A05F", text = "#F5EBD8", assetId = "banner_header_royal" },
	Tooltip = { bg = "#251B16", bg2 = "#1B1310", border = "#C5A05F", text = "#F5EBD8", assetId = "tooltip_frame" },
}

Theme.BUTTON_VARIANTS = {
	Primary = { bg = "#C5A05F", hover = "#E2C27D", pressed = "#9C7B42", border = "#30231D", text = "#2B1F19", assetId = "btn_primary_gold" },
	Secondary = { bg = "#654632", hover = "#7D5840", pressed = "#4D3424", border = "#C5A05F", text = "#F5EBD8", assetId = "btn_secondary_wood" },
	Confirm = { bg = "#526B43", hover = "#6A8C56", pressed = "#3E5232", border = "#C5A05F", text = "#F5EBD8", assetId = "btn_confirm_green" },
	Danger = { bg = "#A34A3F", hover = "#C45B4E", pressed = "#7D362E", border = "#E7D7B6", text = "#F5EBD8", assetId = "btn_danger_crimson" },
	Locked = { bg = "#343B41", hover = "#343B41", pressed = "#343B41", border = "#525C66", text = "#9BA2AA", assetId = "btn_locked_iron" },
	Tab = { bg = "#34566A", hover = "#477591", pressed = "#253F4F", border = "#C5A05F", text = "#F5EBD8", assetId = "btn_tab_banner" },
}

return Theme
