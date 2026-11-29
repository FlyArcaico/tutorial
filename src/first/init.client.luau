-- Pantalla de carga de Slime Ascension (ReplicatedFirst: se ejecuta antes que el resto del juego).
-- Capas, de abajo a arriba:
--   1. Fondo animado (degradado azul/morado + rayos de luz): plan B si no hay imágenes
--   2. Pase de diapositivas con tus imágenes (zoom lento + fundido)
--   3. Capa de lectura (oscurece arriba y abajo) y viñeta
--   4. Partículas en tres profundidades (paralaje con el ratón)
--   5. Logo protagonista, barra de slime líquido con el slime saltando y panel de consejos
-- Ajustes e IDs de imágenes en LoadingConfig (justo al lado de este script).
local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Settings = require(script:WaitForChild("LoadingConfig"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

ReplicatedFirst:RemoveDefaultLoadingScreen()

local startTime = os.clock()

local Colors = {
	Dark = Color3.fromRGB(8, 12, 32),
	White = Color3.new(1, 1, 1),
	Text = Color3.fromRGB(228, 246, 255),
	Accent = Color3.fromRGB(90, 225, 255),
	Teal = Color3.fromRGB(12, 150, 172),
	Cyan = Color3.fromRGB(120, 245, 255),
	Gold = Color3.fromRGB(255, 214, 120),
}

local function create(className, props, parent)
	local instance = Instance.new(className)
	for key, value in props do
		instance[key] = value
	end
	instance.Parent = parent
	return instance
end

local function round(parent, radius)
	return create("UICorner", { CornerRadius = radius or UDim.new(0.5, 0) }, parent)
end

-- Acepta 123456789, "123456789" o "rbxassetid://123456789"
local function toContentId(id)
	if type(id) == "number" then
		return if id > 0 then "rbxassetid://" .. string.format("%d", id) else nil
	elseif type(id) == "string" then
		local trimmed = string.match(id, "^%s*(.-)%s*$") or ""
		if trimmed == "" or trimmed == "0" then
			return nil
		end
		if string.match(trimmed, "^%d+$") then
			return "rbxassetid://" .. trimmed
		end
		return trimmed
	end
	return nil
end

local function assetKey(contentId)
	return string.match(contentId, "(%d+)%s*$") or contentId
end

local function shuffled(list)
	local copy = table.clone(list)
	for i = #copy, 2, -1 do
		local j = math.random(1, i)
		copy[i], copy[j] = copy[j], copy[i]
	end
	return copy
end

local Art = {}
for name, id in Settings.Art or {} do
	Art[name] = toContentId(id) or ""
end

local function lerp(a, b, t)
	return a + (b - a) * t
end

--------------------------------------------------------------------------------
-- Chat oculto mientras se carga (se restaura al terminar)
--------------------------------------------------------------------------------

local chatRestore = {}
task.spawn(function()
	local ok, enabled = pcall(StarterGui.GetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Chat)
	if ok and enabled then
		for _ = 1, 20 do
			if pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Chat, false) then
				table.insert(chatRestore, function()
					pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Chat, true)
				end)
				break
			end
			task.wait(0.1)
		end
	end
	for _, name in { "ChatWindowConfiguration", "ChatInputBarConfiguration" } do
		local config = TextChatService:WaitForChild(name, 5)
		if config and config.Enabled then
			config.Enabled = false
			table.insert(chatRestore, function()
				config.Enabled = true
			end)
		end
	end
end)

--------------------------------------------------------------------------------
-- Interfaz base
--------------------------------------------------------------------------------

local gui = create("ScreenGui", {
	Name = "LoadingScreen",
	IgnoreGuiInset = true,
	ResetOnSpawn = false,
	DisplayOrder = 100, -- por encima de todos los menús
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
}, playerGui)

local root = create("Frame", {
	Name = "Root",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Colors.Dark,
	BorderSizePixel = 0,
	Active = true, -- no deja hacer clic en el menú que hay debajo
}, gui)

--------------------------------------------------------------------------------
-- 1. Fondo animado (plan B): degradado azul profundo / morado
--------------------------------------------------------------------------------

local procedural = create("Frame", {
	Name = "Procedural",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Colors.White,
	BorderSizePixel = 0,
	ZIndex = 1,
}, root)
local proceduralGradient = create("UIGradient", {
	Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(26, 46, 120)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(12, 16, 52)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(58, 26, 104)),
	}),
	Rotation = 60,
}, procedural)

-- Nebulosa con estrellas (Blender) que deriva muy despacio, y niebla que se desliza:
-- un bucle tranquilo encima del degradado
local nebula = create("ImageLabel", {
	Name = "Nebula",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(1.12, 1.12),
	BackgroundTransparency = 1,
	Image = Art.Nebula or "",
	ScaleType = Enum.ScaleType.Crop,
	ZIndex = 1,
}, procedural)
local fogLayers = {}
for index, props in { { y = 0.62, speed = 9, alpha = 0.86 }, { y = 0.8, speed = -6, alpha = 0.9 } } do
	fogLayers[index] = {
		Image = create("ImageLabel", {
			Name = "Fog" .. index,
			AnchorPoint = Vector2.new(0, 0.5),
			BackgroundTransparency = 1,
			Image = Art.Fog or "",
			ImageColor3 = Color3.fromRGB(150, 190, 255),
			ImageTransparency = props.alpha,
			ScaleType = Enum.ScaleType.Tile,
			ZIndex = 2,
		}, procedural),
		Y = props.y,
		Speed = props.speed,
	}
end

--------------------------------------------------------------------------------
-- 2. Pase de diapositivas
--------------------------------------------------------------------------------

local imageLayer = create("Frame", {
	Name = "Slideshow",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	ClipsDescendants = true,
	ZIndex = 2,
}, root)

local function makeSlide()
	return create("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1.1, 1.1),
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Crop,
		ImageTransparency = 1,
		ZIndex = 1,
	}, imageLayer)
end
local slides = { makeSlide(), makeSlide() }
local slideTweens = {}
local frontIndex = 2

-- Zoom lento y desplazamiento suave, sin que se vean nunca los bordes de la imagen
local function kenBurns(slide)
	local zoomIn = math.random() < 0.5
	local fromScale = if zoomIn then 1.05 else 1.16
	local toScale = if zoomIn then 1.16 else 1.05
	local function randomCenter(scale)
		local room = (scale - 1) / 2 * 0.85
		return UDim2.fromScale(0.5 + (math.random() * 2 - 1) * room, 0.5 + (math.random() * 2 - 1) * room)
	end
	if slideTweens[slide] then
		slideTweens[slide]:Cancel()
	end
	slide.Size = UDim2.fromScale(fromScale, fromScale)
	slide.Position = randomCenter(fromScale)
	local duration = Settings.SlideSeconds + Settings.FadeSeconds * 2
	local tween = TweenService:Create(
		slide,
		TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
		{ Size = UDim2.fromScale(toScale, toScale), Position = randomCenter(toScale) }
	)
	slideTweens[slide] = tween
	tween:Play()
