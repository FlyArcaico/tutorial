-- Opciones del creador de personajes: peinados, caras, cuerpo, ropa, calzado y colores.
-- Lo usan el menú (vista previa) y el servidor (validar y crear el personaje real), así
-- que el personaje del menú y el del juego salen SIEMPRE de esta misma lista.
--
-- Para añadir una opción basta con añadir una fila aquí:
--   · Peinados y caras: accesorios UGC del catálogo de Roblox (revisados en Studio, ver
--     art/hair_preview y art/face_preview). El servidor los carga con InsertService.
--   · Ropa interior: imágenes propias (art/character_creator/, subidas a Roblox).
--   · Ropa por capas y calzado: accesorios UGC con WrapLayer (ver "Ropa por capas" abajo).
-- Los Id (texto) son lo que se guarda en los datos del jugador: NO cambiar un Id existente.
local CharacterCatalog = {}

local rgb = Color3.fromRGB

--------------------------------------------------------------------------------
-- Razas del creador (las demás razas existen en Config.Races, pero aún no se pueden crear)
--------------------------------------------------------------------------------

CharacterCatalog.Races = {
	{ Id = "Human", Name = "Humano", Available = true },
	{ Id = "Elf", Name = "Elfo", Available = false },
	{ Id = "Ogre", Name = "Ogro", Available = false },
	{ Id = "Summoned", Name = "Invocado", Available = false },
	{ Id = "Slime", Name = "Slime", Available = false },
}

-- Nombre en español para el menú (si la raza no está aquí, se usa el de Config.Races)
function CharacterCatalog.RaceName(raceId, fallback)
	for _, race in CharacterCatalog.Races do
		if race.Id == raceId then
			return race.Name
		end
	end
	return fallback or raceId
end

function CharacterCatalog.IsRaceCreatable(raceId)
	for _, race in CharacterCatalog.Races do
		if race.Id == raceId then
			return race.Available
		end
	end
	return false
end

--------------------------------------------------------------------------------
-- Pelo: accesorios UGC del catálogo de Roblox en su versión BLANCA (o clara). El juego los
-- tiñe con SurfaceAppearance.Color, así conservan las sombras y brillos de cada mechón.
-- Solo pelo limpio: sin cuernos, capuchas ni adornos. Revisados en Studio (art/hair_preview).
-- Tint = false: el pelo viene de color (no blanco) y solo admite tonos más oscuros.
--------------------------------------------------------------------------------

CharacterCatalog.HairLengths = {
	{ Id = "Short", Name = "Corto" },
	{ Id = "Medium", Name = "Medio" },
	{ Id = "Long", Name = "Largo" },
}

CharacterCatalog.Hairs = {
	{ Id = "Untamed", Name = "Sombra Indomable", Length = "Medium", AssetId = 14899284689 },
	{ Id = "SlimeVeil", Name = "Velo de Slime", Length = "Long", AssetId = 118523415175292, Tint = false },
	{ Id = "LightMist", Name = "Bruma Ligera", Length = "Medium", AssetId = 115532813128224 },
	{ Id = "CrimsonFlame", Name = "Llama Carmesí", Length = "Long", AssetId = 77007708609725 },
	{ Id = "BlazingSoul", Name = "Alma Ardiente", Length = "Long", AssetId = 18562668849 },
	{ Id = "SharpEdge", Name = "Filo Afilado", Length = "Short", AssetId = 10728705859 },
	{ Id = "ShortWind", Name = "Viento Corto", Length = "Short", AssetId = 14352579433 },
	{ Id = "WildSpikes", Name = "Erizo Salvaje", Length = "Short", AssetId = 7855160231 },
	{ Id = "FlameCrown", Name = "Corona de Llamas", Length = "Short", AssetId = 12386307538 },
	{ Id = "AncientFury", Name = "Furia Ancestral", Length = "Long", AssetId = 123533835502952 },
	{ Id = "Limitless", Name = "Ojos del Cielo", Length = "Short", AssetId = 17246043316 },
	{ Id = "FoxSpirit", Name = "Espíritu Zorro", Length = "Short", AssetId = 107031775653316 },
	{ Id = "Thunder", Name = "Trueno Plateado", Length = "Short", AssetId = 112714885466541 },
	{ Id = "Avenger", Name = "Vengador", Length = "Medium", AssetId = 133783185981221 },
	{ Id = "Avenger2", Name = "Vengador Sereno", Length = "Short", AssetId = 17885907354 },
	{ Id = "SunBlade", Name = "Hoja del Sol", Length = "Short", AssetId = 18235531113 },
	{ Id = "CalmWater", Name = "Agua Serena", Length = "Long", AssetId = 79531537547937 },
	{ Id = "CopyNinja", Name = "Ninja Copia", Length = "Short", AssetId = 81242894063126 },
	{ Id = "SilverBlade", Name = "Filo de Plata", Length = "Short", AssetId = 106438237027155 },
	{ Id = "Hunter", Name = "Cazador", Length = "Short", AssetId = 17723465045 },
	{ Id = "WanderingSoul", Name = "Alma Errante", Length = "Medium", AssetId = 88083709961567 },
	{ Id = "GreyWolf", Name = "Lobo Gris", Length = "Medium", AssetId = 108249101096950 },
	{ Id = "WildWolf", Name = "Lobo Salvaje", Length = "Medium", AssetId = 98998352345199 },
	{ Id = "HiddenWolf", Name = "Lobo Oculto", Length = "Medium", AssetId = 105196734538400 },
	{ Id = "Starling", Name = "Estrella Fugaz", Length = "Short", AssetId = 77760952103710 },
	{ Id = "ShadowVeil", Name = "Velo Sombrío", Length = "Short", AssetId = 72089826801254 },
	{ Id = "NightTangle", Name = "Maraña Nocturna", Length = "Medium", AssetId = 118010795558639 },
	{ Id = "Blessed", Name = "Bendecido", Length = "Medium", AssetId = 138897121313251 },
	{ Id = "NobleWaves", Name = "Ondas Nobles", Length = "Medium", AssetId = 93360816337587 },
	{ Id = "HalfMoon", Name = "Media Luna", Length = "Short", AssetId = 14987095603 },
	{ Id = "Cascade", Name = "Cascada Lisa", Length = "Long", AssetId = 118056103257844 },
	{ Id = "SilkFeather", Name = "Pluma de Seda", Length = "Long", AssetId = 18199604519 },
	{ Id = "WarriorTail", Name = "Coleta del Guerrero", Length = "Long", AssetId = 93569810958100 },
}

