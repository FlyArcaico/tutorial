-- Ajustes de las cinemáticas de renacimiento (cliente).
--   · Parte A "Rebirth": antes del creador, para cada slot vacío que aún no la vio.
--   · Parte B "Awakening": al entrar al mundo por primera vez con un personaje recién creado.
-- Quién debe verlas lo decide el servidor (server/IntroFlags.luau); aquí solo está el "cómo".
--
-- Parte A: escenas completas (fase 4). Parte B: todavía pantalla oscura con bandas y Saltar
-- (fase 5).
local IntroConfig = {}

--------------------------------------------------------------------------------
-- Pantalla
--------------------------------------------------------------------------------

IntroConfig.Colors = {
	Dark = Color3.fromRGB(8, 12, 32), -- el MISMO fondo que la pantalla de carga (sin saltos de color)
	Bars = Color3.new(0, 0, 0), -- bandas de cine
}

IntroConfig.DisplayOrder = {
	Curtain = 55, -- telón del arranque: encima del menú (10) y debajo de la pantalla de carga (100)
	Cinematic = 60, -- la cinemática: encima del telón
}

IntroConfig.BarAspect = 2.35 -- formato de las bandas de cine (2.35:1); en pantallas más estrechas, sin bandas
IntroConfig.FadeOutSeconds = 0.6 -- fundido final al devolver la imagen
IntroConfig.CurtainFadeSeconds = 0.5 -- fundido del telón cuando no hay cinemática
IntroConfig.CurtainMaxSeconds = 45 -- el telón nunca se queda más que esto (pase lo que pase)
IntroConfig.LoadingScreenMaxWait = 35 -- espera máxima a que desaparezca la pantalla de carga

--------------------------------------------------------------------------------
-- Partes
--------------------------------------------------------------------------------

-- La duración de la Parte A (~41 s) la marca su lista de planos: Intro/RebirthVoid.luau
-- (A1-A5) e Intro/Rebirth.luau (A6).
IntroConfig.Rebirth = {
	SkipAfter = 4, -- el botón Saltar aparece a los 4 s (evita saltarla sin querer)
	SkipFlashSeconds = 0.45, -- al saltar: fundido al blanco del nacimiento y directos al creador
	MaxSeconds = 90, -- vigilante: pase lo que pase, termina
}

IntroConfig.Awakening = {
	Duration = 6, -- (fase 2) duración desde que el personaje está listo
	SkipAfter = 3,
	CharacterTimeout = 25, -- espera máxima al personaje del servidor (luego se entrega igual)
	MaxSeconds = 120, -- vigilante: pase lo que pase, termina
	FieldOfView = 70, -- el mismo campo de visión que deja el menú al jugar
}

-- Parte A nueva: "el nacimiento del cristal" (Blender: art/cinematic/rebirth_void). Necesita el kit de
-- modelos en ReplicatedStorage.CinematicAssets.RebirthKit y estas texturas (renders de Blender).
-- Enabled = false (o falta algo) -> se usa la versión anterior (el mar entre mundos).
IntroConfig.RebirthKit = {
	Enabled = true,
	Images = {
		Flame = 120616021469134, -- llama de las almas: 16 fotogramas de 128x256 (4x4)
		Portal = 102261699896071,
		Glow = 116449564729378,
		Star = 140402372144905,
		Ring = 91003395534887,
		Column = 101543953252227,
		Braid = 95928560555379,
		Mote = 97834352874784,
		Sky = {
			Bk = 75458693442534,
			Dn = 83283793293534,
			Ft = 100382483704498,
			Lf = 114344190883488,
			Rt = 113538157319334,
			Up = 75660620885879,
		},
	},
}

IntroConfig.SkipText = "Skip  ›"

-- Studio: escribe en Output cada paso de las cinemáticas (inicio, salto, fin, errores)
IntroConfig.DebugLog = true

-- Solo en Studio, para revisar planos: FreezeRebirthAt = 29.5 congela la Parte A en ese
-- segundo (Saltar sigue funcionando). nil = normal. En el juego publicado no hace nada.
IntroConfig.Debug = {
	FreezeRebirthAt = nil,
}

--------------------------------------------------------------------------------
-- Sonido (client/Intro/Audio.luau) — SILENCIOSO hasta que pongáis los ids
--------------------------------------------------------------------------------
-- Cada cue:
--   Id        nombre (sale en Output)          Sound   id del audio ("" o 0 = sin sonido)
--   Group     "Music" | "Ambience" | "Effects"  Volume  0..1 (se multiplica por el del grupo)
--   At        segundo en que empieza, contado desde su Anchor
--   Anchor    "Start" (inicio de la parte, por defecto) | "Ready" (Parte B: personaje listo)
--   Until     (opcional) segundo en que termina; sin Until, suena hasta el final de la parte
--   UntilAnchor (opcional) ancla de Until si es distinta de Anchor
--   FadeIn / FadeOut   segundos de fundido      Loop    true = en bucle      Speed  tono/velocidad
-- Los tiempos siguen la lista de planos aprobada (A1..A6 y B0..B6).

