--!strict
-- LayeredSurface.luau
-- R21.7 Composable 7-Layer UI Surface Engine (reusable across Idle Kingdoms and future Roblox games).
-- Gives every UI surface (modals, cards, side tabs, quick-rail tiles, footer bars, docks)
-- independent, swappable, animatable, and removable layers:
--   L0_Shadow -> L1_Base -> L2_Texture -> L3_GlowEffect -> L4_BevelFrame -> L5_UnderlayIcon -> L6_Content
-- Pure Luau safe at module load time (offline testable in Lune VM as well as Roblox Client).

local TweenService: any = nil
if game ~= nil then
	local ok, svc = pcall(function()
		return game:GetService("TweenService")
	end)
	if ok then
		TweenService = svc
	end
end

local CrownwoodUI = if script ~= nil then script.Parent else nil
local Theme = if CrownwoodUI then require(CrownwoodUI:WaitForChild("Theme")) else nil
local AssetRegistry = if CrownwoodUI then require(CrownwoodUI:WaitForChild("AssetRegistry")) else nil

local LayeredSurface = {}

LayeredSurface.LAYER_ORDER = {
	"L0_Shadow",
	"L1_Base",
	"L2_Texture",
	"L3_GlowEffect",
	"L4_BevelFrame",
	"L5_UnderlayIcon",
	"L6_Content",
}

LayeredSurface.TEXTURE_PRESETS = {
	DotGrid = "tex_dot_grid",
	DiamondMesh = "tex_diamond_mesh",
	DiagonalStripe = "tex_diagonal_stripe",
	HexArmor = "tex_hex_armor",
	BlueprintGrid = "tex_blueprint_grid",
	RadialGlow = "tex_radial_glow_soft",
}

local animIntensity = "Full"

function LayeredSurface.SetAnimationIntensity(mode: string)
	if mode == "Full" or mode == "Reduced" or mode == "Off" then
		animIntensity = mode
	end
end

function LayeredSurface.GetAnimationIntensity(): string
	return animIntensity
end

export type TextureOpts = {
	colorHex: string?,
	transparency: number?,
	tileSize: number?,
	animateScroll: boolean?,
}

export type EffectOpts = {
	colorHex: string?,
	transparency: number?,
	size: UDim2?,
	position: UDim2?,
	animated: boolean?,
}

export type UnderlayOpts = {
	colorHex: string?,
	transparency: number?,
	size: UDim2?,
	position: UDim2?,
	anchorPoint: Vector2?,
	rotation: number?,
}

export type SurfaceHandle = {
	Root: Frame,
	ClipHost: Frame,
	Content: Frame,
	GetLayer: (self: SurfaceHandle, name: string) -> Instance?,
	SetTexture: (self: SurfaceHandle, assetId: string?, opts: TextureOpts?) -> ImageLabel?,
	SetEffect: (self: SurfaceHandle, effectKind: string?, opts: EffectOpts?) -> Instance?,
	SetUnderlayIcon: (self: SurfaceHandle, assetId: string?, opts: UnderlayOpts?) -> ImageLabel?,
	RemoveLayer: (self: SurfaceHandle, name: string) -> (),
	Destroy: (self: SurfaceHandle) -> (),
}