CharacterCatalog.HairColors = {
	{ Id = "Black", Name = "Negro azabache", Color = rgb(38, 36, 44) },
	{ Id = "DarkBrown", Name = "Castaño oscuro", Color = rgb(82, 56, 44) },
	{ Id = "Brown", Name = "Castaño", Color = rgb(130, 86, 56) },
	{ Id = "Copper", Name = "Cobrizo", Color = rgb(196, 104, 56) },
	{ Id = "Blonde", Name = "Rubio", Color = rgb(245, 205, 120) },
	{ Id = "Platinum", Name = "Rubio platino", Color = rgb(250, 238, 200) },
	{ Id = "Silver", Name = "Plateado", Color = rgb(205, 210, 225) },
	{ Id = "White", Name = "Blanco", Color = rgb(255, 255, 255) },
	{ Id = "Blue", Name = "Azul", Color = rgb(70, 120, 235) },
	{ Id = "Sky", Name = "Celeste", Color = rgb(130, 200, 255) },
	{ Id = "Red", Name = "Rojo", Color = rgb(200, 45, 55) },
	{ Id = "Violet", Name = "Violeta", Color = rgb(150, 95, 220) },
	{ Id = "Pink", Name = "Rosa", Color = rgb(250, 150, 190) },
	{ Id = "Green", Name = "Verde", Color = rgb(80, 180, 120) },
}

--------------------------------------------------------------------------------
-- Cara: accesorios de cara UGC (cara completa de Tensura: ojos, cejas, nariz y boca).
-- Cubren toda la cabeza y traen la piel pintada, así que cada cara FIJA el tono de piel
-- del cuerpo (Skin) para que cara y cuello coincidan. Revisadas en Studio (art/face_preview).
--------------------------------------------------------------------------------

CharacterCatalog.Faces = {
	{ Id = "RimuruCrimson", Name = "Rimuru · Carmesí", AssetId = 108491648492355, Skin = "Pale" },
	{ Id = "RimuruGold", Name = "Rimuru · Dorado", AssetId = 79383872785913, Skin = "Pale" },
	{ Id = "RimuruSmile", Name = "Rimuru · Sonrisa", AssetId = 71150699893351, Skin = "Pale" },
	{ Id = "RimuruCalm", Name = "Rimuru · Sereno", AssetId = 119682050863045, Skin = "Pale" },
	{ Id = "RimuruGrin", Name = "Rimuru · Pícaro", AssetId = 135110060463814, Skin = "Pale" },
	{ Id = "RimuruWarm", Name = "Rimuru · Cálido", AssetId = 134146664631788, Skin = "Warm" },
	{ Id = "RimuruFang", Name = "Rimuru · Colmillo", AssetId = 138957499816030, Skin = "Warm" },
	{ Id = "RimuruStern", Name = "Rimuru · Firme", AssetId = 114785145366708, Skin = "Warm" },
	{ Id = "RimuruDual", Name = "Rimuru · Bicolor", AssetId = 14116612191, Skin = "Warm" },
	{ Id = "RimuruFierce", Name = "Rimuru · Intenso", AssetId = 73013089602417, Skin = "Warm" },
	{ Id = "Benimaru", Name = "Benimaru", AssetId = 136885998588358, Skin = "Warm" },
	{ Id = "BenimaruGlow", Name = "Benimaru · Brillo", AssetId = 125887092379804, Skin = "Warm" },
	{ Id = "Shion", Name = "Shion", AssetId = 135334019925984, Skin = "Pale" },
	{ Id = "ShionCalm", Name = "Shion · Serena", AssetId = 132545371761563, Skin = "Pale" },
	{ Id = "Shuna", Name = "Shuna", AssetId = 13116248574, Skin = "Warm" },
	{ Id = "Souei", Name = "Souei", AssetId = 75681786482070, Skin = "Warm" },
	{ Id = "Milim", Name = "Milim", AssetId = 102343675132064, Skin = "Warm" },
	{ Id = "MilimJoy", Name = "Milim · Alegre", AssetId = 138878630351686, Skin = "Warm" },
	{ Id = "MilimSmile", Name = "Milim · Sonrisa", AssetId = 103028168461197, Skin = "Pale" },
	{ Id = "Diablo", Name = "Diablo", AssetId = 105284462994331, Skin = "Warm" },
	{ Id = "DiabloGrin", Name = "Diablo · Sonrisa", AssetId = 111149021629257, Skin = "Warm" },
	{ Id = "Veldora", Name = "Veldora", AssetId = 88743512129015, Skin = "Warm" },
	{ Id = "VeldoraFang", Name = "Veldora · Colmillo", AssetId = 93909262068358, Skin = "Warm" },
	{ Id = "Testarossa", Name = "Testarossa", AssetId = 104146437165326, Skin = "Pale" },
	{ Id = "Hinata", Name = "Hinata", AssetId = 133471715481814, Skin = "Pale" },
	{ Id = "Shizu", Name = "Shizu", AssetId = 74967341142056, Skin = "Warm" },
	{ Id = "Ultima", Name = "Ultima", AssetId = 137735775022286, Skin = "Pale" },
	{ Id = "GuyCrimson", Name = "Guy Crimson", AssetId = 87252476811225, Skin = "Pale" },
}

