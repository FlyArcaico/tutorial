-- Parte A "Rebirth" completa: A1-A5 en el mar entre mundos (Intro/RebirthVoid.luau) y
-- A6 "Dar forma" en el escenario REAL del creador:
--   · los anillos de oro bajan y encajan en las runas de la plataforma (mismos tamaños,
--     texturas y giro: now * velocidad, igual que CharacterCreator/Stage)
--   · una gota de luz cae al centro; de ella se alza la silueta del cuerpo, de los pies a la
--     cabeza; la silueta se aclara y aparece el cuerpo inicial
--   · la cámara baja en espiral y termina EXACTAMENTE en el encuadre del creador (lo calcula
--     el propio CharacterCreator/Preview), así el creador toma el control sin saltos
-- El creador no se modifica: solo se usan Stage.Update, Preview.Update y el cuerpo
-- "CreatorPreview" que el propio creador ya pone en el mundo.
--
-- Garantías: al terminar, al saltar o con un error, se borra todo lo temporal (escenas,
-- luz, transparencias del cuerpo, silueta) y se llama a ctx.Prepare() (abre el creador).
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local IntroConfig = require(script.Parent.IntroConfig)
local CrystalRitual = require(script.Parent.CrystalRitual)
local LightingLayer = require(script.Parent.LightingLayer)
local RebirthVoid = require(script.Parent.RebirthVoid)
local Void = require(script.Parent.Void)

local Creator = script.Parent.Parent:WaitForChild("CharacterCreator")
local CreatorArt = require(Creator:WaitForChild("Art"))
local Preview = require(Creator:WaitForChild("Preview"))
local Stage = require(Creator:WaitForChild("Stage"))

local Rebirth = {}

local VOID_ORIGIN = CFrame.new(0, 220, -9000) -- muy lejos del mundo y del creador

-- Tiempos de A6 (segundos de la cinemática; con el cristal, contados desde su final)
local T = {
	VoidEnd = RebirthVoid.End, -- 32.4: pantalla en blanco, se cambia de escenario
	WhiteFadeStart = 32.5,
	WhiteFadeEnd = 33.8,
	RingsLand = 35.2, -- el último anillo encaja en su runa
	RingsGone = 36.4,
	DropStart = 34.9,
	Landing = 36.0, -- el alma toca la plataforma
	ShapeStart = 36.2, -- la silueta se alza (pies -> cabeza)
	ShapeEnd = 38.6,
	RevealStart = 38.7, -- la silueta se aclara: el cuerpo inicial
	RevealEnd = 40.3,
	CameraEnd = 40.4, -- la cámara llega al encuadre del creador
	End = 40.7,
}

-- Puente del cristal: los TRES anillos de oro reales caen por la columna de luz y encajan en
-- las runas del creador (en el orden de STAGE_RUNES: exterior, medio, interior)
local BRIDGE_RINGS = {
	{ Parts = { "RingOuter", "RingOuterRunes", "OuterBezels", "OuterGems" }, Lands = 34.6, Start = 40, Tilt = Vector2.new(62, -24), Spin = 5 },
	{ Parts = { "RingMiddle", "RingMiddleRunes" }, Lands = 34.9, Start = 54, Tilt = Vector2.new(-40, 55), Spin = -7 },
	{ Parts = { "RingInner" }, Lands = 35.2, Start = 68, Tilt = Vector2.new(30, 70), Spin = 9 },
}
local COLUMN_TOP = 160
Rebirth.Times = T

local WHITE = Color3.fromRGB(236, 255, 255)
local MIST = Color3.fromRGB(120, 230, 255)
local GOLD = Color3.fromRGB(255, 214, 120)
local AQUA = Color3.fromRGB(110, 230, 255)
local POINT_COLOR = Color3.fromRGB(170, 245, 255)

-- Las runas del creador (CharacterCreator/Stage: tamaño, textura, color, velocidad, altura)
local STAGE_RUNES = {
	{ Size = 30, Image = CreatorArt.Images.RuneOuter, Color = Color3.fromRGB(80, 170, 230), Speed = -0.03, Y = -1.38 },
	{ Size = 16.2, Image = CreatorArt.Images.RuneOuter, Color = AQUA, Speed = 0.08, Y = 0.03 },
	{ Size = 11, Image = CreatorArt.Images.RuneInner, Color = Color3.fromRGB(170, 240, 255), Speed = -0.14, Y = 0.04 },
}

--------------------------------------------------------------------------------
-- Ayudas
--------------------------------------------------------------------------------

local function clamp01(x)
	return math.clamp(x, 0, 1)
end
local function seg(t, a, b)
	return clamp01((t - a) / (b - a))
