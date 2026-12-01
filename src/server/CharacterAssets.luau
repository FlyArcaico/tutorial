-- Prepara al arrancar el servidor lo que necesita el creador de personajes y lo deja en
-- ReplicatedStorage.CharacterAssets (así el menú y el servidor usan exactamente lo mismo):
--   Hair/<Id>          peinados UGC (con SurfaceAppearance lista para teñir) cargados con InsertService
--   Faces/<Id>         caras UGC de cara completa
--   Clothing/<Id>      ropa por capas y calzado (carpeta con 1 pieza, o 2 en el calzado)
--   BaseRigs/<Build>   cuerpo R15 vacío para cada complexión, con la cabeza clásica lista
-- Cuando termina pone el atributo Ready = true en la carpeta.
local InsertService = game:GetService("InsertService")
local ServerStorage = game:GetService("ServerStorage")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterAppearance = require(ReplicatedStorage.Shared.CharacterAppearance)
local CharacterCatalog = require(ReplicatedStorage.Shared.CharacterCatalog)

local CharacterAssets = {}

local folder = Instance.new("Folder")
folder.Name = "CharacterAssets"
local hairFolder = Instance.new("Folder")
hairFolder.Name = "Hair"
hairFolder.Parent = folder
local faceFolder = Instance.new("Folder")
faceFolder.Name = "Faces"
faceFolder.Parent = folder
local clothingFolder = Instance.new("Folder")
clothingFolder.Name = "Clothing"
clothingFolder.Parent = folder
local rigFolder = Instance.new("Folder")
rigFolder.Name = "BaseRigs"
rigFolder.Parent = folder
folder.Parent = ReplicatedStorage

local function retry(attempts, fn)
	local ok, result
	for attempt = 1, attempts do
		ok, result = pcall(fn)
		if ok then
			return result
		end
		task.wait(attempt)
	end
	error(result)
end

-- Copia ya preparada en Studio (ServerStorage.CreatorPack, ver tools/build_creator_pack.luau):
-- el pelo trae su SurfaceAppearance lista para teñir (los scripts no pueden crearla)
local function fromPack(entry, target, packFolderName)
	local pack = ServerStorage:FindFirstChild("CreatorPack")
	local source = pack and pack:FindFirstChild(packFolderName) and pack[packFolderName]:FindFirstChild(entry.Id)
	if source and source:GetAttribute("AssetId") == entry.AssetId then
		source:Clone().Parent = target
		return true
	end
	return false
end

-- Carga un accesorio UGC del catálogo (pelo o cara) y lo deja en "target" con el Id del catálogo
local function loadAccessory(entry, target, kind)
	local ok, result = pcall(retry, 3, function()
		return InsertService:LoadAsset(entry.AssetId)
	end)
	if not ok then
		warn("[Slime Ascension] No se pudo cargar", kind, entry.Id, entry.AssetId, result)
		return
	end
	local accessory = result:FindFirstChildWhichIsA("Accessory", true)
	if not accessory then
		warn("[Slime Ascension]", kind, "sin accesorio:", entry.Id)
		result:Destroy()
		return
	end
	accessory.Name = entry.Id
	accessory.Parent = target
	result:Destroy()
end

-- Prenda que no está en CreatorPack: se carga ahora (sin tinte si la prenda lo necesitaba)
local function loadClothing(entry)
	local holder = Instance.new("Folder")
	holder.Name = entry.Id
	for index, assetId in entry.Pieces or { entry.AssetId } do
		local model = retry(3, function()
			return InsertService:LoadAsset(assetId)
		end)
		local accessory = model:FindFirstChildWhichIsA("Accessory", true)
		if not accessory then
			model:Destroy()
			holder:Destroy()
			warn("[Slime Ascension] Prenda sin accesorio:", entry.Id, assetId)
			return
		end
		accessory.Name = "Piece" .. index
		accessory.Parent = holder
		model:Destroy()
	end
	holder.Parent = clothingFolder
end

local function clothingFromPack(entry)
	local pack = ServerStorage:FindFirstChild("CreatorPack")
	local source = pack and pack:FindFirstChild("Clothing") and pack.Clothing:FindFirstChild(entry.Id)
	if source and source:GetAttribute("AssetId") == (entry.AssetId or entry.Pieces[1]) then
		source:Clone().Parent = clothingFolder
		return true
	end
	return false
end

local function buildRig(build)
	local description = Instance.new("HumanoidDescription")
	description.WidthScale = build.Width
	description.DepthScale = build.Depth
	local rig = retry(3, function()
		return Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R15)
	end)
	rig.Name = build.Id
	-- Sin el script "Animate" de Roblox: las animaciones son las nuestras (client/Animator.luau)
	local animate = rig:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	-- Quitar accesorios o ropa que pudieran venir por defecto
	for _, child in rig:GetChildren() do
		if child:IsA("Accessory") or child:IsA("Clothing") or child:IsA("ShirtGraphic") then
			child:Destroy()
		end
	end
	CharacterAppearance.PrepareHead(rig)
	local root = rig:FindFirstChild("HumanoidRootPart")
	if root then
		root.Anchored = false
	end
	rig.Parent = rigFolder
end

function CharacterAssets.Start()
	local tasks = 0
	local function run(fn, ...)
		tasks += 1
		task.spawn(function(...)
			local ok, problem = pcall(fn, ...)
			if not ok then
				warn("[Slime Ascension] CharacterAssets:", problem)
			end
			tasks -= 1
		end, ...)
	end
	for _, build in CharacterCatalog.Builds do
		run(buildRig, build)
	end
	for _, hair in CharacterCatalog.Hairs do
		if not fromPack(hair, hairFolder, "Hair") then
			warn("[Slime Ascension] Peinado fuera de CreatorPack (se verá sin tinte):", hair.Id)
			run(loadAccessory, hair, hairFolder, "peinado")
		end
	end
	for _, face in CharacterCatalog.Faces do
		if not fromPack(face, faceFolder, "Faces") then
			run(loadAccessory, face, faceFolder, "cara")
		end
	end
	for _, entry in CharacterCatalog.ClothingEntries() do
		if not clothingFromPack(entry) then
			warn("[Slime Ascension] Prenda fuera de CreatorPack (se carga ahora):", entry.Id)
			run(loadClothing, entry)
		end
	end
	task.spawn(function()
		while tasks > 0 do
			task.wait(0.1)
		end
		folder:SetAttribute("Ready", true)
	end)
end

-- Espera (hasta "timeout" segundos) a que todo esté cargado
function CharacterAssets.WaitUntilReady(timeout)
	local deadline = os.clock() + (timeout or 20)
	while not folder:GetAttribute("Ready") and os.clock() < deadline do
		task.wait(0.1)
	end
	return folder:GetAttribute("Ready") == true
end

-- Cuerpo nuevo con el aspecto puesto, montado en orden: complexión -> altura y escala de
-- raza -> aspecto ajustado al cuerpo ya escalado. Nil si aún no hay cuerpos.
function CharacterAssets.BuildCharacter(appearance, raceScale, totalScale)
	appearance = CharacterCatalog.Sanitize(appearance)
	local base = rigFolder:FindFirstChild(appearance.Build) or rigFolder:FindFirstChild("Normal")
	if not base then
		return nil
	end
	return CharacterAppearance.Assemble(base, appearance, hairFolder, raceScale, totalScale)
end

CharacterAssets.Folder = folder

return CharacterAssets