IntroConfig.Audio = {
	Volume = {
		Master = 1,
		Groups = { Music = 0.8, Ambience = 0.7, Effects = 1 },
	},
	EndFade = { Rebirth = 2.5, Awakening = 3 }, -- fundido al terminar (A: hacia el creador)
	SkipFade = 0.6, -- fundido al saltar
	DebugCues = true, -- Studio: escribe en Output cada cue en su momento (aunque no tenga audio)

	Cues = {
		Rebirth = {
			-- A1 · Nada (0-4.5): silencio absoluto, un tono grave y un latido débil e irregular
			{ Id = "DeepTone", Sound = "", Group = "Effects", At = 1.5, Volume = 0.6, FadeIn = 1 },
			{
				Id = "HeartbeatWeak",
				Sound = "",
				Group = "Effects",
				At = 2.5,
				Until = 22,
				Volume = 0.45,
				Loop = true,
				FadeIn = 1.5,
				FadeOut = 2,
			},
			-- A2 · El mar entre mundos (4.5-12): pad de drone frío y amplio
			{
				Id = "DronePad",
				Sound = "",
				Group = "Ambience",
				At = 4.5,
				Until = 31.5,
				Volume = 0.55,
				Loop = true,
				FadeIn = 4,
				FadeOut = 0.4,
			},
			-- A3 · Ecos (12-20): cada luz de memoria, una nota de celesta (el motivo, incompleto)
			{ Id = "MemoryChime1", Sound = "", Group = "Music", At = 12.5, Volume = 0.5 },
			{ Id = "MemoryChime2", Sound = "", Group = "Music", At = 14, Volume = 0.5 },
			{ Id = "MemoryChime3", Sound = "", Group = "Music", At = 15.5, Volume = 0.5 },
			{ Id = "MemoryChime4", Sound = "", Group = "Music", At = 17, Volume = 0.45 },
			{ Id = "MemoryChime5", Sound = "", Group = "Music", At = 18.5, Volume = 0.4 },
			-- A4 · La llamada (20-27): el latido se calma y se sincroniza con la gota; cuerdas
			{
				Id = "HeartbeatSteady",
				Sound = "",
				Group = "Effects",
				At = 21.5,
				Until = 31.5,
				Volume = 0.5,
				Loop = true,
				FadeIn = 1,
				FadeOut = 0.4,
			},
			{
				Id = "StringsBuild",
				Sound = "",
				Group = "Music",
				At = 20,
				Until = 31.5,
				Volume = 0.6,
				FadeIn = 3,
				FadeOut = 0.4,
			},
			-- A5 · La ruptura (27-32): todo sube... y 0,5 s de silencio total (31,5-32)
			{ Id = "Riser", Sound = "", Group = "Effects", At = 27, Until = 31.5, Volume = 0.7, FadeOut = 0.3 },
			-- la onda recorre el mar y llega el amanecer aguamarina ("el mundo responde")
			{ Id = "WorldAnswers", Sound = "", Group = "Effects", At = 30, Volume = 0.75 },
			-- A6 · Dar forma (32-40.6): impacto suave, el motivo completo y un pad cálido
			{ Id = "BreakthroughHit", Sound = "", Group = "Effects", At = 32, Volume = 0.8 },
			{ Id = "MotifComplete", Sound = "", Group = "Music", At = 33, Volume = 0.7 },
			{ Id = "WarmPad", Sound = "", Group = "Ambience", At = 33, Volume = 0.5, Loop = true, FadeIn = 2 },
			-- la gota de luz toca la plataforma del creador y de ella se alza la silueta
			{ Id = "LandingChime", Sound = "", Group = "Music", At = 35.5, Volume = 0.6 },
		},

		Awakening = {
			-- B0 · Regreso (espera elástica al personaje): el latido de la Parte A, ya tranquilo
			{
				Id = "HeartbeatReturn",
				Sound = "",
				Group = "Effects",
				At = 0.3, -- desde el inicio de la parte (suena mientras se espera al personaje)
				Volume = 0.45,
				Loop = true,
				FadeIn = 0.8,
				FadeOut = 1.5,
				Until = 2, -- 2 s después de "Ready": se apaga al empezar a despertar
				UntilAnchor = "Ready",
			},
			-- B1 · Primera luz (0-4 desde Ready): viento y agua lejanos, como bajo el agua
			{
				Id = "WindMuffled",
				Sound = "",
				Group = "Ambience",
				At = 0,
				Until = 5,
				Anchor = "Ready",
				Volume = 0.4,
				Loop = true,
				FadeIn = 1.5,
				FadeOut = 1.5,
			},
			-- B2 · Respiración (4-9): primera respiración; pájaros y fuente se aclaran
			{ Id = "FirstBreath", Sound = "", Group = "Effects", At = 4, Anchor = "Ready", Volume = 0.7 },
			{
				Id = "WorldAmbience",
				Sound = "",
				Group = "Ambience",
				At = 4.5,
				Anchor = "Ready",
				Volume = 0.55,
				Loop = true,
				FadeIn = 2.5,
			},
			-- B3 · ¿Quién soy? (9-14): roce de la ropa; el tema empieza muy suave
			{ Id = "ClothRustle", Sound = "", Group = "Effects", At = 9.5, Anchor = "Ready", Volume = 0.5 },
			{ Id = "ThemeIntro", Sound = "", Group = "Music", At = 9, Anchor = "Ready", Volume = 0.6, FadeIn = 3 },
			-- B4 · Salir del cuerpo (14-21): nota sostenida al revelarse la cara
			{ Id = "FaceRevealNote", Sound = "", Group = "Music", At = 18, Anchor = "Ready", Volume = 0.6 },
			-- B5 · El mundo (21-30): clímax del tema (el motivo completo, orquesta)
			{ Id = "ThemeClimax", Sound = "", Group = "Music", At = 21, Anchor = "Ready", Volume = 0.85 },
			-- B6 · Entrega (30-33): todo se funde al ambiente del mundo (EndFade.Awakening)
		},
	},
}

return IntroConfig
