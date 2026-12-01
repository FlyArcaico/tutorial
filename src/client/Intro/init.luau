-- Cinemáticas de renacimiento (cliente). Quién las ve lo decide el servidor (server/IntroFlags):
--   NUEVO:      pantalla de carga -> Parte A "Rebirth" -> creador -> Entrar -> Parte B "Awakening" -> juego
--   EXISTENTE:  pantalla de carga -> menú normal -> Entrar -> juego (sin ninguna cinemática)
--
-- Garantías (pase lo que pase, también con errores o al saltar):
--   · Parte A: el creador SIEMPRE se prepara (una vez) y se avisa al servidor (RebirthDone).
--   · Parte B: SIEMPRE se devuelven la cámara (Custom + tu personaje), los controles y la
--     interfaz de Roblox, y se avisa al servidor (AwakeningDone). El HUD lo enciende quien
--     llama (client/init.client.luau) justo después.
--   · Un vigilante termina cada parte aunque algo se quede colgado.
--
-- Parte A: escenas completas (Intro/Rebirth.luau). Parte B: todavía pantalla oscura +
-- bandas + Saltar (sus escenas llegarán en la fase 5).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")
local Workspace = game:GetService("Workspace")

local IntroConfig = require(script.IntroConfig)
local Audio = require(script.Audio)
local Rebirth = require(script.Rebirth)
local ScreenFx = require(script.ScreenFx)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local rebirthDoneRemote = remotes:WaitForChild("RebirthDone")
local awakeningDoneRemote = remotes:WaitForChild("AwakeningDone")

local Intro = {}

local playing = nil -- "Rebirth" | "Awakening" | nil

local function log(...)
	if IntroConfig.DebugLog and RunService:IsStudio() then
		print("[Cinemática]", ...)
	end
end

local function setPlaying(name)
	playing = name
	-- (atributo solo local: otros sistemas del cliente y las pruebas pueden consultarlo)
	player:SetAttribute("Cinematic", name)
end

function Intro.IsPlaying()
	return playing ~= nil
end

--------------------------------------------------------------------------------
-- Ayudas
--------------------------------------------------------------------------------

-- Interfaz de Roblox que no debe verse durante una cinemática. Devuelve cómo restaurarla
-- (solo lo que estaba encendido).
local HIDDEN_CORE_GUI = {
	Enum.CoreGuiType.Chat,
	Enum.CoreGuiType.PlayerList,
	Enum.CoreGuiType.Backpack,
	Enum.CoreGuiType.EmotesMenu,
}
local function hideCoreGui()
	local restore = {}
	for _, coreType in HIDDEN_CORE_GUI do
		local ok, enabled = pcall(StarterGui.GetCoreGuiEnabled, StarterGui, coreType)
		if ok and enabled and pcall(StarterGui.SetCoreGuiEnabled, StarterGui, coreType, false) then
			table.insert(restore, function()
				pcall(StarterGui.SetCoreGuiEnabled, StarterGui, coreType, true)
			end)
		end
	end
	for _, name in { "ChatWindowConfiguration", "ChatInputBarConfiguration" } do
		local config = TextChatService:FindFirstChild(name)
		if config and config.Enabled then
			config.Enabled = false
			table.insert(restore, function()
				config.Enabled = true
			end)
		end
	end
	return function()
		for _, undo in restore do
			undo()
		end
	end
end

-- Controles de movimiento de Roblox (PlayerModule; el editor no lo conoce, por eso :: any)
local function getControls()
	local ok, controls = pcall(function()
		local playerModule = player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 5) :: any
		return require(playerModule):GetControls()
	end)
	return if ok then controls else nil
end

-- Estado de los controles, para el registro de Studio
local function controlsState(controls)
	if not controls then
		return "NO DISPONIBLES"
	end
	local enabled = (controls :: any).controlsEnabled
	return if enabled == false then "desactivados" elseif enabled == true then "activados" else "desconocido"
end

-- La pantalla de carga (ReplicatedFirst) se borra sola al terminar: hasta entonces la
-- cinemática no empieza (si no, se reproduciría escondida debajo).
local function waitForLoadingScreen()
	local deadline = os.clock() + IntroConfig.LoadingScreenMaxWait
	while playerGui:FindFirstChild("LoadingScreen") and os.clock() < deadline do
		task.wait(0.1)
	end
end