end

local function showSlide(contentId)
	local oldSlide = slides[frontIndex]
	frontIndex = 3 - frontIndex
	local newSlide = slides[frontIndex]
	newSlide.Image = contentId
	newSlide.ZIndex = 2
	oldSlide.ZIndex = 1
	newSlide.ImageTransparency = 1
	kenBurns(newSlide)
	TweenService:Create(newSlide, TweenInfo.new(Settings.FadeSeconds, Enum.EasingStyle.Quad), {
		ImageTransparency = 0,
	}):Play()
	task.delay(Settings.FadeSeconds, function()
		if slides[frontIndex] == newSlide then
			oldSlide.ImageTransparency = 1
		end
	end)
end

--------------------------------------------------------------------------------
-- 3. Rayos de luz, capa de lectura y viñeta
--------------------------------------------------------------------------------

local rays = create("ImageLabel", {
	Name = "LightRays",
	AnchorPoint = Vector2.new(0.5, 0.12),
	Position = UDim2.fromScale(0.5, 0),
	Size = UDim2.fromScale(1.7, 1.7),
	SizeConstraint = Enum.SizeConstraint.RelativeXX,
	BackgroundTransparency = 1,
	Image = Art.LightRays,
	ImageColor3 = Color3.fromRGB(170, 220, 255),
	ImageTransparency = 0.55,
	ZIndex = 3,
}, root)

-- Oscurecido general (más fuerte si hay imágenes: ver ImageDarkness)
local tint = create("Frame", {
	Name = "Tint",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ZIndex = 3,
}, root)

-- Arriba y abajo más oscuro (logo y barra se leen bien), el centro deja ver la imagen
local readability = create("Frame", {
	Name = "Readability",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromRGB(2, 4, 14),
	BorderSizePixel = 0,
	ZIndex = 3,
}, root)
create("UIGradient", {
	Rotation = 90,
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.35, 0.88),
		NumberSequenceKeypoint.new(0.6, 0.78),
		NumberSequenceKeypoint.new(0.8, 0.4),
		NumberSequenceKeypoint.new(1, 0.2),
	}),
}, readability)

create("ImageLabel", {
	Name = "Vignette",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Image = Art.Vignette,
	ImageTransparency = 0.1,
	ZIndex = 3,
}, root)

--------------------------------------------------------------------------------
-- 4. Partículas con paralaje (lejos pequeñas y lentas, cerca grandes y desenfocadas)
--------------------------------------------------------------------------------

local particleLayer = create("Frame", {
	Name = "Particles",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	ZIndex = 4,
}, root)

local particleColors = { Colors.Accent, Colors.Accent, Color3.fromRGB(200, 240, 255), Colors.Gold }
local DEPTHS = {
	{ count = 18, size = { 4, 8 }, speed = 0.012, alpha = { 0.25, 0.55 }, parallax = 5 },
	{ count = 16, size = { 9, 18 }, speed = 0.024, alpha = { 0.35, 0.65 }, parallax = 12 },
	{ count = 8, size = { 26, 54 }, speed = 0.045, alpha = { 0.72, 0.86 }, parallax = 26 },
}
local particles = {}
for depthIndex, depth in DEPTHS do
	local holder = create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = depthIndex,
	}, particleLayer)
	for _ = 1, depth.count do
		local size = math.random(depth.size[1], depth.size[2])
		local frame = create("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(size, size),
			BackgroundTransparency = 1,
			Image = Art.SoftGlow,
			ImageColor3 = particleColors[math.random(1, #particleColors)],
		}, holder)
		table.insert(particles, {
			Frame = frame,
			Holder = holder,
			Depth = depth,
			X = math.random(),
			Y = math.random(),
			Speed = depth.speed * (0.7 + math.random() * 0.6),
			Sway = 0.004 + math.random() * 0.01,
			Phase = math.random() * math.pi * 2,
			Alpha = lerp(depth.alpha[1], depth.alpha[2], math.random()),
		})
	end
end

--------------------------------------------------------------------------------
-- 5a. Logo
--------------------------------------------------------------------------------

local content = create("Frame", {
	Name = "Content",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	ZIndex = 5,
}, root)

-- Título de texto: oculto; solo aparece si el logo no llega a cargar (plan B)
local title = create("TextLabel", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.new(0.9, 0, 0, 96),
	BackgroundTransparency = 1,
	Font = Enum.Font.Fantasy,
	Text = Settings.Title,
	TextScaled = true,
	TextColor3 = Colors.White,
	Visible = false,
}, content)
create("UITextSizeConstraint", { MaxTextSize = 86 }, title)
create("UIStroke", { Color = Color3.fromRGB(20, 80, 150), Thickness = 3 }, title)
create("UIGradient", {
	Rotation = 90,
	Color = ColorSequence.new(Color3.fromRGB(225, 250, 255), Colors.Accent),
}, title)

local logoHolder = create("Frame", {
	Name = "LogoHolder",
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundTransparency = 1,
}, content)
local logo = create("ImageLabel", {
	Name = "Logo",
	AnchorPoint = Vector2.new(0.5, 1), -- se aplasta desde abajo, como una gota que cae
	Position = UDim2.fromScale(0.5, 1),
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Image = toContentId(Settings.LogoImageId) or "",
	ImageTransparency = 1,
	Visible = false,
}, logoHolder)
local logoShine = create("ImageLabel", {
	Name = "Shine",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Image = toContentId(Settings.LogoShineImageId) or "",
	ImageTransparency = 0.35,
}, logo)
local shineGradient = create("UIGradient", {
	Rotation = 25,
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.42, 1),
		NumberSequenceKeypoint.new(0.5, 0.25),
		NumberSequenceKeypoint.new(0.58, 1),
		NumberSequenceKeypoint.new(1, 1),
	}),
	Offset = Vector2.new(-1, 0),
}, logoShine)

local logoShownAt = nil -- momento en que el logo empieza a caer
local LOGO_FLOAT = 0.012 -- cuánto sube y baja al flotar (fracción del tamaño)

--------------------------------------------------------------------------------
-- 5b. Barra de slime líquido
--------------------------------------------------------------------------------

-- Medidas de Bar_Frame.png (1024x128): cuerpo y 30..98, canal x 66..958 / y 42..86,
-- remates con gema hasta x≈92. Todo se escala con k = alto en pantalla / 128.
local FRAME = { BodyTop = 30, BodyBottom = 98, ChannelX = 66, ChannelTop = 42, ChannelBottom = 86, CapEdge = 88 }

