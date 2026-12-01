-- Ajustes de las cinemáticas de renacimiento (cliente).
--   · Parte A "Rebirth": antes del creador, para cada slot vacío que aún no la vio.
--   · Parte B "Awakening": al entrar al mundo por primera vez con un personaje recién creado.
-- Quién debe verlas lo decide el servidor (server/IntroFlags.luau); aquí solo está el "cómo".
--
-- FASE 2: todavía sin escenas ni efectos. Cada parte es una pantalla oscura con bandas de cine
-- y el botón Saltar, con una duración fija. En las fases 4 y 5 las duraciones saldrán de la
-- lista de planos de cada parte.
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

IntroConfig.Rebirth = {
	Duration = 8, -- (fase 2) duración de la pantalla oscura
	SkipAfter = 4, -- el botón Saltar aparece a los 4 s (evita saltarla sin querer)
	MaxSeconds = 90, -- vigilante: pase lo que pase, termina
}

IntroConfig.Awakening = {
	Duration = 6, -- (fase 2) duración desde que el personaje está listo
	SkipAfter = 3,
	CharacterTimeout = 25, -- espera máxima al personaje del servidor (luego se entrega igual)
	MaxSeconds = 120, -- vigilante: pase lo que pase, termina
	FieldOfView = 70, -- el mismo campo de visión que deja el menú al jugar
}

IntroConfig.SkipText = "Skip  ›"

-- Studio: escribe en Output cada paso de las cinemáticas (inicio, salto, fin, errores)
IntroConfig.DebugLog = true

return IntroConfig
