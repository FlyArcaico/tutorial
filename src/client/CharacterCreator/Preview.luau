-- Personaje 3D del menú: el mismo cuerpo R15 y la misma función de aspecto que usa el
-- servidor al aparecer en el mundo (CharacterAssets + CharacterAppearance), con la animación
-- de reposo del juego. Se gira arrastrando con el ratón (o el dedo) y se acerca con la rueda.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CharacterAppearance = require(Shared:WaitForChild("CharacterAppearance"))
local CharacterCatalog = require(Shared:WaitForChild("CharacterCatalog"))
local AnimationData = require(script.Parent.Parent.AnimationData)
local Stage = require(script.Parent.Stage)

local Preview = {}

local JOINT_PATHS = {
	Root = { "LowerTorso", "Root" },
	Waist = { "UpperTorso", "Waist" },
	Neck = { "Head", "Neck" },
	RS = { "RightUpperArm", "RightShoulder" },
	RE = { "RightLowerArm", "RightElbow" },
	RW = { "RightHand", "RightWrist" },
	LS = { "LeftUpperArm", "LeftShoulder" },
	LE = { "LeftLowerArm", "LeftElbow" },
	LW = { "LeftHand", "LeftWrist" },
	RH = { "RightUpperLeg", "RightHip" },
	RK = { "RightLowerLeg", "RightKnee" },
	RA = { "RightFoot", "RightAnkle" },
	LH = { "LeftUpperLeg", "LeftHip" },
	LK = { "LeftLowerLeg", "LeftKnee" },
	LA = { "LeftFoot", "LeftAnkle" },
}

local assets = nil -- ReplicatedStorage.CharacterAssets
local rig = nil
local silhouetteOn = false
local joints = {}
local rootHeight = 3 -- altura del HumanoidRootPart sobre el suelo
local headHeight = 5
local appearance = nil
local silhouette = nil
local builtHeight = nil -- altura con la que se montó el cuerpo actual

local yaw = 0
local yawVelocity = 0
local yawTarget = nil -- giro animado de los botones de flecha
local zoom, zoomTarget = 0, 0
local focusFeet, focusFeetTarget = 0, 0
local idleTime = 0
local dragging = false
local lastDragX = nil

Preview.Enabled = false

local function waitForAssets()
	if assets and assets:GetAttribute("Ready") then
		return assets
	end
	assets = ReplicatedStorage:WaitForChild("CharacterAssets")
	while not assets:GetAttribute("Ready") do
		assets:GetAttributeChangedSignal("Ready"):Wait()
	end
	return assets
end

function Preview.IsReady()
	local folder = ReplicatedStorage:FindFirstChild("CharacterAssets")
	return folder ~= nil and folder:GetAttribute("Ready") == true
end

local function findJoints()
	table.clear(joints)
	for short, path in JOINT_PATHS do
		local part = rig:FindFirstChild(path[1])
		local joint = part and part:FindFirstChild(path[2])
		if joint then
			joints[short] = joint
		end
	end
end

-- Mide dónde quedan los pies respecto al HumanoidRootPart (con la pose neutra)
local function measure()
	for _, joint in joints do
		joint.Transform = CFrame.identity
	end
	local root = rig:FindFirstChild("HumanoidRootPart")
	local lowest = math.huge
	for _, name in { "LeftFoot", "RightFoot" } do
		local foot = rig:FindFirstChild(name)
		if foot then
			lowest = math.min(lowest, foot.Position.Y - foot.Size.Y / 2)
		end
	end
	if root and lowest < math.huge then
		rootHeight = root.Position.Y - lowest
	end
	local head = rig:FindFirstChild("Head")
	if root and head then
		headHeight = rootHeight + (head.Position.Y - root.Position.Y)
	end
end

local function place()
	local root = rig and rig:FindFirstChild("HumanoidRootPart")
	if root then
		root.CFrame = Stage.FloorCFrame() * CFrame.new(0, rootHeight, 0) * CFrame.Angles(0, yaw, 0)
	end
end

-- Monta un cuerpo nuevo en el MISMO orden que el servidor (CharacterAppearance.Assemble):
-- complexión -> altura -> aspecto ajustado al cuerpo ya escalado
local function newRig(newAppearance)
	if silhouette then
		silhouette.Parent = nil -- (si no, se destruiría con el cuerpo viejo)
	end
	if rig then
		rig:Destroy()
	end
	local folder = waitForAssets()
	local base = folder.BaseRigs:FindFirstChild(newAppearance.Build) or folder.BaseRigs:FindFirstChild("Normal")
	rig = CharacterAppearance.Assemble(base, newAppearance, folder.Hair)
	rig.Name = "CreatorPreview"
	local humanoid = rig:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	end
	local root = rig:FindFirstChild("HumanoidRootPart")
	if root then
		root.Anchored = true
	end
	for _, p in rig:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
		end
	end
	findJoints()
	rig:PivotTo(Stage.FloorCFrame() * CFrame.new(0, 3, 0))
	rig.Parent = Workspace
end