local bar = create("Frame", {
	Name = "Bar",
	BackgroundTransparency = 1,
	ZIndex = 6,
}, content)

local channel = create("Frame", {
	Name = "Channel",
	BackgroundColor3 = Color3.fromRGB(4, 10, 24),
	BackgroundTransparency = 0.1,
	BorderSizePixel = 0,
	ZIndex = 2,
}, bar)
round(channel)

-- CanvasGroup para recortar el líquido con las esquinas redondeadas del canal
local liquidClip = create("CanvasGroup", {
	Name = "LiquidClip",
	BackgroundTransparency = 1,
	ZIndex = 3,
}, bar)
round(liquidClip)

local fill = create("Frame", {
	Name = "Fill",
	BackgroundTransparency = 1,
	ClipsDescendants = true,
}, liquidClip)

local function liquidGradient(parent)
	return create("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Colors.Teal),
			ColorSequenceKeypoint.new(0.6, Color3.fromRGB(40, 210, 240)),
			ColorSequenceKeypoint.new(1, Colors.Cyan),
		}),
	}, parent)
end

local liquidBody = create("ImageLabel", {
	Name = "Body",
	BackgroundTransparency = 1,
	Image = Art.BarLiquid,
	ScaleType = Enum.ScaleType.Tile,
	ZIndex = 1,
}, fill)
liquidGradient(liquidBody)

local liquidWave = create("ImageLabel", {
	Name = "Wave",
	BackgroundTransparency = 1,
	Image = Art.BarWave,
	ScaleType = Enum.ScaleType.Tile,
	ZIndex = 2,
}, fill)
liquidGradient(liquidWave)

local fillShine = create("Frame", {
	Name = "Shine",
	BackgroundColor3 = Colors.White,
	BorderSizePixel = 0,
	ZIndex = 4,
}, fill)
create("UIGradient", {
	Rotation = 0,
	Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	}),
}, fillShine)

-- Menisco brillante en la punta del líquido
local fillHead = create("Frame", {
	Name = "Head",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.fromScale(1, 0),
	Size = UDim2.new(0, 6, 1, 0),
	BackgroundColor3 = Color3.fromRGB(210, 255, 255),
	BorderSizePixel = 0,
	ZIndex = 5,
}, fill)
create("UIGradient", {
	Transparency = NumberSequence.new(1, 0.2),
}, fillHead)

local bubbleLayer = create("Frame", {
	Name = "Bubbles",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	ZIndex = 3,
}, fill)

local headGlow = create("ImageLabel", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundTransparency = 1,
	Image = Art.SoftGlow,
	ImageColor3 = Colors.Cyan,
	ImageTransparency = 0.45,
	ZIndex = 4,
}, bar)

-- Marco en tres trozos de Bar_Frame.png (remate izquierdo, centro que se estira, remate derecho)
local FRAME_CAP = 100 -- ancho del remate en la imagen
local framePieces = {}
for index, rect in { { 0, FRAME_CAP }, { FRAME_CAP, 1024 - 2 * FRAME_CAP }, { 1024 - FRAME_CAP, FRAME_CAP } } do
	framePieces[index] = create("ImageLabel", {
		Name = "Frame" .. index,
		BackgroundTransparency = 1,
		Image = Art.BarFrame,
		ImageRectOffset = Vector2.new(rect[1], 0),
		ImageRectSize = Vector2.new(rect[2], 128),
		ScaleType = Enum.ScaleType.Stretch,
		ZIndex = 5,
	}, bar)
end

-- Tipografías: serif con aire de fantasía para títulos y estados, redonda y legible
-- para los consejos
local FONT_SERIF = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local FONT_TEXT = Font.new("rbxasset://fonts/families/Nunito.json", Enum.FontWeight.Bold)

-- Texto de la fase ("Preparing your ascension") con puntos animados y un brillo suave
local statusBase = "Awakening in another world"
local statusDots = true -- puntos animados al final (se apagan en "Ready!")
local statusLabel = create("TextLabel", {
	BackgroundTransparency = 1,
	FontFace = FONT_SERIF,
	Text = statusBase,
	TextScaled = true,
	TextColor3 = Color3.fromRGB(232, 246, 255),
	TextXAlignment = Enum.TextXAlignment.Left,
	ZIndex = 6,
}, content)
create("UIStroke", { Color = Color3.fromRGB(40, 150, 255), Thickness = 2.2, Transparency = 0.55 }, statusLabel)
local percentLabel = create("TextLabel", {
	AnchorPoint = Vector2.new(1, 0),
	BackgroundTransparency = 1,
	FontFace = FONT_SERIF,
	Text = "0%",
	TextScaled = true,
	TextColor3 = Color3.new(1, 1, 1),
	TextXAlignment = Enum.TextXAlignment.Right,
	ZIndex = 6,
}, content)
create("UIStroke", { Color = Color3.fromRGB(60, 30, 5), Thickness = 2, Transparency = 0.2 }, percentLabel)
create("UIGradient", {
	Rotation = 90,
	Color = ColorSequence.new(Color3.fromRGB(255, 240, 190), Color3.fromRGB(240, 175, 70)),
}, percentLabel)

--------------------------------------------------------------------------------
-- 5d. Panel de consejos
--------------------------------------------------------------------------------

local tipPanel = create("ImageLabel", {
	Name = "TipPanel",
	AnchorPoint = Vector2.new(0.5, 1),
	BackgroundTransparency = 1,
	Image = Art.TipFrame,
	ScaleType = Enum.ScaleType.Slice,
	SliceCenter = Rect.new(64, 64, 192, 192),
	ZIndex = 6,
	Visible = #Settings.Tips > 0,
}, content)
-- Cabecera "TIP": placa de oro renderizada en Blender (Tip_Header.png), montada sobre el
-- borde de arriba del panel. Si no carga, texto serif dorado como plan B.
local tipHeader = create("ImageLabel", {
	Name = "TipHeader",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0),
	BackgroundTransparency = 1,
	Image = Art.TipHeader or "",
	ScaleType = Enum.ScaleType.Fit,
	ZIndex = 4,
}, tipPanel)
local tipHeaderText = create("TextLabel", {
	Size = UDim2.fromScale(1, 0.55),
	Position = UDim2.fromScale(0, 0.22),
	BackgroundTransparency = 1,
	FontFace = FONT_SERIF,
	Text = "TIP",
	TextScaled = true,
	TextColor3 = Colors.Gold,
	Visible = (Art.TipHeader or "") == "",
}, tipHeader)
create("UIStroke", { Color = Color3.fromRGB(40, 20, 5), Thickness = 2 }, tipHeaderText)