-- (Se mantiene por compatibilidad con datos guardados; las caras del catálogo traen sus ojos)
CharacterCatalog.EyeColors = {
	{ Id = "Blue", Name = "Azul", Color = rgb(60, 130, 230) },
	{ Id = "Cyan", Name = "Aguamarina", Color = rgb(60, 205, 230) },
	{ Id = "Green", Name = "Verde", Color = rgb(70, 175, 95) },
	{ Id = "Amber", Name = "Ámbar", Color = rgb(225, 160, 50) },
	{ Id = "Brown", Name = "Marrón", Color = rgb(130, 82, 50) },
	{ Id = "Red", Name = "Rojo", Color = rgb(215, 50, 60) },
	{ Id = "Violet", Name = "Violeta", Color = rgb(150, 90, 225) },
	{ Id = "Gold", Name = "Dorado", Color = rgb(245, 205, 80) },
	{ Id = "Grey", Name = "Gris", Color = rgb(150, 160, 175) },
	{ Id = "Pink", Name = "Rosa", Color = rgb(240, 110, 170) },
}

--------------------------------------------------------------------------------
-- Cuerpo
--------------------------------------------------------------------------------

-- Pale y Warm = tonos que fijan las caras (iguales a la piel pintada en ellas). Los demás
-- se conservan para datos antiguos y razas futuras.
CharacterCatalog.SkinTones = {
	{ Id = "Pale", Name = "Pálida", Color = rgb(228, 226, 236) },
	{ Id = "Warm", Name = "Clara cálida", Color = rgb(226, 196, 168) },
	{ Id = "Porcelain", Name = "Porcelana", Color = rgb(252, 232, 218) },
	{ Id = "Fair", Name = "Clara", Color = rgb(255, 222, 192) },
	{ Id = "Light", Name = "Melocotón", Color = rgb(240, 200, 165) },
	{ Id = "Tan", Name = "Trigueña", Color = rgb(222, 176, 136) },
	{ Id = "Olive", Name = "Oliva", Color = rgb(196, 148, 104) },
	{ Id = "Bronze", Name = "Bronce", Color = rgb(160, 110, 74) },
	{ Id = "Brown", Name = "Morena", Color = rgb(122, 82, 56) },
	{ Id = "Deep", Name = "Ébano", Color = rgb(88, 60, 44) },
}

-- Complexión: escalas de anchura/profundidad del cuerpo R15 (HumanoidDescription).
-- El servidor crea un cuerpo base por complexión (server/CharacterAssets.luau).
CharacterCatalog.Builds = {
	{ Id = "Slim", Name = "Esbelto", Width = 0.88, Depth = 0.92 },
	{ Id = "Normal", Name = "Normal", Width = 1, Depth = 1 },
	{ Id = "Strong", Name = "Robusto", Width = 1.12, Depth = 1.08 },
}

-- Altura: escala de todo el personaje. Límites prudentes para no romper movimiento ni combate.
CharacterCatalog.Height = { Min = 0.92, Max = 1.08, Default = 1, Step = 0.01 }

--------------------------------------------------------------------------------
-- Ropa, estilo GPO: la camiseta interior y el pantalón son ropa 2D (plantillas: siempre
-- ajustadas al cuerpo y se ven los zapatos); encima va un exterior opcional (chaqueta,
-- abrigo, haori...) y el calzado, que son ropa por capas.
--
-- Ropa 2D (Shirts / Pants):
--   Template  imagen de la plantilla (lo que va en ShirtTemplate / PantsTemplate)
--   Tint      plantilla en tonos claros: se tiñe con Clothing.Color3
--   Group     filtro del menú
--------------------------------------------------------------------------------

CharacterCatalog.ClothingGroups = {
	{ Id = "All", Name = "Todo" },
	{ Id = "Own", Name = "Propios" },
	{ Id = "Tensura", Name = "Tensura" },
	{ Id = "Fantasy", Name = "Fantasía" },
	{ Id = "Japanese", Name = "Japonés" },
	{ Id = "Casual", Name = "Casual" },
}

-- Plantillas propias (art/character_creator/, subidas a Roblox): camiseta y pantalón de cada
-- atuendo antiguo, con sus colores recomendados
local OWN = {
	{
		Id = "Adventurer",
		Name = "Aventurero",
		Shirt = 127710776485878,
		Pants = 86763531971320,
		Main = "Royal",
		Secondary = "Leather",
	},
	{
		Id = "Swordsman",
		Name = "Espadachín",
		Shirt = 106311642857989,
		Pants = 91293055143460,
		Main = "Midnight",
		Secondary = "Black",
	},
	{
		Id = "Mage",
		Name = "Mago",
		Shirt = 94335096295862,
		Pants = 87551091451210,
		Main = "Violet",
		Secondary = "Midnight",
	},
	{
		Id = "Ranger",
		Name = "Explorador",
		Shirt = 135298543369934,
		Pants = 91509421547433,
		Main = "Forest",
		Secondary = "Sand",
	},
	{
		Id = "Knight",
		Name = "Escudero",
		Shirt = 83291064710108,
		Pants = 95409412047953,
		Main = "White",
		Secondary = "Stone",
	},
	{
		Id = "Traveler",
		Name = "Viajero",
		Shirt = 103954102737858,
		Pants = 93179489026864,
		Main = "Crimson",
		Secondary = "Leather",
	},
}
-- (se mantiene para los datos guardados con el campo antiguo Outfit)
CharacterCatalog.Outfits = OWN

