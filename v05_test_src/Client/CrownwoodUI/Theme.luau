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

-- Material presets for crisp multi-layer Roblox UI panels (ZERO dark CanvasGroup UIGradient tinting!)
Theme.MATERIALS = {
	WalnutMain = {
		bg = "#7A4C2C",
		bg2 = "#4A2A15",
		innerTop = "#FAF2DF",
		innerBot = "#EFE0BE",
		border = "#F5C556",
		outline = "#221208",
		text = "#2B190E",
		assetId = "panel_wood_main",
	},
	ParchmentInner = {
		bg = "#FFFBF0",
		bg2 = "#F3E4C3",
		innerTop = "#FFFBF0",
		innerBot = "#F3E4C3",
		border = "#C9A875",
		outline = "#4A2A15",
		text = "#2B190E",
		assetId = "panel_parchment_inner",
	},
	ForgedIron = {
		bg = "#4A545E",
		bg2 = "#2F3740",
		innerTop = "#3E4752",
		innerBot = "#2D343C",
		border = "#9AA8B6",
		outline = "#181D22",
		text = "#FFFFFF",
		assetId = "panel_iron_dark",
	},
	RoyalBanner = {
		bg = "#4B97E8",
		bg2 = "#235A9E",
		innerTop = "#4B97E8",
		innerBot = "#235A9E",
		border = "#FFD95C",
		outline = "#12294A",
		text = "#FFFFFF",
		assetId = "banner_header_royal",
	},
	Tooltip = {
		bg = "#382417",
		bg2 = "#24160D",
		innerTop = "#382417",
		innerBot = "#24160D",
		border = "#F5C556",
		outline = "#160D06",
		text = "#FFF7E6",
		assetId = "tooltip_frame",
	},
}

-- 3D Tactile Front-Page Glossy Button Variants (topHex/botHex face + lipHex 3D bottom lip + crisp dark textStrokeHex)
Theme.BUTTON_VARIANTS = {
	Primary = {
		bg = "#F2B632",
		topHex = "#FFE066",
		botHex = "#E59A1C",
		lipHex = "#9E5D08",
		hover = "#FFE98A",
		pressed = "#D48814",
		border = "#3B2208",
		text = "#FFFFFF",
		textStrokeHex = "#4A2600",
		assetId = "btn_primary_gold",
	},
	Secondary = {
		bg = "#A66D3C",
		topHex = "#C2844E",
		botHex = "#8C5629",
		lipHex = "#573214",
		hover = "#D4965E",
		pressed = "#75451E",
		border = "#2E1808",
		text = "#FFF7E6",
		textStrokeHex = "#2E1808",
		assetId = "btn_secondary_wood",
	},
	Confirm = {
		bg = "#44B840",
		topHex = "#6CE060",
		botHex = "#349E32",
		lipHex = "#1C661B",
		hover = "#80EC75",
		pressed = "#2B8729",
		border = "#113B10",
		text = "#FFFFFF",
		textStrokeHex = "#0F3D0E",
		assetId = "btn_confirm_green",
	},
	Danger = {
		bg = "#E0443D",
		topHex = "#FA6E66",
		botHex = "#C9302A",
		lipHex = "#7D1814",
		hover = "#FF8680",
		pressed = "#AD2520",
		border = "#4A0D0A",
		text = "#FFFFFF",
		textStrokeHex = "#4A0D0A",
		assetId = "btn_danger_crimson",
	},
	Locked = {
		bg = "#6C7680",
		topHex = "#828D99",
		botHex = "#5C656E",
		lipHex = "#394047",
		hover = "#828D99",
		pressed = "#5C656E",
		border = "#24292E",
		text = "#DCE3EA",
		textStrokeHex = "#24292E",
		assetId = "btn_locked_iron",
	},
	Tab = {
		bg = "#367ED1",
		topHex = "#57A5F5",
		botHex = "#2764B5",
		lipHex = "#173F78",
		hover = "#70B6FF",
		pressed = "#1F5296",
		border = "#0F294D",
		text = "#FFFFFF",
		textStrokeHex = "#0F294D",
		assetId = "btn_tab_banner",
	},
}

return Theme
