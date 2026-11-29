-- Escenario 3D del menú de personajes (solo existe en tu cliente, lejos del pueblo):
-- plataforma circular con runas que giran, plaza de piedra, arcos, faroles, árboles,
-- un castillo con torres al fondo, islas flotantes y cascadas mágicas.
-- Mientras el menú está abierto cambia la luz (hora, niebla, brillo, desenfoque del fondo)
-- y al cerrarlo deja todo como estaba.
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local Art = require(script.Parent.Art)

local Stage = {}

-- Lejos del mundo (el suelo del pueblo mide 800x800 alrededor del origen)
Stage.Origin = CFrame.new(0, 160, 3600)

local folder = nil
local animated = { Runes = {}, Islands = {}, Lanterns = {} }
local saved = nil -- luz original para restaurarla
local effects = {}

local rng = Random.new(20261128)

local MARBLE = Color3.fromRGB(196, 204, 222)
local FAR = Color3.fromRGB(172, 186, 224) -- piedra lejana, algo azulada
local STONE = Color3.fromRGB(92, 102, 130)
local STONE_DARK = Color3.fromRGB(58, 66, 92)
local ROOF = Color3.fromRGB(44, 74, 156)
local GOLD = Color3.fromRGB(226, 182, 96)
local WARM = Color3.fromRGB(255, 204, 130)
local AQUA = Color3.fromRGB(110, 230, 255)

--------------------------------------------------------------------------------
-- Ayudas para construir
--------------------------------------------------------------------------------

local function part(props, parent)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for key, value in props do
		p[key] = value
	end
	p.Parent = parent or folder
	return p
end

local function at(x, y, z)
	return Stage.Origin * CFrame.new(x, y, z)
end

-- Cilindro vertical (Roblox los hace a lo largo de X: se gira 90°)
local function disc(x, y, z, diameter, height, color, material, props)
	local settings = {
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, diameter, diameter),
		CFrame = at(x, y, z) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	}
	for key, value in props or {} do
		settings[key] = value
	end
	return part(settings)
end

local function ball(x, y, z, size, color, material, props)
	local settings = {
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * size,
		CFrame = at(x, y, z),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	}
	for key, value in props or {} do
		settings[key] = value
	end
	return part(settings)
end

local function box(cframe, size, color, material, props)
	local settings = { CFrame = cframe, Size = size, Color = color, Material = material or Enum.Material.SmoothPlastic }
	for key, value in props or {} do
		settings[key] = value
	end
	return part(settings)
end

-- Tejado cónico hecho con cilindros cada vez más estrechos
local function cone(x, y, z, radius, height, color, tiers)
	tiers = tiers or 7
	local pieces = {}
	for i = 0, tiers - 1 do
		local t = i / tiers
		local r = radius * (1 - t) + 0.2
		table.insert(
			pieces,
			disc(x, y + height * t + height / tiers / 2, z, r * 2, height / tiers + 0.02, color, Enum.Material.Slate)
		)
	end
	ball(x, y + height + 0.4, z, math.max(0.8, radius * 0.18), GOLD, Enum.Material.Metal)
	return pieces
end

-- Torre redonda con ventanas iluminadas y tejado azul
local function tower(x, z, radius, height, baseY)
	baseY = baseY or -2
	disc(x, baseY + height / 2, z, radius * 2, height, FAR, Enum.Material.Limestone)
	disc(x, baseY + height + 0.4, z, radius * 2 + 1.2, 0.8, STONE, Enum.Material.Slate)
	cone(x, baseY + height + 0.8, z, radius + 0.6, radius * 2.6, ROOF)
	-- ventanas que miran a la cámara (hacia -Z)
	local rows = math.floor(height / 9)
	for row = 1, rows do
		local wy = baseY + row * 8
		if rng:NextNumber() < 0.8 then
			box(at(x, wy, z - radius + 0.05), Vector3.new(radius * 0.25, 1.6, 0.3), WARM, Enum.Material.Neon)
		end
	end
end

--------------------------------------------------------------------------------
-- Construcción
--------------------------------------------------------------------------------

