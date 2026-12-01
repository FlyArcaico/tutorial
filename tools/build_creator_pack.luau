-- Construye ServerStorage.CreatorPack (peinados, caras y ropa por capas del creador) EN STUDIO.
-- Por qué: los scripts del juego no pueden poner SurfaceAppearance.ColorMap (solo Studio /
-- plugins), y el tinte del pelo y de la ropa blanca lo necesita. Aquí se prepara una vez y se
-- guarda en el lugar; en el juego solo se cambia SurfaceAppearance.Color, que sí está permitido.
--
-- Cómo usarlo: ejecutar en la barra de comandos de Studio (modo edición) o con el MCP
-- (execute_luau, Edit), y GUARDAR el lugar. Volver a ejecutarlo al cambiar
-- shared/CharacterCatalog.luau (Hairs, Faces, Tops, Capes, Bottoms o Shoes).
-- Lo usa server/CharacterAssets.luau.
--
-- Estructura: CreatorPack/Hair/<Id>, CreatorPack/Faces/<Id> (accesorios) y
-- CreatorPack/Clothing/<Id> (carpeta con 1 accesorio, o 2 en el calzado). Cada pieza lleva el
-- atributo AssetId para detectar si el catálogo cambió.
local InsertService = game:GetService("InsertService")
local ServerStorage = game:GetService("ServerStorage")
-- (copia del módulo: en modo edición require() guarda la versión vieja del código)
local catalogCopy = game.ReplicatedStorage.Shared.CharacterCatalog:Clone()
catalogCopy.Parent = game.ReplicatedStorage.Shared
local CharacterCatalog = require(catalogCopy)
catalogCopy:Destroy()

local old = ServerStorage:FindFirstChild("CreatorPack")
local pack = Instance.new("Folder")
pack.Name = "CreatorPack"
local function subfolder(name)
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = pack
	return folder
end
local hairFolder = subfolder("Hair")
local faceFolder = subfolder("Faces")
local clothingFolder = subfolder("Clothing")

local report = {}

-- SurfaceAppearance desde la textura simple, para poder teñir multiplicando
local function makeTintable(accessory)
	for _, part in accessory:GetDescendants() do
		if part:IsA("MeshPart") and part.TextureID ~= "" and not part:FindFirstChildOfClass("SurfaceAppearance") then
			local sa = Instance.new("SurfaceAppearance")
			sa.ColorMap = part.TextureID
			sa.Parent = part
		end
	end
end

local function load(assetId, label)
	for attempt = 1, 3 do
		local ok, model = pcall(InsertService.LoadAsset, InsertService, assetId)
		if ok then
			local accessory = model:FindFirstChildWhichIsA("Accessory", true)
			if accessory then
				accessory.Parent = nil
				model:Destroy()
				return accessory
			end
			model:Destroy()
			table.insert(report, "SIN ACCESORIO " .. label)
			return nil
		end
		task.wait(attempt)
	end
	table.insert(report, "FALLO " .. label)
	return nil
end

-- Reutiliza lo que ya estaba preparado (y no ha cambiado) para no descargarlo otra vez
local function reuse(oldFolderName, id, assetId)
	local previous = old and old:FindFirstChild(oldFolderName) and old[oldFolderName]:FindFirstChild(id)
	if previous and previous:GetAttribute("AssetId") == assetId then
		return previous:Clone()
	end
	return nil
end

local function addAccessory(entry, target, tint, folderName)
	local accessory = reuse(folderName, entry.Id, entry.AssetId) or load(entry.AssetId, entry.Id)
	if not accessory then
		return
	end
	accessory.Name = entry.Id
	accessory:SetAttribute("AssetId", entry.AssetId)
	if tint then
		makeTintable(accessory)
	end
	accessory.Parent = target
end

for _, hair in CharacterCatalog.Hairs do
	addAccessory(hair, hairFolder, true, "Hair")
end
for _, face in CharacterCatalog.Faces do
	addAccessory(face, faceFolder, false, "Faces")
end

local clothingCount = 0
for index, entry in CharacterCatalog.ClothingEntries() do
	local key = entry.AssetId or entry.Pieces[1]
	local holder = reuse("Clothing", entry.Id, key)
	if not holder then
		holder = Instance.new("Folder")
		holder.Name = entry.Id
		holder:SetAttribute("AssetId", key)
		local ok = true
		for pieceIndex, assetId in entry.Pieces or { entry.AssetId } do
			local accessory = load(assetId, entry.Id)
			if not accessory then
				ok = false
				break
			end
			accessory.Name = "Piece" .. pieceIndex
			accessory:SetAttribute("AssetId", assetId)
			local hasWrap = accessory:FindFirstChildWhichIsA("WrapLayer", true) ~= nil
			if not hasWrap then
				table.insert(report, "SIN CAPAS " .. entry.Id)
			end
			accessory.Parent = holder
		end
		if not ok then
			holder:Destroy()
			holder = nil
		end
	end
	if holder then
		if entry.Tint then
			for _, accessory in holder:GetChildren() do
				makeTintable(accessory)
			end
		end
		holder.Parent = clothingFolder
		clothingCount += 1
	end
	if index % 10 == 0 then
		task.wait()
	end
end

if old then
	old:Destroy()
end
pack.Parent = ServerStorage
pcall(function()
	game:GetService("ChangeHistoryService"):SetWaypoint("CreatorPack")
end)
return string.format(
	"pelos=%d caras=%d ropa=%d/%d %s",
	#hairFolder:GetChildren(),
	#faceFolder:GetChildren(),
	clothingCount,
	#CharacterCatalog.ClothingEntries(),
	table.concat(report, "; ")
)
