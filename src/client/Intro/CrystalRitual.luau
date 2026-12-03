-- Parte A en tiempo real: "el nacimiento del cristal" (la cinemática aprobada, hecha en Blender:
-- art/cinematic/rebirth_void/scripts/ritual_v4.py). Roblox solo la reproduce:
--   · los modelos (cristal, corazón, filigrana, aros, 240 fragmentos, grietas) salen de Blender
--     (ReplicatedStorage.CinematicAssets.RebirthKit)
--   · las texturas (llama de las almas, portal, columna, destellos, cielo) son renders de Blender
--   · la cámara es la MISMA del render (muestreada a 24 fps: Intro/RebirthKitData.luau)
--   · el resto (aros, almas, fragmentos...) son las mismas fórmulas del script de Blender
-- Todo depende SOLO del segundo t: cualquier fotograma se puede ver igual (para revisar o saltar).
--
--   0-4 oscuridad | 4-10 la primera luz | 10-20 llegan las almas | 20-30 nace el cristal
--   30-36 despertar | 36-46 acumulación y plena potencia | 46-48 sobrecarga (los aros giran)
--   48-50 la puerta | 50-51.6 grietas de luz | 51.6 estallido | 52.6 el portal y la columna
--   54-56 tu alma cae por la columna, la cámara la sigue, destello blanco
local CrystalRitual = {}

local Data = require(script.Parent.RebirthKitData)
local Pieces = require(script.Parent.BuildPiecesData)

CrystalRitual.End = 56 -- a partir de aquí la pantalla está en blanco (empieza el puente al creador)
CrystalRitual.Duration = Data.Consts.Duration

local S = 4 -- studs por metro de Blender
local TAU = 2 * math.pi
local SHATTER = Data.Consts.Shatter
local PORTAL_Z = Data.Consts.PortalZ
local CENTER = Data.Center
local CORE = Data.Core

local CYAN = Color3.fromRGB(90, 230, 255)
local TURQUOISE = Color3.fromRGB(110, 235, 255)
local BIRTH_LIGHT = Color3.fromRGB(150, 240, 255) -- el frente de luz que genera la gota
local FORGE_HOT = Color3.fromRGB(255, 205, 120) -- la punta de los aros mientras se dibujan
local SHARD_TEAL = Color3.fromRGB(110, 205, 215)
local BIRTH_TEAL = Color3.fromRGB(50, 175, 205)
local BIRTH_WHITE = Color3.fromRGB(220, 255, 255)
local WARM_WHITE = Color3.fromRGB(255, 244, 224)

--------------------------------------------------------------------------------
-- Ayudas (las mismas que el script de Blender)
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
local function smoother(x)
	x = clamp01(x)
	return x * x * x * (x * (x * 6 - 15) + 10)
end
local function lerp(a, b, x)
	return a + (b - a) * x
end
local function heartbeat(t)
	local p = (t % 1.25) / 1.25
	return math.exp(-((p - 0.08) / 0.05) ^ 2) + 0.6 * math.exp(-((p - 0.3) / 0.06) ^ 2)
end
CrystalRitual.Heartbeat = heartbeat

-- Blender (Z arriba, metros) -> Roblox (Y arriba, studs)
local function b2r(v: Vector3): Vector3
	return Vector3.new(v.X, v.Z, -v.Y)
end

-- Un CFrame en el espacio de Blender -> CFrame del mundo. La geometría se exportó con Y arriba
-- (glTF), así que sus ejes locales son: X -> X, Z de Blender -> Y, -Y de Blender -> Z.
local function toWorld(origin: Vector3, cf: CFrame): CFrame
	return CFrame.fromMatrix(origin + b2r(cf.Position) * S, b2r(cf.XVector), b2r(cf.ZVector), -b2r(cf.YVector))
end

-- {px, py, pz, r00..r22} (filas de una matriz de Blender) -> CFrame (sin escala) y escala
local function matCF(m)
	local c0 = Vector3.new(m[4], m[7], m[10])
	local c1 = Vector3.new(m[5], m[8], m[11])
	local c2 = Vector3.new(m[6], m[9], m[12])
	return CFrame.fromMatrix(Vector3.new(m[1], m[2], m[3]), c0.Unit, c1.Unit, c2.Unit), c0.Magnitude
end

local function aroundCenter(angle)
	return CFrame.new(CENTER) * CFrame.Angles(0, 0, angle) * CFrame.new(-CENTER)
end

--------------------------------------------------------------------------------
-- Las curvas del guion (idénticas a ritual_v4.py)
--------------------------------------------------------------------------------

local function awakeningLevel(t)
	local a = 0.06 * smooth(seg(t, 20, 24)) + 0.24 * smooth(seg(t, 24, 30))
	a += 0.25 * smooth(seg(t, 30, 36))
	a += 0.30 * smooth(seg(t, 36, 42))
	a += 0.15 * smooth(seg(t, 42, 45))
	a += 0.03 * math.sin(t * 2.4) * smooth(seg(t, 30, 34))
	return clamp01(a)
end

local function ringPower(t)
	local p = 0.55 * smooth(seg(t, 30, 35)) + 0.9 * smooth(seg(t, 36, 44)) + 0.6 * smooth(seg(t, 45, 47))
	p += 5.5 * smooth(seg(t, 46, 47.8)) ^ 1.5 -- sobrecarga: los aros giran cada vez más rápido
	return p * (1 - smooth(seg(t, 47.75, 48.35))) -- y se paran en seco
end

-- La integral de ringPower (el ángulo girado), precalculada cada 0.02 s
local POWER_STEP = 0.02
local powerIntegral = { [0] = 0 }
do
	local acc = 0
	for k = 1, math.ceil(60 / POWER_STEP) do
		acc += ringPower((k - 0.5) * POWER_STEP) * POWER_STEP
		powerIntegral[k] = acc
	end