-- Texto del consejo: grande, claro, con sombra suave y palabras clave en color (RichText).
-- La sombra es una copia oscura desplazada 2 px.
local function tipText(name, color, zindex)
	local label = create("TextLabel", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		FontFace = FONT_TEXT,
		Text = "",
		RichText = true,
		TextScaled = true,
		TextWrapped = true,
		TextColor3 = color,
		ZIndex = zindex,
	}, tipPanel)
	create("UITextSizeConstraint", { MaxTextSize = 25, MinTextSize = 12 }, label)
	return label
end
local tipShadow = tipText("TipShadow", Color3.new(0, 0, 0), 2)
tipShadow.TextTransparency = 0.45
local tipLabel = tipText("TipText", Color3.fromRGB(240, 248, 255), 3)

--------------------------------------------------------------------------------
-- Colocación (se recalcula al cambiar el tamaño de la pantalla)
--------------------------------------------------------------------------------

local L = {} -- medidas en píxeles que usa la animación

local function layout()
	local W, H = root.AbsoluteSize.X, root.AbsoluteSize.Y
	if W < 10 or H < 10 then
		return
	end
	local short = H < 480
	L.W, L.H, L.Short = W, H, short

	-- abajo del todo: panel de consejos
	local margin = math.max(10, H * 0.04)
	local tipH = math.clamp(H * 0.13, 62, 108)
	local tipW = math.clamp(W * 0.6, math.min(W - 24, 380), 860)
	tipPanel.Size = UDim2.fromOffset(tipW, tipH)
	tipPanel.Position = UDim2.fromOffset(W / 2, H - margin)
	tipPanel.SliceScale = math.clamp(tipH / 190, 0.3, 0.5)
	local glassInset = 30 * tipPanel.SliceScale -- el cristal empieza a 30 px del borde de la imagen
	local pad = glassInset + 10
	-- placa "TIP" a caballo sobre el borde de arriba
	local headerH = math.clamp(tipH * 0.62, 40, 64)
	tipHeader.Size = UDim2.fromOffset(headerH * 640 / 150, headerH)
	tipHeader.Position = UDim2.new(0.5, 0, 0, glassInset + 1)
	-- el texto ocupa todo el ancho del cristal, centrado en horizontal y en vertical
	local innerTop = glassInset + headerH * 0.3
	local innerH = tipH - innerTop - glassInset
	local textLeft = pad
	local textW = tipW - pad * 2
	L.TipTextX, L.TipTextY = textLeft + textW / 2, innerTop + innerH / 2
	for i, label in { tipShadow, tipLabel } do
		local shift = if i == 1 then 2 else 0
		label.Size = UDim2.fromOffset(textW, innerH)
		label.Position = UDim2.fromOffset(L.TipTextX + shift, L.TipTextY + shift)
	end

	-- barra encima del panel
	local gap = math.clamp(H * 0.022, 6, 18)
	local statusH = math.clamp(H * 0.034, 15, 24)
	local statusTop = H - margin - tipH - gap - statusH
	local barH = math.clamp(H * 0.075, 34, 76) -- más fina: la barra es secundaria
	local k = barH / 128
	local barW = math.min(W * (if W < 900 then 0.74 else 0.62), 1000)
	local frameTop = statusTop - 3 - FRAME.BodyBottom * k
	bar.Size = UDim2.fromOffset(barW, barH)
	bar.Position = UDim2.fromOffset((W - barW) / 2, frameTop)
	local capW = FRAME_CAP * k
	framePieces[1].Position = UDim2.fromOffset(0, 0)
	framePieces[1].Size = UDim2.fromOffset(capW, barH)
	framePieces[2].Position = UDim2.fromOffset(capW, 0)
	framePieces[2].Size = UDim2.fromOffset(barW - 2 * capW, barH)
	framePieces[3].Position = UDim2.fromOffset(barW - capW, 0)
	framePieces[3].Size = UDim2.fromOffset(capW, barH)

	local chX0 = FRAME.ChannelX * k
	local chY0 = FRAME.ChannelTop * k
	local chW = barW - 2 * chX0
	local chH = (FRAME.ChannelBottom - FRAME.ChannelTop) * k
	for _, frame in { channel, liquidClip } do
		frame.Position = UDim2.fromOffset(chX0, chY0)
		frame.Size = UDim2.fromOffset(chW, chH)
	end
	L.K, L.BarW, L.ChX0, L.ChH = k, barW, chX0, chH
	L.TrackX0 = FRAME.CapEdge * k -- el líquido asoma por aquí
	L.TrackW = barW - 2 * FRAME.CapEdge * k
	L.SurfaceY = FRAME.BodyTop * k -- borde de arriba de la barra (donde aterriza el slime)
	fill.Size = UDim2.fromScale(0, 1)

	-- líquido: cuerpo abajo y superficie ondulada arriba
	local bodyTop = chH * 0.22
	liquidBody.Position = UDim2.fromOffset(0, bodyTop)
	liquidBody.TileSize = UDim2.fromOffset((chH - bodyTop) * 4, chH - bodyTop)
	local waveH = chH * 0.42
	L.WaveTile = waveH * 4
	L.WaveY = bodyTop - waveH * 0.56
	liquidWave.TileSize = UDim2.fromOffset(L.WaveTile, waveH)
	L.LiquidTile = (chH - bodyTop) * 4
	L.WaveH, L.BodyTop = waveH, bodyTop
	fillShine.Size = UDim2.fromOffset(chH * 3, chH)
	headGlow.Size = UDim2.fromOffset(chH * 3.2, chH * 3.2)

	statusLabel.Size = UDim2.fromOffset(barW * 0.7, statusH)
	statusLabel.Position = UDim2.fromOffset((W - barW) / 2 + L.TrackX0, statusTop)
	percentLabel.Size = UDim2.fromOffset(barW * 0.25, statusH * 1.15)
	percentLabel.Position = UDim2.fromOffset((W + barW) / 2 - L.TrackX0, statusTop - statusH * 0.08)

	-- el slime de la barra ya no se usa (el protagonista flota junto al logo)
	L.SlimeH = math.clamp(barH * 0.95, 34, 84)
	L.HopH = L.SlimeH * 0.42

	-- logo: protagonista, grande y más cerca del centro. Ocupa el hueco entre el borde de
	-- arriba y la barra (contando con lo que flota) y baja hacia el 42 % de la altura.
	local top = math.max(16, H * 0.05)
	local bottom = frameTop + L.SurfaceY - math.max(14, H * 0.025)
	local size = math.max(60, math.min(W * 0.55, (bottom - top) / (1 + 2 * LOGO_FLOAT)))
	local cy = math.clamp(H * 0.42, top + size / 2, bottom - size / 2)
	logoHolder.Size = UDim2.fromOffset(size, size)
	logoHolder.Position = UDim2.fromOffset(W / 2, cy)
	L.LogoSize, L.LogoY = size, cy
	title.Position = UDim2.fromOffset(W / 2, cy)
