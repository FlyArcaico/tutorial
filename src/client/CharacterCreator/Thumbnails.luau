-- Miniaturas 3D para las casillas del creador (peinados, caras, ropa interior) y los
-- retratos de los slots: un cuerpo de verdad con el aspecto puesto, dentro de un
-- ViewportFrame. La ropa por capas usa la imagen del catálogo de Roblox (CatalogImage).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CharacterAppearance = require(Shared:WaitForChild("CharacterAppearance"))
local CharacterCatalog = require(Shared:WaitForChild("CharacterCatalog"))

local Thumbnails = {}

local function assets()
	local folder = ReplicatedStorage:FindFirstChild("CharacterAssets")
	if folder and folder:GetAttribute("Ready") then
		return folder
	end
	return nil
end

function Thumbnails.IsReady()
	return assets() ~= nil
end

-- Cuerpo con el aspecto puesto (sin animar). Nil si los recursos aún no han llegado.
-- options.NoClothes: sin ropa por capas (miniaturas de pelo y cara).
function Thumbnails.Rig(appearance, options)
	local folder = assets()
	if not folder then
		return nil
	end
	appearance = CharacterCatalog.Sanitize(appearance)
	local base = folder.BaseRigs:FindFirstChild(appearance.Build) or folder.BaseRigs:FindFirstChild("Normal")
	local rig = base:Clone()
	CharacterAppearance.Apply(rig, appearance, folder.Hair, options)
	local humanoid = rig:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	return rig
end

-- Encuadres respecto al HumanoidRootPart (el personaje mira hacia -Z)
local SHOTS = {
	Head = { Target = Vector3.new(0, 1.55, 0), Eye = Vector3.new(0.55, 1.75, -3.1), Fov = 32 },
	Face = { Target = Vector3.new(0, 1.5, 0), Eye = Vector3.new(0.25, 1.6, -2.6), Fov = 30 },
	Portrait = { Target = Vector3.new(0, 1.35, 0), Eye = Vector3.new(0.7, 1.6, -4.2), Fov = 34 },
	Body = { Target = Vector3.new(0, -0.1, 0), Eye = Vector3.new(1.6, 0.6, -9.5), Fov = 34 },
	Torso = { Target = Vector3.new(0, 0.4, 0), Eye = Vector3.new(1.2, 0.9, -6.6), Fov = 34 },
	Feet = { Target = Vector3.new(0, -2.5, -0.1), Eye = Vector3.new(1.8, -1.8, -4.4), Fov = 34 },
}

-- ViewportFrame con el modelo dentro y la cámara encuadrada
function Thumbnails.Viewport(parent, rig, shotName, props)
	local viewport = Instance.new("ViewportFrame")
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(150, 160, 185)
	viewport.LightColor = Color3.fromRGB(255, 250, 240)
	viewport.LightDirection = Vector3.new(-0.4, -0.6, 0.7)
	for key, value in props or {} do
		viewport[key] = value
	end
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	local camera = Instance.new("Camera")
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	viewport.Parent = parent
	Thumbnails.SetModel(viewport, rig, shotName)
	return viewport
end

function Thumbnails.SetModel(viewport, rig, shotName)
	local world = viewport:FindFirstChildOfClass("WorldModel")
	for _, child in world:GetChildren() do
		child:Destroy()
	end
	if not rig then
		return
	end
	rig.Parent = world
	local root = rig:FindFirstChild("HumanoidRootPart")
	local shot = SHOTS[shotName] or SHOTS.Portrait
	local base = if root then root.CFrame else rig:GetPivot()
	viewport.CurrentCamera.FieldOfView = shot.Fov
	viewport.CurrentCamera.CFrame = CFrame.lookAt(base * shot.Eye, base * shot.Target)
end

-- Imagen del catálogo de Roblox de una prenda (no necesita cargar la prenda)
function Thumbnails.CatalogImage(entry)
	local assetId = entry.CatalogId or entry.AssetId or (entry.Pieces and entry.Pieces[1])
	if not assetId then
		return ""
	end
	return string.format("rbxthumb://type=Asset&id=%d&w=150&h=150", assetId)
end

return Thumbnails