end
local function smooth(x)
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end
local function easeInOutSine(x)
	return -(math.cos(math.pi * clamp01(x)) - 1) / 2
end
local function lerp(a, b, x)
	return a + (b - a) * x
end

local function toId(value)
	return if type(value) == "number" then "rbxassetid://" .. value else value
end

-- Imágenes: las de la pantalla de carga (LoadingConfig) y las runas del creador
local function artIds()
	local art = {
		SoftGlow = "",
		LightRays = "",
		Sparkle = "",
		RuneOuter = CreatorArt.Images.RuneOuter,
		RuneInner = CreatorArt.Images.RuneInner,
	}
	pcall(function()
		local loading = ReplicatedFirst:FindFirstChild("LoadingScreen")
		local config = require(loading:FindFirstChild("LoadingConfig") :: any)
		art.SoftGlow = toId(config.Art.SoftGlow)
		art.LightRays = toId(config.Art.LightRays)
		art.Sparkle = toId(config.Art.Sparkle)
	end)
	return art
end

-- La Parte A nueva ("el nacimiento del cristal", hecha en Blender) necesita su kit de modelos
-- (ReplicatedStorage.CinematicAssets.RebirthKit) y sus texturas (IntroConfig.RebirthKit).
-- Si falta algo, se usa la versión anterior (el mar entre mundos).
local function crystalKit()
	local config = IntroConfig.RebirthKit
	if not (config and config.Enabled) then
		return nil
	end
	local assets = ReplicatedStorage:FindFirstChild("CinematicAssets")
	local kit = assets and assets:FindFirstChild("RebirthKit")
	if not kit then
		return nil
	end
	local images = {}
	for key, value in config.Images do
		if type(value) == "table" then
			images[key] = {}
			for face, id in value do
				images[key][face] = toId(id)
			end
		else
			images[key] = toId(value)
		end
	end
	return kit, images
end

-- Modo ligero: móviles sin teclado o calidad gráfica baja (sin cristal, polvo ni desenfoque)
local function isLite()
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return true
	end
	local ok, level = pcall(function()
		return UserSettings():GetService("UserGameSettings").SavedQualityLevel.Value
	end)
	return ok and level >= 1 and level <= 3
end

local function part(props, parent)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	for key, value in props do
		p[key] = value
	end
	p.Parent = parent
	return p
end

local function ringAdornment(anchor, color)
	local adornment = Instance.new("CylinderHandleAdornment")
	adornment.Adornee = anchor
	adornment.CFrame = CFrame.Angles(math.rad(90), 0, 0)
	adornment.Height = 0.04
	adornment.Radius = 1
	adornment.InnerRadius = 0.9
	adornment.Color3 = color
	adornment.Transparency = 1
	adornment.Parent = anchor
	return adornment
end

--------------------------------------------------------------------------------
-- A6: dar forma (en el escenario del creador)
--------------------------------------------------------------------------------

local function b2r(v: Vector3): Vector3
	return Vector3.new(v.X, v.Z, -v.Y)
end