local function buildPlatform()
	-- plaza
	disc(0, -1.9, 0, 150, 0.6, STONE, Enum.Material.Cobblestone)
	disc(0, -1.55, 0, 44, 0.3, Color3.fromRGB(110, 120, 150), Enum.Material.Slate)
	-- escalones y plataforma de mármol
	disc(0, -1.1, 0, 22, 0.6, STONE_DARK, Enum.Material.Slate, { CastShadow = true })
	disc(0, -0.55, 0, 17.2, 0.5, MARBLE, Enum.Material.Marble, { CastShadow = true })
	disc(0, -0.28, 0, 17.6, 0.16, GOLD, Enum.Material.Metal)
	disc(0, -0.6, 0, 17.0, 1.1, AQUA, Enum.Material.Neon, { Transparency = 0.35 })
	disc(0, -0.15, 0, 16.4, 0.3, MARBLE, Enum.Material.Marble, { CastShadow = true })

	-- runas (calcomanías sobre piezas invisibles que giran)
	local function runeLayer(size, image, color, speed, y)
		local holder = box(at(0, y, 0), Vector3.new(size, 0.05, size), Color3.new(), nil, { Transparency = 1 })
		local decal = Instance.new("Decal")
		decal.Face = Enum.NormalId.Top
		decal.Texture = image
		decal.Color3 = color
		decal.Transparency = 0.15
		decal.Parent = holder
		table.insert(animated.Runes, { Part = holder, Speed = speed, Angle = 0, Y = y })
	end
	runeLayer(16.2, Art.Images.RuneOuter, AQUA, 0.08, 0.03)
	runeLayer(11, Art.Images.RuneInner, Color3.fromRGB(170, 240, 255), -0.14, 0.04)
	runeLayer(30, Art.Images.RuneOuter, Color3.fromRGB(80, 170, 230), -0.03, -1.38)

	-- luz mágica bajo los pies y chispas que suben
	local glow = box(at(0, 0.8, 0), Vector3.new(14, 0.2, 14), Color3.new(), nil, { Transparency = 1 })
	local light = Instance.new("PointLight")
	light.Color = AQUA
	light.Brightness = 1.4
	light.Range = 13
	light.Parent = glow
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = Art.Images.Sparkle
	sparks.Color = ColorSequence.new(Color3.fromRGB(190, 245, 255), AQUA)
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.2, 0.32),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Transparency = NumberSequence.new(0.1)
	sparks.Lifetime = NumberRange.new(2.5, 4.5)
	sparks.Rate = 9
	sparks.Speed = NumberRange.new(0.6, 1.6)
	sparks.SpreadAngle = Vector2.new(12, 12)
	sparks.Shape = Enum.ParticleEmitterShape.Disc
	sparks.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	sparks.EmissionDirection = Enum.NormalId.Top
	sparks.Rotation = NumberRange.new(0, 360)
	sparks.RotSpeed = NumberRange.new(-60, 60)
	sparks.Parent = glow

	-- luz principal (desde delante y arriba) para iluminar bien al personaje
	local key = box(at(-4, 11, -10), Vector3.one, Color3.new(), nil, { Transparency = 1 })
	key.CFrame = CFrame.lookAt(key.Position, at(0, 2.5, 0).Position)
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Front
	spot.Angle = 45
	spot.Range = 30
	spot.Brightness = 1.5
	spot.Color = Color3.fromRGB(255, 226, 196)
	spot.Shadows = true
	spot.Parent = key
	-- luz de contorno azul desde atrás
	local rim = box(at(3, 7, 8), Vector3.one, Color3.new(), nil, { Transparency = 1 })
	rim.CFrame = CFrame.lookAt(rim.Position, at(0, 2.5, 0).Position)
	local rimLight = Instance.new("SpotLight")
	rimLight.Face = Enum.NormalId.Front
	rimLight.Angle = 60
	rimLight.Range = 20
	rimLight.Brightness = 1.6
	rimLight.Color = Color3.fromRGB(120, 190, 255)
	rimLight.Parent = rim
end

local function lantern(x, z)
	disc(x, 1.5, z, 0.5, 7, Color3.fromRGB(40, 44, 58), Enum.Material.Metal)
	box(at(x, 5.3, z), Vector3.new(1.4, 0.2, 1.4), GOLD, Enum.Material.Metal)
	local lamp = box(at(x, 4.6, z), Vector3.new(1, 1.2, 1), WARM, Enum.Material.Neon, { Transparency = 0.1 })
	box(at(x, 3.9, z), Vector3.new(1.3, 0.2, 1.3), GOLD, Enum.Material.Metal)
	local light = Instance.new("PointLight")
	light.Color = WARM
	light.Brightness = 1.2
	light.Range = 12
	light.Parent = lamp
	table.insert(animated.Lanterns, { Light = light, Seed = rng:NextNumber() * 10 })
end