end
local function ringAngle(t, speed)
	local x = math.max(t, 0) / POWER_STEP
	local k = math.min(math.floor(x), #powerIntegral - 1)
	return speed * TAU * lerp(powerIntegral[k], powerIntegral[k + 1], x - k)
end

local function heartDrop(t)
	return -3.6 * math.max(0, t - 54) ^ 2
end
local function heartPos(t)
	return CORE + Vector3.new(0, 0, 0.07 * math.sin(t * 0.9) + heartDrop(t))
end

local CRYSTAL_BASE = matCF(Data.CrystalBase)
local function crystalMatrix(t)
	local fo = Vector3.new(0, 0, 0.07 * math.sin(t * 0.9))
	return CFrame.new(fo) * aroundCenter(0.06 * math.max(0, t - 20)) * CRYSTAL_BASE
end

-- El alma i en el segundo t: espiral decidida hasta el corazón (u = 0.75) y desaparece
local function soulPos(s, t)
	local u = clamp01((t - s.Ts) / s.Dur)
	local approach = clamp01(smoother(seg(u, 0, 0.75)))
	local rad = s.R0 * (1 - approach) ^ 1.6
	local th = s.Theta0 + TAU * s.Turns * approach
	local meander = s.Ma * math.sin(TAU * s.Mf * u + s.Mp) * (1 - approach)
	return CORE
		+ s.B1 * (rad * math.cos(th))
		+ s.B2 * (rad * math.sin(th))
		+ s.Axis * (s.H0 * (1 - approach) ^ 1.5 + meander)
end

-- La cámara del render (24 fps, ya en el espacio de Roblox, metros)
local function renderCamera(origin: Vector3, t)
	local cam = Data.Camera
	local count = #cam // 8
	local x = math.clamp(t * Data.CameraFps, 0, count - 1)
	local i = math.min(math.floor(x), count - 2)
	local u = x - i
	local function at(k)
		local b = k * 8
		local p = origin + Vector3.new(cam[b + 1], cam[b + 2], cam[b + 3]) * S
		return CFrame.new(p.X, p.Y, p.Z, cam[b + 4], cam[b + 5], cam[b + 6], cam[b + 7]), cam[b + 8]
	end
	local a, fa = at(i)
	local b, fb = at(i + 1)
	local p0 = at(math.max(i - 1, 0)).Position
	local p3 = at(math.min(i + 2, count - 1)).Position
	local p1, p2 = a.Position, b.Position
	local u2, u3 = u * u, u * u * u
	-- (curva suave entre las muestras: sin quiebros cada 1/24 s)
	local pos = 0.5
		* ((2 * p1) + (-p0 + p2) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u2 + (-p0 + 3 * p1 - 3 * p2 + p3) * u3)
	local rot = a.Rotation:Lerp(b.Rotation, u)
	-- respiración de cámara en mano, muy leve
	local breath = CFrame.Angles(
		math.rad(0.35) * math.sin(t * 0.71),
		math.rad(0.45) * math.sin(t * 0.53 + 1.3),
		math.rad(0.25) * math.sin(t * 0.37 + 2.1)
	)
	return CFrame.new(pos) * rot * breath, lerp(fa, fb, u)
end

--------------------------------------------------------------------------------
-- Construcción
--------------------------------------------------------------------------------

local function billboard(adornee, image, sizeStuds, color, brightness)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(sizeStuds, sizeStuds)
	gui.LightInfluence = 0
	gui.Brightness = brightness or 1
	gui.Adornee = adornee
	gui.ResetOnSpawn = false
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

local function anchorPart(name, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.one * 0.2
	p.Parent = parent
	return p
end

local function quiet(p: BasePart)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
end

-- art = { Flame, Portal, Glow, Star, Ring, Column, Braid, Mote, Sky = {Bk..Up} } (ids rbxassetid://)
-- kit = el modelo RebirthKit (no se toca: se clona). origin = dónde está el corazón en el mundo.
function CrystalRitual.Build(origin: Vector3, kit: Instance, art, lite: boolean)
	local folder = Instance.new("Folder")
	folder.Name = "IntroCrystalRitual"
	local scene = { Folder = folder, Origin = origin, Parts = {}, Lite = lite }

	local function take(name)
		local source = kit:FindFirstChild(name, true)
		if not source then
			return nil
		end
		local p = source:Clone()
		quiet(p)
		p.Parent = folder
		return p
	end

	-- piezas fijas del cristal y los aros: cada una con su posición de reposo (Base) y su centro
	for name, info in Data.Meshes do
		local p = take(name)
		if p then
			local base, scale = nil, 1
			if info.Base then
				base, scale = matCF(info.Base)
			end
			if name == "RingInner" and base then
				-- (inclinado 40°: con el ángulo del render la cámara lo veía de canto, una barra oscura)
				base *= CFrame.Angles(0, math.rad(-40), 0)
			end
			scene.Parts[name] = {
				Part = p,
				Size = p.Size,
				Offset = info.Offset,
				Base = base,
				Scale = scale,
				Parent = info.Parent,
			}
			p.Size = p.Size * S * scale
		end
	end
	for k = 1, 3 do
		local p = take("CrackShell" .. k)
		if p then
			scene.Parts["CrackShell" .. k] = {
				Part = p,
				Size = p.Size,
				Offset = Data.Meshes.CrackShell.Offset,
				Base = matCF(Data.Meshes.CrackShell.Base),
				Scale = 1,
			}
			p.Size = p.Size * S
			p.Transparency = 1
		end
	end

	-- la "piel" del cristal: la talla esmeralda horneada en Blender (facetas oscuras y brillantes y la luz
	-- del corazón) sobre la malla con UVs de las grietas; brilla sola, sin depender de las luces
	local skin = take("CrystalSkin")
	if skin then
		scene.Parts.CrystalSkin = {
			Part = skin,
			Size = skin.Size,
			Offset = Data.Meshes.CrackShell.Offset,
			Base = matCF(Data.Meshes.CrackShell.Base),
			Scale = 1,
		}
		skin.Size = skin.Size * S
		skin.Transparency = 1
		skin.Reflectance = 0
		scene.SkinLook = skin:FindFirstChildOfClass("SurfaceAppearance")
		scene.SkinEmissive = if scene.SkinLook then scene.SkinLook.EmissiveStrength else 0
		-- el relleno de luz: crece desde el corazón hasta llenar la gota antes de que llegue el vidrio
		local fill = skin:Clone()
		fill.Name = "CrystalFill"
		for _, child in fill:GetChildren() do
			child:Destroy()
		end
		fill.Material = Enum.Material.Neon
		fill.Color = Color3.fromRGB(70, 200, 230)
		fill.Transparency = 1
		fill.Parent = folder
		scene.Fill = fill
	end

	-- el aura del cristal: una copia apenas mayor con material de campo de fuerza (la energía)
	local crystal = scene.Parts.Crystal
	if crystal then
		local aura = crystal.Part:Clone()
		aura.Name = "CrystalAura"
		aura.Material = Enum.Material.ForceField
		aura.Color = CYAN
		aura.Size = crystal.Part.Size * 1.025
		aura.Parent = folder
		scene.Aura = aura
	end

	-- fragmentos
	scene.Shards = {}
	for index, info in Data.Shards do
		local p = take(string.format("Shard%03d", index - 1))
		if p then
			-- (el material Glass de Roblox no deja ver los brillos de detrás: se vería negro)
			-- (en neón eran triángulos planos de cian chillón: el estallido parecía de otro estilo;
			-- en plástico con reflejo tienen luz y sombra, como vidrio del mismo cristal)
			p.Material = Enum.Material.SmoothPlastic
			p.Reflectance = 0.35
			p.Color = SHARD_TEAL
			p.Transparency = 1
			table.insert(scene.Shards, { Part = p, Size = p.Size, Info = info, H = 0 })
		end
	end

	local zLo, zHi = math.huge, -math.huge
	for _, shard in scene.Shards do
		zLo, zHi = math.min(zLo, shard.Info.C.Z), math.max(zHi, shard.Info.C.Z)
	end
	local bins = {}
	for _, shard in scene.Shards do
		shard.H = (shard.Info.C.Z - zLo) / math.max(zHi - zLo, 1e-3)
		local b = math.clamp(math.floor(shard.H * 15), 0, 14)
		bins[b] = math.max(bins[b] or 0, Vector2.new(shard.Info.C.X, shard.Info.C.Y).Magnitude)
	end
	scene.ZLo, scene.ZHi, scene.RadiusAt = zLo, zHi, bins
	-- la línea de luz que sube mientras el cristal se genera
	local scan = Instance.new("Part")
	scan.Name = "BirthScan"
	scan.Shape = Enum.PartType.Cylinder
	scan.Material = Enum.Material.Neon
	scan.Color = Color3.fromRGB(190, 255, 255)
	scan.Anchored, scan.CanCollide, scan.CanQuery, scan.CanTouch, scan.CastShadow = true, false, false, false, false
	scan.Transparency = 1
	scan.Size = Vector3.new(0.02 * S, 1, 1)
	scan.Parent = folder
	scene.Scan = scan

	-- piezas de construcción (kit.BuildPieces): la gota en franjas y los aros en arcos, cortados en Blender
	local pieceFolder = kit:FindFirstChild("BuildPieces")
	if pieceFolder then
		scene.Build = { Skin = {}, Rings = {} }
		for pieceName, info in Pieces.Pieces do
			local source = pieceFolder:FindFirstChild(pieceName)
			if source then
				local p = source:Clone()
				quiet(p)
				p.Transparency = 1
				p.Parent = folder
				local entry = { Part = p, Info = info, Shown = false }
				if info.Source == "Skin" then
					table.insert(scene.Build.Skin, entry)
				else
					scene.Build.Rings[info.Source] = scene.Build.Rings[info.Source] or {}
					table.insert(scene.Build.Rings[info.Source], entry)
				end
			end
		end
	end

	-- los aros se dibujan: un trazo de oro que crece alrededor hasta cerrar el círculo
	-- (versión de respaldo con bloques, solo sin las piezas de Blender)
	scene.RingDraw = {}
	for ringName in if scene.Build then {} else Data.Rings do
		local item = scene.Parts[ringName]
		if item then
			local size = item.Part.Size
			local radius = size.X * 0.5 * 0.985
			local count = if lite then 32 else 72
			local segLen = TAU * radius / count * 1.08
			local segs = {}
			for index = 1, count do
				local seg_ = Instance.new("Part")
				seg_.Name = ringName .. "Draw"
				seg_.Material = Enum.Material.Metal
				seg_.Color = item.Part.Color
				seg_.Anchored, seg_.CanCollide, seg_.CanQuery, seg_.CanTouch, seg_.CastShadow =
					true, false, false, false, false
				seg_.Size = Vector3.new(math.max(size.X * 0.03, 0.05), math.max(size.Y * 0.8, 0.05), segLen)
				seg_.Transparency = 1
				seg_.Parent = folder
				segs[index] = seg_
			end
			scene.RingDraw[ringName] = { Segs = segs, Radius = radius, Shown = false }
		end
	end

	-- destellos que titilan sobre las facetas (posiciones reales de las caras del cristal)
	scene.Glints = {}
	local glintRng = Random.new(5)
	for _ = 1, (if lite then 10 else 26) do
		local shard = scene.Shards[glintRng:NextInteger(1, math.max(#scene.Shards, 1))]
		if shard then
			local g = anchorPart("Glint", folder)
			local _, label = billboard(g, art.Star, glintRng:NextNumber(0.5, 1.1) * S, Color3.fromRGB(220, 255, 255), 4)
			table.insert(scene.Glints, {
				Anchor = g,
				Label = label,
				C = shard.Info.C + shard.Info.N * 0.02,
				Speed = glintRng:NextNumber(0.8, 2.2),
				Phase = glintRng:NextNumber(0, TAU),
			})
		end
	end

	-- luz del corazón y de la escena (equivalen a las luces del render)
	local heartAnchor = anchorPart("HeartLight", folder)
	scene.HeartAnchor = heartAnchor
	scene.HeartLight = Instance.new("PointLight")
	scene.HeartLight.Color = Color3.fromRGB(205, 255, 240) -- casi blanca: tiñe de verde el oro si es turquesa
	scene.HeartLight.Shadows = false
	scene.HeartLight.Range = 9
	scene.HeartLight.Brightness = 0
	scene.HeartLight.Parent = heartAnchor
	scene.BurstLight = Instance.new("PointLight")
	scene.BurstLight.Color = Color3.fromRGB(200, 250, 255)
	scene.BurstLight.Shadows = false
	scene.BurstLight.Range = 60
	scene.BurstLight.Brightness = 0
	scene.BurstLight.Parent = heartAnchor
	local glowGui, glowLabel = billboard(heartAnchor, art.Glow, 3 * S, TURQUOISE, 3)
	glowGui.AlwaysOnTop = false
	scene.HeartGlow = glowLabel
	scene.HeartGlowGui = glowGui

	local function sceneLight(name, offset, color)
		local a = anchorPart(name, folder)
		a.CFrame = CFrame.new(origin + b2r(CENTER + offset) * S)
		local l = Instance.new("PointLight")
		l.Color = color
		l.Shadows = false
		l.Range = 60
		l.Brightness = 0
		l.Parent = a
		return l
	end
	scene.GoldKey = sceneLight("GoldKey", Vector3.new(2.2, -3.2, 3.0), Color3.fromRGB(255, 200, 130))
	scene.GoldFill = sceneLight("GoldFill", Vector3.new(-2.0, -2.6, -1.5), Color3.fromRGB(255, 214, 160))
	scene.RimTeal = sceneLight("RimTeal", Vector3.new(-2.6, 3.0, 1.2), Color3.fromRGB(150, 205, 255))

	-- la primera luz (lejos, con su halo)
	local seed = anchorPart("Seed", folder)
	seed.CFrame = CFrame.new(origin + b2r(CORE) * S)
	scene.Seed = seed
	local _, seedStar = billboard(seed, art.Star, 6 * S, Color3.fromRGB(200, 255, 245), 4)
	local _, seedHalo = billboard(seed, art.Glow, 6 * S, TURQUOISE, 2)
	scene.SeedStar, scene.SeedHalo = seedStar, seedHalo

	-- almas: llama (fotogramas renderizados), chispas que deja atrás y anillo al fundirse
	scene.Souls = {}
	local soulCount = if lite then 24 else #Data.Souls
	for index = 1, soulCount do
		local s = Data.Souls[index]
		local a = anchorPart("Soul" .. index, folder)
		local k = s.Size * 2.5 * S -- metros del render * studs
		local side = 10.2 * k
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromScale(side, side)
		gui.LightInfluence = 0
		gui.Brightness = 2
		gui.Adornee = a
		gui.Parent = a
		local spin = Instance.new("Frame")
		spin.Size = UDim2.fromScale(1, 1)
		spin.BackgroundTransparency = 1
		spin.Parent = gui
		local flame = Instance.new("ImageLabel")
		flame.AnchorPoint = Vector2.new(0.5, 0.5)
		flame.Size = UDim2.fromScale(3.5 * k / side, 7 * k / side)
		flame.Position = UDim2.fromScale(0.5, 0.5 - 1.6 * k / side)
		flame.BackgroundTransparency = 1
		flame.Image = art.Flame
		flame.ImageRectSize = Vector2.new(128, 256)
		flame.ImageTransparency = 1
		flame.Parent = spin
		local sparks = Instance.new("ParticleEmitter")
		sparks.Texture = art.Mote
		sparks.Color = ColorSequence.new(Color3.fromRGB(170, 255, 240))
		sparks.LightEmission = 1
		sparks.LightInfluence = 0
		sparks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.5 * k),
			NumberSequenceKeypoint.new(1, 0),
		})
		sparks.Transparency = NumberSequence.new(0.2, 1)
		sparks.Lifetime = NumberRange.new(0.6, 1.2)
		sparks.Speed = NumberRange.new(0.2, 0.8)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Rate = 0
		sparks.Parent = a
		-- la estela fina de luz que dejan al volar (como en el render)
		local tail0 = Instance.new("Attachment")
		tail0.Position = Vector3.new(0, 0.025 * S, 0)
		tail0.Parent = a
		local tail1 = Instance.new("Attachment")
		tail1.Position = Vector3.new(0, -0.025 * S, 0)
		tail1.Parent = a
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = tail0, tail1
		trail.Lifetime = 0.35
		trail.LightEmission = 1
		trail.LightInfluence = 0
		trail.FaceCamera = true
		trail.WidthScale = NumberSequence.new(1, 0)
		trail.Color = ColorSequence.new(Color3.fromRGB(200, 255, 245))
		trail.Transparency = NumberSequence.new(0.35, 1)
		trail.Enabled = false
		trail.Parent = a
		-- núcleo 3D (bola de luz) y halo suave: así se leen como cuerpos en la escena, no recortes planos
		local core = Instance.new("Part")
		core.Name = "SoulCore"
		core.Shape = Enum.PartType.Ball
		core.Material = Enum.Material.Neon
		core.Color = Color3.fromRGB(190, 250, 255)
		core.Size = Vector3.one * 0.3 * k
		core.Anchored, core.CanCollide, core.CanQuery, core.CanTouch, core.CastShadow = true, false, false, false, false
		core.Transparency = 1
		core.Parent = folder
		local _, halo = billboard(a, art.Glow, 2.6 * k, Color3.fromRGB(120, 225, 255), 2)
		local wisps = Instance.new("ParticleEmitter")
		wisps.Texture = art.Glow
		wisps.Color = ColorSequence.new(Color3.fromRGB(160, 240, 255), Color3.fromRGB(60, 140, 255))
		wisps.LightEmission = 1
		wisps.LightInfluence = 0
		wisps.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.9 * k),
			NumberSequenceKeypoint.new(1, 0.1 * k),
		})
		wisps.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		})
		wisps.Lifetime = NumberRange.new(0.35, 0.7)
		wisps.Speed = NumberRange.new(0.1, 0.4)
		wisps.SpreadAngle = Vector2.new(180, 180)
		wisps.Drag = 3
		wisps.Rate = 0
		wisps.Parent = a
		local flashAnchor = anchorPart("SoulFlash" .. index, folder)
		local _, flash = billboard(flashAnchor, art.Ring, 1, Color3.fromRGB(190, 255, 245), 3)
		table.insert(scene.Souls, {
			Data = s,
			Anchor = a,
			Spin = spin,
			Flame = flame,
			Sparks = sparks,
			Trail = trail,
			Core = core,
			Halo = halo,
			Wisps = wisps,
			FlashAnchor = flashAnchor,
			Flash = flash,
			FlashGui = flash.Parent,
			Frame = (index * 5) % 16,
		})
	end

	-- flujos de poder: una cabeza de luz con su estela trenzada
	scene.Flows = {}
	for index, path in Data.Flows do
		local head = anchorPart("Flow" .. index, folder)
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, 0.5, 0)
		a0.Parent = head
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, -0.5, 0)
		a1.Parent = head
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = a0, a1
		trail.Texture = art.Braid
		trail.TextureMode = Enum.TextureMode.Wrap
		trail.TextureLength = 3
		trail.FaceCamera = true
		trail.LightEmission = 1
		trail.LightInfluence = 0
		trail.Brightness = 4
		trail.Lifetime = 0.55
		trail.Color = ColorSequence.new(Color3.fromRGB(150, 255, 235), CYAN)
		trail.Transparency = NumberSequence.new(0.05, 1)
		trail.WidthScale = NumberSequence.new(1, 0.2)
		trail.Enabled = false
		trail.Parent = head
		local _, glow = billboard(head, art.Glow, 0.7 * S, Color3.fromRGB(180, 255, 240), 3)
		table.insert(scene.Flows, { Head = head, Trail = trail, Glow = glow, Path = path })
	end

	-- polvo del vacío (y el estallido de luz al romperse)
	local dust = anchorPart("Dust", folder)
	dust.Size = Vector3.new(28, 20, 28) * S
	dust.CFrame = CFrame.new(origin + b2r(CENTER) * S)
	local motes = Instance.new("ParticleEmitter")
	motes.Texture = art.Mote
	motes.Color = ColorSequence.new(Color3.fromRGB(170, 240, 255))
	motes.LightEmission = 1
	motes.LightInfluence = 0
	motes.Size = NumberSequence.new(0.18)
	motes.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0.5),
		NumberSequenceKeypoint.new(0.7, 0.5),
		NumberSequenceKeypoint.new(1, 1),
	})
	motes.Lifetime = NumberRange.new(8, 14)
	motes.Speed = NumberRange.new(0.2, 0.6)
	motes.SpreadAngle = Vector2.new(180, 180)
	motes.Shape = Enum.ParticleEmitterShape.Box
	motes.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	motes.Rate = if lite then 20 else 60
	motes.Parent = dust
	scene.Motes = motes
	-- capa cercana: polvo fino alrededor del cristal, de tamaños distintos (profundidad)
	local near = anchorPart("DustNear", folder)
	near.Size = Vector3.new(9, 7, 9) * S
	near.CFrame = CFrame.new(origin + b2r(CENTER) * S)
	local fine = motes:Clone()
	fine.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05, 0.04),
		NumberSequenceKeypoint.new(1, 0.12, 0.08),
	})
	fine.Color = ColorSequence.new(Color3.fromRGB(150, 230, 255), Color3.fromRGB(210, 250, 255))
	fine.Lifetime = NumberRange.new(10, 16)
	fine.Speed = NumberRange.new(0.05, 0.25)
	fine.RotSpeed = NumberRange.new(-20, 20)
	fine.Rate = if lite then 15 else 55
	fine.Parent = near
	scene.Fine = fine
	-- estrellas lejanas que titilan
	local far = anchorPart("Stars", folder)
	far.Size = Vector3.new(90, 60, 90) * S
	far.CFrame = CFrame.new(origin + b2r(CENTER) * S)
	local stars = motes:Clone()
	stars.Texture = art.Star
	stars.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6, 0.4),
		NumberSequenceKeypoint.new(1, 0.6, 0.4),
	})
	stars.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, 0.35),
		NumberSequenceKeypoint.new(0.5, 0.7),
		NumberSequenceKeypoint.new(0.8, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	stars.Lifetime = NumberRange.new(14, 24)
	stars.Speed = NumberRange.new(0, 0.05)
	stars.Rate = if lite then 10 else 30
	stars.Parent = far
	-- el vacío ya está lleno desde el primer fotograma
	task.defer(function()
		motes:Emit(if lite then 150 else 450)
		fine:Emit(if lite then 120 else 400)
		stars:Emit(if lite then 200 else 500)
	end)
	-- neblina: nubes de luz turquesa y azul muy tenues alrededor (la atmósfera del render)
	scene.Haze = {}
	local hazeRng = Random.new(11)
	for index = 1, (if lite then 4 else 9) do
		local h = anchorPart("Haze" .. index, folder)
		local az = hazeRng:NextNumber(0, TAU)
		local rad = hazeRng:NextNumber(3, 9)
		local offset = Vector3.new(math.cos(az) * rad, math.sin(az) * rad, hazeRng:NextNumber(-3, 3))
		local size = hazeRng:NextNumber(7, 14) * S
		local color = if index % 3 == 0 then Color3.fromRGB(60, 110, 230) else Color3.fromRGB(40, 170, 200)
		local _, label = billboard(h, art.Glow, size, color, 1)
		table.insert(scene.Haze, { Anchor = h, Label = label, Offset = offset, Phase = hazeRng:NextNumber(0, TAU) })
	end
	local burst = Instance.new("ParticleEmitter")
	burst.Texture = art.Mote
	burst.Color = ColorSequence.new(Color3.fromRGB(200, 255, 250))
	burst.LightEmission = 1
	burst.LightInfluence = 0
	burst.Size = NumberSequence.new(0.35, 0)
	burst.Lifetime = NumberRange.new(1.2, 2.4)
	burst.Speed = NumberRange.new(12, 40)
	burst.Drag = 2
	burst.SpreadAngle = Vector2.new(180, 180)
	burst.Rate = 0
	burst.Parent = heartAnchor
	scene.Burst = burst

	-- el portal (un disco de energía que gira) y la columna de luz que cae de él
	local portal = anchorPart("Portal", folder)
	portal.Size = Vector3.new(2.36 * S, 0.05, 2.36 * S)
	local portalGui = Instance.new("SurfaceGui")
	portalGui.Face = Enum.NormalId.Bottom -- se ve desde abajo (la cámara cae bajo el portal)...
	portalGui.LightInfluence = 0
	portalGui.Brightness = 3
	portalGui.CanvasSize = Vector2.new(512, 512)
	portalGui.Adornee = portal
	portalGui.Parent = portal
	local portalTop = portalGui:Clone()
	portalTop.Face = Enum.NormalId.Top -- ...y desde arriba
	portalTop.Parent = portal
	scene.Portal = portal
	scene.PortalImages = {}
	for _, gui in { portalGui, portalTop } do
		local image = Instance.new("ImageLabel")
		image.Size = UDim2.fromScale(1, 1)
		image.BackgroundTransparency = 1
		image.Image = art.Portal
		image.ImageColor3 = Color3.fromRGB(130, 235, 255)
		image.ImageTransparency = 1
		image.Parent = gui
		table.insert(scene.PortalImages, image)
	end

	scene.Columns = {}
	for _, spec in { { Radius = 0.62, Gain = 1 }, { Radius = 0.16, Gain = 3 } } do
		local top = Instance.new("Attachment")
		top.Parent = portal
		local bottom = Instance.new("Attachment")
		bottom.Parent = portal
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = top, bottom
		beam.Texture = art.Column
		beam.TextureMode = Enum.TextureMode.Wrap
		beam.TextureLength = 6 * S
		beam.TextureSpeed = -0.5
		beam.FaceCamera = true
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Brightness = 2 * spec.Gain
		beam.Segments = 24
		beam.Color = ColorSequence.new(if spec.Gain > 1 then WARM_WHITE else Color3.fromRGB(120, 235, 255))
		-- nace suave del portal y se apaga suave hacia abajo (sin cortes)
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.025, 0.15),
			NumberSequenceKeypoint.new(0.35, 0.15),
			NumberSequenceKeypoint.new(1, 1),
		})
		beam.Enabled = false
		beam.Parent = portal
		table.insert(scene.Columns, { Beam = beam, Top = top, Bottom = bottom, Radius = spec.Radius })
	end

	folder.Parent = workspace

	-- todas las texturas cargadas ANTES de empezar (si no, el portal o las almas salen negros);
	-- como mucho 6 s (después la cinemática empieza igual)
	local ids = {}
	for _, value in art do
		if type(value) == "table" then
			for _, id in value do
				table.insert(ids, id)
			end
		else
			table.insert(ids, value)
		end
	end
	local loaded = false
	task.spawn(function()
		pcall(function()
			game:GetService("ContentProvider"):PreloadAsync({ folder, table.unpack(ids) } :: { any })
		end)
		loaded = true
	end)
	local waitStart = os.clock()
	while not loaded and os.clock() - waitStart < 6 do
		task.wait()
	end

	function scene:Destroy()
		folder:Destroy()
	end
	return scene
