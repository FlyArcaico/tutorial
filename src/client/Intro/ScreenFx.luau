-- Capas de pantalla de las cinemáticas de renacimiento:
--   · Telón del arranque (IntroCurtain): tapa el menú mientras se decide si el jugador es nuevo,
--     con el mismo color que la pantalla de carga para que su fundido final no se note.
--   · Pantalla de la cinemática (Intro): fondo oscuro, bandas de cine 2.35:1 y botón Saltar.
-- (Fase 2: sin efectos; las escenas llegarán en las fases 4 y 5.)
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local IntroConfig = require(script.Parent.IntroConfig)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local ScreenFx = {}

local function create(className, props, parent)
	local instance = Instance.new(className)
	for key, value in props do
		instance[key] = value
	end
	instance.Parent = parent
	return instance
end

local function fade(instance, seconds, goal)
	local tween = TweenService:Create(instance, TweenInfo.new(seconds, Enum.EasingStyle.Quad), goal)
	tween:Play()
	return tween
end

--------------------------------------------------------------------------------
-- Telón del arranque
--------------------------------------------------------------------------------

local curtain = nil

function ScreenFx.ShowCurtain()
	if curtain then
		return
	end
	local gui = create("ScreenGui", {
		Name = "IntroCurtain",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		DisplayOrder = IntroConfig.DisplayOrder.Curtain,
	}, playerGui)
	create("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = IntroConfig.Colors.Dark,
		BorderSizePixel = 0,
		Active = true, -- no deja tocar el menú que hay debajo
	}, gui)
	curtain = gui
	-- Vigilante: el telón nunca se queda puesto para siempre
	task.delay(IntroConfig.CurtainMaxSeconds, function()
		if curtain == gui then
			warn("[Cinemática] El telón seguía puesto: se quita por seguridad")
			ScreenFx.HideCurtain(true)
		end
	end)
end

-- fadeOut = true: fundido suave; false: se quita al instante (otra capa ya tapa la pantalla)
function ScreenFx.HideCurtain(fadeOut)
	local gui = curtain
	if not gui then
		return
	end
	curtain = nil
	if not fadeOut then
		gui:Destroy()
		return
	end
	local fill = gui:FindFirstChild("Fill")
	if fill then
		fill.Active = false
		fade(fill, IntroConfig.CurtainFadeSeconds, { BackgroundTransparency = 1 }).Completed:Connect(function()
			gui:Destroy()
		end)
	else
		gui:Destroy()
	end
end

function ScreenFx.HasCurtain()
	return curtain ~= nil
end

--------------------------------------------------------------------------------
-- Pantalla de la cinemática
--------------------------------------------------------------------------------

-- Alto de cada banda de cine para el formato BarAspect (0 si la pantalla es más estrecha)
local function barHeight(viewport)
	return math.max(0, math.floor((viewport.Y - viewport.X / IntroConfig.BarAspect) / 2))
end

