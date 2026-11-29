-- Ajustes de la pantalla de carga de Slime Ascension.
-- Está en ReplicatedFirst (no en Shared/Config) a propósito: así se lee al instante,
-- antes de que llegue el resto del juego, y el fondo aparece enseguida.
-- Los IDs aceptan número solo (123456789) o "rbxassetid://123456789".
-- Todas las imágenes salen de loading_assets/ (se crean con art/loading_screen/build_ui.py).
local LoadingConfig = {}

LoadingConfig.Title = "Slime Ascension" -- se ve solo si el logo no carga
LoadingConfig.Version = "v0.1 Alpha" -- abajo a la derecha
LoadingConfig.Copyright = "© Slime Ascension" -- abajo a la izquierda

--------------------------------------------------------------------------------
-- Logo
--------------------------------------------------------------------------------

LoadingConfig.LogoImageId = 126238349069125 -- Logo_SlimeAscension_v3.png (alta calidad, 1024 px)
LoadingConfig.LogoShineImageId = 111858088605574 -- Logo_Shine_v3.png (silueta blanca para el destello)

--------------------------------------------------------------------------------
-- Fondo: pase de diapositivas con tus imágenes
--------------------------------------------------------------------------------

-- Vacío a propósito: se usa el fondo azul oscuro con estrellas (nebulosa, niebla,
-- degradado y partículas: Art.Nebula / Art.Fog). Si se ponen IDs aquí, se usan esas
-- imágenes en su lugar. Paisajes guardados por si acaso: 116790914787628
-- (BG_Valley_Day_v2.png) y 73290960982748 (BG_Valley_Dusk_v2.png).
LoadingConfig.BackgroundImageIds = {}

LoadingConfig.SlideSeconds = 9 -- cada cuánto cambia la imagen
LoadingConfig.FadeSeconds = 2 -- duración del fundido entre imágenes
LoadingConfig.ImageDarkness = 0.12 -- oscurecido general sobre tus imágenes (0 = nada, 1 = negro)
LoadingConfig.ImagePreloadMaxWait = 4 -- segundos máximos esperando tus imágenes antes de cargar el resto

--------------------------------------------------------------------------------
-- Slime protagonista (diseño original de Slime Ascension, sin boca)
--------------------------------------------------------------------------------

-- Siempre con los ojos cerrados de felicidad y mejillas sonrosadas (nunca cambia de cara).
LoadingConfig.HeroHappyImageId = 114454064833906 -- Slime_Happy_v5.png (cara de la v4 + silueta de gelatina, aprobada)
LoadingConfig.HeroImageAspect = 512 / 340

--------------------------------------------------------------------------------
-- Piezas de la interfaz
--------------------------------------------------------------------------------

LoadingConfig.Art = {
	BarFrame = 130750291652193, -- Bar_Frame.png (1024x128, se corta en 3 trozos)
	Nebula = 124932680480923, -- BG_Nebula.png (fondo en bucle)
	Fog = 99612080004722, -- Fog_Tile.png (niebla que se desliza)
	BarLiquid = 92516684852252, -- Bar_Liquid.png
	BarWave = 94904006089934, -- Bar_Wave.png
	TipFrame = 87912941039739, -- Tip_Frame_v2.png (9-slice 256x256, cristal + oro + aguamarina)
	TipHeader = 109050559411950, -- Tip_Header.png (placa "TIP" de oro, 640x150)
	SoftGlow = 134562866463429, -- Soft_Glow.png
	Sparkle = 105514127378423, -- Sparkle.png
	LightRays = 136094424294335, -- Light_Rays.png
	Vignette = 115679549321764, -- Vignette.png
}

--------------------------------------------------------------------------------
-- Tiempos
--------------------------------------------------------------------------------

LoadingConfig.TipSeconds = 5.5 -- cada cuánto cambia el consejo
LoadingConfig.MinimumSeconds = 10 -- la barra tarda al menos esto en llenarse (avance suave)
LoadingConfig.MaxLoadSeconds = 30 -- pase lo que pase, a los 30 s se entra al juego

--------------------------------------------------------------------------------
-- Consejos (en inglés; salen en orden aleatorio)
--------------------------------------------------------------------------------
-- Marcas de color: {c}habilidad{/c} cian · {g}objeto/premio{/g} oro · {r}peligro{/r} rojo
-- Solo mecánicas que existen en el juego (comprobadas en shared/Config.luau).
LoadingConfig.Tips = {
	"Create your hero in the {g}character creator{/g}: hairstyle, face, body, outfit and boots. Every journey starts as a {c}Human{/c}.",
	"Inside the {g}village safe zone{/g} monsters can't attack you, and your health slowly recovers.",
	"Monsters defeated by a Slime leave {c}essences{/c} behind. Absorb them before they fade away!",
	"Absorbing essences can teach a Slime {c}new skills{/c} stolen from monsters.",
	"Slimes {c}evolve{/c} on their own: a bigger form at {g}level 5{/g} and another at {g}level 10{/g}.",
	"A Slime's jelly body takes {c}25% less physical damage{/c}.",
	"Not a Slime? Hold {c}F{/c} to block. Your guard drains with every hit you take.",
	"Use the {c}mouse wheel{/c} to lock onto a target. Middle-click to release it.",
	"Villagers with {g}quests{/g} are waiting in town. Talk to them to find out what they need.",
	"Village {g}shops{/g} sell potions for health, mana and stamina and other supplies for your journey.",
	"Running drains your {c}stamina{/c}. Slow down for a moment and it comes back.",
	"A fight going badly? Retreat to the {g}safe zone{/g}. {r}Monsters{/r} won't follow you in.",
}

return LoadingConfig
