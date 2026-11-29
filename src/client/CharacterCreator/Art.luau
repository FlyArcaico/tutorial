-- Imágenes, colores y fuentes del menú de personajes (estilo Slime Ascension:
-- cristal azul noche, oro y aguamarina). Las imágenes salen de
-- art/character_creator/build_ui_cc.py y de la pantalla de carga (loading_assets/).
local Art = {}

local function id(n)
	return "rbxassetid://" .. n
end

Art.Images = {
	-- Creador de personajes
	HeaderPlate = id(82756091855308), -- 1024x150
	ButtonPrimary = id(126228963323084), -- 768x168
	ButtonSecondary = id(96967886518727), -- 512x128
	CardNormal = id(119442037448893), -- 9-slice 256 (64..192)
	CardSelected = id(123692552988551), -- 9-slice 256 (64..192)
	TabActive = id(75770280951580), -- 9-slice 192x96
	SliderThumb = id(100593097964118),
	Divider = id(72559485451025), -- 512x32
	RuneOuter = id(113703336158310),
	RuneInner = id(104367631690669),
	-- Iconos blancos (se tiñen con ImageColor3)
	IconHair = id(93954026323625),
	IconFace = id(118934738248959),
	IconBody = id(81652659181750),
	IconClothes = id(115631583994906),
	IconShoes = id(111245948085108),
	IconLock = id(103763039239252),
	IconMouse = id(101249558181877),
	IconArrow = id(71800193648915),
	IconRace = id(89369073290258),
	IconDiamond = id(75424697606745),
	IconCheck = id(89958726288780),
	IconAlert = id(93462649016262),
	-- De la pantalla de carga
	PanelFrame = id(87912941039739), -- Tip_Frame_v2: 9-slice 256 (64..192)
	Logo = id(126238349069125),
	Slime = id(114454064833906), -- mascota (aspecto 512/340)
	SoftGlow = id(134562866463429),
	Sparkle = id(105514127378423),
	Vignette = id(115679549321764),
	LightRays = id(136094424294335),
}

Art.Colors = {
	Night = Color3.fromRGB(8, 14, 34),
	Panel = Color3.fromRGB(14, 24, 54),
	PanelLight = Color3.fromRGB(28, 46, 92),
	Text = Color3.fromRGB(236, 242, 255),
	Muted = Color3.fromRGB(150, 172, 210),
	Dim = Color3.fromRGB(96, 112, 150),
	Aqua = Color3.fromRGB(110, 230, 255),
	Cyan = Color3.fromRGB(70, 190, 255),
	Gold = Color3.fromRGB(255, 214, 120),
	GoldDeep = Color3.fromRGB(214, 168, 82),
	Red = Color3.fromRGB(255, 110, 120),
	Green = Color3.fromRGB(110, 230, 150),
}

Art.Fonts = {
	Title = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold),
	Fantasy = Font.new("rbxasset://fonts/families/Fondamento.json"),
	Body = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Medium),
	Bold = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Bold),
}

return Art