end

layout()

-- Detalles de juego grande: versión abajo a la derecha y copyright abajo a la izquierda
local function cornerText(text, anchorX, xScale, xOffset)
	local label = create("TextLabel", {
		AnchorPoint = Vector2.new(anchorX, 1),
		Position = UDim2.new(xScale, xOffset, 1, -10),
		Size = UDim2.fromOffset(260, 16),
		BackgroundTransparency = 1,
		FontFace = FONT_SERIF,
		Text = text,
		TextSize = 13,
		TextColor3 = Color3.fromRGB(170, 190, 225),
		TextTransparency = 0.25,
		TextXAlignment = if anchorX == 0 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right,
		ZIndex = 7,
	}, content)
	create("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1, Transparency = 0.5 }, label)
	return label
end
cornerText(Settings.Copyright or "© Slime Ascension", 0, 0, 16)
cornerText(Settings.Version or "v0.1 Alpha", 1, 1, -16)

-- Entrada cinematográfica: todo empieza en negro y se aclara despacio
local curtain = create("Frame", {
	Name = "Curtain",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BorderSizePixel = 0,
	ZIndex = 50,
}, root)
TweenService:Create(curtain, TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), {
	BackgroundTransparency = 1,
}):Play()
task.delay(1.7, function()
	curtain:Destroy()
end)
root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)

--------------------------------------------------------------------------------
-- Animaciones
--------------------------------------------------------------------------------

-- Logo: cae como una gota, rebota gelatinoso, luego flota y le pasa un destello
local function updateLogo(now)
	if not logoShownAt or not L.LogoSize then
		return
	end
	local t = now - logoShownAt
	local size = L.LogoSize
	local y, sx, sy, rot = 0, 1, 1, 0
	local FALL, SETTLE = 0.5, 0.9
	if t < FALL then
		local u = t / FALL
		y = -(L.LogoY + size) * (1 - u * u)
		sx, sy = 0.93, 1.08
		logo.ImageTransparency = math.max(0, 1 - u * 3)
	elseif t < FALL + SETTLE then
		local u = (t - FALL) / SETTLE
		local wobble = math.exp(-4.5 * u) * math.cos(u * math.pi * 5)
		sy, sx = 1 - 0.17 * wobble, 1 + 0.13 * wobble
		logo.ImageTransparency = 0
	else
		local f = t - FALL - SETTLE
		y = math.sin(f * 1.3) * size * LOGO_FLOAT
		rot = math.sin(f * 0.8) * 0.8
		-- destello cada 4.5 s
		local s = (f % 4.5) / 1.1
		shineGradient.Offset = Vector2.new(if s < 1 then lerp(-1, 1, s) else -1, 0)
	end
	logo.Size = UDim2.fromScale(sx, sy)
	logo.Position = UDim2.new(0.5, 0, 1, y)
	logo.Rotation = rot
end

-- Estado del salto final (lo usa el slime protagonista, ver updateHero)
local finalJumpStart = nil
local finalJumpDone = false
local burstDone = false
-- Burbujas que suben dentro del líquido
local bubbles = {}
local nextBubble = 0
local function updateBubbles(now, dt, fillWidth)
	if fillWidth > 24 and now > nextBubble and #bubbles < 16 then
		nextBubble = now + 0.09 + math.random() * 0.12
		local r = L.ChH * (0.08 + math.random() * 0.1)
		local bubble = create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(r * 2, r * 2),
			BackgroundColor3 = Colors.White,
			BackgroundTransparency = 0.8,
			BorderSizePixel = 0,
		}, bubbleLayer)
		round(bubble)
		create("UIStroke", { Color = Colors.White, Thickness = 1, Transparency = 0.35 }, bubble)
		table.insert(bubbles, {
			Frame = bubble,
			X = math.random() * (fillWidth - 10) + 4,
			Y = L.ChH + r,
			Speed = L.ChH * (0.8 + math.random() * 0.9),
			Phase = math.random() * 6,
		})
	end
	for i = #bubbles, 1, -1 do
		local b = bubbles[i]
		b.Y -= b.Speed * dt
		local top = L.BodyTop + 1
		if b.Y < top then
			b.Frame:Destroy()
			table.remove(bubbles, i)
		else
			b.Frame.Position = UDim2.fromOffset(b.X + math.sin(now * 5 + b.Phase) * 1.5, b.Y)
			b.Frame.BackgroundTransparency = 0.8 + 0.15 * (1 - (b.Y - top) / (L.ChH - top))
		end
	end
end

--------------------------------------------------------------------------------
-- Slime protagonista (diseño original de Slime Ascension, sin boca): flota junto al
-- anillo del logo, abajo a la derecha, por delante del borde pero nunca encima del
-- título. Se deforma como gelatina; su cara es SIEMPRE la misma (ojos cerrados de
-- felicidad y mejillas sonrosadas): no parpadea ni cambia de expresión.
--------------------------------------------------------------------------------

local HERO_ASPECT = Settings.HeroImageAspect or 1.3
local hero = create("Frame", {
	Name = "HeroSlime",
	AnchorPoint = Vector2.new(0.5, 0.5),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 8, -- por delante del logo
}, content)
local heroImage = create("ImageLabel", {
	Name = "Happy",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.fromScale(0.5, 1),
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Image = toContentId(Settings.HeroHappyImageId) or "",
	ScaleType = Enum.ScaleType.Stretch,
}, hero)
local heroShownAt = nil

local function heroSparkles(center, size)
	local flash = create("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(center.X, center.Y),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Image = Art.SoftGlow,
		ImageColor3 = Color3.fromRGB(200, 250, 255),
		ImageTransparency = 0.2,
		ZIndex = 9,
	}, content)
	TweenService:Create(flash, TweenInfo.new(0.7, Enum.EasingStyle.Quad), {
		Size = UDim2.fromOffset(size * 3.5, size * 3.5),
		ImageTransparency = 1,
	}):Play()
	for i = 1, 12 do
		local angle = (i / 12) * math.pi * 2 + math.random() * 0.3
		local s = size * (0.25 + math.random() * 0.25)
		local spark = create("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(center.X, center.Y),
			Size = UDim2.fromOffset(s, s),
			BackgroundTransparency = 1,
			Image = Art.Sparkle,
			ImageColor3 = if i % 3 == 0 then Colors.Gold else Colors.Accent,
			ZIndex = 9,
		}, content)
		local dist = size * (1.1 + math.random() * 0.7)
		TweenService:Create(spark, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.fromOffset(center.X + math.cos(angle) * dist, center.Y + math.sin(angle) * dist),
			Size = UDim2.fromOffset(s * 0.3, s * 0.3),
			ImageTransparency = 1,
			Rotation = 90,
		}):Play()
	end