-- Lo nuevo del puente del cristal: anillos reales, columna de luz y el alma que baja
local function buildCrystalBridge(shaping, kit, kitArt)
	local floor, folder = shaping.Floor, shaping.Folder
	local data = require(script.Parent.RebirthKitData)
	shaping.Bridge = {}
	for index, spec in BRIDGE_RINGS do
		local rune = STAGE_RUNES[index]
		local main = kit:FindFirstChild(spec.Parts[1]) :: BasePart
		local base = data.Meshes[spec.Parts[1]].Offset
		local factor = rune.Size / main.Size.X
		local scale = Vector3.new(factor, factor * 0.55, factor) -- más finos: aros, no barriles
		local entry = { Spec = spec, Rune = rune, Pieces = {}, Thick = main.Size.Y * scale.Y }
		for _, name in spec.Parts do
			local source = kit:FindFirstChild(name) :: BasePart
			if source then
				local piece = source:Clone()
				piece.Anchored = true
				piece.CanCollide = false
				piece.CanQuery = false
				piece.CanTouch = false
				piece.CastShadow = false
				piece.Size = source.Size * scale
				piece.Transparency = 1
				piece.Parent = folder
				table.insert(entry.Pieces, {
					Part = piece,
					Offset = b2r(data.Meshes[name].Offset - base) * scale,
				})
			end
		end
		table.insert(shaping.Bridge, entry)
	end

	-- columna de luz desde el cielo (la misma textura que la del cristal)
	local anchor = part({ Name = "BridgeColumn", Size = Vector3.one, CFrame = floor, Transparency = 1 }, folder)
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, COLUMN_TOP, 0)
	top.Parent = anchor
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(0, 0.1, 0)
	bottom.Parent = anchor
	shaping.Columns = {}
	for _, spec in { { Width = 7, Gain = 1, Color = Color3.fromRGB(120, 235, 255) }, { Width = 1.6, Gain = 3, Color = Color3.fromRGB(255, 250, 235) } } do
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = top, bottom
		beam.Texture = kitArt.Column
		beam.TextureMode = Enum.TextureMode.Wrap
		beam.TextureLength = 24
		beam.TextureSpeed = -0.6
		beam.FaceCamera = true
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Brightness = 2 * spec.Gain
		beam.Segments = 24
		beam.Width0, beam.Width1 = spec.Width, spec.Width
		beam.Color = ColorSequence.new(spec.Color)
		beam.Enabled = false
		beam.Parent = anchor
		table.insert(shaping.Columns, { Beam = beam, Width = spec.Width })
	end
	local columnLight = Instance.new("PointLight")
	columnLight.Color = Color3.fromRGB(150, 240, 255)
	columnLight.Range = 26
	columnLight.Brightness = 0
	columnLight.Shadows = false
	columnLight.Parent = anchor
	shaping.ColumnLight = columnLight
	local goldLight = Instance.new("PointLight")
	goldLight.Color = GOLD
	goldLight.Range = 30
	goldLight.Brightness = 0
	goldLight.Shadows = false
	goldLight.Parent = anchor
	shaping.GoldLight = goldLight

	-- el alma: la misma llama (flipbook) que las almas del cristal, con su estela de chispas
	local soul = part({ Name = "BridgeSoul", Size = Vector3.one * 0.2, CFrame = floor, Transparency = 1 }, folder)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(5, 10)
	gui.SizeOffset = Vector2.new(0, 0.3) -- la cabeza de la llama en el punto, la cola hacia arriba
	gui.LightInfluence = 0
	gui.Brightness = 5
	gui.Adornee = soul
	gui.Parent = soul
	local flame = Instance.new("ImageLabel")
	flame.Size = UDim2.fromScale(1, 1)
	flame.BackgroundTransparency = 1
	flame.Image = kitArt.Flame
	flame.ImageRectSize = Vector2.new(128, 256)
	flame.ImageColor3 = Color3.fromRGB(200, 255, 245)
	flame.ImageTransparency = 1
	flame.Parent = gui
	local glowGui = Instance.new("BillboardGui")
	glowGui.Size = UDim2.fromScale(13, 13)
	glowGui.LightInfluence = 0
	glowGui.Brightness = 3
	glowGui.Adornee = soul
	glowGui.Parent = soul
	local glow = Instance.new("ImageLabel")
	glow.Size = UDim2.fromScale(1, 1)
	glow.BackgroundTransparency = 1
	glow.Image = kitArt.Glow
	glow.ImageColor3 = Color3.fromRGB(150, 245, 255)
	glow.ImageTransparency = 1
	glow.Parent = glowGui
	local star = Instance.new("ImageLabel") -- destello en cruz: se lee aunque cruce la columna
	star.AnchorPoint = Vector2.new(0.5, 0.5)
	star.Position = UDim2.fromScale(0.5, 0.5)
	star.Size = UDim2.fromScale(0.8, 0.8)
	star.BackgroundTransparency = 1
	star.Image = kitArt.Star
	star.ImageColor3 = Color3.fromRGB(235, 255, 255)
	star.ImageTransparency = 1
	star.Parent = glowGui
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = kitArt.Mote
	sparks.Color = ColorSequence.new(Color3.fromRGB(170, 255, 240))
	sparks.LightEmission = 1
	sparks.LightInfluence = 0
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
	sparks.Transparency = NumberSequence.new(0.1, 1)
	sparks.Lifetime = NumberRange.new(0.5, 1.1)
	sparks.Speed = NumberRange.new(0.5, 2)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Rate = 0
	sparks.Parent = soul
	-- al tocar el suelo: un anillo de chispas que se abre
	local burst = Instance.new("ParticleEmitter")
	burst.Texture = kitArt.Mote
	burst.Color = ColorSequence.new(Color3.fromRGB(190, 255, 245))
	burst.LightEmission = 1
	burst.LightInfluence = 0
	burst.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) })
	burst.Transparency = NumberSequence.new(0, 1)
	burst.Lifetime = NumberRange.new(0.8, 1.4)
	burst.Speed = NumberRange.new(10, 18)
	burst.SpreadAngle = Vector2.new(180, 6)
	burst.EmissionDirection = Enum.NormalId.Front
	burst.Drag = 2.5
	burst.Rate = 0
	burst.Parent = soul
	shaping.Soul = { Part = soul, Flame = flame, Glow = glow, Star = star, Sparks = sparks, Burst = burst }

	-- mientras baja la luz, el día del creador se oscurece un poco (vuelve al encuadre final)
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "IntroBridgeGrade"
	grade.Parent = Workspace.CurrentCamera
	shaping.Grade = grade