local function tree(x, z, size)
	local trunkH = 6 * size
	disc(x, -1.6 + trunkH / 2, z, 1.2 * size, trunkH, Color3.fromRGB(92, 64, 46), Enum.Material.Wood)
	local greens = { Color3.fromRGB(58, 132, 92), Color3.fromRGB(74, 156, 104), Color3.fromRGB(46, 116, 96) }
	for _ = 1, 5 do
		ball(
			x + rng:NextNumber(-2.2, 2.2) * size,
			-1.6 + trunkH + rng:NextNumber(-0.5, 2.5) * size,
			z + rng:NextNumber(-2.2, 2.2) * size,
			rng:NextNumber(4.2, 6) * size,
			greens[rng:NextInteger(1, #greens)],
			Enum.Material.Grass
		)
	end
end

local function bush(x, z)
	for _ = 1, 3 do
		ball(
			x + rng:NextNumber(-1, 1),
			-1.2,
			z + rng:NextNumber(-1, 1),
			rng:NextNumber(2, 3),
			Color3.fromRGB(60, 140, 96),
			Enum.Material.Grass
		)
	end
	-- flores brillantes
	local flowers = { Color3.fromRGB(255, 150, 200), AQUA, Color3.fromRGB(255, 226, 120) }
	for _ = 1, 3 do
		ball(
			x + rng:NextNumber(-1.4, 1.4),
			-0.2 + rng:NextNumber(-0.3, 0.4),
			z + rng:NextNumber(-1.4, 1.4),
			0.35,
			flowers[rng:NextInteger(1, 3)],
			Enum.Material.Neon
		)
	end
end

-- Arco de piedra con estandarte azul y dorado
local function arch(x, z, width, height)
	for _, side in { -1, 1 } do
		disc(
			x + side * width / 2,
			-1.6 + height / 2,
			z,
			2.2,
			height,
			MARBLE,
			Enum.Material.Marble,
			{ CastShadow = true }
		)
		box(at(x + side * width / 2, -1.2, z), Vector3.new(3, 0.8, 3), STONE_DARK, Enum.Material.Slate)
		box(at(x + side * width / 2, height - 1.4, z), Vector3.new(2.8, 0.6, 2.8), GOLD, Enum.Material.Metal)
	end
	box(at(x, height - 0.4, z), Vector3.new(width + 3.4, 1.6, 2.6), MARBLE, Enum.Material.Marble)
	box(at(x, height + 0.6, z), Vector3.new(width + 1.4, 0.5, 2.2), STONE, Enum.Material.Slate)
	for _, side in { -1, 1 } do
		local wedge = Instance.new("WedgePart")
		wedge.Anchored = true
		wedge.CanCollide = false
		wedge.CanQuery = false
		wedge.CanTouch = false
		wedge.Size = Vector3.new(2.4, 2.4, width * 0.3)
		wedge.CFrame = at(x + side * (width / 2 - width * 0.15 - 1.1), height - 2.4, z)
			* CFrame.Angles(0, math.rad(side * 90), 0)
			* CFrame.Angles(math.rad(180), 0, 0)
		wedge.Color = MARBLE
		wedge.Material = Enum.Material.Marble
		wedge.Parent = folder
	end
	-- estandarte
	box(
		at(x, height - 4.6, z - 0.2),
		Vector3.new(width * 0.32, 5.4, 0.12),
		Color3.fromRGB(34, 54, 130),
		Enum.Material.Fabric
	)
	box(at(x, height - 7.4, z - 0.25), Vector3.new(width * 0.32, 0.25, 0.14), GOLD, Enum.Material.Metal)
	box(at(x, height - 4.4, z - 0.3), Vector3.new(0.9, 0.9, 0.06), AQUA, Enum.Material.Neon)
end

local function castle()
	local baseY = -6
	local DZ = 150 -- todo el castillo, más lejos
	-- acantilado lejano donde se alza el castillo (más allá de la plaza hay un valle)
	box(at(0, -46, 330), Vector3.new(460, 80, 140), Color3.fromRGB(70, 80, 108), Enum.Material.Rock)
	-- torre del homenaje y torres
	disc(0, baseY + 45, 190 + DZ, 34, 90, FAR, Enum.Material.Limestone)
	cone(0, baseY + 90, 190 + DZ, 20, 46, ROOF, 9)
	for _, spec in
		{
			{ -30, 175, 7, 70 },
			{ 30, 175, 7, 74 },
			{ -55, 165, 6, 52 },
			{ 55, 168, 6, 56 },
			{ -14, 210, 6, 110 },
			{ 16, 214, 5, 118 },
			{ -80, 185, 8, 64 },
			{ 82, 188, 8, 60 },
			{ -110, 160, 5, 44 },
			{ 108, 158, 5, 46 },
			{ -40, 230, 6, 96 },
			{ 44, 234, 6, 100 },
		}
	do
		tower(spec[1], spec[2] + DZ, spec[3], spec[4], baseY)
	end
	-- puente con arcos entre dos torres altas
	box(at(0, 70, 212 + DZ), Vector3.new(28, 2, 4), FAR, Enum.Material.Limestone)
	-- cascadas mágicas
	for _, x in { -64, 70 } do
		box(at(x, -30, 258), Vector3.new(10, 70, 1), Color3.fromRGB(150, 220, 255), Enum.Material.ForceField)
		box(
			at(x, -30, 258.6),
			Vector3.new(11, 70, 0.6),
			Color3.fromRGB(120, 190, 240),
			Enum.Material.Glass,
			{ Transparency = 0.55 }
		)
	end
	-- montañas lejanas
	for i = -4, 4 do
		local wedge = Instance.new("WedgePart")
		wedge.Anchored = true
		wedge.CanCollide = false
		wedge.Size = Vector3.new(160, rng:NextNumber(90, 170), 120)
		wedge.CFrame = at(i * 120 + rng:NextNumber(-30, 30), wedge.Size.Y / 2 - 20, 700 + rng:NextNumber(0, 150))
			* CFrame.Angles(0, math.rad(180 + rng:NextNumber(-20, 20)), 0)
		wedge.Color = Color3.fromRGB(110, 130, 180)
		wedge.Material = Enum.Material.Rock
		wedge.Parent = folder
	end
end

local function island(x, y, z, radius)
	local pieces = {}
	-- roca invertida
	for i = 0, 4 do
		local r = radius * (1 - i * 0.2)
		table.insert(
			pieces,
			disc(x, y - i * radius * 0.35, z, r * 2, radius * 0.4, Color3.fromRGB(90, 96, 120), Enum.Material.Rock)
		)
	end
	table.insert(
		pieces,
		disc(x, y + radius * 0.22, z, radius * 2.05, radius * 0.12, Color3.fromRGB(70, 150, 100), Enum.Material.Grass)
	)
	-- torrecilla encima
	local h = radius * 1.6
	table.insert(pieces, disc(x, y + h / 2 + 0.2, z, radius * 0.5, h, MARBLE, Enum.Material.Limestone))
	for _, p in cone(x, y + h + 0.2, z, radius * 0.4, radius * 0.9, ROOF, 5) do
		table.insert(pieces, p)
	end
	table.insert(
		animated.Islands,
		{ Parts = pieces, Base = {}, Phase = rng:NextNumber() * 6, Amp = rng:NextNumber(0.8, 1.6) }
	)
	local entry = animated.Islands[#animated.Islands]
	for _, p in pieces do
		entry.Base[p] = p.CFrame
	end
end

local function build()
	folder = Instance.new("Folder")
	folder.Name = "CreatorStage"

	buildPlatform()

	-- Columnas con faroles alrededor (detrás y a los lados)
	for _, angle in { 40, 75, 105, 140, -40, -75, -105, -140 } do
		local a = math.rad(angle + 90)
		lantern(math.cos(a) * 15, math.sin(a) * 15)
	end
	-- Arcos a los lados y al fondo
	arch(-31, 20, 10, 16)
	arch(31, 20, 10, 16)

	-- Balaustrada detrás de la plaza
	for i = -10, 10 do
		local a = math.rad(i * 7 + 90)
		local x, z = math.cos(a) * 40, math.sin(a) * 40
		disc(x, -0.2, z, 1, 3, MARBLE, Enum.Material.Marble)
	end

	-- Árboles y arbustos (a los lados, dejando libre la vista al castillo)
	for _ = 1, 14 do
		local side = if rng:NextNumber() < 0.5 then -1 else 1
		tree(side * rng:NextNumber(30, 60), rng:NextNumber(-6, 40), rng:NextNumber(0.9, 1.5))
	end
	for _ = 1, 18 do
		local a = math.rad(rng:NextNumber(10, 170))
		local r = rng:NextNumber(17, 30)
		bush(math.cos(a) * r * (if rng:NextNumber() < 0.5 then -1 else 1), math.abs(math.sin(a) * r) - 4)
	end

	-- fondo del valle, muy abajo (se pierde en la niebla)
	disc(0, -90, 300, 2000, 4, Color3.fromRGB(64, 112, 96), Enum.Material.Grass)

	castle()
	island(-95, 70, 230, 12)
	island(110, 85, 260, 15)
	island(-40, 105, 320, 9)
	island(60, 55, 120, 6)
end

--------------------------------------------------------------------------------
-- Luz del menú (se guarda la del juego y se restaura al salir)
--------------------------------------------------------------------------------

local LIGHT_PROPS =
	{ "ClockTime", "Brightness", "Ambient", "OutdoorAmbient", "ExposureCompensation", "GeographicLatitude" }
local ATMOSPHERE_PROPS = { "Density", "Offset", "Color", "Decay", "Glare", "Haze" }

local function applyLighting()
	saved = { Lighting = {}, Atmosphere = nil, Effects = {} }
	for _, prop in LIGHT_PROPS do
		saved.Lighting[prop] = Lighting[prop]
	end
	-- Los efectos del juego (brillo, color...) se apagan mientras está el menú: tiene los suyos
	for _, child in Lighting:GetChildren() do
		if child:IsA("PostEffect") then
			saved.Effects[child] = child.Enabled
			child.Enabled = false
		end
	end
	Lighting.ClockTime = 16.4
	Lighting.Brightness = 1.6
	Lighting.Ambient = Color3.fromRGB(60, 58, 72)
	Lighting.OutdoorAmbient = Color3.fromRGB(118, 116, 132)
	Lighting.ExposureCompensation = -0.1

	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		saved.Atmosphere = {}
		for _, prop in ATMOSPHERE_PROPS do
			saved.Atmosphere[prop] = atmosphere[prop]
		end
	else
		atmosphere = Instance.new("Atmosphere")
		atmosphere.Name = "CreatorAtmosphere"
		atmosphere.Parent = Lighting
		table.insert(effects, atmosphere)
	end
	atmosphere.Density = 0.3
	atmosphere.Offset = 0.2
	atmosphere.Color = Color3.fromRGB(170, 196, 245)
	atmosphere.Decay = Color3.fromRGB(96, 124, 200)
	atmosphere.Glare = 0.4
	atmosphere.Haze = 0.9

	local function effect(className, props)
		local instance = Instance.new(className)
		instance.Name = "Creator" .. className
		for key, value in props do
			instance[key] = value
		end
		instance.Parent = Lighting
		table.insert(effects, instance)
		return instance
	end
	effect("BloomEffect", { Intensity = 0.35, Size = 24, Threshold = 1.7 })
	effect("ColorCorrectionEffect", {
		Saturation = 0.14,
		Contrast = 0.08,
		Brightness = 0,
		TintColor = Color3.fromRGB(250, 248, 255),
	})
	effect("SunRaysEffect", { Intensity = 0.05, Spread = 0.6 })
	Stage.DepthOfField = effect("DepthOfFieldEffect", {
		FarIntensity = 0.5,
		NearIntensity = 0,
		FocusDistance = 14,
		InFocusRadius = 16,
	})
end

local function restoreLighting()
	for _, instance in effects do
		instance:Destroy()
	end
	table.clear(effects)
	Stage.DepthOfField = nil
	if not saved then
		return
	end
	for prop, value in saved.Lighting do
		Lighting[prop] = value
	end
	for child, enabled in saved.Effects do
		if child.Parent then
			child.Enabled = enabled
		end
	end
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere and saved.Atmosphere then
		for prop, value in saved.Atmosphere do
			atmosphere[prop] = value
		end
	end
	saved = nil
end

--------------------------------------------------------------------------------
-- API
--------------------------------------------------------------------------------

function Stage.Enter()
	if not folder then
		build()
	end
	folder.Parent = Workspace
	if not saved then
		applyLighting()
	end
end

function Stage.Exit()
	if folder then
		folder.Parent = nil
	end
	restoreLighting()
end

-- Animaciones suaves del escenario (lo llama el menú cada fotograma)
function Stage.Update(now)
	if not folder or not folder.Parent then
		return
	end
	for _, rune in animated.Runes do
		rune.Part.CFrame = Stage.Origin * CFrame.new(0, rune.Y, 0) * CFrame.Angles(0, now * rune.Speed, 0)
	end
	for _, entry in animated.Islands do
		local offset = CFrame.new(0, math.sin(now * 0.4 + entry.Phase) * entry.Amp, 0)
		for p, base in entry.Base do
			p.CFrame = offset * base
		end
	end
	for _, lamp in animated.Lanterns do
		lamp.Light.Brightness = 1.1 + math.sin(now * 3.1 + lamp.Seed) * 0.08 + math.sin(now * 7.3 + lamp.Seed) * 0.05
	end
end

-- Punto del suelo de la plataforma donde se pone el personaje
function Stage.FloorCFrame()
	return Stage.Origin
end

return Stage