-- Personaje del servidor completo: en el mundo, con su cuerpo y ya preparado
-- (MagicResist/PhysicalResist es lo último que pone el servidor: PlayerData.applyStats)
local function readyCharacter()
	local character = player.Character
	if not character or not character:IsDescendantOf(Workspace) then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or not character:FindFirstChild("HumanoidRootPart") then
		return nil
	end
	if character:GetAttribute("PhysicalResist") == nil then
		return nil
	end
	return character, humanoid
end

-- Espera "seconds" o hasta que se salte / venza el vigilante
local function waitUnless(seconds, stop)
	local deadline = os.clock() + seconds
	while os.clock() < deadline and not stop() do
		task.wait()
	end
end

--------------------------------------------------------------------------------
-- Telón del arranque (lo pone client/init.client.luau y lo quita el menú al decidir)
--------------------------------------------------------------------------------

function Intro.ShowCurtain()
	ScreenFx.ShowCurtain()
end

-- Sin cinemática: se quita el telón. Si la pantalla de carga aún tapa todo, al instante
-- (su propio fundido ya enseña el menú); si no, con un fundido suave.
function Intro.HideCurtain()
	ScreenFx.HideCurtain(playerGui:FindFirstChild("LoadingScreen") == nil)
end

--------------------------------------------------------------------------------
-- Parte A · Rebirth (antes del creador)
--------------------------------------------------------------------------------

-- summary = resumen del slot (servidor). prepare() deja listo el creador DEBAJO de la pantalla
-- oscura; se llama siempre exactamente una vez (haya cinemática o no, falle o no).
-- Devuelve true si se reprodujo la Parte A.
function Intro.RebirthIfNeeded(summary, prepare)
	local prepared = false
	local function runPrepare()
		if prepared then
			return
		end
		prepared = true
		if prepare then
			local ok, problem = pcall(prepare)
			if not ok then
				warn("[Cinemática] Error al preparar el creador:", problem)
			end
		end
	end

	if type(summary) ~= "table" or summary.Rebirth ~= true or playing then
		runPrepare()
		return false
	end

	local settings = IntroConfig.Rebirth
	setPlaying("Rebirth")
	local started = os.clock()
	local skipped = false
	local screen, restoreCoreGui, track = nil, nil, nil

	local ok, problem = pcall(function()
		Audio.Preload("Rebirth") -- (mientras la pantalla de carga termina)
		waitForLoadingScreen()
		started = os.clock() -- el reloj de la parte empieza cuando de verdad se ve
		screen = ScreenFx.Begin(function()
			skipped = true
			log("Parte A: saltada a los", string.format("%.1f s", os.clock() - started))
			if track then
				track:Stop(IntroConfig.Audio.SkipFade) -- el sonido se va ya, con el fundido al blanco
			end
		end)
		ScreenFx.HideCurtain(false) -- la pantalla de la cinemática ya tapa lo mismo
		restoreCoreGui = hideCoreGui()
		track = Audio.Start("Rebirth")
		log("Parte A: inicio (slot " .. tostring(summary.Index) .. ")")

		task.delay(settings.SkipAfter, function()
			if playing == "Rebirth" and screen then
				screen:ShowSkip()
			end
		end)

		-- A1-A6 (Intro/Rebirth.luau). Siempre termina llamando a runPrepare (abre el creador).
		Rebirth.Play({
			Screen = screen,
			Prepare = runPrepare,
			Skipped = function()
				return skipped
			end,
			Log = log,
			MaxSeconds = settings.MaxSeconds,
		})
	end)
	if not ok then
		warn("[Cinemática] Error en la Parte A:", problem)
	end

	-- Final (siempre): el creador queda listo debajo, el servidor apunta que ya se vio
	-- (saltarla también cuenta) y se devuelve la imagen
	if track then
		pcall(track.Stop, track, if skipped then IntroConfig.Audio.SkipFade else IntroConfig.Audio.EndFade.Rebirth)
	end
	runPrepare()
	summary.Rebirth = false
	pcall(rebirthDoneRemote.FireServer, rebirthDoneRemote, summary.Index)
	if screen then
		local ended = pcall(screen.End, screen, IntroConfig.FadeOutSeconds)
		if not ended then
			pcall(screen.Destroy, screen)
		end
	end
	ScreenFx.HideCurtain(false)
	if restoreCoreGui then
		restoreCoreGui()
	end
	setPlaying(nil)
	log("Parte A: fin")
	return true