end

local function buildShaping(art, kit, kitArt)
	local floor = Stage.FloorCFrame()
	local folder = Instance.new("Folder")
	folder.Name = "IntroShaping"
	local shaping = { Folder = folder, Floor = floor, Rings = {}, Rig = nil, Saved = {} }

	for _, rune in STAGE_RUNES do
		local holder = part({
			Name = "LandingRing",
			Size = Vector3.new(rune.Size, 0.05, rune.Size),
			CFrame = floor,
			Transparency = 1,
		}, folder)
		local decal = Instance.new("Decal")
		decal.Face = Enum.NormalId.Top
		decal.Texture = rune.Image
		decal.Color3 = GOLD
		decal.Transparency = 1
		decal.Parent = holder
		table.insert(shaping.Rings, { Part = holder, Decal = decal, Rune = rune })
	end

	shaping.Drop = part({
		Name = "Seed",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.35,
		CFrame = floor * CFrame.new(0, 13, 0),
		Color = Color3.fromRGB(170, 248, 255),
		Material = Enum.Material.Neon,
		Transparency = 1,
	}, folder)
	local light = Instance.new("PointLight")
	light.Color = AQUA
	light.Range = 10
	light.Brightness = 0
	light.Shadows = false
	light.Parent = shaping.Drop
	shaping.DropLight = light
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(2.4, 2.4)
	gui.LightInfluence = 0
	gui.Adornee = shaping.Drop
	gui.Parent = shaping.Drop
	local image = Instance.new("ImageLabel")
	image.Size = UDim2.fromScale(1, 1)
	image.BackgroundTransparency = 1
	image.Image = art.SoftGlow
	image.ImageColor3 = Color3.fromRGB(170, 248, 255)
	image.ImageTransparency = 1
	image.Parent = gui
	shaping.DropGlow = image

	local pulseAnchor = part({ Name = "LandingPulse", Size = Vector3.one, CFrame = floor, Transparency = 1 }, folder)
	shaping.Pulse = ringAdornment(pulseAnchor, Color3.fromRGB(170, 250, 255)) -- al tocar la plataforma
	shaping.ScanAnchor = part({ Name = "ShapeScan", Size = Vector3.one, CFrame = floor, Transparency = 1 }, folder)
	shaping.Scan = ringAdornment(shaping.ScanAnchor, Color3.fromRGB(150, 245, 255)) -- da forma al cuerpo

	if kit and kitArt then
		buildCrystalBridge(shaping, kit, kitArt)
	end
	folder.Parent = Workspace
	return shaping
end

-- El cuerpo que muestra el creador (lo pone CharacterCreator/Preview) y su silueta
local function trackRig(shaping)
	local rig = Workspace:FindFirstChild("CreatorPreview")
	if rig ~= shaping.Rig then
		shaping.Rig = rig
		shaping.RigTop = nil
		shaping.Parts = nil
		if rig then
			local ok, cframe, size = pcall(rig.GetBoundingBox, rig)
			if ok then
				shaping.RigTop = cframe.Position.Y + size.Y / 2
			end
			local highlight = rig:FindFirstChildOfClass("Highlight")
			if highlight and not shaping.Saved[highlight] then
				shaping.Saved[highlight] = {
					Fill = highlight.FillTransparency,
					Outline = highlight.OutlineTransparency,
				}
			end
			shaping.Highlight = highlight
		end
	end
	if rig and not shaping.Parts then
		shaping.Parts = {}
		for _, descendant in rig:GetDescendants() do
			if descendant:IsA("BasePart") then
				table.insert(shaping.Parts, descendant)
			end
		end
	end
	return rig
end

-- Deja el cuerpo y la silueta como los tenía el creador
local function restoreRig(shaping)
	local rig = Workspace:FindFirstChild("CreatorPreview")
	if rig then
		for _, descendant in rig:GetDescendants() do
			if descendant:IsA("BasePart") then
				descendant.LocalTransparencyModifier = 0
			end
		end
	end
	for highlight, values in shaping.Saved do
		highlight.FillTransparency = values.Fill
		highlight.OutlineTransparency = values.Outline
	end
	table.clear(shaping.Saved)
end

-- Encuadre del creador: lo calcula CharacterCreator/Preview (y anima el reposo del cuerpo)
local function creatorFraming(dt)
	local camera = Workspace.CurrentCamera
	if Preview.Enabled then
		Preview.Update(dt)
		return camera.CFrame, camera.FieldOfView
	end
	local floor = Stage.FloorCFrame()
	return CFrame.lookAt((floor * CFrame.new(0, 3.3, -17)).Position, (floor * CFrame.new(0, 2.2, 0)).Position), 36
