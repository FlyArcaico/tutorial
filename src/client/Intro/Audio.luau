-- Sonido de las cinemáticas de renacimiento: reproduce la lista de "cues" de cada parte
-- (IntroConfig.Audio) sincronizada con el reloj de la cinemática.
--
--   · SILENCIOSO por defecto: un cue sin Sound (id vacío) no crea nada; en Studio solo se
--     escribe en Output en su momento exacto, para comprobar los tiempos sin tener audios.
--   · Sincronía: cada cue tiene su tiempo (At) desde un "ancla" de la parte ("Start" = inicio,
--     "Ready" = personaje listo en la Parte B). Si un cue arranca tarde (un tirón del juego),
--     el sonido empieza ya adelantado lo que se retrasó: nunca se desincroniza.
--   · Volumen: general x grupo (Music / Ambience / Effects, con SoundGroup) x el de cada cue.
--   · Al terminar o saltar, todo se funde y se borra; los cues pendientes ya no suenan.
local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local IntroConfig = require(script.Parent.IntroConfig)

local Audio = {}

local settings = IntroConfig.Audio

local function contentId(value)
	if type(value) == "number" and value > 0 then
		return "rbxassetid://" .. value
	elseif type(value) == "string" and value ~= "" then
		return if string.match(value, "^%d+$") then "rbxassetid://" .. value else value
	end
	return nil
end

local function log(part, seconds, text)
	if settings.DebugCues and RunService:IsStudio() then
		print(string.format("[Cinemática·audio] %s %6.2f s  %s", part, seconds, text))
	end
end

-- Grupos de volumen: se crean solo la primera vez que suena algo de verdad
local groups = nil
local function getGroups()
	if groups then
		return groups
	end
	local master = Instance.new("SoundGroup")
	master.Name = "IntroAudio"
	master.Volume = settings.Volume.Master
	groups = { Master = master }
	for name, volume in settings.Volume.Groups do
		local group = Instance.new("SoundGroup")
		group.Name = name
		group.Volume = volume
		group.Parent = master
		groups[name] = group
	end
	master.Parent = SoundService
	return groups
end

local function fadeTo(sound, volume, seconds)
	if seconds <= 0 then
		sound.Volume = volume
		return
	end
	TweenService:Create(sound, TweenInfo.new(seconds, Enum.EasingStyle.Sine), { Volume = volume }):Play()
end

local function fadeOutAndDestroy(sound, seconds)
	fadeTo(sound, 0, seconds)
	task.delay(seconds + 0.05, function()
		sound:Destroy()
	end)
end

-- Precarga (en segundo plano) los sonidos de una parte que ya tengan id
function Audio.Preload(partName)
	local list = {}
	for _, cue in settings.Cues[partName] or {} do
		local id = contentId(cue.Sound)
		if id then
			local sound = Instance.new("Sound")
			sound.SoundId = id
			table.insert(list, sound)
		end
	end
	if #list == 0 then
		return
	end
	task.spawn(function()
		pcall(ContentProvider.PreloadAsync, ContentProvider, list)
		for _, sound in list do
			sound:Destroy()
		end
	end)
end

-- Empieza la pista de una parte. Devuelve un objeto con :Mark(ancla) y :Stop(segundos).
function Audio.Start(partName)
	local cues = settings.Cues[partName] or {}
	local anchors = { Start = os.clock() }
	local pending = table.clone(cues)
	local playing = {} -- [cue] = Sound (solo los que tienen id)
	local stopped = false

	local function timeOn(anchorName, now)
		local anchor = anchors[anchorName or "Start"]
		return if anchor then now - anchor else nil
	end

	local function start(cue, late)
		local id = contentId(cue.Sound)
		log(
			partName,
			cue.At,
			cue.Id
				.. (if id then "" else "  (sin audio)")
				.. (if late > 0.05 then string.format("  [+%.2f s tarde]", late) else "")
		)
		if not id then
			return
		end
		local sound = Instance.new("Sound")
		sound.Name = cue.Id
		sound.SoundId = id
		sound.Looped = cue.Loop == true
		sound.PlaybackSpeed = cue.Speed or 1
		sound.SoundGroup = getGroups()[cue.Group or "Effects"] or getGroups().Master
		local volume = cue.Volume or 1
		local fadeIn = cue.FadeIn or 0
		sound.Volume = if fadeIn > 0 then 0 else volume
		sound.Parent = getGroups().Master
		-- Arranque tardío: empezar ya adelantado (en bucle, dentro de su duración)
		if late > 0.05 then
			local length = sound.TimeLength
			sound.TimePosition = if cue.Loop and length > 0 then late % length else late
		end
		sound:Play()
		fadeTo(sound, volume, fadeIn)
		playing[cue] = sound
		if not cue.Loop then
			sound.Ended:Connect(function()
				if playing[cue] == sound then
					playing[cue] = nil
				end
				sound:Destroy()
			end)
		end
	end

	local connection
	connection = RunService.Heartbeat:Connect(function()
		if stopped then
			return
		end
		local now = os.clock()
		for index = #pending, 1, -1 do
			local cue = pending[index]
			local t = timeOn(cue.Anchor, now)
			if t and t >= cue.At then
				table.remove(pending, index)
				start(cue, t - cue.At)
			end
		end
		for cue, sound in playing do
			local t = cue.Until and timeOn(cue.UntilAnchor or cue.Anchor, now)
			if t and t >= cue.Until then
				playing[cue] = nil
				log(partName, cue.Until, cue.Id .. "  (fin)")
				fadeOutAndDestroy(sound, cue.FadeOut or 1)
			end
		end
	end)

	local track = {}

	-- Fija un ancla (p. ej. "Ready" cuando el personaje de la Parte B está listo)
	function track:Mark(anchorName)
		if not anchors[anchorName] then
			anchors[anchorName] = os.clock()
			log(partName, os.clock() - anchors.Start, "ancla " .. anchorName)
		end
	end

	-- Termina la pista: los cues pendientes ya no suenan y lo que suena se funde
	function track:Stop(fadeSeconds)
		if stopped then
			return
		end
		stopped = true
		connection:Disconnect()
		log(partName, os.clock() - anchors.Start, string.format("fin de la pista (fundido %.1f s)", fadeSeconds))
		for cue, sound in playing do
			playing[cue] = nil
			fadeOutAndDestroy(sound, fadeSeconds)
		end
		table.clear(pending)
	end

	return track
end

return Audio
