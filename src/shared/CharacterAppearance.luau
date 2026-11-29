-- Pone el aspecto del creador (pelo, cara, piel, ropa, calzado) a un cuerpo R15.
-- Es la MISMA función para la vista previa del menú (cliente) y para el personaje real
-- (servidor, al pulsar "Entrar al mundo"): así el personaje del juego es idéntico al creado.
--
-- El cuerpo base sale de server/CharacterAssets.luau (uno por complexión) y ya trae la
-- cabeza clásica ("HeadShape") donde van las calcomanías de la cara.
--
-- Orden de montaje (CharacterAppearance.Assemble):
--   1. cuerpo de la complexión elegida   2. altura (y escala de raza) con Model:ScaleTo
--   3. piel, cara, pelo, ropa y calzado AJUSTADOS al cuerpo ya escalado
--   4. (servidor) equipo visible, encima de todo (shared/EquipmentVisuals)
local CharacterCatalog = require(script.Parent.CharacterCatalog)

local CharacterAppearance = {}

local BODY_PARTS = {
	"Head",
	"UpperTorso",
	"LowerTorso",
	"LeftUpperArm",
	"LeftLowerArm",
	"LeftHand",
	"RightUpperArm",
	"RightLowerArm",
	"RightHand",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
}

local SOLE_COLOR = Color3.fromRGB(42, 34, 30)
local GOLD = Color3.fromRGB(214, 172, 84)
local STEEL = Color3.fromRGB(146, 154, 172)

local function colorOf(field, id)
	local entry = CharacterCatalog.Get(field, id) or CharacterCatalog.Get(field, CharacterCatalog.Default[field])
	return entry.Color
end

--------------------------------------------------------------------------------
-- Cabeza clásica: la cabeza R15 por defecto es "dinámica" (las calcomanías siguen su
-- mapa UV y salen rotas), así que se oculta y encima va una cabeza clásica del mismo
-- tamaño. El pelo sigue enganchado a la cabeza real, así que encaja igual.
--------------------------------------------------------------------------------

function CharacterAppearance.PrepareHead(rig)
	local head = rig:FindFirstChild("Head")
	if not head then
		return nil
	end
	local shape = rig:FindFirstChild("HeadShape")
	if shape then
		return shape
	end

	head.Transparency = 1
	for _, child in head:GetChildren() do
		if child:IsA("FaceControls") or child:IsA("Decal") then
			child:Destroy()
		end
	end

	shape = Instance.new("Part")
	shape.Name = "HeadShape"
	shape.Size = head.Size
	shape.CFrame = head.CFrame
	shape.Color = head.Color
	shape.CanCollide = false
	shape.CanQuery = false
	shape.CanTouch = false
	shape.Massless = true
	shape.TopSurface = Enum.SurfaceType.Smooth
	shape.BottomSurface = Enum.SurfaceType.Smooth
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Head
	mesh.Parent = shape
	local weld = Instance.new("Weld")
	weld.Name = "HeadShapeWeld"
	weld.Part0 = head
	weld.Part1 = shape
	weld.Parent = shape

	for index, name in { "FaceIris", "FaceBrows", "FaceLines" } do
		local decal = Instance.new("Decal")
		decal.Name = name
		decal.Face = Enum.NormalId.Front
		decal.ZIndex = index
		decal.Parent = shape
	end
	shape.Parent = rig
	return shape
end

--------------------------------------------------------------------------------
-- Piezas que se pegan al cuerpo (pelo, calzado)
--------------------------------------------------------------------------------

local function findAttachment(rig, name)
	for _, partName in BODY_PARTS do
		local part = rig:FindFirstChild(partName)
		local attachment = part and part:FindFirstChild(name)
		if attachment and attachment:IsA("Attachment") then
			return attachment
		end
	end
	return nil
end