end

local function softEnds(alpha)
	local body = 1 - alpha * 0.85
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.45, lerp(1, body, 0.5)),
		NumberSequenceKeypoint.new(0.85, body),
		NumberSequenceKeypoint.new(0.985, body),
		NumberSequenceKeypoint.new(1, 1),
	})
end

-- Los anillos de oro caen girando por la columna, se enderezan y encajan en las runas
local function applyCrystalBridge(shaping, t, now)
	local floor = shaping.Floor
	local gold = 0
	for _, entry in shaping.Bridge do
		local spec, rune = entry.Spec, entry.Rune
		local d = seg(t, T.VoidEnd, spec.Lands)
		local rest = 1 - d
		local height = lerp(spec.Start, rune.Y + entry.Thick / 2 + 0.03, 1 - rest ^ 3)
		local wobble = rest ^ 2
		local spin = now * rune.Speed + spec.Spin * rest ^ 2
		local tilt = CFrame.Angles(math.rad(spec.Tilt.X) * wobble, 0, math.rad(spec.Tilt.Y) * wobble)
		local ringCFrame = floor * CFrame.new(0, height, 0) * tilt * CFrame.Angles(0, spin, 0)
		-- aparece desde la niebla y, ya encajado, su luz pasa a la runa
		local alpha = smooth(seg(t, T.VoidEnd, T.VoidEnd + 0.6)) * (1 - smooth(seg(t, spec.Lands + 0.35, spec.Lands + 1.3)))
		for _, piece in entry.Pieces do
			piece.Part.CFrame = ringCFrame * CFrame.new(piece.Offset)
			piece.Part.Transparency = 1 - alpha
		end
		if t >= spec.Lands then
			gold += 1 - seg(t, spec.Lands, spec.Lands + 1.2)
		end
	end
	-- las runas del creador se encienden en oro cuando su anillo encaja
	for index, ring in shaping.Rings do
		local lands = BRIDGE_RINGS[index].Lands
		local flash = if t >= lands then 1 - smooth(seg(t, lands + 0.2, lands + 1.8)) else 0
		ring.Part.CFrame = floor * CFrame.new(0, ring.Rune.Y + 0.02, 0) * CFrame.Angles(0, now * ring.Rune.Speed, 0)
		ring.Decal.Color3 = ring.Rune.Color:Lerp(GOLD, flash)
		ring.Decal.Transparency = 1 - 0.9 * flash
	end
	shaping.GoldLight.Brightness = 3 * gold

	-- la columna baja del cielo; al llegar el alma se ensancha un instante y se apaga
	local columnIn = smooth(seg(t, T.VoidEnd, T.VoidEnd + 0.8))
	local columnOut = 1 - smooth(seg(t, T.Landing + 0.15, T.Landing + 1.6))
	local surge = if t >= T.Landing then (1 - seg(t, T.Landing, T.Landing + 0.6)) else 0
	local columnAlpha = columnIn * columnOut
	-- (mientras baja el alma, el núcleo blanco se atenúa para que ella se vea)
	local soulIn = smooth(seg(t, T.DropStart, T.DropStart + 0.5)) * (1 - smooth(seg(t, T.Landing, T.Landing + 0.35)))
	for index, column in shaping.Columns do
		local alpha = columnAlpha * (if index == 2 then lerp(1, 0.3, soulIn) else 1)
		column.Beam.Enabled = alpha > 0.01
		column.Beam.Transparency = softEnds(math.clamp(alpha + surge * 0.3, 0, 1))
		local width = column.Width * (1 + 1.4 * surge) * lerp(0.4, 1, columnOut)
		column.Beam.Width0, column.Beam.Width1 = width, width
	end
	shaping.ColumnLight.Brightness = 2.5 * columnAlpha + 6 * surge
	local mood = 1 - smooth(seg(t, 36.6, 39))
	shaping.Grade.Brightness = -0.14 * mood + 0.25 * surge
	shaping.Grade.Contrast = 0.18 * mood
	shaping.Grade.Saturation = -0.25 * mood
	shaping.Grade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(200, 228, 255), mood)

	-- el alma baja por la columna (cada vez más deprisa) y entra en la plataforma
	local soul = shaping.Soul
	local fall = seg(t, T.DropStart, T.Landing)
	local soulY = lerp(48, 0.9, fall ^ 1.6)
	soul.Part.CFrame = floor * CFrame.new(0, soulY, 0)
	shaping.SoulY = soulY
	local soulAlpha = smooth(seg(t, T.DropStart, T.DropStart + 0.5)) * (1 - smooth(seg(t, T.Landing, T.Landing + 0.35)))
	soul.Flame.ImageTransparency = 1 - soulAlpha
	soul.Glow.ImageTransparency = 1 - 0.85 * math.max(soulAlpha, surge)
	soul.Star.ImageTransparency = 1 - soulAlpha
	soul.Star.Rotation = now * 40
	local frame = math.floor(now * 12) % 16
	soul.Flame.ImageRectOffset = Vector2.new((frame % 4) * 128, (frame // 4) * 256)
	soul.Sparks.Rate = if soulAlpha > 0.05 then 60 else 0
	if t >= T.Landing and not shaping.Burst then
		shaping.Burst = true
		soul.Burst:Emit(90)
	end
end

local function applyShaping(shaping, screen, t, dt, now)
	local floor = shaping.Floor
	Stage.Update(now) -- (el menú está escondido: las runas y faroles los mueve la cinemática)
	local framing, framingFov = creatorFraming(dt)

	-- Del blanco a una niebla aguamarina y a la imagen
	local white = seg(t, T.WhiteFadeStart, T.WhiteFadeEnd)
	screen:SetOverlay(WHITE:Lerp(MIST, smooth(white)), smooth(white))

	-- Los anillos de oro bajan y encajan en las runas del creador (mismo giro: now * velocidad)
	local bridge = shaping.Bridge ~= nil
	if bridge then
		applyCrystalBridge(shaping, t, now)
	end
	local land = smooth(seg(t, T.VoidEnd, T.RingsLand))
	local gone = smooth(seg(t, T.RingsLand + 0.1, T.RingsGone))
	for index, ring in if bridge then {} else shaping.Rings do
		local rune = ring.Rune
		local height = lerp(3 + index * 3, rune.Y + 0.02, land)
		ring.Part.CFrame = floor * CFrame.new(0, height, 0) * CFrame.Angles(0, now * rune.Speed, 0)
		ring.Decal.Color3 = GOLD:Lerp(rune.Color, smooth(seg(t, 33.4, T.RingsLand)))
		ring.Decal.Transparency = lerp(0.15, 1, gone)
	end

	-- La gota cae al centro y, al tocar la plataforma, una onda recorre las runas
	local fall = seg(t, T.DropStart, T.Landing)
	local landed = t >= T.Landing
	shaping.Drop.CFrame = floor * CFrame.new(0, lerp(13, 0.25, fall * fall), 0)
	local seedAlpha = if bridge
		then 0 -- (con el cristal baja el alma de verdad: applyCrystalBridge)
		else smooth(seg(t, T.DropStart, T.DropStart + 0.5)) * (1 - smooth(seg(t, T.Landing, T.Landing + 0.4)))
	shaping.Drop.Transparency = 1 - seedAlpha
	shaping.DropGlow.ImageTransparency = 1 - 0.8 * seedAlpha
	shaping.DropLight.Brightness = 3 * seedAlpha + (if landed and not bridge then 4 * (1 - seg(t, T.Landing, 37)) else 0)
	local pulse = seg(t, T.Landing, T.Landing + 0.9)
	shaping.Pulse.Radius = 0.5 + 8.6 * (1 - (1 - pulse) ^ 3)
	shaping.Pulse.InnerRadius = shaping.Pulse.Radius * 0.9
	shaping.Pulse.Transparency = if landed and pulse < 1 then lerp(0.1, 1, pulse) else 1

	-- La silueta se alza de la luz: de los pies a la cabeza
	local rig = trackRig(shaping)
	local shape = seg(t, T.ShapeStart, T.ShapeEnd)
	if rig and shaping.Parts then
		local bottom, top = floor.Y, shaping.RigTop or (floor.Y + 6)
		local scanY = if t < T.ShapeStart then -math.huge else lerp(bottom - 0.2, top + 0.3, easeInOutSine(shape))
		for _, bodyPart in shaping.Parts do
			if bodyPart.Parent then
				bodyPart.LocalTransparencyModifier = if bodyPart.Position.Y <= scanY then 0 else 1
			end
		end
		if scanY > -math.huge then
			shaping.ScanAnchor.CFrame = CFrame.new(floor.X, scanY, floor.Z)
		end
		shaping.Scan.Radius = 1.9
		shaping.Scan.InnerRadius = 1.72
		shaping.Scan.Transparency = if t >= T.ShapeStart and shape < 1
			then 0.15
			else (if shape >= 1 then lerp(0.15, 1, seg(t, T.ShapeEnd, T.ShapeEnd + 0.4)) else 1)
		-- La silueta se aclara: aparece el cuerpo inicial (la "arcilla" que el jugador moldeará)
		local highlight = shaping.Highlight
		local saved = highlight and shaping.Saved[highlight]
		if saved then
			local reveal = smooth(seg(t, T.RevealStart, T.RevealEnd))
			highlight.FillTransparency = lerp(saved.Fill, 1, reveal)
			highlight.OutlineTransparency = lerp(saved.Outline, 1, reveal)
		end
	end

	-- Cámara: desde arriba, baja en espiral y termina en el encuadre exacto del creador
	local pivot = floor.Position + Vector3.new(0, 2.6, 0)
	local relative = floor:VectorToObjectSpace(framing.Position - pivot)
	local finalDistance = relative.Magnitude
	local finalAzimuth = math.atan2(relative.X, relative.Z)
	local finalElevation = math.asin(math.clamp(relative.Y / math.max(finalDistance, 0.01), -1, 1))
	local u = easeInOutSine(seg(t, T.VoidEnd, T.CameraEnd))
	local azimuth = lerp(finalAzimuth + math.rad(200), finalAzimuth, u)
	local elevation = lerp(math.rad(86), finalElevation, u ^ 0.85)
	local distance = lerp(44, finalDistance, u)
	if bridge then
		-- desde abajo, mirando al cielo: la columna y los anillos que caen; luego baja con ellos
		-- y gira en espiral hasta el encuadre del creador
		azimuth = lerp(finalAzimuth + math.rad(160), finalAzimuth, u)
		elevation = lerp(math.rad(12), finalElevation, smooth(seg(t, 34.2, T.CameraEnd)))
		distance = lerp(36, finalDistance, u)
	end
	local direction = Vector3.new(
		math.cos(elevation) * math.sin(azimuth),
		math.sin(elevation),
		math.cos(elevation) * math.cos(azimuth)
	)
	local position = pivot + floor:VectorToWorldSpace(direction * distance)
	local finalTarget = framing.Position + framing.LookVector * 10
	local target = (floor.Position + Vector3.new(0, 0.5, 0)):Lerp(finalTarget, smooth(u))
	local fov = lerp(50, framingFov, u)
	if bridge then
		local follow = lerp(34, 5, smooth(seg(t, T.VoidEnd + 0.2, T.RingsLand + 0.1)))
		-- y luego acompaña al alma en su caída
		local soulWatch = smooth(seg(t, T.DropStart - 0.3, T.DropStart + 0.2)) * (1 - smooth(seg(t, T.Landing, T.Landing + 0.5)))
		follow = lerp(follow, math.max(follow, (shaping.SoulY or 0) * 0.7), soulWatch)
		target = (floor.Position + Vector3.new(0, follow, 0)):Lerp(finalTarget, smooth(seg(t, T.ShapeStart, T.CameraEnd)))
		fov = lerp(58, framingFov, smooth(seg(t, 34.6, T.CameraEnd)))
	end
	local camera = CFrame.lookAt(position, target)
	if t >= T.CameraEnd then
		camera, fov = framing, framingFov
	end
	return camera, fov
end

--------------------------------------------------------------------------------
-- La parte completa
--------------------------------------------------------------------------------

-- ctx = { Screen, Prepare(), Skipped() -> bool, Log(...), MaxSeconds }
-- Espera hasta el final (o el salto). Siempre llama a ctx.Prepare() y deja todo limpio.
function Rebirth.Play(ctx)
	local screen = ctx.Screen
	local camera = Workspace.CurrentCamera
	local lite = isLite()
	local art = artIds()
	local started = os.clock()
	local freezeAt = IntroConfig.Debug and IntroConfig.Debug.FreezeRebirthAt
	if not RunService:IsStudio() then
		freezeAt = nil
	end

	local scene, layer, fx, shaping = nil, nil, nil, nil
	local finished = false
	local skipping, skipStart = false, 0
	local done = Instance.new("BindableEvent")

	local function teardownVoid()
		if scene then
			scene:Destroy()
			scene = nil
		end
		if layer then
			layer:Pop()
			layer = nil
		end
	end

	local function finish(reason)
		if finished then
			return
		end
		finished = true
		RunService:UnbindFromRenderStep("IntroRebirth")
		pcall(teardownVoid)
		if shaping then
			pcall(restoreRig, shaping)
			pcall(function()
				shaping.Folder:Destroy()
				if shaping.Grade then
					shaping.Grade:Destroy()
				end
			end)
			shaping = nil
		end
		-- El creador toma el control (su menú vuelve a mover la cámara, las runas y el cuerpo)
		pcall(ctx.Prepare)
		ctx.Log("Parte A:", reason, string.format("a los %.1f s", os.clock() - started))
		done:Fire()
	end

	-- La Parte A nueva dura más: el puente al creador (A6) empieza cuando ella acaba
	local kit, kitArt = crystalKit()
	local crystal = kit ~= nil
	local shift = if crystal then CrystalRitual.RealEnd - T.VoidEnd else 0

	local ok, problem = pcall(function()
		layer = LightingLayer.Push()
		if crystal then
			scene = CrystalRitual.Build(VOID_ORIGIN.Position, kit, kitArt, lite)
			fx = CrystalRitual.SetupLighting(layer, kitArt, lite)
		else
			scene = Void.Build(VOID_ORIGIN, art, lite)
			scene.Folder.Parent = Workspace
			fx = RebirthVoid.SetupLighting(layer, lite)
		end
		camera.CameraType = Enum.CameraType.Scriptable
	end)
	if not ok then
		warn("[Cinemática] No se pudo preparar la Parte A:", problem)
		finish("error al preparar")
		done:Destroy()
		return
	end
	ctx.Log(
		"Parte A: escena lista"
			.. (if crystal then " (el nacimiento del cristal)" else " (el mar entre mundos)")
			.. (if lite then " (modo ligero)" else "")
	)

	RunService:BindToRenderStep("IntroRebirth", Enum.RenderPriority.Camera.Value + 2, function(dt)
		if finished then
			return
		end
		local stepOk, stepProblem = pcall(function()
			local now = os.clock()
			local t = now - started
			if freezeAt then
				t = math.min(t, freezeAt)
			end
			-- Saltar: fundido al blanco del nacimiento y directos al creador
			if not skipping and ctx.Skipped() then
				skipping, skipStart = true, now
			end
			if skipping then
				local white = seg(now - skipStart, 0, IntroConfig.Rebirth.SkipFlashSeconds)
				screen:SetOverlay(WHITE, 1 - smooth(white))
				if white >= 1 then
					finish("saltada")
				end
				return
			end
			if now - started > ctx.MaxSeconds then
				finish("vigilante (tiempo máximo)")
				return
			end

			-- A1: oscuridad total (el fondo oscuro tapa la escena) y un único punto de luz que late,
			-- dibujado justo donde está la gota en 3D. Luego "la oscuridad se aclara" (4.5-9.5 s).
			local backdrop = if crystal then smooth(seg(t, 0.3, 2.5)) else smooth(seg(t, 4.5, 9.5))
			screen:SetBackdrop(backdrop)

			local cameraCFrame, fov
			if crystal and t < CrystalRitual.RealEnd then
				local ct = CrystalRitual.FromReal(t)
				cameraCFrame, fov = CrystalRitual.Apply(scene, fx, ct, camera)
				-- tu alma cae por la columna: todo se vuelve luz
				screen:SetOverlay(WHITE, 1 - smooth(seg(ct, 55.2, CrystalRitual.End)))
			elseif not crystal and t < T.VoidEnd then
				cameraCFrame, fov = RebirthVoid.Apply(scene, layer, fx, t, now)
				-- Estallido: blanco del nacimiento
				screen:SetOverlay(WHITE, 1 - smooth(seg(t, 31.85, T.VoidEnd)))
			else
				if not shaping then
					-- Bajo el blanco: fuera el mar, vuelve la luz del creador, empieza A6
					teardownVoid()
					shaping = buildShaping(art, kit, kitArt)
					ctx.Log("Parte A: A6 (dar forma) en el escenario del creador")
				end
				cameraCFrame, fov = applyShaping(shaping, screen, t - shift, dt, now)
				if t - shift >= T.End then
					finish("fin")
					return
				end
			end
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = cameraCFrame
			camera.FieldOfView = fov
			if scene and not crystal and backdrop < 1 then
				local spot, inFront = camera:WorldToViewportPoint(scene.Drop.Core.Position)
				local pulse = RebirthVoid.Heartbeat(t)
				local presence = smooth(seg(t, 1.5, 2.4))
				local alpha = if inFront then presence * (0.45 + 0.5 * pulse) * (1 - backdrop) else 0
				screen:SetPoint(
					art.SoftGlow,
					Vector2.new(spot.X, spot.Y),
					34 * (1 + 0.35 * pulse),
					POINT_COLOR,
					1 - alpha
				)
			elseif backdrop >= 1 then
				screen:SetPoint(art.SoftGlow, Vector2.zero, 0, POINT_COLOR, 1)
			end
		end)
		if not stepOk then
			warn("[Cinemática] Error en la Parte A:", stepProblem)
			finish("error")
		end
	end)

	if not finished then
		done.Event:Wait()
	end
	done:Destroy()
end

-- Solo para revisar planos del puente en Studio (no se usa en el juego)
Rebirth._Bridge = { Build = buildShaping, Apply = applyShaping, Kit = crystalKit, Art = artIds }

return Rebirth
