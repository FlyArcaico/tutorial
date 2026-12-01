-- Parte A, planos A1-A5 ("el mar entre mundos"), según el guion aprobado.
-- Todo se calcula SOLO a partir del segundo "t" de la cinemática (sin estado acumulado):
-- cualquier fotograma se puede reproducir igual (para revisar, saltar o probar en Studio).
--
--   A1  0    - 4.5   Nada: oscuridad total y un punto de luz que late débil
--   A2  4.5  - 12    El mar entre mundos: la oscuridad se aclara, horizonte y estrellas
--   A3  12   - 20    Ecos: 5 luces ámbar (recuerdos) salen del agua y se van
--   A4  20   - 27    La llamada: la gota de luz, latido estable, anillos de runas de oro
--   A5  27   - 32.4  El nacimiento: ascenso, la onda y el amanecer aguamarina, el
--                    aliento contenido, silencio... y el estallido de luz
-- (A6 "Dar forma" ocurre ya en el escenario del creador: Intro/Rebirth.luau)
local RebirthVoid = {}

RebirthVoid.End = 32.4 -- a partir de aquí la pantalla está en blanco y empieza A6

local DROP = Vector3.new(0, 3, -120) -- la gota, respecto al origen del mar (A1-A3: en el horizonte)
-- A4 "la llamada": la gota VIENE hacia ti (no es la cámara la que se acerca) y se detiene en
-- el centro de los anillos de runas; desde ahí ocurre todo A5.
local ARRIVE = Vector3.new(0, 3, -62)
local APPROACH_START, APPROACH_END = 20, 24.3

--------------------------------------------------------------------------------
-- Ayudas
--------------------------------------------------------------------------------

local function clamp01(x)
	return math.clamp(x, 0, 1)
end

local function seg(t, a, b) -- 0..1 entre a y b
	return clamp01((t - a) / (b - a))
end

local function smooth(x) -- suave al empezar y al terminar
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end

local function easeOut(x)
	x = clamp01(x)
	return 1 - (1 - x) ^ 3
end

local function easeIn(x)
	x = clamp01(x)
	return x * x * x
end

local function lerp(a, b, x)
	return a + (b - a) * x
end

local function lerpColor(a, b, x)
	return a:Lerp(b, clamp01(x))
end

local function catmull(p0, p1, p2, p3, u)
	local u2, u3 = u * u, u * u * u
	return 0.5 * ((2 * p1) + (p2 - p0) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u2 + (3 * p1 - p0 - 3 * p2 + p3) * u3)
end