-- Igual que Humanoid:AddAccessory pero funciona también fuera del mundo (antes de aparecer)
local function attachAccessory(rig, accessory)
	local handle = accessory:FindFirstChild("Handle")
	if not handle then
		return false
	end
	for _, attachment in handle:GetChildren() do
		if attachment:IsA("Attachment") then
			local target = findAttachment(rig, attachment.Name)
			if target then
				handle.CFrame = target.WorldCFrame * attachment.CFrame:Inverse()
				local weld = Instance.new("Weld")
				weld.Name = "AccessoryWeld"
				weld.Part0 = target.Parent
				weld.Part1 = handle
				weld.C0 = target.CFrame
				weld.C1 = attachment.CFrame
				weld.Parent = handle
				accessory.Parent = rig
				return true
			end
		end
	end
	return false
end

local function decorPart(name, size, color, material)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = true
	return part
end

-- Pieza pegada a "base" con un desplazamiento local
-- Escala del cuerpo mientras se ajustan piezas (el cuerpo ya está escalado: altura y raza).
-- Las medidas de los estilos están pensadas a escala 1; piece() las adapta.
local fitScale = 1

-- Tamaño de una parte del cuerpo como si estuviera a escala 1
local function sizeOf(part)
	return part.Size / fitScale
end

local function piece(model, base, name, size, offset, color, material, shape)
	size *= fitScale
	offset = CFrame.new(offset.Position * fitScale) * offset.Rotation
	local part = decorPart(name, size, color, material)
	if shape then
		part.Shape = shape
	end
	part.CFrame = base.CFrame * offset
	local weld = Instance.new("Weld")
	weld.Part0 = base
	weld.Part1 = part
	weld.C0 = offset
	weld.Parent = part
	part.Parent = model
	return part
end

--------------------------------------------------------------------------------
-- Calzado: cada estilo construye piezas sobre el pie y la parte baja de la pierna.
-- En R15 el frente es -Z.
--------------------------------------------------------------------------------

local LEATHER = Enum.Material.Leather
local FABRIC = Enum.Material.Fabric
local METAL = Enum.Material.Metal

local function shell(model, foot, color, material, extraHeight)
	local fs = sizeOf(foot)
	local h = fs.Y + 0.05 + (extraHeight or 0)
	piece(
		model,
		foot,
		"Shoe",
		Vector3.new(fs.X + 0.08, h, fs.Z + 0.12),
		CFrame.new(0, h / 2 - fs.Y / 2 - 0.01, -0.05),
		color,
		material
	)
	piece(
		model,
		foot,
		"Sole",
		Vector3.new(fs.X + 0.12, 0.09, fs.Z + 0.16),
		CFrame.new(0, -fs.Y / 2 - 0.02, -0.05),
		SOLE_COLOR,
		Enum.Material.SmoothPlastic
	)
end

local function shaft(model, leg, height, color, material, grow)
	local ls = sizeOf(leg)
	grow = grow or 0.07
	return piece(
		model,
		leg,
		"Shaft",
		Vector3.new(ls.X + grow, height, ls.Z + grow),
		CFrame.new(0, -ls.Y / 2 + height / 2, 0),
		color,
		material
	)
end

local function ring(model, leg, y, thickness, grow, color, material)
	local ls = sizeOf(leg)
	return piece(
		model,
		leg,
		"Band",
		Vector3.new(ls.X + grow, thickness, ls.Z + grow),
		CFrame.new(0, -ls.Y / 2 + y, 0),
		color,
		material
	)
end

local SHOE_BUILDERS = {}

function SHOE_BUILDERS.TravelBoots(model, foot, leg, color)
	local dark = color:Lerp(Color3.new(), 0.35)
	shell(model, foot, color, LEATHER)
	local h = sizeOf(leg).Y * 0.55
	shaft(model, leg, h, color, LEATHER)
	ring(model, leg, h - 0.06, 0.16, 0.16, color:Lerp(Color3.new(1, 1, 1), 0.12), LEATHER) -- doblez
	ring(model, leg, h * 0.45, 0.08, 0.1, dark, LEATHER) -- correa
	piece(
		model,
		leg,
		"Buckle",
		Vector3.new(0.18, 0.14, 0.04),
		CFrame.new(0.18, -sizeOf(leg).Y / 2 + h * 0.45, -sizeOf(leg).Z / 2 - 0.06),
		GOLD,
		METAL
	)
end

