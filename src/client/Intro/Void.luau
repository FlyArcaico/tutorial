-- Escenario de la Parte A (A1-A5): "el mar entre mundos". Solo existe en tu cliente, muy
-- lejos del mundo y del creador. Nada choca, nada proyecta sombra y nada se puede tocar.
--   · el mar: un espejo negro que refleja el cielo
--   · 5 luces ámbar (recuerdos de la vida anterior) con sus ondas en el agua
--   · la gota de luz (el alma) con su brillo, su reflejo (destellos en el agua) y sus rayos
--   · 3 anillos de runas de oro (las MISMAS texturas y tamaños que la plataforma del creador)
--   · la onda expansiva (borde de luz + el agua que se ilumina a su paso)
--   · polvo muy tenue (el único emisor de partículas de toda la Parte A; no en modo ligero)
-- Este módulo solo construye; la animación de cada plano está en Intro/RebirthVoid.luau.
local Void = {}

local AQUA = Color3.fromRGB(110, 230, 255)
local AMBER = Color3.fromRGB(255, 176, 96)
local GOLD = Color3.fromRGB(255, 214, 120)

local function part(props, parent)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		p[key] = value
	end
	p.Parent = parent
	return p
end

-- Brillo (imagen siempre de frente) de "size" studs
local function glow(adornee, image, size, color, alwaysOnTop)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(size, size)
	gui.LightInfluence = 0
	gui.AlwaysOnTop = alwaysOnTop == true
	gui.Adornee = adornee
	gui.Parent = adornee
	local label = Instance.new("ImageLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Image = image
	label.ImageColor3 = color
	label.ImageTransparency = 1
	label.Parent = gui
	return gui, label
end

-- Anillo plano (CylinderHandleAdornment hueco) sobre una pieza invisible
local function ring(anchor, color)
	local adornment = Instance.new("CylinderHandleAdornment")
	adornment.Adornee = anchor
	adornment.CFrame = CFrame.Angles(math.rad(90), 0, 0) -- eje del cilindro en vertical
	adornment.Height = 0.04
	adornment.Radius = 1
	adornment.InnerRadius = 0.9
	adornment.Color3 = color
	adornment.Transparency = 1
	adornment.Parent = anchor
	return adornment
end

-- origin: CFrame del punto de partida de la cámara (el agua está en origin.Y).
-- art: { SoftGlow, LightRays, Sparkle, RuneOuter, RuneInner } (ids "rbxassetid://...").
-- lite: true en móviles / calidad baja (sin cristal ni polvo).
function Void.Build(origin, art, lite)
	local folder = Instance.new("Folder")
	folder.Name = "IntroVoid"

	local scene = { Folder = folder, Origin = origin, Lite = lite }
	local function at(x, y, z)
		return origin * CFrame.new(x, y, z)
	end

	-- El mar (espejo negro). 2048 es el máximo por pieza; la niebla esconde el borde.
	scene.Water = part({
		Name = "Sea",
		Size = Vector3.new(2048, 1, 2048),
		CFrame = at(0, -0.5, -300),
		Color = Color3.fromRGB(5, 8, 20),
		Material = Enum.Material.SmoothPlastic,
		Reflectance = 0.35,
	}, folder)

	-- Agua que se ilumina tras la onda (disco de neón muy fino que crece)
	scene.Fill = part({
		Name = "SeaGlow",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.05, 1, 1),
		CFrame = at(0, 0.03, -120) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(16, 110, 120),
		Material = Enum.Material.Neon,
		Transparency = 1,
	}, folder)

	-- Borde de la onda expansiva y ondas de las luces de recuerdo
	scene.WaveAnchor = part({ Name = "Wave", Size = Vector3.one, CFrame = at(0, 0.08, -120), Transparency = 1 }, folder)
	scene.Wave = ring(scene.WaveAnchor, Color3.fromRGB(170, 252, 255))

	-- La gota de luz (el alma)
	local drop = {}
	drop.Core = part({
		Name = "DropCore",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.9,
		CFrame = at(0, 3, -120),
		Color = Color3.fromRGB(150, 245, 255),
		Material = Enum.Material.Neon,
	}, folder)
	if not lite then
		drop.Shell = part({
			Name = "DropShell",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 1.7,
			CFrame = drop.Core.CFrame,
			Color = Color3.fromRGB(150, 230, 255),
			Material = Enum.Material.Glass,
			Transparency = 0.55,
		}, folder)
	end
	drop.Light = Instance.new("PointLight")
	drop.Light.Color = AQUA
	drop.Light.Range = 18
	drop.Light.Brightness = 0
	drop.Light.Shadows = false
	drop.Light.Parent = drop.Core
	drop.GlowGui, drop.Glow = glow(drop.Core, art.SoftGlow, 7, Color3.fromRGB(150, 240, 255), true)
	drop.RaysGui, drop.Rays = glow(drop.Core, art.LightRays, 30, Color3.fromRGB(190, 250, 255), false)
	-- Reflejo de la gota en el agua: destellos sueltos entre la gota y la cámara (RebirthVoid los
	-- hace derivar hacia la cámara, titilar y apagarse con la distancia)
	-- La base: la imagen de brillo suave estirada sobre el agua (se apaga sola hacia los bordes)
	drop.PoolLength = 26
	drop.Pool = part({
		Name = "DropReflection",
		Size = Vector3.new(3, 0.02, drop.PoolLength),
		CFrame = at(0, 0.025, -120),
		Transparency = 1,
	}, folder)
	local poolGui = Instance.new("SurfaceGui")
	poolGui.Face = Enum.NormalId.Top
	poolGui.LightInfluence = 0
	poolGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	poolGui.CanvasSize = Vector2.new(64, 512)
	poolGui.Adornee = drop.Pool
	poolGui.Parent = drop.Pool
	drop.PoolImage = Instance.new("ImageLabel")
	drop.PoolImage.Size = UDim2.fromScale(1, 1)
	drop.PoolImage.BackgroundTransparency = 1
	drop.PoolImage.Image = art.SoftGlow
	drop.PoolImage.ImageColor3 = AQUA
	drop.PoolImage.ImageTransparency = 1
	drop.PoolImage.Parent = poolGui
	-- Encima, los destellos
	drop.GlintReach = 28
	drop.Glints = {}
	local random = Random.new(7) -- siempre el mismo dibujo
	local count = if lite then 10 else 20
	for index = 1, count do
		local glint = {
			Start = (index - 1) / count + random:NextNumber(0, 0.6 / count), -- dónde empieza su recorrido
			Offset = random:NextNumber(-1, 1),
			Width = random:NextNumber(0.6, 1.2),
			Length = random:NextNumber(0.08, 0.18),
			Speed = random:NextNumber(1.6, 3.4),
			Phase = random:NextNumber(0, math.pi * 2),
		}
		glint.Part = part({
			Name = "DropGlint",
			Size = Vector3.new(glint.Width, 0.02, glint.Length),
			CFrame = at(0, 0.03, -120),
			Color = AQUA,
			Material = Enum.Material.Neon,
			Transparency = 1,
		}, folder)
		table.insert(drop.Glints, glint)
	end
	scene.Drop = drop

	-- Luces de recuerdo (ámbar)
	scene.Memories = {}
	for index = 1, 5 do
		local ball = part({
			Name = "Memory" .. index,
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 0.45,
			CFrame = at(0, -5, 0),
			Color = Color3.fromRGB(255, 200, 140),
			Material = Enum.Material.Neon,
			Transparency = 1,
		}, folder)
		local light = Instance.new("PointLight")
		light.Color = AMBER
		light.Range = 14
		light.Brightness = 0
		light.Shadows = false
		light.Parent = ball
		local _, image = glow(ball, art.SoftGlow, 5, AMBER, false)
		local rippleAnchor = part({ Name = "Ripple" .. index, Size = Vector3.one, Transparency = 1 }, folder)
		local ripple = ring(rippleAnchor, Color3.fromRGB(255, 214, 160))
		table.insert(scene.Memories, {
			Ball = ball,
			Light = light,
			Glow = image,
			RippleAnchor = rippleAnchor,
			Ripple = ripple,
		})
	end

	-- Anillos de runas: mismos tamaños y texturas que la plataforma del creador
	-- (CharacterCreator/Stage: 16.2 RuneOuter, 11 RuneInner, 30 RuneOuter)
	scene.Rings = {}
	for _, spec in
		{
			{ Size = 30, Image = art.RuneOuter }, -- base (la más grande)
			{ Size = 16.2, Image = art.RuneOuter },
			{ Size = 11, Image = art.RuneInner },
		}
	do
		local holder = part({
			Name = "RuneRing",
			Size = Vector3.new(spec.Size, 0.05, spec.Size),
			CFrame = at(0, -2, -120),
			Transparency = 1,
		}, folder)
		local decal = Instance.new("Decal")
		decal.Face = Enum.NormalId.Top
		decal.Texture = spec.Image
		decal.Color3 = GOLD
		decal.Transparency = 1
		decal.Parent = holder
		local under = decal:Clone() -- (también se ve desde abajo cuando la cámara pasa bajo los anillos)
		under.Face = Enum.NormalId.Bottom
		under.Parent = holder
		table.insert(scene.Rings, { Part = holder, Decals = { decal, under }, Size = spec.Size })
	end

	-- Polvo muy tenue alrededor del recorrido de la cámara
	if not lite then
		local volume =
			part({ Name = "Dust", Size = Vector3.new(50, 8, 130), CFrame = at(0, 4, -60), Transparency = 1 }, folder)
		local dust = Instance.new("ParticleEmitter")
		dust.Texture = art.Sparkle
		dust.Color = ColorSequence.new(Color3.fromRGB(180, 210, 255))
		dust.LightEmission = 1
		dust.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.3, 0.09),
			NumberSequenceKeypoint.new(1, 0),
		})
		dust.Transparency = NumberSequence.new(0.45)
		dust.Lifetime = NumberRange.new(10, 14)
		dust.Rate = 3
		dust.Speed = NumberRange.new(0.1, 0.3)
		dust.SpreadAngle = Vector2.new(180, 180)
		dust.Shape = Enum.ParticleEmitterShape.Box
		dust.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		dust.Enabled = false
		dust.Parent = volume
		scene.Dust = dust
	end

	function scene:Destroy()
		folder:Destroy()
	end

	return scene
end

return Void