CharacterCatalog.Shirts = {}
CharacterCatalog.Pants = {}
for _, own in OWN do
	table.insert(CharacterCatalog.Shirts, {
		Id = "s" .. own.Id,
		Name = own.Name,
		Template = own.Shirt,
		Tint = true,
		Color = own.Main,
		Group = "Own",
	})
	table.insert(CharacterCatalog.Pants, {
		Id = "p" .. own.Id,
		Name = own.Name,
		Template = own.Pants,
		Tint = true,
		Color = own.Secondary,
		Group = "Own",
	})
end

-- Ropa 2D del catálogo de Roblox (estilo MMORPG de fantasía), elegida en
-- art/wardrobe_preview/clasica/: CatalogId = prenda del catálogo (su imagen sale en el menú),
-- Template = su plantilla. Los colores vienen pintados (no se tiñen).
local function classic(catalogId, template, name, group)
	return { Id = "c" .. catalogId, Name = name, Template = template, CatalogId = catalogId, Group = group }
end

local CLASSIC_SHIRTS = {
	classic(13020739324, 13020739285, "Rimuru Tempest", "Tensura"), -- C1 rimuru tempest tensura slime
	classic(13422528511, 13422528495, "Rimuru", "Tensura"), -- C24 [TenSura] Rimuru Tempest
	classic(130294198705444, 74865043837887, "Rimuru 2", "Tensura"), -- C26 Rimuru Tempest [+]
	classic(74575587847839, 71021679962648, "Rimuru 3", "Tensura"), -- C27 Rimuru Tempest [+]
	classic(4798579763, 4798579756, "Rimuru 4", "Tensura"), -- C30 Rimuru Tempest Goblin Village [+]
	classic(6394496007, 6394495976, "Rimuru 5", "Tensura"), -- C36 Rimuru [+] reincarnated as a slime
	classic(116263380768402, 111820315168633, "Noble", "Fantasy"), -- C55 Julio Novachrono Royal Fantasy Shirt [ + ]
	classic(3534416881, 3534416867, "Aventurero", "Fantasy"), -- C95 Brown Adventure T-Shirt (Ayo!)
	classic(71887179794283, 81501772354752, "Armadura", "Fantasy"), -- C103 Medieval Knight Silver Plate Armor
	classic(8906457738, 8906457726, "Aventurero 2", "Fantasy"), -- C110 ð’ð¢ð¥ð¯ðžð« ðð®ð¥ð¥ðžð­
	classic(595225271, 595225266, "Medieval", "Fantasy"), -- C112 Medieval Villager / Peasent Tunic 2 [+]
	classic(8979911916, 8979911886, "Medieval 2", "Fantasy"), -- C113 Medieval Villager Shirt
	classic(1586347940, 1586347932, "Aventurero 3", "Fantasy"), -- C114 SA
	classic(12126184219, 12126184207, "Armadura 2", "Fantasy"), -- C119 [EVIL_PRO_TEAM] "'medieval armor" + [purple color]
	classic(79414224307450, 98806341894599, "Caballero", "Fantasy"), -- C123 Knight +
	classic(109322747486984, 87524106851243, "Caballero 2", "Fantasy"), -- C124 Knight [+]
	classic(102411430195122, 111379563598639, "Caballero 3", "Fantasy"), -- C126 Royal Knight Golden Shirt
	classic(71788398613238, 75825695803296, "Caballero 4", "Fantasy"), -- C139 Knight [+]
	classic(124777508388562, 79318616454472, "Caballero 5", "Fantasy"), -- C141 Moon Knight [+]
	classic(6962895458, 6962895453, "Caballero 6", "Fantasy"), -- C148 Black and Gold Knight Shirt
	classic(74247672449983, 134146605344587, "Guerrero", "Fantasy"), -- C152 Warrior [+]
	classic(101197092781932, 75711281352831, "Mago", "Fantasy"), -- C154 Asta Black Clover Magic Warrior Top Shirt [ + ]
	classic(84666261960547, 129140368004403, "Guerrero 2", "Fantasy"), -- C163 Black warrior suit
	classic(8398501730, 8398501717, "Túnica", "Fantasy"), -- C165 White Jedi Assassin Warrior Robe +
	classic(3690810338, 3690810233, "Guerrero 3", "Fantasy"), -- C168 Dune Warrior Shirt
	classic(6238966041, 6238966016, "Samurái", "Japanese"), -- C177 White Samurai Robe
	classic(7456262449, 7456262433, "Kimono", "Japanese"), -- C178 Foggy White & Grey Kimono Anime Samurai Robe +
	classic(6347671682, 6347671667, "Samurái 2", "Japanese"), -- C182 Samurai [ + ]
	classic(7241682816, 7241682814, "Samurái 3", "Japanese"), -- C183 Black & Gold Samurai
	classic(5666902007, 5666901996, "Samurái 4", "Japanese"), -- C184 Samurai (Shogun) Shirt
	classic(8399280075, 8399280066, "Kimono 2", "Japanese"), -- C199 White & Blue Hoari Water Anime Samurai Robe +
	classic(84288768677421, 108055444438042, "Kimono 3", "Japanese"), -- C201 Black Dragon Kimono Shirt â€“ Yellow Pattern Eye
	classic(6279861907, 6279861865, "Kimono 4", "Japanese"), -- C202 underworld kimono (sleeves)
	classic(6290883235, 6290883206, "Kimono 5", "Japanese"), -- C203 Kimono top black and white japanese flower
	classic(5822080588, 5822080563, "Kimono 6", "Japanese"), -- C211 Black and Red Kimono
	classic(182766522, 182766521, "Kimono 7", "Japanese"), -- C216 Black Kimono Top - CProductions
	classic(81276532921457, 123349386220171, "Cazador", "Fantasy"), -- C239 real hunters dont hide
	classic(83179640915500, 117222078368903, "Cazador 2", "Fantasy"), -- C245 The Hunter [+]
	classic(116016913257607, 114905551098368, "Cazador 3", "Fantasy"), -- C249 Hunter +
	classic(13894732451, 13894732433, "Cazador 4", "Fantasy"), -- C252 Hunter
	classic(159558266, 159558265, "Cazador 5", "Fantasy"), -- C253 Xigniusâ„¢[A.D] Killua Zoldyck (Hunter Exams) [Top]
	classic(106876546740382, 94905330620310, "Mago 2", "Fantasy"), -- C257 Asta Black Clover Winter Mage Shirt [ + ]
	classic(133311539816542, 126758539624278, "Mago 3", "Fantasy"), -- C261 Asta Black Clover Wizard Mage Shirt [ + ]
	classic(123260258980736, 134698493217544, "Mago 4", "Fantasy"), -- C269 Mystical Mage Outfit Shirt [ + ]
	classic(7103290692, 7103290688, "Mago 5", "Fantasy"), -- C270 TDS Mage Accelerator LVL 3 - 5 Shirt
	classic(136904535196582, 70724031099657, "Mago 6", "Fantasy"), -- C271 Mage warrior suit
	classic(7103280494, 7103280486, "Mago 7", "Fantasy"), -- C273 TDS Mage Accelerator LVL 0 - 2 Shirt
	classic(8400313314, 8400313296, "Mago 8", "Fantasy"), -- C280 Classic OG Wizard Blazing Robe Of Ice Spark Mage
	classic(5983450646, 5983450620, "Noble 2", "Fantasy"), -- C281 Noble Shirt
	classic(5047749315, 5047749252, "Aventurero 4", "Fantasy"), -- C285 SA
	classic(3061254368, 3061254299, "Noble 3", "Fantasy"), -- C286 Blue & Gold Fantasy Noble Suit Top
	classic(6016740507, 6016740474, "Noble 4", "Fantasy"), -- C290 Noble White [ + ]
	classic(8489088410, 8489088396, "Noble 5", "Fantasy"), -- C294 Red Noble 1700s Top
	classic(127751495516179, 86808620704120, "Noble 6", "Fantasy"), -- C297 Rococo Victorian Coat Noble Black (+)
	classic(5109313210, 5109313178, "Noble 7", "Fantasy"), -- C298 Purple Noble Tunic
	classic(15431871185, 15431871170, "Aventurero 5", "Fantasy"), -- C299 HALO Reach
	classic(77100526184940, 71444799834956, "Noble 8", "Fantasy"), -- C301 Noble Ouji Vintage Victorian Black & White suit +
}