function SHOE_BUILDERS.AnkleBoots(model, foot, leg, color)
	shell(model, foot, color, LEATHER)
	local h = sizeOf(leg).Y * 0.24
	shaft(model, leg, h, color, LEATHER)
	ring(model, leg, h - 0.03, 0.07, 0.11, color:Lerp(Color3.new(), 0.4), LEATHER)
	-- lengüeta delantera con cordones
	piece(
		model,
		leg,
		"Tongue",
		Vector3.new(0.34, h, 0.04),
		CFrame.new(0, -sizeOf(leg).Y / 2 + h / 2, -sizeOf(leg).Z / 2 - 0.05),
		color:Lerp(Color3.new(1, 1, 1), 0.15),
		LEATHER
	)
	for k = 1, 2 do
		piece(
			model,
			leg,
			"Lace",
			Vector3.new(0.36, 0.035, 0.03),
			CFrame.new(0, -sizeOf(leg).Y / 2 + h * k / 3, -sizeOf(leg).Z / 2 - 0.075),
			SOLE_COLOR
		)
	end
end

function SHOE_BUILDERS.ClothShoes(model, foot, leg, color)
	shell(model, foot, color, FABRIC, -0.02)
	ring(model, leg, 0.05, 0.08, 0.1, color:Lerp(Color3.new(), 0.3), FABRIC)
end

function SHOE_BUILDERS.TallBoots(model, foot, leg, color)
	local dark = color:Lerp(Color3.new(), 0.35)
	shell(model, foot, color, LEATHER)
	local h = sizeOf(leg).Y * 0.86
	shaft(model, leg, h, color, LEATHER)
	ring(model, leg, h - 0.02, 0.2, 0.22, color:Lerp(Color3.new(1, 1, 1), 0.1), LEATHER) -- borde ancho
	for _, y in { h * 0.3, h * 0.58 } do
		ring(model, leg, y, 0.07, 0.11, dark, LEATHER)
		piece(
			model,
			leg,
			"Buckle",
			Vector3.new(0.14, 0.12, 0.04),
			CFrame.new(0.2, -sizeOf(leg).Y / 2 + y, -sizeOf(leg).Z / 2 - 0.07),
			GOLD,
			METAL
		)
	end
end

function SHOE_BUILDERS.PlateBoots(model, foot, leg, color)
	shell(model, foot, STEEL, METAL)
	local fs = sizeOf(foot)
	piece(
		model,
		foot,
		"ToeTrim",
		Vector3.new(fs.X + 0.1, 0.06, 0.06),
		CFrame.new(0, fs.Y * 0.2, -fs.Z / 2 - 0.12),
		GOLD,
		METAL
	)
	local h = sizeOf(leg).Y * 0.8
	shaft(model, leg, h, color, LEATHER) -- cuero (del color elegido) debajo de las placas
	-- placa delantera y rodillera
	piece(
		model,
		leg,
		"Greave",
		Vector3.new(sizeOf(leg).X * 0.78, h * 0.92, 0.08),
		CFrame.new(0, -sizeOf(leg).Y / 2 + h * 0.48, -sizeOf(leg).Z / 2 - 0.07),
		STEEL,
		METAL
	)
	piece(
		model,
		leg,
		"GreaveTrim",
		Vector3.new(sizeOf(leg).X * 0.82, 0.06, 0.1),
		CFrame.new(0, -sizeOf(leg).Y / 2 + h * 0.94, -sizeOf(leg).Z / 2 - 0.08),
		GOLD,
		METAL
	)
	piece(
		model,
		leg,
		"Knee",
		Vector3.new(sizeOf(leg).X * 0.62, 0.34, 0.14),
		CFrame.new(0, sizeOf(leg).Y / 2 - 0.12, -sizeOf(leg).Z / 2 - 0.04),
		STEEL,
		METAL
	)
	piece(
		model,
		leg,
		"KneeGem",
		Vector3.new(0.12, 0.12, 0.05),
		CFrame.new(0, sizeOf(leg).Y / 2 - 0.12, -sizeOf(leg).Z / 2 - 0.12) * CFrame.Angles(0, 0, math.rad(45)),
		GOLD,
		METAL
	)
end