-- Curva suave por puntos clave { {t, valor}, ... } (Vector3 o número)
local function sample(keys, t)
	if t <= keys[1][1] then
		return keys[1][2]
	end
	for i = 1, #keys - 1 do
		local a, b = keys[i], keys[i + 1]
		if t <= b[1] then
			local u = (t - a[1]) / (b[1] - a[1])
			local p0 = (keys[i - 1] or a)[2]
			local p3 = (keys[i + 2] or b)[2]
			return catmull(p0, a[2], b[2], p3, u)
		end
	end
	return keys[#keys][2]
end

-- Dónde está la gota (sin el flotar ni el ascenso) en el segundo t
local function dropBase(t)
	return DROP:Lerp(ARRIVE, smooth(seg(t, APPROACH_START, APPROACH_END)))
end

-- Latido: "pum-pum" dentro de cada ciclo (fase 0..1)
local function beat(phase)
	local function bump(x, c, w)
		local d = (x - c) / w
		return math.exp(-d * d)
	end
	return bump(phase, 0.08, 0.035) + 0.6 * bump(phase, 0.24, 0.04)
end

-- A1-A3: débil e irregular (cada 1.25 s con un pequeño desfase). Desde 21.5: estable (0.92 s).
-- (Si se añaden sonidos de latido, conviene que sus bucles tengan estos mismos periodos.)
local WEAK_START, WEAK_PERIOD = 2.5, 1.25
local STEADY_START, STEADY_PERIOD = 21.5, 0.92
local function heartbeat(t)
	if t < WEAK_START then
		return 0
	elseif t < STEADY_START then
		local n = math.floor((t - WEAK_START) / WEAK_PERIOD)
		local jitter = (math.sin(n * 12.9898) * 43758.5453) % 1 * 0.3
		local phase = ((t - WEAK_START) - n * WEAK_PERIOD - jitter) / WEAK_PERIOD
		return if phase < 0 then 0 else beat(phase) * 0.55
	end
	return beat(((t - STEADY_START) % STEADY_PERIOD) / STEADY_PERIOD)
end
RebirthVoid.Heartbeat = heartbeat

--------------------------------------------------------------------------------
-- Cámara (respecto al origen del mar; -Z = hacia la gota)
--------------------------------------------------------------------------------

-- A5: medio giro alrededor de la columna (0° = de frente, delante de la gota)
local function orbit(angle, radius, height)
	local a = math.rad(angle)
	return Vector3.new(math.sin(a) * radius, height, ARRIVE.Z + math.cos(a) * radius)
end

local CAMERA_KEYS = {
	{ 0, Vector3.new(0, 2, 0) },
	{ 4.5, Vector3.new(0, 2, -0.4) },
	{ 12, Vector3.new(0.3, 2.2, -6) },
	{ 16, Vector3.new(0.1, 2.3, -8.2) },
	{ 20, Vector3.new(0, 2.2, -9.5) },
	-- A4: la cámara apenas avanza y SUBE (los anillos, planos sobre el agua, se leen desde
	-- arriba como elipses); quien recorre la distancia es la gota
	{ 22.5, Vector3.new(0, 4, -21) },
	{ 24.3, Vector3.new(0, 7.5, -32) },
	{ 25.8, Vector3.new(0, 6, -35) },
	{ 27, orbit(0, 24, 1.2) }, -- A5: baja al agua para ver subir la gota
	{ 28, orbit(22, 21, 1.5) },
	{ 29, orbit(55, 17.5, 2) },
	{ 30, orbit(88, 15, 2.6) },
	{ 31, orbit(100, 15.5, 3.6) },
	{ 31.5, orbit(101, 15.5, 3.7) }, -- el aliento contenido: la cámara se para
	{ 31.9, orbit(101, 15.4, 3.7) },
}

-- Hacia dónde mira (puntos del espacio del mar)
local LOOK_KEYS = {
	{ 0, Vector3.new(0, 14, -120) }, -- horizonte en el tercio inferior: mucho cielo
	{ 12, Vector3.new(0, 13.5, -120) },
	{ 13.2, Vector3.new(-9, 7, -26) }, -- recuerdo 1 (izquierda)
	{ 15.8, Vector3.new(8, 8, -30) }, -- recuerdos 2-3 (derecha)
	{ 18.2, Vector3.new(-2, 6, -24) },
	{ 19.6, Vector3.new(0.5, 3.4, -14) }, -- el quinto pasa delante del objetivo
	{ 21, Vector3.new(0, 9, -115) }, -- vuelve a la llamada
	{ 24, Vector3.new(0, 2.2, ARRIVE.Z) }, -- la gota llega al centro de los anillos
}

local MEMORY_SPOTS = {
	-- { segundo en que sale, x, z, deriva x }
	{ 12.5, -11, -26, -1.2 },
	{ 14, 9, -30, 1.4 },
	{ 15.5, -5, -21, -0.8 },
	{ 17, 13, -38, 1 },
	{ 18.5, 0.9, -13, -0.4 }, -- este sube hacia la cámara y pasa delante
}

--------------------------------------------------------------------------------
-- Luz
--------------------------------------------------------------------------------

local NIGHT_FOG = Color3.fromRGB(8, 12, 32)
local SEA_FOG = Color3.fromRGB(34, 50, 104)
local SEA_DECAY = Color3.fromRGB(16, 26, 64)
local DAWN_FOG = Color3.fromRGB(86, 200, 210)
local DAWN_DECAY = Color3.fromRGB(28, 104, 128)
local NAVY = Color3.fromRGB(5, 8, 20)
local TEAL_SEA = Color3.fromRGB(8, 46, 58)
local WHITE = Color3.new(1, 1, 1)
local COLD = Color3.fromRGB(222, 232, 255)
local DAWN_TINT = Color3.fromRGB(214, 255, 250)
local GOLD = Color3.fromRGB(255, 214, 120)
local GOLD_HOT = Color3.fromRGB(255, 240, 200)
-- Las calcomanías reciben la luz de la escena: de noche (ambiente azul + luz aguamarina de la
-- gota + tinte frío) el oro se vería verde. Este color lo compensa para que se lea oro; con el
-- amanecer vuelve al oro normal. (Valores > 1 = la calcomanía brilla más.)
-- selene: allow(roblox_incorrect_color3_new_bounds)
local GOLD_NIGHT = Color3.new(2.4, 1.15, 0.35)
-- selene: allow(roblox_incorrect_color3_new_bounds)
local GOLD_NIGHT_HOT = Color3.new(2.5, 1.4, 0.75)

-- Efectos de la capa de luz de la Parte A (todo se quita con layer:Pop())
function RebirthVoid.SetupLighting(layer, lite)
	local fx = {}
	layer.Sky.CelestialBodiesShown = false -- ni sol ni luna: solo estrellas (y luego el amanecer)
	layer.Sky.StarCount = 5000
	fx.Bloom = layer:Effect("BloomEffect", { Intensity = 0.6, Size = 30, Threshold = 0.95 })
	fx.Color = layer:Effect("ColorCorrectionEffect", { Saturation = -0.05, Contrast = 0.1 })
	if not lite then
		fx.Depth = layer:Effect("DepthOfFieldEffect", {
			FarIntensity = 0.12,
			NearIntensity = 0,
			FocusDistance = 120,
			InFocusRadius = 90,
		})
	end
	return fx
end

--------------------------------------------------------------------------------
-- Un fotograma
--------------------------------------------------------------------------------

-- Pone todo como está en el segundo t. "now" = os.clock() (giro de las runas, igual que el
-- creador). Devuelve la cámara (CFrame) y el campo de visión.
function RebirthVoid.Apply(scene, layer, fx, t, now)
	local origin = scene.Origin
	local Lighting = game:GetService("Lighting")
	local atmosphere = layer.Atmosphere
	local pulse = heartbeat(t)

	-- Fases del clímax (todo es UN mismo acontecimiento: la gota sube -> los anillos se apilan ->
	-- el anillo de la base cae al agua y se convierte en la onda -> el mundo responde (amanecer)
	-- -> toda la energía vuelve a la gota -> silencio -> estallido)
	local rise = smooth(seg(t, 27, 30)) -- la gota sube y los anillos se apilan
	local wave = easeOut(seg(t, 30, 31.6)) -- la onda recorre el mar
	local dawn = smooth(seg(t, 30.1, 31.4)) -- el mundo responde
	local gather = smooth(seg(t, 31, 31.5)) -- todo vuelve a la gota
	local burst = easeIn(seg(t, 31.85, 32.4)) -- estallido

	----------------------------------------------------------------------------
	-- Luz general: A1 niebla total -> A2 se aclara -> A3 frío tras los recuerdos -> A5 amanecer
	----------------------------------------------------------------------------
	local clear = smooth(seg(t, 4.5, 9.5))
	Lighting.ClockTime = lerp(0, 5.9, dawn)
	Lighting.Brightness = lerp(0.15, 1.6, dawn)
	Lighting.Ambient = lerpColor(Color3.fromRGB(4, 6, 12), Color3.fromRGB(40, 70, 80), dawn)
	Lighting.OutdoorAmbient = lerpColor(Color3.fromRGB(10, 14, 28), Color3.fromRGB(70, 140, 150), dawn)
	-- (A2: lo justo para leer horizonte y estrellas sin perder el misterio)
	Lighting.ExposureCompensation = lerp(lerp(-0.6, 0.8, clear), 0.5, dawn) + 2.6 * burst
	atmosphere.Density = lerp(lerp(0.92, 0.34, clear), 0.3, smooth(seg(t, 20, 27)) * (1 - dawn) + dawn)
	atmosphere.Offset = 0.15
	atmosphere.Color = lerpColor(lerpColor(NIGHT_FOG, SEA_FOG, clear), DAWN_FOG, dawn)
	atmosphere.Decay = lerpColor(lerpColor(NIGHT_FOG, SEA_DECAY, clear), DAWN_DECAY, dawn)
	atmosphere.Haze = lerp(lerp(0, 1.75, clear), 2.4, dawn)
	atmosphere.Glare = lerp(0, 0.7, dawn)

	local cold = smooth(seg(t, 18.5, 21.5)) * (1 - dawn) -- el pasado se ha ido: todo más frío
	fx.Color.TintColor = lerpColor(lerpColor(WHITE, COLD, cold), DAWN_TINT, dawn)
	fx.Color.Saturation = lerp(-0.05, -0.2, cold) + 0.15 * dawn
	fx.Color.Brightness = 0.04 * dawn
	fx.Bloom.Intensity = lerp(0.6, 1.3, math.max(dawn, gather)) + 1.5 * burst
	if fx.Depth then
		-- A3: el último recuerdo pasa delante del objetivo, desenfocado
		local near = smooth(seg(t, 18.6, 19.3)) * (1 - smooth(seg(t, 20, 21)))
		fx.Depth.NearIntensity = 0.75 * near
		fx.Depth.FocusDistance = lerp(120, 40, near)
		fx.Depth.InFocusRadius = lerp(90, 30, near)
	end

	-- El mar: negro -> teal por donde pasa la onda
	scene.Water.Color = lerpColor(NAVY, TEAL_SEA, dawn)
	if scene.Dust then
		scene.Dust.Enabled = t > 4 and t < 29
	end

	----------------------------------------------------------------------------
	-- La gota de luz
	----------------------------------------------------------------------------
	local drop = scene.Drop
	local base = dropBase(t)
	local dropY = DROP.Y + 0.12 * math.sin(t * 1.3) * (1 - rise) + 5 * rise
	local dropLocal = Vector3.new(base.X, dropY, base.Z)
	local dropPos = origin * dropLocal
	local presence = smooth(seg(t, 1.5, 2.4)) -- aparece en A1
	local call = smooth(seg(t, 20, 25)) -- A4: se acerca y crece
	local size = lerp(0.9, 1.1, call) * (1 + 0.12 * pulse) * lerp(1, 0.35, gather)
	drop.Core.Size = Vector3.one * size
	drop.Core.CFrame = CFrame.new(dropPos)
	drop.Core.Transparency = 1 - presence
	if drop.Shell then
		drop.Shell.Size = Vector3.one * lerp(1.7, 2.1, call) * (1 + 0.06 * pulse) * lerp(1, 0.3, gather)
		drop.Shell.CFrame = drop.Core.CFrame
		drop.Shell.Transparency = lerp(1, 0.55, presence)
	end
	drop.Light.Brightness = (lerp(0.6, 2.6, call) + 1.2 * pulse + 4 * gather) * presence
	drop.Light.Range = lerp(10, 20, call)
	-- El brillo: un punto lejano en A1-A2 que late; en A4 se vuelve presencia; al reunirse todo, cegador.
	-- (En A4 la gota ya está el doble de cerca, así que en pantalla crece sola: el halo solo
	-- crece un poco y se mantiene suave para no tapar el anillo interior, de 11 studs.)
	local glowSize = lerp(5, 6.5, call) * (1 + 0.3 * pulse) * lerp(1, 1.6, gather)
	drop.GlowGui.Size = UDim2.fromScale(glowSize, glowSize)
	drop.Glow.ImageTransparency = 1 - presence * (0.55 + 0.4 * math.max(pulse, gather, call * 0.8))
	-- Rayos detrás de la gota: se abren al ascender
	drop.Rays.ImageTransparency = 1 - 0.75 * rise * (1 - 0.6 * gather)
	drop.Rays.Rotation = t * 6
	drop.RaysGui.Size = UDim2.fromScale(lerp(14, 34, rise), lerp(14, 34, rise))
	-- Reflejo de la gota en el agua: destellos sueltos hacia la cámara (como la luna en el mar).
	-- Cada uno titila a su ritmo y se apagan con la distancia: nada de una pieza sólida.
	-- Los destellos derivan despacio hacia la cámara (como el agua) y se abren al acercarse.
	local reflection = presence * lerp(0.45, 0.8, call) * (1 - rise * 0.7) * (1 - dawn)
	-- Debajo, una mancha de luz suave y alargada (sin bordes) que respira con el latido
	local poolLength = drop.PoolLength
	local poolWidth = lerp(2.2, 3.4, call) * (1 + 0.06 * math.sin(t * 0.9)) * (1 - 0.6 * rise)
	drop.Pool.Size = Vector3.new(poolWidth, 0.02, poolLength)
	drop.Pool.CFrame = origin * CFrame.new(base.X, 0.025, base.Z + poolLength * 0.42)
	drop.PoolImage.ImageTransparency = 1 - reflection * 0.6 * (0.85 + 0.15 * pulse)
	local reach = drop.GlintReach
	for index, glint in drop.Glints do
		local flow = (glint.Start + t * 0.035) % 1
		local d = 1.5 + flow ^ 1.3 * (reach - 2)
		local fade = (1 - d / reach) ^ 2 * smooth(flow / 0.08) -- (nace sin saltos junto a la gota)
		local shimmer = (0.5 + 0.5 * math.sin(t * glint.Speed + glint.Phase)) ^ 2
		local width = glint.Width * lerp(0.4, 1.5, d / reach) * (0.8 + 0.4 * shimmer) * (1 - 0.8 * rise)
		local x = base.X + glint.Offset * (0.3 + d * 0.07) + 0.15 * math.sin(t * 0.8 + index * 1.7)
		glint.Part.Size = Vector3.new(math.max(width, 0.05), 0.02, glint.Length)
		glint.Part.CFrame = origin * CFrame.new(x, 0.03, base.Z + d)
		glint.Part.Transparency = 1 - reflection * fade * (0.15 + 0.85 * shimmer)
	end

	----------------------------------------------------------------------------
	-- A3: las luces de recuerdo
	----------------------------------------------------------------------------
	for index, memory in scene.Memories do
		local spot = MEMORY_SPOTS[index]
		local u = t - spot[1]
		if u < 0 or u > 9 then
			memory.Ball.Transparency = 1
			memory.Glow.ImageTransparency = 1
			memory.Light.Brightness = 0
			memory.Ripple.Transparency = 1
		else
			local emerge = smooth(u / 0.7) -- brillo bajo la superficie
			local up = math.max(0, u - 0.6)
			local height = 0.25 + up * 0.85 + up * up * 0.03
			local x, z = spot[2] + spot[4] * up * 0.35 + 0.35 * math.sin(u * 1.4 + index), spot[3]
			if index == 5 then
				-- el último sube hacia la cámara y pasa justo delante del objetivo
				local toward = smooth(up / 1.6)
				x = lerp(spot[2], 0.45, toward)
				z = lerp(spot[3], -9.8, toward)
				height = 0.25 + up * 1.55
			end
			local fade = 1 - smooth(seg(u, 6.5, 8.6)) -- se va desvaneciendo hacia la niebla
			local farewell = math.exp(-((u - 5.2) / 0.35) ^ 2) -- late una vez al despedirse
			memory.Ball.CFrame = origin * CFrame.new(x, height, z)
			memory.Ball.Transparency = 1 - smooth(seg(u, 0.4, 1)) * fade
			memory.Glow.ImageTransparency = 1 - emerge * fade * (0.55 + 0.35 * farewell)
			memory.Glow.Parent.Size = UDim2.fromScale(4 + 2 * farewell, 4 + 2 * farewell)
			memory.Light.Brightness = 2.2 * emerge * fade * math.clamp(1.4 - height * 0.12, 0.3, 1.4)
			-- La onda al romper la superficie
			local ripple = seg(u, 0.5, 3.2)
			memory.RippleAnchor.CFrame = origin * CFrame.new(spot[2], 0.04, spot[3])
			memory.Ripple.Radius = 0.4 + 5.5 * easeOut(ripple)
			memory.Ripple.InnerRadius = memory.Ripple.Radius * 0.96
			memory.Ripple.Transparency = if ripple <= 0 or ripple >= 1 then 1 else lerp(0.35, 1, ripple)
		end
	end

	----------------------------------------------------------------------------
	-- A4-A5: anillos de runas (giran como en el creador: now * velocidad) que se apilan
	----------------------------------------------------------------------------
	local ringRise = {
		smooth(seg(t, 21, 23.5)),
		smooth(seg(t, 22, 24.5)),
		smooth(seg(t, 23, 25.5)),
	}
	local stacked = { 0.08, lerp(1.2, 3.6, rise), lerp(2.3, 8, rise) } -- base / media / interior
	local speeds = { -0.03, 0.08, -0.14 } -- las mismas que en el creador
	for index, ring in scene.Rings do
		local visible = ringRise[index]
		local y = lerp(-1.5, stacked[index], visible)
		-- Al reunirse todo: los anillos se cierran hacia la gota
		local shrink = lerp(1, 0.04, gather)
		local spin = now * speeds[index] + (if speeds[index] > 0 then 1 else -1) * 2.2 * rise ^ 2
		-- (salen del agua donde se detiene la gota: la gota llega al centro de los anillos)
		local position = if gather > 0
			then CFrame.new(origin * Vector3.new(0, y, ARRIVE.Z)):Lerp(drop.Core.CFrame, gather)
			else origin * CFrame.new(0, y, ARRIVE.Z)
		local ringSize = ring.Size * shrink
		if index == 1 then
			-- El anillo de la base se hunde en el agua y SE CONVIERTE en la onda
			ringSize = ring.Size * (1 + 0.5 * wave)
		end
		ring.Part.Size = Vector3.new(ringSize, 0.05, ringSize)
		ring.Part.CFrame = CFrame.new(position.Position) * (origin - origin.Position) * CFrame.Angles(0, spin, 0)
		local alpha = visible * (if index == 1 then 1 - smooth(seg(t, 30.1, 30.7)) else 1 - gather)
		local warm = lerpColor(GOLD_NIGHT, GOLD, dawn)
		local hot = lerpColor(GOLD_NIGHT_HOT, GOLD_HOT, dawn)
		local color = lerpColor(warm, hot, math.max(rise * 0.6, gather))
		for _, decal in ring.Decals do
			decal.Transparency = 1 - 0.85 * alpha
			decal.Color3 = color
		end
	end

	----------------------------------------------------------------------------
	-- A5: la onda expansiva (nace del anillo de la base) y el agua que se ilumina
	----------------------------------------------------------------------------
	local radius = lerp(15, 1000, wave)
	scene.WaveAnchor.CFrame = origin * CFrame.new(0, 0.08, ARRIVE.Z)
	scene.Fill.CFrame = origin * CFrame.new(0, 0.03, ARRIVE.Z) * CFrame.Angles(0, 0, math.rad(90))
	scene.Wave.Radius = radius
	scene.Wave.InnerRadius = radius - (1.2 + radius * 0.015)
	scene.Wave.Transparency = if t < 30 or wave >= 1 then 1 else lerp(0.05, 0.85, wave)
	local fillSize = math.min(2040, radius * 2)
	scene.Fill.Size = Vector3.new(0.05, fillSize, fillSize)
	scene.Fill.Transparency = if t < 30 then 1 else lerp(0.6, 0.82, wave) + 0.1 * gather

	----------------------------------------------------------------------------
	-- Cámara
	----------------------------------------------------------------------------
	local position = sample(CAMERA_KEYS, t)
	local look = sample(LOOK_KEYS, t)
	if t > 26 then
		-- A4 -> A5: mira a la gota mientras sube; luego un poco hacia el mar para ver la onda
		local towardDrop = smooth(seg(t, 26, 27.5))
		local sea = dropLocal + Vector3.new(-30, -6, 30)
		look = look:Lerp(dropLocal:Lerp(sea, 0.35 * smooth(seg(t, 30, 30.8)) * (1 - gather)), towardDrop)
	end
	-- Flotar (A2-A3) que se calma cuando llega la llamada
	local floatAmount = smooth(seg(t, 4.5, 8)) * (1 - smooth(seg(t, 20, 24)))
	position += Vector3.new(0, 0.07 * math.sin(t * 0.9) * floatAmount, 0)
	local roll = math.rad(1.4) * math.sin(t * 0.45) * floatAmount
	-- Estallido: la cámara se lanza dentro de la gota
	local worldPosition = origin * position
	local worldLook = origin * look
	if burst > 0 then
		local target = drop.Core.Position
		worldPosition = worldPosition:Lerp(target - (target - worldPosition).Unit * 1.2, burst)
		worldLook = worldLook:Lerp(target, burst)
	end
	local camera = CFrame.lookAt(worldPosition, worldLook) * CFrame.Angles(0, 0, roll)

	local fov = 50
	fov = lerp(fov, 55, smooth(seg(t, 4.5, 9)))
	fov = lerp(fov, 42, smooth(seg(t, 24.3, 27))) -- (después de la llegada: que A4 no parezca un zoom)
	fov = lerp(fov, 30, burst)
	return camera, fov
end

return RebirthVoid