end

--------------------------------------------------------------------------------
-- Luz general (capa de Intro/LightingLayer)
--------------------------------------------------------------------------------

function CrystalRitual.SetupLighting(layer, art, lite)
	local fx = {}
	local sky = layer.Sky
	sky.CelestialBodiesShown = false
	sky.StarCount = 0
	if art.Sky then
		sky.SkyboxBk = art.Sky.Bk
		sky.SkyboxDn = art.Sky.Dn
		sky.SkyboxFt = art.Sky.Ft
		sky.SkyboxLf = art.Sky.Lf
		sky.SkyboxRt = art.Sky.Rt
		sky.SkyboxUp = art.Sky.Up
	end
	local Lighting = game:GetService("Lighting")
	Lighting.ClockTime = 0
	Lighting.Brightness = 0
	Lighting.Ambient = Color3.fromRGB(6, 10, 16)
	Lighting.OutdoorAmbient = Color3.fromRGB(4, 8, 14)
	Lighting.EnvironmentDiffuseScale = 0.1
	Lighting.EnvironmentSpecularScale = 0.25 -- el cielo turquesa no debe teñir el oro
	Lighting.GlobalShadows = false
	local atmosphere = layer.Atmosphere
	atmosphere.Density = 0
	atmosphere.Haze = 0
	atmosphere.Glare = 0
	fx.Bloom = layer:Effect("BloomEffect", { Intensity = 0.9, Size = 34, Threshold = 0.85 })
	fx.Color = layer:Effect("ColorCorrectionEffect", { Saturation = 0.05, Contrast = 0.12 })
	if not lite then
		fx.Depth = layer:Effect("DepthOfFieldEffect", {
			FarIntensity = 0.25,
			NearIntensity = 0.15,
			FocusDistance = 40,
			InFocusRadius = 18,
		})
	end
	return fx
