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
--      (la ropa y el calzado son ropa por capas: se adaptan solos al cuerpo con WrapLayer)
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
-- Piezas que se pegan al cuerpo (pelo, cara, ropa por capas)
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

--------------------------------------------------------------------------------
-- API
--------------------------------------------------------------------------------

-- Prepara un accesorio (pelo, cara o prenda), lo escala como el cuerpo (que ya tiene su
-- altura) y lo pega en su sitio. Devuelve true si se pudo colocar.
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

-- Tiñe una prenda blanca multiplicando su textura (solo prendas con Tint en el catálogo)
local function tintClothing(accessory, color)
	for _, part in accessory:GetDescendants() do
		if part:IsA("SurfaceAppearance") then
			part.Color = color
		end
	end
end

-- Ropa por capas: cada hueco (Shoes, Outer, Cape) con su capa fija (ClothingLayer).
-- Si la prenda de un hueco no cambia, solo se actualiza el tinte (volver a ponerla obliga
-- a recalcular el ajuste al cuerpo, y la vista previa llama a Apply en cada cambio).
local CLOTHING_SLOTS = { "Shoes", "Outer", "Cape" }

local function applyClothing(rig, appearance, clothingLibrary)
	for _, slot in CLOTHING_SLOTS do
		local id = appearance[slot]
		local entry = CharacterCatalog.Get(slot, id)
		local colorField = CharacterCatalog.ClothingColorField[slot]
		local color = if entry
				and entry.Tint
				and colorField
			then colorOf(colorField, appearance[colorField])
			else Color3.new(1, 1, 1)
		local current = {}
		for _, child in rig:GetChildren() do
			if child:IsA("Accessory") and child:GetAttribute("CreatorClothing") == slot then
				table.insert(current, child)
			end
		end
		local same = #current > 0 and current[1]:GetAttribute("ClothingId") == id
		if same then
			for _, accessory in current do
				tintClothing(accessory, color)
			end
		else
			for _, accessory in current do
				accessory:Destroy()
			end
			local source = clothingLibrary and clothingLibrary:FindFirstChild(id)
			if source then
				for _, piece in source:GetChildren() do
					if piece:IsA("Accessory") then
						local accessory = piece:Clone()
						accessory:SetAttribute("CreatorClothing", slot)
						accessory:SetAttribute("ClothingId", id)
						local wrap = accessory:FindFirstChildWhichIsA("WrapLayer", true)
						if wrap then
							wrap.Order = CharacterCatalog.ClothingLayer[slot]
						end
						tintClothing(accessory, color)
						fitAccessory(rig, accessory)
					end
				end
			end
		end
	end
end

-- Pone todo el aspecto (menos la altura). hairLibrary = carpeta con los accesorios de
-- pelo por Id (ReplicatedStorage.CharacterAssets.Hair); las caras y la ropa se buscan en
-- sus hermanas CharacterAssets.Faces y CharacterAssets.Clothing. Se puede llamar varias
-- veces sobre el mismo cuerpo (la vista previa lo hace en cada cambio).
-- options.NoClothes: sin ropa por capas (miniaturas de pelo y cara, mucho más ligeras).
function CharacterAppearance.Apply(rig, appearance, hairLibrary, options)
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

	-- Camiseta interior y pantalón: ropa 2D (plantillas), debajo de la ropa por capas
	for _, child in rig:GetChildren() do
		if child:IsA("Clothing") or child:IsA("ShirtGraphic") then
			child:Destroy()
		end
	end
	local shirtEntry = CharacterCatalog.Get("Shirt", appearance.Shirt)
	local shirt = Instance.new("Shirt")
	shirt.Name = "Shirt"
	shirt.ShirtTemplate = "rbxassetid://" .. shirtEntry.Template
	shirt.Color3 = if shirtEntry.Tint then colorOf("ShirtColor", appearance.ShirtColor) else Color3.new(1, 1, 1)
	shirt.Parent = rig
	local pantsEntry = CharacterCatalog.Get("Pants", appearance.Pants)
	local pants = Instance.new("Pants")
	pants.Name = "Pants"
	pants.PantsTemplate = "rbxassetid://" .. pantsEntry.Template
	pants.Color3 = if pantsEntry.Tint then colorOf("PantsColor", appearance.PantsColor) else Color3.new(1, 1, 1)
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

	-- Ropa por capas y calzado
	if not (options and options.NoClothes) then
		local clothingLibrary = hairLibrary and hairLibrary.Parent and hairLibrary.Parent:FindFirstChild("Clothing")
		applyClothing(rig, appearance, clothingLibrary)
	end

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
