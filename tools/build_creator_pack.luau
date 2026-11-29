-- Construye ServerStorage.CreatorPack (peinados y caras del creador de personajes) EN STUDIO.
-- Por qué: los scripts del juego no pueden poner SurfaceAppearance.ColorMap (solo Studio /
-- plugins), y el tinte del pelo lo necesita. Aquí se prepara una vez y se guarda en el lugar;
-- en el juego solo se cambia SurfaceAppearance.Color, que sí está permitido.
--
-- Cómo usarlo: ejecutar en la barra de comandos de Studio (modo edición) o con el MCP
-- (execute_luau, Edit), y GUARDAR el lugar. Volver a ejecutarlo al cambiar
-- shared/CharacterCatalog.luau (Hairs o Faces). Lo usa server/CharacterAssets.luau.
local InsertService = game:GetService("InsertService")
local ServerStorage = game:GetService("ServerStorage")
local CharacterCatalog = require(game.ReplicatedStorage.Shared.CharacterCatalog)

local old = ServerStorage:FindFirstChild("CreatorPack")
if old then
	old:Destroy()
end
local pack = Instance.new("Folder")
pack.Name = "CreatorPack"
local hairFolder = Instance.new("Folder")
hairFolder.Name = "Hair"
hairFolder.Parent = pack
local faceFolder = Instance.new("Folder")
faceFolder.Name = "Faces"
faceFolder.Parent = pack

local report = {}
local function add(entry, target, tint)
	local ok, model = pcall(InsertService.LoadAsset, InsertService, entry.AssetId)
	if not ok then
		table.insert(report, "FALLO " .. entry.Id .. ": " .. tostring(model))
		return
	end
	local accessory = model:FindFirstChildWhichIsA("Accessory", true)
	if not accessory then
		table.insert(report, "SIN ACCESORIO " .. entry.Id)
		model:Destroy()
		return
	end
	accessory.Name = entry.Id
	accessory:SetAttribute("AssetId", entry.AssetId)
	if tint then
		for _, part in accessory:GetDescendants() do
			if part:IsA("MeshPart") and part.TextureID ~= "" and not part:FindFirstChildOfClass("SurfaceAppearance") then
				local sa = Instance.new("SurfaceAppearance")
				sa.ColorMap = part.TextureID
				sa.Parent = part
			end
		end
	end
	accessory.Parent = target
	model:Destroy()
end

for _, hair in CharacterCatalog.Hairs do
	add(hair, hairFolder, true)
end
for _, face in CharacterCatalog.Faces do
	add(face, faceFolder, false)
end
pack.Parent = ServerStorage
pcall(function()
	game:GetService("ChangeHistoryService"):SetWaypoint("CreatorPack")
end)
return string.format("pelos=%d caras=%d %s", #hairFolder:GetChildren(), #faceFolder:GetChildren(), table.concat(report, "; "))