function SHOE_BUILDERS.MageBoots(model, foot, leg, color)
	shell(model, foot, color, FABRIC)
	local fs = sizeOf(foot)
	-- punta curvada hacia arriba
	piece(
		model,
		foot,
		"Toe",
		Vector3.new(fs.X * 0.6, 0.18, 0.4),
		CFrame.new(0, fs.Y * 0.05, -fs.Z / 2 - 0.2) * CFrame.Angles(math.rad(28), 0, 0),
		color,
		FABRIC
	)
	piece(
		model,
		foot,
		"ToeTip",
		Vector3.new(0.18, 0.18, 0.18),
		CFrame.new(0, fs.Y * 0.32, -fs.Z / 2 - 0.36),
		GOLD,
		METAL,
		Enum.PartType.Ball
	)
	local h = sizeOf(leg).Y * 0.42
	shaft(model, leg, h, color, FABRIC)
	ring(model, leg, h - 0.03, 0.08, 0.14, GOLD, METAL)
	ring(model, leg, h - 0.13, 0.05, 0.1, color:Lerp(Color3.new(1, 1, 1), 0.25), FABRIC)
end

local function buildShoes(rig, shoesId, color)
	local old = rig:FindFirstChild("CC_Shoes")
	if old then
		old:Destroy()
	end
	local builder = SHOE_BUILDERS[shoesId] or SHOE_BUILDERS[CharacterCatalog.Default.Shoes]
	local model = Instance.new("Model")
	model.Name = "CC_Shoes"
	fitScale = rig:GetScale()
	for _, side in { "Left", "Right" } do
		local foot = rig:FindFirstChild(side .. "Foot")
		local leg = rig:FindFirstChild(side .. "LowerLeg")
		if foot and leg then
			builder(model, foot, leg, color)
		end
	end
	fitScale = 1
	model.Parent = rig
end

--------------------------------------------------------------------------------
-- API
--------------------------------------------------------------------------------

-- Prepara un accesorio (pelo o cara), lo escala como el cuerpo (que ya tiene su altura) y
-- lo pega en su sitio. Devuelve true si se pudo colocar.
local function fitAccessory(rig, accessory)
	for _, part in accessory:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
		end
	end
	local scale = rig:GetScale()
	if math.abs(scale - 1) > 0.0001 then
		local holder = Instance.new("Model")
		accessory.Parent = holder
		holder:ScaleTo(scale)
		accessory.Parent = nil
		holder:Destroy()
	end
	if attachAccessory(rig, accessory) then
		return true
	end
	accessory:Destroy()
	return false
end

-- Tiñe un pelo multiplicando su textura (las sombras y brillos pintados se conservan)
function CharacterAppearance.TintHair(accessory, color)
	for _, part in accessory:GetDescendants() do
		if part:IsA("MeshPart") then
			local sa = part:FindFirstChildOfClass("SurfaceAppearance")
			if sa then
				sa.Color = color
			else
				-- (sin SurfaceAppearance preparada: color liso como último recurso)
				part.TextureID = ""
				part.Color = color
			end
		end
	end
end