-- Attaches composable L2_Texture / L3_GlowEffect / L5_UnderlayIcon / L4_BevelFrame layers
-- onto any existing Frame (or creates a fresh clipped host inside it) so callers can swap,
-- animate, or delete individual layers without rebuilding the component.
function LayeredSurface.Attach(target: Frame, opts: {
	cornerRadius: number?,
	zBase: number?,
	bevelHex: string?,
	bevelTransparency: number?,
	topGloss: boolean?,
}?): SurfaceHandle
	local cfg = opts or {}
	local radius = cfg.cornerRadius or 10
	local zBase = cfg.zBase or target.ZIndex
	local activeTweens: { [string]: any } = {}

	local clipHost = target:FindFirstChild("SurfaceLayers") :: Frame?
	if not clipHost then
		local host = Instance.new("Frame")
		host.Name = "SurfaceLayers"
		host.Size = UDim2.fromScale(1, 1)
		host.BackgroundTransparency = 1
		host.BorderSizePixel = 0
		host.ClipsDescendants = true
		host.Active = false
		host.ZIndex = zBase
		host.Parent = target
		if radius > 0 then
			local hc = Instance.new("UICorner")
			hc.CornerRadius = UDim.new(0, radius)
			hc.Parent = host
		end
		clipHost = host
	end
	local hostRef = clipHost :: Frame

	local content = target:FindFirstChild("L6_Content") :: Frame?
	if not content then
		local c = Instance.new("Frame")
		c.Name = "L6_Content"
		c.Size = UDim2.fromScale(1, 1)
		c.BackgroundTransparency = 1
		c.BorderSizePixel = 0
		c.Active = false
		c.ZIndex = zBase + 4
		c.Parent = target
		content = c
	end

	-- Optional L4_BevelFrame (inner specular rim + 1px top highlight)
	if cfg.bevelHex or cfg.topGloss then
		local existingBevel = hostRef:FindFirstChild("L4_BevelFrame")
		if existingBevel then existingBevel:Destroy() end
		local bevel = Instance.new("Frame")
		bevel.Name = "L4_BevelFrame"
		bevel.Size = UDim2.new(1, -4, 1, -4)
		bevel.Position = UDim2.fromOffset(2, 2)
		bevel.BackgroundTransparency = 1
		bevel.BorderSizePixel = 0
		bevel.Active = false
		bevel.ZIndex = zBase + 2
		bevel.Parent = hostRef
		if radius > 2 then
			local bc = Instance.new("UICorner")
			bc.CornerRadius = UDim.new(0, math.max(2, radius - 2))
			bc.Parent = bevel
		end
		if cfg.bevelHex then
			local bs = Instance.new("UIStroke")
			bs.Color = Theme.Color(cfg.bevelHex)
			bs.Transparency = cfg.bevelTransparency or 0.55
			bs.Thickness = 1.2
			bs.Parent = bevel
		end
		if cfg.topGloss then
			local gloss = Instance.new("Frame")
			gloss.Name = "TopGlossLine"
			gloss.Size = UDim2.new(1, -12, 0, 1)
			gloss.Position = UDim2.fromOffset(6, 0)
			gloss.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			gloss.BackgroundTransparency = 0.72
			gloss.BorderSizePixel = 0
			gloss.Active = false
			gloss.ZIndex = zBase + 2
			gloss.Parent = bevel
		end
	end

	local function stopTween(key: string)
		local tw = activeTweens[key]
		if tw then
			pcall(function() tw:Cancel() end)
			activeTweens[key] = nil
		end
	end

	local handle: SurfaceHandle
	handle = {
		Root = target,
		ClipHost = hostRef,
		Content = content :: Frame,

		GetLayer = function(_self: SurfaceHandle, name: string): Instance?
			return hostRef:FindFirstChild(name) or target:FindFirstChild(name)
		end,

		RemoveLayer = function(_self: SurfaceHandle, name: string)
			stopTween(name)
			local layer = hostRef:FindFirstChild(name) or target:FindFirstChild(name)
			if layer then
				layer:Destroy()
			end
		end,

		SetTexture = function(self: SurfaceHandle, assetId: string?, tOpts: TextureOpts?): ImageLabel?
			self:RemoveLayer("L2_Texture")
			if not assetId or assetId == "" then
				return nil
			end
			local resolvedId = LayeredSurface.TEXTURE_PRESETS[assetId] or assetId
			local props = AssetRegistry.GetImageProps(resolvedId)
			if not props.hasUploadedAsset then
				return nil
			end
			local o = tOpts or {}
			local tilePx = o.tileSize or 36
			local img = Instance.new("ImageLabel")
			img.Name = "L2_Texture"
			img.Size = if o.animateScroll then UDim2.new(1, tilePx, 1, tilePx) else UDim2.fromScale(1, 1)
			img.Position = UDim2.fromOffset(0, 0)
			img.BackgroundTransparency = 1
			img.Image = props.image
			img.ImageColor3 = if o.colorHex then Theme.Color(o.colorHex) else Color3.fromRGB(255, 255, 255)
			img.ImageTransparency = o.transparency or 0.84
			img.ScaleType = Enum.ScaleType.Tile
			img.TileSize = UDim2.fromOffset(tilePx, tilePx)
			img.Active = false
			img.ZIndex = zBase
			img.Parent = hostRef
			AssetRegistry.WatchImageLoad(img, resolvedId, function()
				if img.Parent then img.Visible = false end
			end)
			if o.animateScroll and animIntensity == "Full" and TweenService then
				local tw = TweenService:Create(
					img,
					TweenInfo.new(6.0, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1, false),
					{ Position = UDim2.fromOffset(-tilePx, -tilePx) }
				)
				activeTweens["L2_Texture"] = tw
				tw:Play()
			end
			return img
		end,

		SetEffect = function(self: SurfaceHandle, effectKind: string?, eOpts: EffectOpts?): Instance?
			self:RemoveLayer("L3_GlowEffect")
			if not effectKind or effectKind == "None" then
				return nil
			end
			local o = eOpts or {}
			if effectKind == "RadialGlow" then
				local props = AssetRegistry.GetImageProps("tex_radial_glow_soft")
				if not props.hasUploadedAsset then
					return nil
				end
				local glow = Instance.new("ImageLabel")
				glow.Name = "L3_GlowEffect"
				glow.Size = o.size or UDim2.fromScale(1.35, 1.35)
				glow.AnchorPoint = Vector2.new(0.5, 0.5)
				glow.Position = o.position or UDim2.fromScale(0.5, 0.45)
				glow.BackgroundTransparency = 1
				glow.Image = props.image
				glow.ImageColor3 = Theme.Color(o.colorHex or "#3D9BFF")
				glow.ImageTransparency = o.transparency or 0.68
				glow.ScaleType = Enum.ScaleType.Stretch
				glow.Active = false
				glow.ZIndex = zBase + 1
				glow.Parent = hostRef
				AssetRegistry.WatchImageLoad(glow, "tex_radial_glow_soft", function()
					if glow.Parent then glow.Visible = false end
				end)
				if o.animated and animIntensity == "Full" and TweenService then
					local baseT = glow.ImageTransparency
					local tw = TweenService:Create(
						glow,
						TweenInfo.new(2.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
						{ ImageTransparency = math.clamp(baseT + 0.14, 0, 0.96) }
					)
					activeTweens["L3_GlowEffect"] = tw
					tw:Play()
				end
				return glow
			elseif effectKind == "DiagonalSheen" then
				local sheen = Instance.new("Frame")
				sheen.Name = "L3_GlowEffect"
				sheen.Size = UDim2.fromScale(1, 1)
				sheen.BackgroundColor3 = Theme.Color(o.colorHex or "#FFFFFF")
				sheen.BackgroundTransparency = 0
				sheen.BorderSizePixel = 0
				sheen.Active = false
				sheen.ZIndex = zBase + 1
				sheen.Parent = hostRef
				local sg = Instance.new("UIGradient")
				sg.Rotation = 28
				local peak = o.transparency or 0.72
				sg.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 1.0),
					NumberSequenceKeypoint.new(0.36, 1.0),
					NumberSequenceKeypoint.new(0.50, peak),
					NumberSequenceKeypoint.new(0.64, 1.0),
					NumberSequenceKeypoint.new(1.0, 1.0),
				})
				sg.Offset = Vector2.new(-0.35, 0)
				sg.Parent = sheen
				if o.animated and animIntensity ~= "Off" and TweenService then
					sg.Offset = Vector2.new(-1.1, 0)
					local tw = TweenService:Create(
						sg,
						TweenInfo.new(3.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, false, 1.4),
						{ Offset = Vector2.new(1.1, 0) }
					)
					activeTweens["L3_GlowEffect"] = tw
					tw:Play()
				end
				return sheen
			end
			return nil
		end,

		SetUnderlayIcon = function(self: SurfaceHandle, assetId: string?, uOpts: UnderlayOpts?): ImageLabel?
			self:RemoveLayer("L5_UnderlayIcon")
			if not assetId or assetId == "" then
				return nil
			end
			local props = AssetRegistry.GetImageProps(assetId)
			if not props.hasUploadedAsset then
				return nil
			end
			local o = uOpts or {}
			local img = Instance.new("ImageLabel")
			img.Name = "L5_UnderlayIcon"
			img.Size = o.size or UDim2.fromOffset(64, 64)
			img.AnchorPoint = o.anchorPoint or Vector2.new(0.5, 0.5)
			img.Position = o.position or UDim2.fromScale(0.5, 0.5)
			img.Rotation = o.rotation or 0
			img.BackgroundTransparency = 1
			img.Image = props.image
			if o.colorHex then
				img.ImageColor3 = Theme.Color(o.colorHex)
			end
			img.ImageTransparency = o.transparency or 0.86
			img.ScaleType = Enum.ScaleType.Fit
			img.Active = false
			img.ZIndex = zBase + 3
			img.Parent = hostRef
			AssetRegistry.WatchImageLoad(img, assetId, function()
				if img.Parent then img.Visible = false end
			end)
			return img
		end,

		Destroy = function(_self: SurfaceHandle)
			for k in pairs(activeTweens) do
				stopTween(k)
			end
			if hostRef.Parent then hostRef:Destroy() end
		end,
	}

	return handle
end

return LayeredSurface
