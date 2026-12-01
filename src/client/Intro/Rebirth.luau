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
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local IntroConfig = require(script.Parent.IntroConfig)
local LightingLayer = require(script.Parent.LightingLayer)
local RebirthVoid = require(script.Parent.RebirthVoid)
local Void = require(script.Parent.Void)

local Creator = script.Parent.Parent:WaitForChild("CharacterCreator")
local CreatorArt = require(Creator:WaitForChild("Art"))
local Preview = require(Creator:WaitForChild("Preview"))
local Stage = require(Creator:WaitForChild("Stage"))

local Rebirth = {}

local VOID_ORIGIN = CFrame.new(0, 220, -9000) -- muy lejos del mundo y del creador

-- Tiempos de A6 (segundos de la cinemática)
local T = {
	VoidEnd = RebirthVoid.End, -- 32.4: pantalla en blanco, se cambia de escenario
	WhiteFadeStart = 32.7,
	WhiteFadeEnd = 34.2,
	RingsLand = 34.3, -- los anillos encajan en las runas
	RingsGone = 35.3,
	DropStart = 33.7,
	Landing = 35.5, -- la gota toca la plataforma
	ShapeStart = 35.7, -- la silueta se alza (pies -> cabeza)
	ShapeEnd = 38.3,
	RevealStart = 38.5, -- la silueta se aclara: el cuerpo inicial
	RevealEnd = 40.2,
	CameraEnd = 40.3, -- la cámara llega al encuadre del creador
	End = 40.6,
}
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

local function buildShaping(art)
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

local function applyShaping(shaping, screen, t, dt, now)
	local floor = shaping.Floor
	Stage.Update(now) -- (el menú está escondido: las runas y faroles los mueve la cinemática)
	local framing, framingFov = creatorFraming(dt)

	-- Del blanco a una niebla aguamarina y a la imagen
	local white = seg(t, T.WhiteFadeStart, T.WhiteFadeEnd)
	screen:SetOverlay(WHITE:Lerp(MIST, smooth(white)), smooth(white))

	-- Los anillos de oro bajan y encajan en las runas del creador (mismo giro: now * velocidad)
	local land = smooth(seg(t, T.VoidEnd, T.RingsLand))
	local gone = smooth(seg(t, T.RingsLand + 0.1, T.RingsGone))
	for index, ring in shaping.Rings do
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
	local seedAlpha = smooth(seg(t, T.DropStart, T.DropStart + 0.5)) * (1 - smooth(seg(t, T.Landing, T.Landing + 0.4)))
	shaping.Drop.Transparency = 1 - seedAlpha
	shaping.DropGlow.ImageTransparency = 1 - 0.8 * seedAlpha
	shaping.DropLight.Brightness = 3 * seedAlpha + (if landed then 4 * (1 - seg(t, T.Landing, 37)) else 0)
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
	local direction = Vector3.new(
		math.cos(elevation) * math.sin(azimuth),
		math.sin(elevation),
		math.cos(elevation) * math.cos(azimuth)
	)
	local position = pivot + floor:VectorToWorldSpace(direction * distance)
	local finalTarget = framing.Position + framing.LookVector * 10
	local target = (floor.Position + Vector3.new(0, 0.5, 0)):Lerp(finalTarget, smooth(u))
	local camera = CFrame.lookAt(position, target)
	local fov = lerp(50, framingFov, u)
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
			end)
			shaping = nil
		end
		-- El creador toma el control (su menú vuelve a mover la cámara, las runas y el cuerpo)
		pcall(ctx.Prepare)
		ctx.Log("Parte A:", reason, string.format("a los %.1f s", os.clock() - started))
		done:Fire()
	end

	local ok, problem = pcall(function()
		scene = Void.Build(VOID_ORIGIN, art, lite)
		scene.Folder.Parent = Workspace
		layer = LightingLayer.Push()
		fx = RebirthVoid.SetupLighting(layer, lite)
		camera.CameraType = Enum.CameraType.Scriptable
	end)
	if not ok then
		warn("[Cinemática] No se pudo preparar la Parte A:", problem)
		finish("error al preparar")
		done:Destroy()
		return
	end
	ctx.Log("Parte A: escena lista" .. (if lite then " (modo ligero)" else ""))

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
			local backdrop = smooth(seg(t, 4.5, 9.5))
			screen:SetBackdrop(backdrop)

			local cameraCFrame, fov
			if t < T.VoidEnd then
				cameraCFrame, fov = RebirthVoid.Apply(scene, layer, fx, t, now)
				-- Estallido: blanco del nacimiento
				screen:SetOverlay(WHITE, 1 - smooth(seg(t, 31.85, T.VoidEnd)))
			else
				if not shaping then
					-- Bajo el blanco: fuera el mar, vuelve la luz del creador, empieza A6
					teardownVoid()
					shaping = buildShaping(art)
					ctx.Log("Parte A: A6 (dar forma) en el escenario del creador")
				end
				cameraCFrame, fov = applyShaping(shaping, screen, t, dt, now)
				if t >= T.End then
					finish("fin")
					return
				end
			end
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = cameraCFrame
			camera.FieldOfView = fov
			if scene and backdrop < 1 then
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

return Rebirth