end

local function updateHero(now)
	if not heroShownAt or not L.LogoSize then
		return
	end
	local size = L.LogoSize
	local h = size * 0.2
	local w = h * HERO_ASPECT
	local t = now - heroShownAt

	-- punto sobre el anillo del logo, abajo a la derecha (45°..65° bajo la horizontal):
	-- ahí queda siempre por debajo de "ASCENSION"
	local angle = math.rad(55 + 10 * math.sin(t * 0.22))
	local radius = size * 0.47
	local x = L.W / 2 + math.cos(angle) * radius
	local y = L.LogoY + math.sin(angle) * radius + math.sin(t * 1.5) * size * 0.012

	-- gelatina: respira (estira/aplasta) sin parar, y cada 4 s da un botecito
	local wobble = math.sin(t * 3.1) * 0.035
	local sx, sy = 1 + wobble, 1 - wobble
	local hop = (t % 4) / 4
	if hop > 0.82 then
		local k = (hop - 0.82) / 0.18
		y -= math.sin(k * math.pi) * h * 0.18
		local squash = math.sin(k * math.pi * 2) * 0.07
		sx, sy = sx + squash, sy - squash
	end

	-- entrada: aparece con un "plop" elástico y cara feliz
	local pop = 1
	if t < 0.8 then
		local k = t / 0.8
		pop = 1 - math.exp(-6 * k) * math.cos(k * math.pi * 3.2)
	end

	-- salto final con destellos cuando la carga llega al 100 %
	if finalJumpStart then
		local e = now - finalJumpStart
		local JUMP = 0.9
		if e < JUMP then
			local k = e / JUMP
			y -= math.sin(k * math.pi) * h * 0.9
			local stretch = 0.15 * math.abs(math.cos(k * math.pi))
			sx, sy = sx - stretch * 0.5, sy + stretch
			if k > 0.45 and not burstDone then
				burstDone = true
				heroSparkles(Vector2.new(x, y - h * 0.5), h)
			end
		elseif e < JUMP + 0.4 then
			local k = (e - JUMP) / 0.4
			local squash = math.sin(k * math.pi) * 0.18
			sx, sy = sx + squash, sy - squash
		else
			finalJumpDone = true
		end
	end

	hero.Position = UDim2.fromOffset(x, y)
	hero.Size = UDim2.fromOffset(w * sx * pop, h * sy * pop)
	hero.Rotation = math.sin(t * 0.9) * 3
end

-- Solo en PC: se decide por los dispositivos de entrada, no por el tamaño de pantalla
-- (una ventana de PC pequeña sigue siendo PC). Móviles y tablets son táctiles sin ratón;
-- las consolas usan la interfaz de "10 pies". Un portátil táctil con ratón cuenta como PC.
local function isDesktop()
	if GuiService:IsTenFootInterface() then
		return false
	end
	if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
		return false
	end
	return UserInputService.KeyboardEnabled and UserInputService.MouseEnabled
end

-- Aparece cuando el logo ya ha caído y está quieto (solo en PC)
task.spawn(function()
	if not isDesktop() then
		return -- en móvil/tablet/consola no se muestra ni se descarga
	end
	local loaded = false
	pcall(function()
		ContentProvider:PreloadAsync({ heroImage }, function(_, status)
			loaded = status == Enum.AssetFetchStatus.Success
		end)
	end)
	if not loaded then
		return -- sin la imagen no se muestra (la barra y los consejos siguen igual)
	end
	while not logoShownAt or os.clock() - logoShownAt < 1.3 do
		task.wait(0.05)
	end
	hero.Visible = true
	heroShownAt = os.clock()
end)

local imagesShowing = false -- true cuando el paisaje pintado está a la vista
local targetProgress = 0
local shownProgress = 0

local frameConnection = RunService.RenderStepped:Connect(function(dt)
	local now = os.clock()
	if not L.W then
		return
	end

	-- fondo
	proceduralGradient.Rotation = 60 + math.sin(now * 0.12) * 25
	proceduralGradient.Offset = Vector2.new(math.sin(now * 0.07) * 0.15, math.cos(now * 0.09) * 0.1)
	-- nebulosa: deriva lenta en bucle (sin bordes: es un 12 % más grande que la pantalla)
	nebula.Position = UDim2.fromScale(0.5 + math.sin(now * 0.05) * 0.025, 0.5 + math.cos(now * 0.04) * 0.02)
	nebula.Rotation = math.sin(now * 0.03) * 1.2
	-- niebla: dos capas que se deslizan en sentidos contrarios
	local fogScale = L.H / 576 * 1.4
	local tileW, tileH = 512 * fogScale, 256 * fogScale
	for _, fog in fogLayers do
		local offset = (now * fog.Speed * fogScale) % tileW
		fog.Image.TileSize = UDim2.fromOffset(tileW, tileH)
		fog.Image.Size = UDim2.fromOffset(L.W + tileW * 2, tileH)
		fog.Image.Position = UDim2.new(0, -tileW + offset, fog.Y, 0)
	end
	rays.Rotation = math.sin(now * 0.15) * 7
	if not imagesShowing then
		rays.ImageTransparency = 0.62 + 0.08 * math.sin(now * 0.6)
	end

	-- partículas con paralaje
	local mouse = UserInputService:GetMouseLocation()
	local mx = math.clamp(mouse.X / L.W - 0.5, -0.5, 0.5)
	local my = math.clamp(mouse.Y / L.H - 0.5, -0.5, 0.5)
	for _, p in particles do
		p.Y -= p.Speed * dt
		if p.Y < -0.08 then
			p.Y = 1.08
			p.X = math.random()
		end
		local sway = math.sin(now * 0.7 + p.Phase) * p.Sway
		p.Frame.Position = UDim2.new(p.X + sway, -mx * p.Depth.parallax, p.Y, -my * p.Depth.parallax)
		local twinkle = 0.5 + 0.5 * math.sin(now * 1.8 + p.Phase * 3)
		p.Frame.ImageTransparency = math.min(0.97, p.Alpha + twinkle * 0.2 + (if imagesShowing then 0.3 else 0))
	end

	-- logo
	updateLogo(now)

	-- barra: avanza suave y constante, sin saltos. Nunca va por delante de la carga real
	-- ni de una curva suavizada de MinimumSeconds (así dura al menos ese tiempo).
	local timeK = math.clamp((now - startTime) / Settings.MinimumSeconds, 0, 1)
	local timeCap = timeK * timeK * (3 - 2 * timeK)
	local goal = math.min(targetProgress, timeCap)
	local step = (goal - shownProgress) * math.min(1, dt * 2.5)
	shownProgress += math.clamp(step, 0, dt * 0.22) -- como mucho un 22 % por segundo
	if goal >= 1 and shownProgress > 0.996 then
		shownProgress = 1
	end
	local fillWidth = (L.TrackX0 - L.ChX0) + shownProgress * L.TrackW
	fill.Size = UDim2.new(0, fillWidth, 1, 0)
	liquidBody.Size = UDim2.new(0, fillWidth + L.LiquidTile, 1, -L.BodyTop)
	liquidBody.Position = UDim2.fromOffset(-((now * L.ChH * 0.6) % L.LiquidTile), L.BodyTop)
	liquidWave.Size = UDim2.fromOffset(fillWidth + L.WaveTile, L.WaveH)
	liquidWave.Position = UDim2.fromOffset(-((now * L.ChH * 1.6) % L.WaveTile), L.WaveY + math.sin(now * 3) * 1)
	local shineT = (now % 2.6) / 2.6
	fillShine.Position = UDim2.fromOffset(lerp(-L.ChH * 3, fillWidth + L.ChH, shineT), 0)
	local headX = L.TrackX0 + shownProgress * L.TrackW
	headGlow.Position = UDim2.fromOffset(headX, L.SurfaceY + (L.ChH * 0.5))
	headGlow.ImageTransparency = 0.5 + 0.12 * math.sin(now * 4)
	percentLabel.Text = math.floor(shownProgress * 100) .. "%"
	if statusDots then
		statusLabel.Text = statusBase .. string.rep(".", math.floor(now * 2.5) % 4)
	end
	updateBubbles(now, dt, fillWidth)

	updateHero(now)
end)