local CLASSIC_PANTS = {
	classic(13508263877, 13508263849, "Diablo", "Tensura"), -- P6 Diablo Tensura (-)
	classic(15804671049, 15804671024, "Rimuru", "Tensura"), -- P22 [TenSura] Rimuru Tempest
	classic(4798577680, 4798577670, "Rimuru 2", "Tensura"), -- P33 Rimuru Tempest Goblin Village [-]
	classic(6393616239, 6393616207, "Rimuru 3", "Tensura"), -- P34 Rimuru [-] reincarnated as a slime
	classic(13204000131, 13204000103, "Rimuru 4", "Tensura"), -- P38 Rimuru (-)
	classic(5390104811, 5390104765, "Rimuru 5", "Tensura"), -- P50 Rimuru Tempest -
	classic(127319999922184, 139888274443418, "Mago", "Fantasy"), -- P60 Fantasy Mage Style Pants [ - ]
	classic(96609360492429, 96543262323544, "Aventurero", "Fantasy"), -- P71 Yuno Black Clover Dark Fantasy Pants [ - ]
	classic(93189705885249, 113029292880018, "Aventurero 2", "Fantasy"), -- P85 Ben 10 Adventure Inspired Pants [ - ]
	classic(8906468652, 8906468640, "Aventurero 3", "Fantasy"), -- P109 ð’ð¢ð¥ð¯ðžð« ðð®ð¥ð¥ðžð­
	classic(595223818, 595223815, "Medieval", "Fantasy"), -- P111 Medieval Villager / Peasent Tunic 2 [-]
	classic(11028399324, 11028399289, "Caballero", "Fantasy"), -- P113 Medieval Knight [-]
	classic(10013957828, 10013957806, "Medieval 2", "Fantasy"), -- P117 Medieval Villager Pants
	classic(8979783775, 8979783741, "Medieval 3", "Fantasy"), -- P120 Medieval Pants
	classic(137955207140418, 110019350255050, "Caballero 2", "Fantasy"), -- P123 Balenci Chevalier Knight Pant(remake
	classic(106503429446161, 90417854750173, "Caballero 3", "Fantasy"), -- P124 Hornet Hollow Knight
	classic(10914703582, 10914703571, "Caballero 4", "Fantasy"), -- P127 Royal Knight Golden Pants
	classic(4110257458, 4110257424, "Caballero 5", "Fantasy"), -- P135 Knight [-]
	classic(6962899523, 6962899515, "Caballero 6", "Fantasy"), -- P136 Black and Gold Knight 2 Pants
	classic(11341497609, 11341497578, "Caballero 7", "Fantasy"), -- P137 White Royal Knight Golden pants
	classic(13223845819, 13223845803, "Caballero 8", "Fantasy"), -- P139 Dark knight [-]
	classic(8593663457, 8593663451, "Caballero 9", "Fantasy"), -- P147 Moon Knight [-]
	classic(134563436891107, 115522867240124, "Guerrero", "Fantasy"), -- P155 Loki Elbaf Warrior Battle Pants [ - ]
	classic(5866594578, 5866594562, "Guerrero 2", "Fantasy"), -- P156 The Accursed Warrior -
	classic(52825617, 52825616, "Guerrero 3", "Fantasy"), -- P162 Black warrior outfit
	classic(6909353451, 6909353441, "Samurái", "Japanese"), -- P170 Flower Black Samurai Armor [-]
	classic(7456298584, 7456298577, "Kimono", "Japanese"), -- P173 Foggy White & Grey Kimono Anime Samurai Robe +
	classic(6348957585, 6348957554, "Samurái 2", "Japanese"), -- P174 Samurai [ - ]
	classic(12970321116, 12970321065, "Samurái 3", "Japanese"), -- P180 Samurai
	classic(3905873202, 3905873175, "Hakama", "Japanese"), -- P186 Samurai Hakama with Haori
	classic(8399282003, 8399281996, "Kimono 2", "Japanese"), -- P187 White & Blue Hoari Water Anime Samurai Robe -
	classic(462731765, 462731764, "Kimono 3", "Japanese"), -- P193 White Samurai+ Kimono Lower
	classic(92432207533915, 106273297639742, "Ninja", "Japanese"), -- P228 Toge Inumaki JJK Anime Ninja Pants Avatar [ - ]
	classic(111290606968807, 110291409098976, "Cazador", "Fantasy"), -- P245 Hunter
	classic(76090741935566, 112116418027953, "Cazador 2", "Fantasy"), -- P248 Green Hunter [-]
	classic(85621849060734, 85449782097099, "Cazador 3", "Fantasy"), -- P249 Hunter
	classic(88187947724305, 109898264777871, "Cazador 4", "Fantasy"), -- P250 HUNTER REVAMP
	classic(159558278, 159558277, "Cazador 5", "Fantasy"), -- P251 Xigniusâ„¢[A.D] Killua Zoldyck (Hunter Exams) [Pants
	classic(85529246954659, 91141802702171, "Mago 2", "Fantasy"), -- P258 Asta Black Clover Roleplay Mage Bottom Pants [ - ]
	classic(7037780640, 7037780636, "Mago 3", "Fantasy"), -- P262 mage
	classic(7608425385, 7608425368, "Mago 4", "Fantasy"), -- P268 Mage Merchant Cloak [-]
	classic(7815263083, 7815263072, "Armadura", "Fantasy"), -- P274 Female Armored Mage Gear [-]
	classic(5983458845, 5983458807, "Noble", "Fantasy"), -- P289 Noble Pants
	classic(3061255470, 3061255455, "Noble 2", "Fantasy"), -- P290 Blue & Gold Fantasy Noble Suit
	classic(1848485587, 1848485576, "Noble 3", "Fantasy"), -- P294 Noble Alchemist -
	classic(81955360627382, 82748044453402, "Noble 4", "Fantasy"), -- P296 Sixth Noble Spartan Pants
	classic(7458573178, 7458573168, "Noble 5", "Fantasy"), -- P299 Noble-
	classic(15431856729, 15431856701, "Aventurero 4", "Fantasy"), -- P305 HALO Reach
	classic(107064844651327, 101972781359402, "Aventurero 5", "Fantasy"), -- P308 Siberia Hills Anime Sweatpants
}

for _, entry in CLASSIC_SHIRTS do
	table.insert(CharacterCatalog.Shirts, entry)
end
for _, entry in CLASSIC_PANTS do
	table.insert(CharacterCatalog.Pants, entry)
end

-- Paleta de colores de ropa y calzado (tonos de fantasía que combinan con el juego)
CharacterCatalog.ClothColors = {
	{ Id = "Midnight", Name = "Medianoche", Color = rgb(34, 42, 72) },
	{ Id = "Royal", Name = "Azul real", Color = rgb(52, 86, 178) },
	{ Id = "Sky", Name = "Celeste", Color = rgb(116, 176, 232) },
	{ Id = "White", Name = "Blanco", Color = rgb(236, 236, 242) },
	{ Id = "Stone", Name = "Piedra", Color = rgb(124, 130, 142) },
	{ Id = "Black", Name = "Negro", Color = rgb(30, 30, 36) },
	{ Id = "Crimson", Name = "Carmesí", Color = rgb(164, 38, 50) },
	{ Id = "Wine", Name = "Vino", Color = rgb(104, 32, 54) },
	{ Id = "Forest", Name = "Bosque", Color = rgb(50, 104, 66) },
	{ Id = "Emerald", Name = "Esmeralda", Color = rgb(42, 152, 114) },
	{ Id = "Sand", Name = "Arena", Color = rgb(204, 178, 134) },
	{ Id = "Leather", Name = "Cuero", Color = rgb(122, 82, 52) },
	{ Id = "Violet", Name = "Violeta", Color = rgb(104, 64, 164) },
	{ Id = "Gold", Name = "Oro", Color = rgb(214, 172, 84) },
}

--------------------------------------------------------------------------------
-- Ropa por capas (accesorios UGC con WrapLayer, del catálogo de Roblox). Elegida y probada
-- por el dueño en Studio sobre nuestro cuerpo: art/wardrobe_preview/SELECCION.md. Los
-- trajes enteros (Tensura, Rimuru, kimonos con hakama) se quitaron: tapaban pantalón y
-- zapatos y abultaban demasiado.
-- Las piezas se preparan en Studio (ServerStorage.CreatorPack.Clothing, ver
-- tools/build_creator_pack.luau): volver a ejecutarlo al cambiar estas listas.
--   AssetId          una pieza (exterior, capa)
--   Pieces = {a, b}  calzado: pie izquierdo y derecho (el orden da igual)
--   Tint = true      prenda blanca/clara: se puede teñir (SurfaceAppearance.Color)
-- La capa de cada hueco (WrapLayer.Order) la pone el juego: calzado 3 < exterior 5 < capa 7.
--------------------------------------------------------------------------------

CharacterCatalog.ClothingLayer = { Shoes = 3, Outer = 5, Cape = 7 }

local function asset(id, name, group, extra)
	local entry = { Id = "u" .. id, Name = name, AssetId = id, Group = group }
	for key, value in extra or {} do
		entry[key] = value
	end
	return entry
end

local function pair(a, b, name, group, extra)
	local entry = { Id = "u" .. a, Name = name, Pieces = { a, b }, Group = group }
	for key, value in extra or {} do
		entry[key] = value
	end
	return entry
end

local TINT = { Tint = true }

-- Exterior: chaquetas, abrigos, haoris y túnicas que dejan ver el pantalón
CharacterCatalog.Outers = {
	{ Id = "None", Name = "Sin exterior" },
	asset(14836299688, "Túnica de aventurero", "Fantasy"),
	asset(91359280176800, "Túnica sencilla", "Fantasy"),
	asset(106685566467274, "Uniforme de aventurero", "Fantasy"),
	asset(14903402542, "Capa anime", "Fantasy"),
	asset(8648380153, "Gabardina blanca", "Fantasy", TINT),
	asset(9039392927, "Abrigo largo negro", "Fantasy"),
	asset(83192762942800, "Gabardina de cazador", "Fantasy"),
	asset(18129926922, "Gabardina infernal", "Fantasy"),
	asset(13022027698, "Abrigo cazademonios", "Fantasy"),
	asset(100517956281783, "Abrigo de sombras", "Fantasy"),
	asset(71449421757011, "Abrigo del cazador", "Fantasy"),
	asset(129857106068910, "Espadachín negro", "Fantasy"),
	asset(88771598809034, "Haori negro", "Fantasy"),
	asset(126196764463969, "Haori rojo", "Fantasy"),
	asset(122161042499889, "Túnica de mago blanca", "Fantasy", TINT),
	asset(72026427000184, "Túnica de mago negra", "Fantasy"),
	asset(131385946887337, "Abrigo de mago astral", "Fantasy"),
	asset(113163126746906, "Armadura de caballero", "Fantasy"),
	asset(112929817250753, "Abrigo militar real", "Fantasy"),
	asset(126677711048379, "Abrigo de vampiro", "Fantasy"),
	asset(72929649230798, "Abrigo de aristócrata", "Fantasy"),
	asset(111819458299154, "Abrigo de monarca", "Fantasy"),
	asset(12444042879, "Sudadera blanca", "Casual", TINT),
	asset(86300207603569, "Sudadera ancha", "Casual", TINT),
	asset(12164571233, "Chaqueta anime negra", "Casual"),
	asset(12164526478, "Chaqueta anime bicolor", "Casual"),
}

-- Capas: van encima del exterior
CharacterCatalog.Capes = {
	{ Id = "None", Name = "Sin capa" },
	asset(133985089133707, "Esclavina oscura", "Fantasy"),
	asset(86620908219572, "Capa real", "Fantasy"),
}

CharacterCatalog.Shoes = {
	pair(131930891541791, 82467185703619, "Botas de cuero", "Fantasy"),
	pair(94240599866454, 132071393038995, "Botas marrones", "Fantasy"),
	pair(94694193329021, 78718565630768, "Botas altas negras", "Fantasy"),
	pair(72856223955579, 98087763477410, "Botas medievales", "Fantasy"),
	pair(94202381824736, 128314204004100, "Botas de fantasía", "Fantasy"),
	pair(139407528542817, 120596455533086, "Botas de viaje", "Fantasy"),
	pair(103708966943089, 114017338041498, "Botas con pelo", "Fantasy"),
	pair(117607948486304, 89101576588034, "Botas de combate", "Fantasy"),
	pair(134816564607991, 136124505926837, "Botas de caballero", "Fantasy"),
	pair(127395236549459, 100793845925288, "Botas de caballero oscuro", "Fantasy"),
	pair(96811617658222, 133447578621743, "Grebas de caballero", "Fantasy"),
	pair(97788508887641, 131594260992163, "Grebas berserker", "Fantasy"),
	pair(112152419442173, 90590441811399, "Botas de sacerdotisa", "Fantasy"),
	pair(85823924880402, 73774614267993, "Botas de príncipe", "Fantasy"),
	pair(87242422009653, 115499796696975, "Botas élficas curvas", "Fantasy"),
	pair(108245788141469, 74117171206085, "Botas élficas", "Fantasy"),
	pair(71695721147368, 91167059249439, "Botas tabi ninja", "Fantasy"),
	pair(123111626813561, 70613449333202, "Zōri", "Fantasy"),
	pair(86805549211394, 87585806579454, "Geta de madera", "Fantasy"),
	pair(96687891114431, 103756945041281, "Geta negras", "Fantasy"),
	pair(133290321572395, 107148586883606, "Sandalias negras", "Fantasy"),
	pair(136283177453383, 134540453511430, "Zapatillas blancas", "Casual", TINT),
	pair(132422534075114, 99862372765323, "Mocasines negros", "Casual"),
	pair(121043383749410, 110524788097721, "Chanclas negras", "Casual"),
	{ Id = "Barefoot", Name = "Descalzo", Group = "Fantasy" },
}

-- Todas las piezas que hay que preparar (pack del creador y servidor)
function CharacterCatalog.ClothingEntries()
	local all = {}
	for _, list in { CharacterCatalog.Outers, CharacterCatalog.Capes, CharacterCatalog.Shoes } do
		for _, entry in list do
			if entry.AssetId or entry.Pieces then
				table.insert(all, entry)
			end
		end
	end
	return all
end

--------------------------------------------------------------------------------
-- Aspecto por defecto y nombre
--------------------------------------------------------------------------------

CharacterCatalog.Default = {
	Hair = "Untamed",
	HairColor = "Black",
	Face = "RimuruCrimson",
	EyeColor = "Blue",
	Skin = "Pale",
	Build = "Normal",
	Height = 1,
	Shirt = "sAdventurer",
	ShirtColor = "Royal",
	Outer = "None",
	OuterColor = "White",
	Cape = "None",
	Pants = "pAdventurer",
	PantsColor = "Leather",
	Shoes = "u131930891541791", -- botas de cuero
	ShoesColor = "White",
}

CharacterCatalog.Name = { Min = 3, Max = 16 }

-- Campo del aspecto -> lista donde se busca su Id
local LISTS = {
	Hair = CharacterCatalog.Hairs,
	HairColor = CharacterCatalog.HairColors,
	Face = CharacterCatalog.Faces,
	EyeColor = CharacterCatalog.EyeColors,
	Skin = CharacterCatalog.SkinTones,
	Build = CharacterCatalog.Builds,
	Shirt = CharacterCatalog.Shirts,
	ShirtColor = CharacterCatalog.ClothColors,
	Outer = CharacterCatalog.Outers,
	OuterColor = CharacterCatalog.ClothColors,
	Cape = CharacterCatalog.Capes,
	Pants = CharacterCatalog.Pants,
	PantsColor = CharacterCatalog.ClothColors,
	Shoes = CharacterCatalog.Shoes,
	ShoesColor = CharacterCatalog.ClothColors,
}

-- Hueco de ropa -> campo de su color (solo se usa si la prenda admite tinte)
CharacterCatalog.ClothingColorField =
	{ Shirt = "ShirtColor", Outer = "OuterColor", Pants = "PantsColor", Shoes = "ShoesColor" }
CharacterCatalog.Fields = LISTS

local indexCache = {}
function CharacterCatalog.Find(list, id)
	local index = indexCache[list]
	if not index then
		index = {}
		for _, entry in list do
			index[entry.Id] = entry
		end
		indexCache[list] = index
	end
	return index[id]
end

-- Busca la opción de un campo (p. ej. Get("Hair", "Spiky"))
function CharacterCatalog.Get(field, id)
	local list = LISTS[field]
	return list and CharacterCatalog.Find(list, id)
end

-- Devuelve un aspecto válido: lo que no exista o venga mal se cambia por el valor por defecto.
-- El servidor lo usa con lo que manda el cliente (nunca se guarda nada sin pasar por aquí).
function CharacterCatalog.Sanitize(appearance)
	local clean = {}
	local source = if type(appearance) == "table" then appearance else {}
	-- Datos antiguos: el atuendo (Outfit) pasa a camiseta + pantalón 2D con sus colores
	if source.Shirt == nil and type(source.Outfit) == "string" then
		source = table.clone(source)
		source.Shirt = "s" .. source.Outfit
		source.Pants = "p" .. source.Outfit
		source.ShirtColor = source.OutfitColor
		source.PantsColor = source.OutfitColor2
	end
	for field, list in LISTS do
		local value = source[field]
		if type(value) == "string" and CharacterCatalog.Find(list, value) then
			clean[field] = value
		else
			clean[field] = CharacterCatalog.Default[field]
		end
	end
	local height = tonumber(source.Height)
	local limits = CharacterCatalog.Height
	if not height or height ~= height then -- (height ~= height detecta NaN)
		height = limits.Default
	end
	height = math.clamp(height, limits.Min, limits.Max)
	clean.Height = math.round(height / limits.Step) / math.round(1 / limits.Step) -- (sin errores de redondeo)
	-- La cara elegida fija la piel (su piel viene pintada): cara y cuello siempre coinciden
	local face = CharacterCatalog.Find(CharacterCatalog.Faces, clean.Face)
	if face and face.Skin and CharacterCatalog.Find(CharacterCatalog.SkinTones, face.Skin) then
		clean.Skin = face.Skin
	end
	return clean
end

-- Limpia el nombre (espacios de sobra) y comprueba longitud y caracteres.
-- Devuelve el nombre limpio, o nil y el motivo. (El filtro de Roblox se pasa en el servidor.)
function CharacterCatalog.CheckName(name)
	if type(name) ~= "string" then
		return nil, "Escribe un nombre"
	end
	name = string.gsub(name, "%s+", " ")
	name = string.match(name, "^%s*(.-)%s*$") or ""
	local length = utf8.len(name)
	if not length then
		return nil, "El nombre tiene caracteres no válidos"
	end
	if length < CharacterCatalog.Name.Min then
		return nil, "El nombre necesita al menos " .. CharacterCatalog.Name.Min .. " letras"
	end
	if length > CharacterCatalog.Name.Max then
		return nil, "El nombre puede tener como máximo " .. CharacterCatalog.Name.Max .. " letras"
	end
	-- Letras (también con tilde y ñ), números, espacios, guion y guion bajo
	for _, code in utf8.codes(name) do
		local char = utf8.char(code)
		local ok = string.match(char, "^[%w _%-]$") ~= nil or code >= 0xC0 and code <= 0x24F
		if not ok then
			return nil, "Usa solo letras, números, espacios o guiones"
		end
	end
	return name
end

return CharacterCatalog