end

--------------------------------------------------------------------------------
-- Un fotograma
--------------------------------------------------------------------------------

local function place(scene, name, cfB: CFrame, sizeMul: number?)
	local item = scene.Parts[name]
	if not item then
		return
	end
	item.Part.CFrame = toWorld(scene.Origin, cfB * CFrame.new(item.Offset * item.Scale))
	if sizeMul then
		item.Part.Size = item.Size * S * item.Scale * math.max(sizeMul, 0.03)
	end
end

-- coloca una pieza de construcción sobre su pieza entera (misma escala por eje)
-- la línea que sube por la gota (0 = base, 1 = punta); llega a SKIN_SOFT por encima para terminar de fundir
local SKIN_SOFT = 0.14
-- el estallido: la piel se funde en SKIN_OUT s, los fragmentos nacen ya algo separados (SHARD_GAP m)
-- y el destello empieza FLASH_LEAD s antes, para que nunca se vea la gota entera de fragmentos lisos
local SKIN_OUT = 0.2
local SHARD_IN = 0.16
local SHARD_GAP = 0.07
local FLASH_LEAD = 0.12
local function skinFront(rise)
	return rise * (1 + SKIN_SOFT + 0.02) - 0.02
end

-- (las mallas de los trozos de aro llegan giradas media vuelta sobre su eje: sin corregir se ve su cara
-- de dentro, sin runas, como bloques oscuros mientras el aro se dibuja)
local PIECE_TURN = CFrame.Angles(0, math.pi, 0)
local function placePiece(entry, whole: BasePart, turned: boolean?)
	local src = Pieces.Sources[entry.Info.Source]
	local k = Vector3.new(whole.Size.X / src.Size.X, whole.Size.Y / src.Size.Y, whole.Size.Z / src.Size.Z)
	entry.Part.CFrame = whole.CFrame
		* CFrame.new(entry.Info.Offset * k)
		* (if turned then PIECE_TURN else CFrame.identity)
	entry.Part.Size = entry.Info.Size * k