-- Pone (o actualiza) el aspecto del personaje. Devuelve false si los recursos no están listos.
function Preview.Show(newAppearance)
	appearance = CharacterCatalog.Sanitize(newAppearance)
	if not Preview.IsReady() then
		task.spawn(function()
			waitForAssets()
			if appearance and Preview.Enabled then
				Preview.Show(appearance)
			end
		end)
		return false
	end
	-- Si cambian la complexión o la altura se monta de nuevo (cuerpo y altura primero, luego
	-- lo demás encima). Si no, se actualiza el mismo cuerpo: la ropa por capas que no cambia
	-- se queda puesta (volver a ajustarla al cuerpo cuesta).
	if rig and rig.Parent and rig:GetAttribute("Build") == appearance.Build and builtHeight == appearance.Height then
		CharacterAppearance.Apply(rig, appearance, waitForAssets().Hair)
		for _, p in rig:GetDescendants() do
			if p:IsA("BasePart") then
				p.CanCollide = false
				p.CanQuery = false
				p.CanTouch = false
			end
		end
	else
		newRig(appearance)
		builtHeight = appearance.Height
	end
	Preview.SetSilhouette(silhouetteOn)
	measure()
	place()
	return true
end

-- Silueta oscura con borde brillante (slot vacío)
function Preview.SetSilhouette(enabled)
	silhouetteOn = enabled == true
	if enabled and rig then
		if not silhouette then
			silhouette = Instance.new("Highlight")
			silhouette.FillColor = Color3.fromRGB(8, 14, 34)
			silhouette.FillTransparency = 0.05
			silhouette.OutlineColor = Color3.fromRGB(110, 230, 255)
			silhouette.OutlineTransparency = 0.1
			silhouette.DepthMode = Enum.HighlightDepthMode.Occluded
		end
		silhouette.Adornee = rig
		silhouette.Parent = rig
	elseif silhouette then
		silhouette.Parent = nil
	end
end

function Preview.Hide()
	if rig then
		rig.Parent = nil
	end
end

function Preview.Destroy()
	if silhouette then
		silhouette.Parent = nil
	end
	if rig then
		rig:Destroy()
		rig = nil
	end
end

--------------------------------------------------------------------------------
-- Girar y acercar
--------------------------------------------------------------------------------

function Preview.Rotate(step)
	yawTarget = (yawTarget or yaw) + step
	yawVelocity = 0
end

function Preview.ResetView()
	yawTarget = math.round(yaw / (2 * math.pi)) * 2 * math.pi
end

-- 0 = cuerpo entero, 1 = cara
function Preview.SetZoom(value)
	zoomTarget = math.clamp(value, 0, 1)
	focusFeetTarget = 0
end

function Preview.FocusFeet()
	zoomTarget = 0.3
	focusFeetTarget = 0.6
end

function Preview.GetZoom()
	return zoomTarget
end

local function onInputBegan(input, processed)
	if processed or not Preview.Enabled then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		lastDragX = input.Position.X
		yawTarget = nil
	end
end

local function onInputChanged(input, processed)
	if not Preview.Enabled then
		return
	end
	if
		dragging
		and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch)
	then
		local dx = input.Position.X - (lastDragX or input.Position.X)
		lastDragX = input.Position.X
		yaw += dx * 0.011
		yawVelocity = dx * 0.011 * 60
	elseif input.UserInputType == Enum.UserInputType.MouseWheel and not processed then
		zoomTarget = math.clamp(zoomTarget + input.Position.Z * 0.14, 0, 1)
		focusFeetTarget = 0
	end
end

local function onInputEnded(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
		lastDragX = nil
	end
end

UserInputService.InputBegan:Connect(onInputBegan)
UserInputService.InputChanged:Connect(onInputChanged)
UserInputService.InputEnded:Connect(onInputEnded)

--------------------------------------------------------------------------------
-- Cada fotograma: animación de reposo, giro con inercia y cámara
--------------------------------------------------------------------------------

local idleSet = AnimationData.GetSet("Human")

function Preview.Update(dt)
	if not Preview.Enabled then
		return
	end
	local scale = if appearance then appearance.Height else 1

	-- Giro
	if yawTarget then
		yaw += (yawTarget - yaw) * math.min(1, dt * 8)
		if math.abs(yawTarget - yaw) < 0.002 then
			yaw = yawTarget
			yawTarget = nil
		end
	elseif not dragging then
		yaw += yawVelocity * dt
		yawVelocity *= math.exp(-dt * 4)
	end
	zoom += (zoomTarget - zoom) * math.min(1, dt * 7)
	focusFeet += (focusFeetTarget - focusFeet) * math.min(1, dt * 7)

	-- Reposo del juego (el mismo que usa client/Animator.luau)
	if rig and rig.Parent then
		idleTime += dt
		local pose = AnimationData.Sample(idleSet.Idle, idleTime)
		for short, joint in joints do
			joint.Transform = pose[short] or CFrame.identity
		end
		place()
	end

	-- Cámara: de cuerpo entero (zoom 0) a la cara (zoom 1); "pies" baja el punto de mira
	local floor = Stage.FloorCFrame()
	local bodyY = rootHeight * 0.72 -- algo por debajo del centro: el personaje queda más arriba (sobre el nombre)
	local faceY = headHeight + 0.15 * scale
	local faceBlend = math.clamp(zoom * 1.5, 0, 1)
	faceBlend = faceBlend * faceBlend * (3 - 2 * faceBlend)
	local targetY = bodyY + (faceY - bodyY) * faceBlend
	targetY += (0.9 * scale - targetY) * focusFeet
	local distance = (17 + (4.6 - 17) * zoom) * (0.85 + 0.15 * scale)
	local lift = 1.4 * (1 - zoom) + 0.25
	local target = floor * Vector3.new(0, targetY, 0)
	local eye = floor * Vector3.new(0, targetY + lift, -distance)
	local camera = Workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = 36
	camera.CFrame = CFrame.lookAt(eye, target)
	if Stage.DepthOfField then
		Stage.DepthOfField.FocusDistance = distance
		Stage.DepthOfField.InFocusRadius = math.max(6, distance * 0.9)
	end
end

return Preview