-- Pone todo el aspecto (menos la altura). hairLibrary = carpeta con los accesorios de
-- pelo por Id (ReplicatedStorage.CharacterAssets.Hair); las caras se buscan en su hermana
-- CharacterAssets.Faces. Se puede llamar varias veces
-- sobre el mismo cuerpo (la vista previa lo hace en cada cambio).
function CharacterAppearance.Apply(rig, appearance, hairLibrary)
	appearance = CharacterCatalog.Sanitize(appearance)

	-- Piel
	local skin = colorOf("Skin", appearance.Skin)
	for _, name in BODY_PARTS do
		local part = rig:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			part.Color = skin
		end
	end
	local bodyColors = rig:FindFirstChildOfClass("BodyColors")
	if bodyColors then
		bodyColors.HeadColor3 = skin
		bodyColors.TorsoColor3 = skin
		bodyColors.LeftArmColor3 = skin
		bodyColors.RightArmColor3 = skin
		bodyColors.LeftLegColor3 = skin
		bodyColors.RightLegColor3 = skin
	end

	-- Cara: accesorio UGC de cara completa (trae su piel pintada; la piel del cuerpo ya se
	-- igualó a ella en Sanitize). La cabeza clásica de debajo se oculta para que no asome.
	local faceLibrary = hairLibrary and hairLibrary.Parent and hairLibrary.Parent:FindFirstChild("Faces")
	local headShape = CharacterAppearance.PrepareHead(rig)
	for _, child in rig:GetChildren() do
		if child:IsA("Accessory") and child:GetAttribute("CreatorFace") then
			child:Destroy()
		end
	end
	-- (si Roblox retirara una cara, se usa la de por defecto)
	local faceSource = faceLibrary
		and (faceLibrary:FindFirstChild(appearance.Face) or faceLibrary:FindFirstChild(CharacterCatalog.Default.Face))
	local faceOn = false
	if faceSource then
		local accessory = faceSource:Clone()
		accessory:SetAttribute("CreatorFace", true)
		faceOn = fitAccessory(rig, accessory)
	end
	if headShape then
		headShape.Color = skin
		-- sin cara del catálogo (aún cargando): cabeza lisa del color de la piel
		headShape.Transparency = if faceOn then 1 else 0
		for _, decal in headShape:GetChildren() do
			if decal:IsA("Decal") then
				decal.Transparency = 1
			end
		end
	end

	-- Ropa (plantillas teñidas)
	for _, child in rig:GetChildren() do
		if child:IsA("Clothing") or child:IsA("ShirtGraphic") then
			child:Destroy()
		end
	end
	local outfit = CharacterCatalog.Get("Outfit", appearance.Outfit)
	local shirt = Instance.new("Shirt")
	shirt.Name = "Shirt"
	shirt.ShirtTemplate = "rbxassetid://" .. outfit.Shirt
	shirt.Color3 = colorOf("OutfitColor", appearance.OutfitColor)
	shirt.Parent = rig
	local pants = Instance.new("Pants")
	pants.Name = "Pants"
	pants.PantsTemplate = "rbxassetid://" .. outfit.Pants
	pants.Color3 = colorOf("OutfitColor2", appearance.OutfitColor2)
	pants.Parent = rig

	-- Pelo: accesorio UGC teñido con SurfaceAppearance.Color (conserva sombras y brillos).
	-- El servidor ya le preparó la SurfaceAppearance (server/CharacterAssets).
	for _, child in rig:GetChildren() do
		if child:IsA("Accessory") and child:GetAttribute("CreatorHair") then
			child:Destroy()
		end
	end
	-- (si Roblox retirara un peinado, se usa el de por defecto)
	local source = hairLibrary
		and (hairLibrary:FindFirstChild(appearance.Hair) or hairLibrary:FindFirstChild(CharacterCatalog.Default.Hair))
	if source then
		local accessory = source:Clone()
		accessory:SetAttribute("CreatorHair", true)
		CharacterAppearance.TintHair(accessory, colorOf("HairColor", appearance.HairColor))
		fitAccessory(rig, accessory)
	end

	-- Calzado
	buildShoes(rig, appearance.Shoes, colorOf("ShoesColor", appearance.ShoesColor))

	rig:SetAttribute("Build", appearance.Build)
	return appearance
end

-- Escala de altura (para Model:ScaleTo)
function CharacterAppearance.Scale(appearance)
	return CharacterCatalog.Sanitize(appearance).Height
end

-- Montaje completo en el orden correcto. baseRig = cuerpo de la complexión (no se toca:
-- se trabaja sobre una copia). extraScale = escala de la raza (Ogre, Major Elf...).
-- totalScale (opcional) fuerza la escala final (el Slime usa 1: su cuerpo humano no se ve).
function CharacterAppearance.Assemble(baseRig, appearance, hairLibrary, extraScale, totalScale)
	appearance = CharacterCatalog.Sanitize(appearance)
	local rig = baseRig:Clone()
	local scale = totalScale or appearance.Height * (extraScale or 1)
	if math.abs(scale - 1) > 0.0001 then
		rig:ScaleTo(scale)
	end
	CharacterAppearance.Apply(rig, appearance, hairLibrary)
	return rig, appearance
end

return CharacterAppearance