--------------------------------------------------------------------------------
-- Consejos rotando (se desvanecen y se deslizan)
--------------------------------------------------------------------------------

local running = true

task.spawn(function()
	if #Settings.Tips == 0 then
		return
	end
	-- Marcas de color en los consejos: {c}habilidad{/c} cian, {g}objeto/premio{/g} oro,
	-- {r}peligro{/r} rojo
	local TAGS = { c = "#6FEAFF", g = "#FFD36E", r = "#FF7A6E" }
	local function richTip(text)
		text = string.gsub(text, "&", "&amp;")
		text = string.gsub(text, "<", "&lt;")
		text = string.gsub(text, "{(%a)}", function(tag)
			return if TAGS[tag] then '<font color="' .. TAGS[tag] .. '">' else ""
		end)
		return (string.gsub(text, "{/%a}", "</font>"))
	end

	local labels = { tipShadow, tipLabel }
	local function place(offset, transparency)
		for i, label in labels do
			local shift = if i == 1 then 2 else 0
			label.Position = UDim2.fromOffset((L.TipTextX or 0) + shift, (L.TipTextY or 0) + shift + offset)
			label.TextTransparency = if i == 1 then 0.45 + 0.55 * transparency else transparency
		end
	end

	local bag = {}
	local last = nil
	while running do
		if #bag == 0 then
			bag = shuffled(Settings.Tips)
			if #bag > 1 and bag[#bag] == last then
				bag[1], bag[#bag] = bag[#bag], bag[1]
			end
		end
		local tip = table.remove(bag)
		last = tip
		-- salida: sube un poco y se desvanece
		if tipLabel.Text ~= "" then
			local t0 = os.clock()
			while os.clock() - t0 < 0.3 do
				local k = (os.clock() - t0) / 0.3
				place(-6 * k, k)
				task.wait()
			end
		end
		-- entrada: aparece letra a letra (efecto máquina de escribir) mientras sube a su sitio
		local text = richTip(tip)
		for _, label in labels do
			label.Text = text
			label.MaxVisibleGraphemes = 0
		end
		local graphemes = utf8.len(tipLabel.ContentText) or #tipLabel.ContentText
		local typeTime = math.clamp(graphemes * 0.018, 0.5, 1.2)
		local t0 = os.clock()
		while os.clock() - t0 < typeTime do
			local k = (os.clock() - t0) / typeTime
			local eased = 1 - (1 - k) ^ 2
			for _, label in labels do
				label.MaxVisibleGraphemes = math.ceil(graphemes * eased)
			end
			place(6 * (1 - eased), 0)
			task.wait()
		end
		for _, label in labels do
			label.MaxVisibleGraphemes = -1
		end
		place(0, 0)
		task.wait(Settings.TipSeconds)
	end
end)

--------------------------------------------------------------------------------
-- Carga de las imágenes propias (lo primero de todo)
--------------------------------------------------------------------------------

local backgroundIds = {}
for _, id in Settings.BackgroundImageIds or {} do
	local contentId = toContentId(id)
	if contentId and not table.find(backgroundIds, contentId) then
		table.insert(backgroundIds, contentId)
	end
end

local readyImages = {}
local imagesFinished = false

local function warnBadImage(contentId)
	warn(
		"[Pantalla de carga] No se pudo cargar la imagen "
			.. contentId
			.. ". Revisa que sea el ID de la IMAGEN (no del Decal) y que esté aprobada."
	)
end

-- Precarga con instancias: una imagen 100 % transparente no se descarga sola
local function preloadImage(contentId)
	local probe = create("ImageLabel", { Image = contentId, ImageTransparency = 1 })
	local success = false
	pcall(function()
		ContentProvider:PreloadAsync({ probe }, function(_, status)
			success = status == Enum.AssetFetchStatus.Success
		end)
	end)
	probe:Destroy()
	return success
end

-- Logo (en paralelo; el título de texto se ve mientras tanto)
task.spawn(function()
	local logoId = toContentId(Settings.LogoImageId)
	if not logoId or not preloadImage(logoId) then
		if logoId then
			warnBadImage(logoId)
		end
		title.Visible = true -- solo si el logo no carga
		return
	end
	local shineId = toContentId(Settings.LogoShineImageId)
	if shineId then
		task.spawn(preloadImage, shineId)
	end
	logo.Visible = true
	logoShownAt = os.clock()
end)

-- Piezas de la interfaz (para que aparezcan a la vez)
task.spawn(function()
	local list = {}
	for _, id in Art do
		if id ~= "" then
			table.insert(list, create("ImageLabel", { Image = id }))
		end
	end
	pcall(function()
		ContentProvider:PreloadAsync(list)
	end)
	for _, item in list do
		item:Destroy()
	end
end)

-- Fondos
task.spawn(function()
	if #backgroundIds == 0 then
		imagesFinished = true
		return
	end
	local probes = {}
	local byKey = {}
	for _, contentId in backgroundIds do
		byKey[assetKey(contentId)] = contentId
		table.insert(probes, create("ImageLabel", { Image = contentId }))
	end
	local ok, problem = pcall(function()
		ContentProvider:PreloadAsync(probes, function(loadedId, status)
			local contentId = byKey[assetKey(loadedId)]
			if not contentId then
				return
			end
			if status == Enum.AssetFetchStatus.Success then
				if not table.find(readyImages, contentId) then
					table.insert(readyImages, contentId)
				end
			else
				warnBadImage(contentId)
			end
		end)
	end)
	if not ok then
		warn("[Pantalla de carga] Fallo al precargar las imágenes:", problem)
	end
	for _, probe in probes do
		probe:Destroy()
	end
	imagesFinished = true
end)

-- Pase de diapositivas: arranca en cuanto hay una imagen lista
task.spawn(function()
	if #backgroundIds == 0 then
		return
	end
	while running and #readyImages == 0 and not imagesFinished do
		task.wait(0.05)
	end
	if not running or #readyImages == 0 then
		return -- ninguna cargó: se queda el fondo animado
	end
	TweenService:Create(tint, TweenInfo.new(Settings.FadeSeconds), {
		BackgroundTransparency = 1 - Settings.ImageDarkness,
	}):Play()
	-- con un paisaje pintado sobran los efectos del fondo animado: se apagan para que
	-- la ilustración se vea limpia (y se ahorra trabajo por frame)
	local quiet = TweenInfo.new(Settings.FadeSeconds)
	TweenService:Create(rays, quiet, { ImageTransparency = 1 }):Play()
	TweenService:Create(nebula, quiet, { ImageTransparency = 1 }):Play()
	for _, fog in fogLayers do
		TweenService:Create(fog.Image, quiet, { ImageTransparency = 1 }):Play()
	end
	imagesShowing = true
	task.delay(Settings.FadeSeconds, function()
		rays.Visible = false
		nebula.Visible = false
		for _, fog in fogLayers do
			fog.Image.Visible = false
		end
	end)

	local bag = {}
	local last = nil
	while running do
		if #bag == 0 then
			bag = shuffled(readyImages)
			if #bag > 1 and bag[#bag] == last then
				bag[1], bag[#bag] = bag[#bag], bag[1]
			end
		end
		local contentId = table.remove(bag)
		last = contentId
		showSlide(contentId)
		task.wait(Settings.SlideSeconds)
	end
end)

--------------------------------------------------------------------------------
-- Carga del juego
--------------------------------------------------------------------------------

local function setStatus(text)
	-- los puntos "..." se animan solos en cada frame
	statusBase = string.gsub(text, "%.+$", "")
	statusLabel.Text = statusBase
end

local function timeLeft()
	return Settings.MaxLoadSeconds - (os.clock() - startTime)
end

-- Instancias con texturas, mallas o sonidos que conviene tener listas antes de jugar
local function collectAssets()
	local list = {}
	for _, container in { Workspace, ReplicatedStorage, Lighting } do
		for _, item in container:GetDescendants() do
			if
				item:IsA("Decal") -- incluye Texture
				or item:IsA("MeshPart")
				or item:IsA("SpecialMesh")
				or item:IsA("SurfaceAppearance")
				or item:IsA("Sound")
				or item:IsA("ImageLabel")
				or item:IsA("ImageButton")
				or item:IsA("ParticleEmitter")
				or item:IsA("Sky")
				or item:IsA("Animation")
			then
				table.insert(list, item)
				if #list >= 600 then
					return list
				end
			end
		end
	end
	return list
end

local function finish()
	running = false
	-- Fundido final: todo dentro de un CanvasGroup para desvanecerlo de una vez
	local fader = create("CanvasGroup", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	}, gui)
	root.Parent = fader
	local tween = TweenService:Create(fader, TweenInfo.new(0.7, Enum.EasingStyle.Quad), { GroupTransparency = 1 })
	tween:Play()
	tween.Completed:Wait()
	frameConnection:Disconnect()
	gui:Destroy()
	for _, restore in chatRestore do
		restore()
	end
end

task.spawn(function()
	local imageWaitStart = os.clock()
	while not imagesFinished and os.clock() - imageWaitStart < Settings.ImagePreloadMaxWait do
		task.wait(0.05)
	end

	-- 1) Esperar a que llegue el mundo (0% → 30%)
	setStatus("Loading the world...")
	while not game:IsLoaded() and timeLeft() > 0 do
		targetProgress += (0.3 - targetProgress) * 0.05
		task.wait(0.1)
	end
	targetProgress = math.max(targetProgress, 0.3)

	-- 2) Precargar texturas, mallas y sonidos (30% → 85%)
	setStatus("Waking up the monsters...")
	local assets = collectAssets()
	local BATCH = 25
	for first = 1, #assets, BATCH do
		if timeLeft() <= 0 then
			break
		end
		local batch = {}
		for i = first, math.min(first + BATCH - 1, #assets) do
			table.insert(batch, assets[i])
		end
		pcall(function()
			ContentProvider:PreloadAsync(batch)
		end)
		targetProgress = 0.3 + 0.55 * math.min(1, (first + #batch - 1) / #assets)
	end
	targetProgress = math.max(targetProgress, 0.85)

	-- 3) Esperar a que el menú del juego esté creado (85% → 95%)
	setStatus("Preparing your ascension...")
	while not playerGui:FindFirstChild("Menu") and timeLeft() > 0 do
		targetProgress += (0.95 - targetProgress) * 0.05
		task.wait(0.1)
	end
	targetProgress = math.max(targetProgress, 0.95)

	-- Tiempo mínimo en pantalla (para que se vea el fondo y algún consejo)
	while os.clock() - startTime < Settings.MinimumSeconds do
		task.wait(0.1)
	end

	-- 4) ¡100%! El slime da su gran salto con destellos y entramos
	targetProgress = 1
	while shownProgress < 1 do
		task.wait()
	end
	setStatus("Ready!")
	statusDots = false
	finalJumpStart = os.clock()
	-- Solo se espera al salto si el slime está a la vista (en móvil no se muestra, o su
	-- imagen pudo fallar): si no, la pantalla se quedaría para siempre en el 100 %.
	-- Aun así, nunca más de 2 s.
	if heroShownAt then
		while not finalJumpDone and os.clock() - finalJumpStart < 2 do
			task.wait()
		end
	else
		task.wait(0.5)
	end
	task.wait(0.25)
	finish()
end)
