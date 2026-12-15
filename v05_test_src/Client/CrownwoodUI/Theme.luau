--!strict
-- Theme.luau
-- R21.4 Crownwood Front-Page Hybrid material presets, 3D button palettes, and Turkish formatters.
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

-- R21.6 Obsidian-Gold Citadel material presets (ZERO dark CanvasGroup UIGradient tinting!)
Theme.MATERIALS = {
	WalnutMain = {
		bg = "#1B2842",
		bg2 = "#0C1322",
		innerTop = "#0C1222",
		innerBot = "#070B15",
		border = "#D9A441",
		outline = "#050810",
		text = "#F2F6FF",
		assetId = "panel_wood_main",
	},
	ParchmentInner = {
		bg = "#141E33",
		bg2 = "#0B1120",
		innerTop = "#141E33",
		innerBot = "#0B1120",
		border = "#2E446B",
		outline = "#050810",
		text = "#F2F6FF",
		assetId = "panel_parchment_inner",
	},
	ForgedIron = {
		bg = "#2B384F",
		bg2 = "#172030",
		innerTop = "#1D283B",
		innerBot = "#111826",
		border = "#6E85A8",
		outline = "#070B14",
		text = "#FFFFFF",
		assetId = "panel_iron_dark",
	},
	RoyalBanner = {
		bg = "#3D9BFF",
		bg2 = "#174FA3",
		innerTop = "#3D9BFF",
		innerBot = "#174FA3",
		border = "#FFD86B",
		outline = "#0A1A36",
		text = "#FFFFFF",
		assetId = "banner_header_royal",
	},
	Tooltip = {
		bg = "#101829",
		bg2 = "#080C16",
		innerTop = "#101829",
		innerBot = "#080C16",
		border = "#D9A441",
		outline = "#04060C",
		text = "#F2F6FF",
		assetId = "tooltip_frame",
	},
}

-- 3D Tactile Front-Page Glossy Button Variants (topHex/botHex face + lipHex 3D bottom lip + crisp dark textStrokeHex)
Theme.BUTTON_VARIANTS = {
	Primary = {
		bg = "#F2B632",
		topHex = "#FFE270",
		botHex = "#E09216",
		lipHex = "#8A5206",
		hover = "#FFEE99",
		pressed = "#CC7E0E",
		border = "#2E1A04",
		text = "#FFFFFF",
		textStrokeHex = "#3B1E00",
		assetId = "btn_primary_gold",
	},
	Secondary = {
		bg = "#263757",
		topHex = "#344B75",
		botHex = "#1C2942",
		lipHex = "#0F1729",
		hover = "#425E91",
		pressed = "#162136",
		border = "#070B14",
		text = "#F2F6FF",
		textStrokeHex = "#080D1A",
		assetId = "btn_secondary_wood",
	},
	Confirm = {
		bg = "#36C24E",
		topHex = "#62EE72",
		botHex = "#249E3B",
		lipHex = "#125C20",
		hover = "#7BF588",
		pressed = "#1D8530",
		border = "#0A3312",
		text = "#FFFFFF",
		textStrokeHex = "#0A3312",
		assetId = "btn_confirm_green",
	},
	Danger = {
		bg = "#E03B43",
		topHex = "#FF6970",
		botHex = "#C4252D",
		lipHex = "#701116",
		hover = "#FF858B",
		pressed = "#A61C23",
		border = "#3D080B",
		text = "#FFFFFF",
		textStrokeHex = "#3D080B",
		assetId = "btn_danger_crimson",
	},
	Locked = {
		bg = "#475366",
		topHex = "#5A687E",
		botHex = "#3A4454",
		lipHex = "#232A36",
		hover = "#5A687E",
		pressed = "#3A4454",
		border = "#141821",
		text = "#AEBBD1",
		textStrokeHex = "#141821",
		assetId = "btn_locked_iron",
	},
	Tab = {
		bg = "#2D86FF",
		topHex = "#52ADFF",
		botHex = "#1754B3",
		lipHex = "#0D2F69",
		hover = "#75C1FF",
		pressed = "#134594",
		border = "#081C40",
		text = "#FFFFFF",
		textStrokeHex = "#081C40",
		assetId = "btn_tab_banner",
	},
}

return Theme