-- Crea la pantalla (ya opaca: tapa todo desde el primer fotograma). onSkip se llama una vez
-- si el jugador pulsa Saltar. Devuelve un objeto con :ShowSkip() y :End(segundos).
function ScreenFx.Begin(onSkip)
	local gui = create("ScreenGui", {
		Name = "Intro",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		DisplayOrder = IntroConfig.DisplayOrder.Cinematic,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, playerGui)

	local backdrop = create("Frame", {
		Name = "Backdrop",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = IntroConfig.Colors.Dark,
		BorderSizePixel = 0,
		Active = true, -- nada de lo que hay debajo recibe clics
		ZIndex = 1,
	}, gui)

	-- Capa de color para fundidos dentro de la cinemática (blanco del nacimiento, niebla
	-- aguamarina...). Va por encima de la imagen y por debajo de las bandas.
	local overlay = create("Frame", {
		Name = "Overlay",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 3,
	}, gui)

	-- Punto de luz dibujado sobre el fondo oscuro (A1: lo único que se ve en la oscuridad)
	local point = create("ImageLabel", {
		Name = "Point",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(0, 0),
		BackgroundTransparency = 1,
		ImageTransparency = 1,
		ZIndex = 2,
	}, gui)

	local topBar = create("Frame", {
		Name = "TopBar",
		BackgroundColor3 = IntroConfig.Colors.Bars,
		BorderSizePixel = 0,
		ZIndex = 4,
	}, gui)
	local bottomBar = create("Frame", {
		Name = "BottomBar",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		BackgroundColor3 = IntroConfig.Colors.Bars,
		BorderSizePixel = 0,
		ZIndex = 4,
	}, gui)

	-- Botón Saltar: grande (fácil de pulsar con el dedo), abajo a la derecha, encima de la banda
	local skip = create("TextButton", {
		Name = "Skip",
		AnchorPoint = Vector2.new(1, 1),
		Size = UDim2.fromOffset(132, 48),
		BackgroundColor3 = Color3.fromRGB(12, 18, 40),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = IntroConfig.SkipText,
		TextColor3 = Color3.fromRGB(228, 246, 255),
		TextTransparency = 1,
		Font = Enum.Font.GothamMedium,
		TextSize = 18,
		Visible = false,
		Active = false,
		ZIndex = 5,
	}, gui)
	create("UICorner", { CornerRadius = UDim.new(0, 10) }, skip)
	local stroke = create("UIStroke", {
		Color = Color3.fromRGB(110, 230, 255),
		Transparency = 1,
		Thickness = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, skip)

	local camera = Workspace.CurrentCamera
	local function layout()
		local viewport = (Workspace.CurrentCamera or camera).ViewportSize
		local height = barHeight(viewport)
		topBar.Size = UDim2.new(1, 0, 0, height)
		bottomBar.Size = UDim2.new(1, 0, 0, height)
		skip.Position = UDim2.new(1, -24, 1, -(height + 20))
	end
	layout()
	local viewportConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)

	local skipped = false
	skip.Activated:Connect(function()
		if skipped or not skip.Active then
			return
		end
		skipped = true
		skip.Active = false
		fade(skip, 0.2, { TextTransparency = 1, BackgroundTransparency = 1 })
		fade(stroke, 0.2, { Transparency = 1 })
		if onSkip then
			task.spawn(onSkip)
		end
	end)

	local screen = {}
	local ended = false

	function screen:ShowSkip()
		if ended or skipped or skip.Visible then
			return
		end
		skip.Visible = true
		skip.Active = true
		fade(skip, 0.4, { TextTransparency = 0, BackgroundTransparency = 0.35 })
		fade(stroke, 0.4, { Transparency = 0.5 })
	end

	-- Fondo oscuro (0 = tapa todo, 1 = deja ver la escena 3D)
	function screen:SetBackdrop(transparency)
		if not ended then
			backdrop.BackgroundTransparency = math.clamp(transparency, 0, 1)
		end
	end

	-- Punto de luz sobre el fondo oscuro: imagen, posición en pantalla, tamaño (px), color, transparencia
	function screen:SetPoint(image, position, size, color, transparency)
		if ended then
			return
		end
		point.Image = image
		point.Position = UDim2.fromOffset(position.X, position.Y)
		point.Size = UDim2.fromOffset(size, size)
		point.ImageColor3 = color
		point.ImageTransparency = math.clamp(transparency, 0, 1)
	end

	-- Capa de color (blanco del nacimiento, niebla...): transparency 1 = invisible
	function screen:SetOverlay(color, transparency)
		if not ended then
			overlay.BackgroundColor3 = color
			overlay.BackgroundTransparency = math.clamp(transparency, 0, 1)
		end
	end

	-- Devuelve la imagen: fundido de todo y se borra (espera a que termine)
	function screen:End(seconds)
		if ended then
			return
		end
		ended = true
		viewportConnection:Disconnect()
		skip.Active = false
		backdrop.Active = false
		seconds = math.max(seconds or 0, 0)
		fade(backdrop, seconds, { BackgroundTransparency = 1 })
		fade(overlay, seconds, { BackgroundTransparency = 1 })
		fade(point, seconds, { ImageTransparency = 1 })
		fade(topBar, seconds, { BackgroundTransparency = 1 })
		fade(bottomBar, seconds, { BackgroundTransparency = 1 })
		fade(skip, math.min(seconds, 0.2), { TextTransparency = 1, BackgroundTransparency = 1 })
		fade(stroke, math.min(seconds, 0.2), { Transparency = 1 })
		-- (se espera por tiempo y no por el evento del tween: así nunca se queda colgado)
		task.wait(seconds)
		gui:Destroy()
	end

	-- Quitarla de golpe (solo si algo falló de verdad)
	function screen:Destroy()
		ended = true
		viewportConnection:Disconnect()
		gui:Destroy()
	end

	return screen
end

return ScreenFx