end

local function setAlpha(scene, name, transparency)
	local item = scene.Parts[name]
	if item then
		item.Part.Transparency = transparency
		item.Part.LocalTransparencyModifier = 0
	end
end

-- Pone todo como está en el segundo t. Devuelve la cámara (CFrame) y el campo de visión.
function CrystalRitual.Apply(scene, fx, t, camera: Camera)
	local origin = scene.Origin
	local Lighting = game:GetService("Lighting")
	local a = awakeningLevel(t)

	-- flotar y girar despacio
	local life = smooth(seg(t, 20, 30))
	local floatOff = Vector3.new(0, 0, 0.07 * math.sin(t * 0.9) * life)
	local over = smooth(seg(t, 46, 47.8)) * (1 - smooth(seg(t, 47.8, 48.3)))
	floatOff += Vector3.new(math.sin(t * 61) + math.sin(t * 37.3), math.sin(t * 53.1), 0) * 0.008 * over
	local floatM = CFrame.new(floatOff)
	local yaw = aroundCenter(0.06 * math.max(0, t - 20))

	-- 2 · la primera luz: lejos, latiendo; crece mientras llegan las almas
	local seedOn = smooth(seg(t, 4, 6.5)) * (1 - smooth(seg(t, 21, 23.5)))
	local gather = smooth(seg(t, 12, 22))
	local beat = heartbeat(t)
	local far = 1 - smooth(seg(t, 10, 18))
	scene.Seed.CFrame = CFrame.new(origin + b2r(CORE + floatOff) * S)
	local seedSize = (lerp(1.6, 2.6, gather) + 1.6 * far) * 0.55 * S
	scene.SeedStar.Parent.Size = UDim2.fromScale(seedSize * (1 + 0.15 * beat), seedSize * (1 + 0.15 * beat))
	scene.SeedStar.ImageTransparency = 1 - seedOn * (0.55 + 0.35 * beat + 0.1 * gather)
	scene.SeedHalo.Parent.Size =
		UDim2.fromScale(seedSize * 2.4 * lerp(1, 0.55, gather), seedSize * 2.4 * lerp(1, 0.55, gather))
	scene.SeedHalo.ImageTransparency = 1 - seedOn * (0.35 + 0.2 * beat)

	-- 4 · el nacimiento: núcleo -> aristas de luz -> cristal -> filigrana -> perlas -> aros
	local coreGrow = smoother(seg(t, 20, 23))
	local edgeGrow = smoother(seg(t, 21.3, 25.5))
	local edgeGain = 0 -- (sin aristas previas: el cristal se genera de una pieza, de abajo arriba)
	local RISE0, RISE1 = 22.4, 27.6 -- la generación sube por la gota
	local rise = smoother(seg(t, RISE0, RISE1))
	local glassIn = smoother(seg(t, 27.2, 28.8))
	local fillIn = 0
	local ghost = 0
	local filigree = smoother(seg(t, 27.4, 28.9))
	local beads = filigree
	local broken = t >= SHATTER

	local crystalCF = floatM * yaw
	for _, name in
		{
			"Crystal",
			"Ridges",
			"FiligreeRope_Part1",
			"FiligreeRope_Part2",
			"FiligreeWire_Part1",
			"FiligreeWire_Part2",
			"Beads",
		}
	do
		local item = scene.Parts[name]
		if item then
			local mul = if name == "Ridges" then math.max(edgeGrow, 0.03) else nil
			place(scene, name, crystalCF * item.Base, mul)
		end
	end
	-- (en las grietas el cristal se aclara para que la luz de dentro se vea)
	local skinGone = smooth(seg(t, SHATTER, SHATTER + SKIN_OUT))
	local glassAlpha = if glassIn < 0.01 or skinGone >= 1
		then 1
		else lerp(lerp(lerp(1, 0.3, glassIn), 0.6, smooth(seg(t, 49.8, 50.5))), 1, skinGone)
	local skinItem = scene.Parts.CrystalSkin
	if skinItem then
		place(scene, "CrystalSkin", crystalCF * skinItem.Base)
		skinItem.Part.Transparency = glassAlpha
		if scene.Build and #scene.Build.Skin > 0 then
			-- la gota se genera de abajo arriba, franja a franja (la pieza entera llega al terminar)
			local building = t >= RISE0 and t < RISE1 + 0.15 and not broken
			if building or scene.Build.SkinShown then
				-- (frente suave: cada franja aparece fundida, brilla al cruzarla la luz y se asienta
				-- en la misma transparencia que la gota entera, así el relevo no se nota)
				local front = skinFront(rise)
				local count = Pieces.Sources.Skin.Count
				for _, entry in scene.Build.Skin do
					local h = (entry.Info.Index + 0.5) / count
					local d = front - h
					if building and d > 0 then
						placePiece(entry, skinItem.Part)
						local fade = smooth(math.clamp(d / SKIN_SOFT, 0, 1))
						entry.Part.Transparency = lerp(1, lerp(0.3, 0.02, math.exp(-d * 9)), fade)
						-- la franja del frente es luz pura (neón turquesa) y se enfría en vidrio
						entry.BaseColor = entry.BaseColor or entry.Part.Color
						entry.BaseMaterial = entry.BaseMaterial or entry.Part.Material
						local hot = d < SKIN_SOFT * 0.3
						entry.Part.Material = if hot then Enum.Material.Neon else entry.BaseMaterial
						entry.Part.Color = if hot then BIRTH_LIGHT else entry.BaseColor
						if hot then
							local light = lerp(1, 0.3, smooth(math.clamp(d / (SKIN_SOFT * 0.08), 0, 1)))
							entry.Part.Transparency =
								lerp(light, 0.8, smooth(seg(d, SKIN_SOFT * 0.12, SKIN_SOFT * 0.3)))
						end
					else
						entry.Part.Transparency = 1
					end
				end
				scene.Build.SkinShown = building
			end
			skinItem.Part.Transparency = if t < RISE1 + 0.1 and not broken
				then 1
				else (if skinGone >= 1 then 1 else lerp(0.3, 1, skinGone))
		end
		-- (el brillo propio sube con el vidrio: si no, se enciende de golpe)
		if scene.SkinLook then
			scene.SkinLook.EmissiveStrength = scene.SkinEmissive * (if broken then 1 else glassIn ^ 1.6)
		end
		setAlpha(scene, "Crystal", 1) -- (la malla sin UVs ya no se ve)
	else
		setAlpha(scene, "Crystal", glassAlpha)
	end
	setAlpha(scene, "Ridges", if edgeGain <= 0.002 then 1 else 1 - edgeGain * 0.9)
	for _, name in { "FiligreeWire_Part1", "FiligreeWire_Part2" } do
		setAlpha(scene, name, if broken then 1 else 1 - filigree)
	end
	-- el cordón trenzado: solo con la malla importada a escala x10 (atributo CleanMesh); la de tamaño real
	-- tiene hebras de menos de 3 mm, Roblox suelda sus vértices y salen pinchos
	for _, name in { "FiligreeRope_Part1", "FiligreeRope_Part2" } do
		local item = scene.Parts[name]
		local _ = item
		setAlpha(scene, name, 1) -- (incluso a escala x10 Roblox lo dibuja con pinchos: fuera)
	end
	setAlpha(scene, "Beads", if broken or beads < 0.01 then 1 else 1 - beads)

	-- el aura: el fantasma del nacimiento y luego la energía que crece con el despertar
	if scene.Aura and scene.Parts.Crystal then
		scene.Aura.CFrame = scene.Parts.Crystal.Part.CFrame
		-- (solo el fantasma del nacimiento: encima del vidrio el campo de fuerza parpadea)
		local energy = 0.45 * ghost * (1 - glassIn)
		scene.Aura.Transparency = if broken or energy < 0.01 then 1 else 1 - math.min(energy, 0.4)
	end

	-- corazón: crece desde un punto, late; al final cae por la columna
	local drop = CFrame.new(0, 0, heartDrop(t))
	for _, name in { "Heart", "Nucleus" } do
		local item = scene.Parts[name]
		if item then
			place(scene, name, drop * crystalCF * item.Base, math.max(coreGrow, 0.03))
			-- (el corazón lleva horneado el de Blender, facetas y núcleo incluidos: opaco)
			item.Part.Transparency = if coreGrow < 0.03 then 1 else 0
		end
	end
	local hp = heartPos(t)
	if scene.Fill and skinItem then
		local skinCF = skinItem.Part.CFrame
		local heartW = origin + b2r(hp + Vector3.new(0, 0, floatOff.Z)) * S
		local k = lerp(0.1, 0.97, fillIn)
		scene.Fill.Size = skinItem.Size * S * k
		scene.Fill.CFrame = skinCF.Rotation + heartW:Lerp(skinCF.Position, fillIn)
		local fillOn = smooth(seg(t, 22.6, 23.4)) * (1 - smooth(seg(t, 28, 30.5)))
		scene.Fill.Transparency = 1
		local _ = fillOn
	end
	scene.HeartAnchor.CFrame = CFrame.new(origin + b2r(hp + Vector3.new(0, 0, floatOff.Z)) * S)
	local nucleusGain = (1.5 + 24 * a ^ 1.3) / 25
	local soul = smooth(seg(t, SHATTER - 0.3, SHATTER + 0.8))
	scene.HeartLight.Brightness = coreGrow * (0.6 + 3 * nucleusGain) + soul * 4
	-- la luz interior: llena el cristal desde el corazón (el render la tiene por la luz volumétrica)
	scene.HeartGlow.ImageTransparency = 1
		- math.clamp(coreGrow * (0.25 + 0.45 * nucleusGain) + soul * (0.6 + 0.3 * heartbeat(t)), 0, 1)
	local glowSize = (if broken then 2.2 else lerp(2.4, 4.2, nucleusGain)) * S
	scene.HeartGlowGui.Size = UDim2.fromScale(glowSize, glowSize)

	-- luces de la escena: suben con el despertar
	-- (luces doradas suaves: más fuertes tiñen de oro el cristal turquesa)
	scene.GoldKey.Brightness = 0.3 + 1.0 * a ^ 1.4
	scene.GoldFill.Brightness = 0.15 + 0.45 * a ^ 1.4
	scene.RimTeal.Brightness = 0.15 + 0.6 * a ^ 1.5

	-- 5 · aros: aparecen con su arco de luz, giran con el poder; 8 · se bloquean en una puerta;
	-- 11 · se tumban en un portal vivo bajo el corazón
	local prec = aroundCenter(0.035 * math.max(0, t - 26))
	local gateDir = Vector3.new(math.sin(math.rad(Data.Consts.GateAz)), -math.cos(math.rad(Data.Consts.GateAz)), 0)
	local up = Vector3.new(0, 0, 1)
	local gate = CFrame.fromMatrix(Vector3.zero, up:Cross(gateDir), up, gateDir)
	local lock = smoother(seg(t, 47.9, 49.3))
	for ringName, ring in Data.Rings do
		local item = scene.Parts[ringName]
		if not item then
			continue
		end
		local m = floatM * prec * item.Base * CFrame.Angles(0, 0, ringAngle(t, ring.Speed))
		if lock > 0 then
			local rot = m.Rotation:Lerp(gate, lock)
			local loc = m.Position
			local t0 = SHATTER + 0.1 + ring.PortalDelay
			local f = smoother(seg(t, t0, t0 + 1.5))
			if f > 0 then
				rot = rot:Lerp(CFrame.identity, f)
				local settle = math.max(0, t - t0 - 1)
				local wob = 0.16 * math.sin(5.5 * (t - t0)) * math.exp(-1.3 * settle) * smooth(seg(t, t0, t0 + 0.5))
				rot = rot * CFrame.fromAxisAngle(Vector3.xAxis, wob)
				local spin = ring.PortalSpin
					* TAU
					* 0.22
					* smooth(seg(t, t0 + 0.8, t0 + 2.2))
					* math.max(0, t - t0 - 0.8)
				rot = CFrame.Angles(0, 0, spin) * rot
				loc = loc:Lerp(Vector3.new(0, 0, PORTAL_Z), f)
			end
			m = CFrame.new(loc) * rot
		end
		local sweep = smoother(seg(t, ring.Sweep[1], ring.Sweep[2]))
		-- el aro real aparece cuando el trazo casi ha cerrado el círculo
		local done = smooth(seg(sweep, 0.88, 1))
		local ringPieces = scene.Build and scene.Build.Rings[ringName]
		if ringPieces then
			done = if sweep >= 0.999 then 1 else 0
		end
		local alpha = if done <= 0.001 then 1 else 1 - done
		place(scene, ringName, m)
		setAlpha(scene, ringName, alpha)
		if ringPieces then
			-- el aro crece en arco: sus propios trozos aparecen uno tras otro alrededor
			local drawing = sweep > 0.001 and sweep < 0.999
			local runeItem = scene.Parts[ringName .. "Runes"]
			if runeItem then
				place(scene, ringName .. "Runes", m)
			end
			-- la franja de runas se dibuja a la vez que el oro (si no, el aro se ve hueco hasta cerrarse);
			-- las runas no se forjan: entran ya con su textura
			local runePieces = scene.Build.Rings[ringName .. "Runes"]
			for _, group in { ringPieces, runePieces or {} } do
				local isRunes = group ~= ringPieces
				local whole = if isRunes then (runeItem and runeItem.Part) else item.Part
				for _, entry in group do
					local count = Pieces.Sources[entry.Info.Source].Count
					local reach = sweep * (count + 8) -- (+8: la punta se ha enfriado cuando llega el aro entero)
					if drawing and whole and entry.Info.Index < reach then
						-- la punta del arco se forja: entra fundida (oro neón) y se enfría a metal
						local behind = reach - entry.Info.Index
						entry.BaseColor = entry.BaseColor or entry.Part.Color
						entry.BaseMaterial = entry.BaseMaterial or entry.Part.Material
						local heat = if isRunes then 0 else 1 - smooth(math.clamp((behind - 0.5) / 7, 0, 1))
						placePiece(entry, whole, true)
						entry.Part.Transparency = lerp(0.7, 0, smooth(math.clamp(behind, 0, 1)))
						-- (con textura horneada el neón sale NEGRO: entonces se tiñe la textura y no se cambia el material)
						local look = entry.Part:FindFirstChildOfClass("SurfaceAppearance")
						if look then
							entry.BaseLook = entry.BaseLook or look.Color
							look.Color = entry.BaseLook:Lerp(FORGE_HOT, heat)
						else
							entry.Part.Material = if heat > 0.3 then Enum.Material.Neon else entry.BaseMaterial
							entry.Part.Color = entry.BaseColor:Lerp(FORGE_HOT, if heat > 0.3 then heat else 0)
						end
						entry.Shown = true
					elseif entry.Shown then
						entry.Part.Transparency = 1
						entry.Part.Material = entry.BaseMaterial or entry.Part.Material
						entry.Part.Color = entry.BaseColor or entry.Part.Color
						local look = entry.Part:FindFirstChildOfClass("SurfaceAppearance")
						if look and entry.BaseLook then
							look.Color = entry.BaseLook
						end
						entry.Shown = false
					end
				end
			end
		end
		local draw = scene.RingDraw[ringName]
		if draw then
			-- (con piezas de construcción el aro ya se dibuja con ellas: el trazo viejo salía como bloques negros)
			local drawing = sweep > 0.001 and done < 1 and not ringPieces
			if drawing or draw.Shown then
				local ringCF = item.Part.CFrame
				local count = #draw.Segs
				local reach = sweep * count
				for index, part in draw.Segs do
					local visible = drawing and index - 1 < reach
					if visible then
						local theta = (index - 0.5) / count * TAU
						part.CFrame = ringCF * CFrame.Angles(0, -theta, 0) * CFrame.new(draw.Radius, 0, 0)
						local head = math.clamp(1 - (reach - index) / 4, 0, 1)
						part.Material = if head > 0.2 then Enum.Material.Neon else Enum.Material.Metal
						part.Color = item.Part.Color:Lerp(Color3.fromRGB(255, 236, 170), head)
						part.Transparency = done
					else
						part.Transparency = 1
					end
				end
				draw.Shown = drawing
			end
		end
		local runes = scene.Parts[ringName .. "Runes"]
		if runes then
			place(scene, ringName .. "Runes", m)
			runes.Part.Transparency = alpha
		end
		if ringName == "RingOuter" then
			for _, kid in { "OuterBezels", "OuterGems" } do
				place(scene, kid, m)
				setAlpha(scene, kid, if t < 30 then 1 else (if kid == "OuterGems" then 0.25 else 0))
			end
		end
	end

	-- 3 · las almas: llegan en espiral, entran en el corazón y desaparecen (con un anillo de luz)
	for _, soulFx in scene.Souls do
		local s = soulFx.Data
		local alive = t >= s.Ts and t <= s.Ts + 0.8 * s.Dur
		if alive then
			local u = (t - s.Ts) / s.Dur
			local fade = smooth(seg(u, 0, 0.12)) * (1 - smooth(seg(u, 0.68, 0.79)))
			local flick = 1 + s.Flicker * math.sin(t * 7.3 + s.Fph) * math.sin(t * 2.1 + s.Fph)
			local g = s.Bright * fade * flick * (1 + 0.8 * smooth(seg(t, 20, 28)))
			local head = soulPos(s, t)
			local behind = soulPos(s, math.max(s.Ts, t - 0.08))
			local world = origin + b2r(head) * S
			soulFx.Anchor.CFrame = CFrame.new(world)
			-- la cola apunta hacia atrás en pantalla
			local p0 = camera:WorldToViewportPoint(world)
			local p1 = camera:WorldToViewportPoint(origin + b2r(behind) * S)
			local dx, dy = p1.X - p0.X, p1.Y - p0.Y
			if dx * dx + dy * dy > 0.01 then
				soulFx.Spin.Rotation = math.deg(math.atan2(dx, -dy))
			end
			local frame = (math.floor(t * 12) + soulFx.Frame) % 16
			soulFx.Flame.ImageRectOffset = Vector2.new((frame % 4) * 128, (frame // 4) * 256)
			-- al acercarse al corazón se encogen y se apagan: entran una a una, sin amontonarse
			local near = smooth(seg(u, 0.4, 0.74))
			local gui = soulFx.Spin.Parent
			soulFx.BaseSize = soulFx.BaseSize or gui.Size
			gui.Size =
				UDim2.fromScale(soulFx.BaseSize.X.Scale * (1 - 0.7 * near), soulFx.BaseSize.Y.Scale * (1 - 0.7 * near))
			soulFx.Flame.ImageTransparency = 1 - math.clamp(0.1 + g / 10, 0, 0.85) * fade * (1 - 0.6 * near)
			gui.Brightness = (1.5 + g * 0.25) * (1 - 0.5 * near)
			soulFx.Sparks.Rate = if scene.Lite then 0 else 6 * fade
			soulFx.Core.CFrame = CFrame.new(world)
			soulFx.Core.Transparency = 1 - math.clamp(0.3 + g / 6, 0, 1) * fade
			soulFx.Halo.ImageTransparency = 1 - math.clamp(0.15 + g / 14, 0, 0.5) * fade * (1 - 0.8 * near)
			soulFx.Wisps.Rate = if scene.Lite then 0 else 22 * fade
			if not soulFx.Trail.Enabled then
				soulFx.Trail:Clear()
				soulFx.Trail.Enabled = true
			end
		else
			soulFx.Flame.ImageTransparency = 1
			soulFx.Sparks.Rate = 0
			soulFx.Trail.Enabled = false
			soulFx.Core.Transparency = 1
			soulFx.Halo.ImageTransparency = 1
			soulFx.Wisps.Rate = 0
		end
		local fl0 = s.Ts + 0.72 * s.Dur
		if t >= fl0 and t <= fl0 + 0.5 then
			local fl = seg(t, fl0, fl0 + 0.5)
			soulFx.FlashAnchor.CFrame = CFrame.new(origin + b2r(soulPos(s, s.Ts + 0.75 * s.Dur)) * S)
			local size = lerp(0.04, 0.22 + 2.5 * s.Size, fl ^ 0.5) * 2 * S
			soulFx.FlashGui.Size = UDim2.fromScale(size, size)
			soulFx.Flash.ImageTransparency = 1 - math.clamp(s.Bright / 9 * 1.1 * (1 - fl) ^ 2 + 0.2 * (1 - fl), 0, 1)
		else
			soulFx.Flash.ImageTransparency = 1
		end
	end

	-- 5 · los flujos de poder rodean el cristal
	local flowOn = smooth(seg(t, 30, 33)) * (1 - smooth(seg(t, 46, 47)))
	for i, flow in scene.Flows do
		local k = i - 1
		local cyc = (k * 0.37 + (0.11 + 0.03 * k) * math.max(0, t - 30) * (1 + 1.2 * smooth(seg(t, 36, 42)))) % 1.25
		local vis = flowOn * smooth(seg(cyc, 0, 0.1)) * (1 - smooth(seg(cyc, 0.88, 1)))
		local on = vis > 0.01
		if on then
			local n = #flow.Path
			local x = clamp01(cyc) * (n - 1)
			local j = math.min(math.floor(x), n - 2)
			local p = flow.Path[j + 1]:Lerp(flow.Path[j + 2], x - j)
			flow.Head.CFrame = CFrame.new(origin + b2r(p) * S)
		end
		-- (la estela no debe dibujar el salto del final del recorrido al principio)
		if flow.Trail.Enabled ~= on then
			flow.Trail.Enabled = on
			if on then
				flow.Trail:Clear()
			end
		end
		flow.Trail.Transparency = NumberSequence.new(1 - 0.95 * vis, 1)
		flow.Glow.ImageTransparency = 1 - vis * 0.25 -- (solo un brillo leve: la estela es el flujo, no una bola)
	end

	-- 6 · el polvo: más vivo con el despertar
	scene.Motes.Rate = (if scene.Lite then 15 else 45) * (0.3 + 1.7 * a)
	local voidIn = smooth(seg(t, 1, 6)) * (1 - smooth(seg(t, 55, 56)))
	for _, haze in scene.Haze do
		local drift = Vector3.new(math.sin(t * 0.05 + haze.Phase), math.cos(t * 0.04 + haze.Phase), 0) * 0.6
		haze.Anchor.CFrame = CFrame.new(origin + b2r(CENTER + haze.Offset + drift) * S)
		haze.Label.ImageTransparency = 1 - voidIn * (0.1 + 0.04 * math.sin(t * 0.3 + haze.Phase) + 0.05 * a)
	end

	-- destellos en las facetas: el brillo de la talla
	local glint = if broken then 0 else glassIn
	local GM = crystalCF * CRYSTAL_BASE
	for _, g in scene.Glints do
		local blink = math.max(0, math.sin(t * g.Speed + g.Phase)) ^ 10
		g.Anchor.CFrame = toWorld(origin, CFrame.new(GM * g.C))
		g.Label.ImageTransparency = 1 - glint * blink * 0.95
		g.Label.Rotation = t * 25 + g.Phase * 30
	end

	-- 9 · grietas de luz desde el corazón (tres etapas que se encadenan)
	local crackR = lerp(0, 2.6, smoother(seg(t, 50, 51.5)))
	local crack = smooth(seg(t, 50, 50.6)) * (1 + 0.35 * math.sin(t * 31))
	crack = crack * (1 - 0.88 * smooth(seg(t, SHATTER, 52.3)))
	local stages = { 0.8, 1.6, 2.6 }
	for k = 1, 3 do
		local name = "CrackShell" .. k
		local item = scene.Parts[name]
		if item then
			place(scene, name, crystalCF * item.Base)
			local lo = if k == 1 then 0 else stages[k - 1]
			local show = smooth(seg(crackR, lo, stages[k]))
				* (if k < 3 then 1 - smooth(seg(crackR, stages[k], stages[k] + 0.4)) else 1)
			local v = math.clamp(crack * show * (1 - skinGone), 0, 1)
			item.Part.Transparency = if v < 0.01 then 1 else 1 - v
		end
	end

	-- 10 · el estallido: el cristal se convierte en sus propias facetas; el corazón sobrevive
	local shardsOn = t >= SHATTER and t <= 55.9
	if shardsOn then
		local M = crystalMatrix(SHATTER)
		local Mr = M.Rotation
		local heartC = heartPos(SHATTER)
		local b = 1 - (1 - seg(t, SHATTER, SHATTER + 1.1)) ^ 3
		for _, shard in scene.Shards do
			local info = shard.Info
			local cw = M * info.C
			local nw = Mr * info.N
			local d = ((cw - heartC).Unit + 0.3 * nw).Unit
			local p1 = cw + d * (info.Vel * b + SHARD_GAP)
			local u2 = smoother(seg(t, 52.3 + 0.5 * info.R1, 55.3))
			local th = math.atan2(p1.Y, p1.X) + TAU * info.Turns * u2
			local rad = lerp(Vector2.new(p1.X, p1.Y).Magnitude, 0.15 + 0.85 * info.R2, smoother(seg(u2, 0, 0.7)))
			local z = lerp(p1.Z, PORTAL_Z, smoother(seg(u2, 0, 0.6))) - 14 * info.R2 * smooth(seg(u2, 0.55, 1))
			local pos = Vector3.new(rad * math.cos(th), rad * math.sin(th), z)
			local fade = 1 - smooth(seg(t, 54.6 + 0.5 * info.R1, 55.8))
			local rot = CFrame.fromAxisAngle(info.Axis, info.Spin * (t - SHATTER) * (1 - 0.5 * u2))
			local k = math.max(fade, 0.06)
			shard.Part.CFrame = toWorld(origin, CFrame.new(pos) * rot * Mr)
			shard.Part.Size = shard.Size * S * k
			-- (aparecen fundidos mientras la piel se va: el relevo es un cruce, no un corte)
			local appear = smooth(seg(t, SHATTER, SHATTER + SHARD_IN))
			shard.Part.Transparency = lerp(1, lerp(0.2, 0.55, smooth(seg(t, SHATTER, 52.4))), appear)
		end
	elseif t >= RISE0 and t <= 29 and not scene.Build then
		-- 4b · el cristal se genera de abajo arriba: cada faceta se enciende en su sitio al pasar la línea
		local M = crystalCF * CRYSTAL_BASE
		local Mr = M.Rotation
		local front = rise * 1.08 - 0.04
		local after = smooth(seg(t, 27.6, 28.9))
		for _, shard in scene.Shards do
			local d = front - shard.H
			if d < 0 or after >= 1 then
				shard.Part.Transparency = 1
				continue
			end
			local flash = math.exp(-d * 14)
			shard.Part.CFrame = toWorld(origin, CFrame.new(M * shard.Info.C) * Mr)
			shard.Part.Size = shard.Size * S
			shard.Part.Color = BIRTH_TEAL:Lerp(BIRTH_WHITE, flash)
			shard.Part.Transparency = lerp(lerp(0.35, 0.05, flash), 1, after)
		end
		scene.ShardsShown = true
		scene.Rising = true
	elseif scene.ShardsShown ~= false then
		for _, shard in scene.Shards do
			shard.Part.Transparency = 1
			shard.Part.Color = SHARD_TEAL
		end
	end
	if not (t >= RISE0 and t <= 29) or shardsOn or scene.Build then
		scene.ShardsShown = shardsOn
	end
	if scene.Rising and t > 29 then
		scene.Rising = false
		for _, shard in scene.Shards do
			shard.Part.Color = SHARD_TEAL
		end
	end
	-- la línea de luz que sube
	local scanOn = if t >= RISE0 and t <= RISE1 + 0.4
		then smooth(seg(t, RISE0, RISE0 + 0.3)) * (1 - smooth(seg(t, RISE1, RISE1 + 0.4)))
		else 0
	if scanOn > 0.01 and not scene.Build then
		local h = math.clamp(rise * 1.08 - 0.04, 0, 1)
		local b = math.clamp(math.floor(h * 15), 0, 14)
		local radius = (scene.RadiusAt[b] or 0.1) * 1.06
		local z = scene.ZLo + h * (scene.ZHi - scene.ZLo)
		local M = crystalCF * CRYSTAL_BASE
		scene.Scan.CFrame = toWorld(origin, M * CFrame.new(0, 0, z) * CFrame.Angles(0, -math.pi / 2, 0))
		scene.Scan.Size = Vector3.new(0.02 * S, radius * 2 * S, radius * 2 * S)
		scene.Scan.Transparency = 1 - 0.75 * scanOn
	else
		scene.Scan.Transparency = 1
	end

	local burstE = if t < SHATTER
		then smooth(seg(t, SHATTER - FLASH_LEAD, SHATTER))
		else math.exp(-(t - SHATTER) / 0.35)
	scene.BurstLight.Brightness = 12 * burstE + 1.5 * smooth(seg(t, 52.5, 55))
	if broken and not scene.BurstDone then
		scene.BurstDone = true
		scene.Burst:Emit(if scene.Lite then 60 else 180)
	elseif not broken then
		scene.BurstDone = false
	end

	-- 11 · el portal
	local po = smoother(seg(t, SHATTER + 0.7, SHATTER + 2))
	local portalSize = 2.36 * (0.4 + 0.6 * po) * S
	scene.Portal.Size = Vector3.new(portalSize, 0.05, portalSize)
	scene.Portal.CFrame = CFrame.new(origin + b2r(Vector3.new(0, 0, PORTAL_Z + 0.01)) * S)
	for _, image in scene.PortalImages do
		image.ImageTransparency = if po < 0.01 then 1 else 1 - math.clamp(0.9 * po, 0, 1)
		image.Rotation = math.deg(1.4 * t)
	end
	for _, image in scene.PortalImages do
		(image.Parent :: SurfaceGui).Brightness = 2 + 2 * po + 6 * smooth(seg(t, 55, 56))
	end

	-- la columna de luz cae del portal hacia la oscuridad (bordes suaves)
	local grow = smoother(seg(t, 52.5, 54.3))
	for _, column in scene.Columns do
		column.Beam.Enabled = grow >= 0.01
		local width = 2 * column.Radius * (0.3 + 0.7 * grow) * S
		column.Beam.Width0, column.Beam.Width1 = width, width
		column.Top.Position = Vector3.zero
		column.Bottom.Position = Vector3.new(0, -(70 * grow + 0.01) * S, 0)
		column.Beam.Brightness = (if column.Radius < 0.3 then 3 else 1) * (1.5 + 2 * grow + 4 * smooth(seg(t, 55, 56)))
	end

	-- exposición: el aliento contenido, el destello del estallido y el blanco final
	-- (el destello sube justo antes del estallido y tapa el relevo piel -> fragmentos)
	local flash = if t < SHATTER
		then 1.1 * smooth(seg(t, SHATTER - FLASH_LEAD, SHATTER))
		else 1.1 * math.exp(-(t - SHATTER) / 0.3)
	local dip = -0.35 * smooth(seg(t, 48.3, 49)) * (1 - smooth(seg(t, 49.6, 50.2)))
	Lighting.ExposureCompensation = dip + flash + 2.2 * smooth(seg(t, 55, 56)) ^ 1.5
	if fx.Bloom then
		fx.Bloom.Intensity = 0.9 + 1.2 * burstE + 0.8 * smooth(seg(t, 54.5, 56))
	end

	-- 12 · la cámara del render
	local camCF, fov = renderCamera(origin, t)
	if fx.Depth then
		fx.Depth.FocusDistance = (camCF.Position - scene.HeartAnchor.Position).Magnitude
		fx.Depth.InFocusRadius = math.max(6, 0.45 * fx.Depth.FocusDistance)
	end
	return camCF, fov
end

-- Para el puente al creador: dónde está el corazón (tu alma) y cuánto brilla
function CrystalRitual.HeartWorld(scene)
	return scene.HeartAnchor.Position
end

-- Ritmo: el tramo entre el nacimiento y las grietas (33-50 s del render) va más rápido en el juego.
-- (frenaba ya a los 47 s: el cristal tardaba en estallar; ahora frena justo cuando salen las grietas)
-- FromReal(segundos reales) -> segundo del render; RealEnd = segundos reales hasta el blanco final.
local function speedAt(tc)
	return 1 + 1.6 * smooth(seg(tc, 32, 34.5)) * (1 - smooth(seg(tc, 49.6, 50.8)))
end
local WARP_STEP = 1 / 120
local warpTable = { 0 }
do
	local tc = 0
	while tc < CrystalRitual.End do
		tc += WARP_STEP * speedAt(tc)
		table.insert(warpTable, tc)
	end
end
CrystalRitual.RealEnd = (#warpTable - 1) * WARP_STEP
function CrystalRitual.FromReal(tr: number): number
	local x = math.clamp(tr / WARP_STEP, 0, #warpTable - 1)
	local i = math.min(math.floor(x), #warpTable - 2)
	return warpTable[i + 1] + (warpTable[i + 2] - warpTable[i + 1]) * (x - i)
end

return CrystalRitual