end

--------------------------------------------------------------------------------
-- Parte B · Awakening (al entrar al mundo)
--------------------------------------------------------------------------------

-- result = respuesta del servidor a "Play". Se llama justo después de cerrar el menú y ANTES
-- de encender el HUD. Espera hasta el final de la Parte B. Devuelve true si se reprodujo.
function Intro.AwakenIfNeeded(result)
	if type(result) ~= "table" or result.Awakening ~= true or playing then
		return false
	end

	local settings = IntroConfig.Awakening
	setPlaying("Awakening")
	local started = os.clock()
	local skipped = false
	local camera = Workspace.CurrentCamera
	local screen, restoreCoreGui, controls, characterConnection = nil, nil, nil, nil
	local cameraGuard, track = nil, nil

	local ok, problem = pcall(function()
		screen = ScreenFx.Begin(function()
			skipped = true
			log("Parte B: saltada a los", string.format("%.1f s", os.clock() - started))
		end)
		-- La cámara se queda quieta hasta la entrega (el personaje aún no existe)
		camera.CameraType = Enum.CameraType.Scriptable
		-- Al aparecer el personaje, Roblox vuelve a poner la cámara en Custom: mientras dure la
		-- Parte B la cámara es de la cinemática (se comprueba en cada fotograma)
		cameraGuard = RunService.RenderStepped:Connect(function()
			local current = Workspace.CurrentCamera
			if current and current.CameraType ~= Enum.CameraType.Scriptable then
				current.CameraType = Enum.CameraType.Scriptable
			end
		end)
		restoreCoreGui = hideCoreGui()
		controls = getControls()
		if controls then
			controls:Disable()
		end
		log("Parte B: controles", controlsState(controls))
		-- Por si el módulo de controles de Roblox los vuelve a encender al aparecer el personaje
		characterConnection = player.CharacterAdded:Connect(function()
			if controls and playing == "Awakening" then
				controls:Disable()
			end
		end)
		Audio.Preload("Awakening")
		track = Audio.Start("Awakening")
		log("Parte B: inicio")

		local function stop()
			return skipped or os.clock() - started > settings.MaxSeconds
		end
		task.delay(settings.SkipAfter, function()
			if playing == "Awakening" and screen then
				screen:ShowSkip()
			end
		end)

		-- B0: esperar al personaje completo. Saltar no lo acorta (no se puede entregar la
		-- cámara a un personaje que no existe), pero tiene un tiempo máximo.
		local deadline = os.clock() + settings.CharacterTimeout
		while not readyCharacter() and os.clock() < deadline do
			task.wait(0.1)
		end
		log(
			"Parte B: personaje",
			if readyCharacter() then "listo" else "NO llegó a tiempo",
			"a los",
			string.format("%.1f s", os.clock() - started)
		)
		track:Mark("Ready") -- (también si no llegó: la cinemática sigue igual)

		-- (fase 2: sin escenas todavía)
		waitUnless(settings.Duration, stop)
	end)
	if not ok then
		warn("[Cinemática] Error en la Parte B:", problem)
	end

	-- Entrega (siempre): la misma cámara que la entrada normal (client/init.client.luau)
	if track then
		pcall(track.Stop, track, if skipped then IntroConfig.Audio.SkipFade else IntroConfig.Audio.EndFade.Awakening)
	end
	if characterConnection then
		characterConnection:Disconnect()
	end
	if cameraGuard then
		cameraGuard:Disconnect()
	end
	camera = Workspace.CurrentCamera or camera
	local _, humanoid = readyCharacter()
	humanoid = humanoid or (player.Character and player.Character:FindFirstChildOfClass("Humanoid"))
	camera.CameraType = Enum.CameraType.Custom
	if humanoid then
		camera.CameraSubject = humanoid
	end
	camera.FieldOfView = settings.FieldOfView
	if controls then
		pcall(controls.Enable, controls)
	end
	log("Parte B: entrega -> controles", controlsState(controls))
	pcall(awakeningDoneRemote.FireServer, awakeningDoneRemote)
	if screen then
		local ended = pcall(screen.End, screen, IntroConfig.FadeOutSeconds)
		if not ended then
			pcall(screen.Destroy, screen)
		end
	end
	if restoreCoreGui then
		restoreCoreGui()
	end
	setPlaying(nil)
	log("Parte B: fin (cámara y controles devueltos)")
	return true
end

return Intro
