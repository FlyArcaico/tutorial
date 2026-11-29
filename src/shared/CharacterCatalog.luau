-- Opciones del creador de personajes: peinados, caras, cuerpo, ropa, calzado y colores.
-- Lo usan el menú (vista previa) y el servidor (validar y crear el personaje real), así
-- que el personaje del menú y el del juego salen SIEMPRE de esta misma lista.
--
-- Para añadir una opción basta con añadir una fila aquí:
--   · Peinados y caras: accesorios UGC del catálogo de Roblox (revisados en Studio, ver
--     art/hair_preview y art/face_preview). El servidor los carga con InsertService.
--   · Ropa: imágenes propias (art/character_creator/, subidas a Roblox).
--   · Calzado: piezas 3D que se construyen en shared/CharacterAppearance.luau.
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
-- Ropa (plantillas propias en tonos claros: Roblox las tiñe con Clothing.Color3)
--------------------------------------------------------------------------------

CharacterCatalog.Outfits = {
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
-- Calzado (piezas 3D: ver CharacterAppearance.luau)
--------------------------------------------------------------------------------

CharacterCatalog.Shoes = {
	{ Id = "TravelBoots", Name = "Botas de viaje" },
	{ Id = "AnkleBoots", Name = "Botines" },
	{ Id = "ClothShoes", Name = "Zapatos de tela" },
	{ Id = "TallBoots", Name = "Botas altas" },
	{ Id = "PlateBoots", Name = "Grebas de placas" },
	{ Id = "MageBoots", Name = "Botas de mago" },
}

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
	Outfit = "Swordsman",
	OutfitColor = "Midnight",
	OutfitColor2 = "Black",
	Shoes = "TravelBoots",
	ShoesColor = "Leather",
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
	Outfit = CharacterCatalog.Outfits,
	OutfitColor = CharacterCatalog.ClothColors,
	OutfitColor2 = CharacterCatalog.ClothColors,
	Shoes = CharacterCatalog.Shoes,
	ShoesColor = CharacterCatalog.ClothColors,
}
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
