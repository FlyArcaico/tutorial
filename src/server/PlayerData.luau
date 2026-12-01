-- Guarda el progreso (ProfileService): 3 slots por jugador, cada uno con su raza,
-- nivel, oro y habilidades. También controla el menú, los spins y el aspecto del personaje.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local TextService = game:GetService("TextService")
local Workspace = game:GetService("Workspace")

local CharacterCatalog = require(ReplicatedStorage.Shared.CharacterCatalog)
local Config = require(ReplicatedStorage.Shared.Config)
local EquipmentCatalog = require(ReplicatedStorage.Shared.EquipmentCatalog)
local SlimeModel = require(ReplicatedStorage.Shared.SlimeModel)
local ProfileService = require(ServerScriptService.ServerPackages.ProfileService)
local CharacterAssets = require(script.Parent.CharacterAssets)
local DataMigrations = require(script.Parent.DataMigrations)
local EquipmentService = require(script.Parent.EquipmentService)
local IntroFlags = require(script.Parent.IntroFlags)
local Remotes = require(script.Parent.Remotes)

local PlayerData = {}

local function newSlot()
	return {
		Level = 1,
		XP = 0,
		Gold = 0,
		Race = Config.DefaultRace,
		Spins = Config.StartingSpins,
		Skills = {}, -- [skillId] = true (solo Slime)
		Absorbed = {}, -- [monsterId] = cantidad (solo Slime)
		Inventory = {}, -- [itemId] = cantidad
		StatPoints = {}, -- [statId] = puntos libres repartidos
		Weapons = {}, -- [weaponId] = true (armas compradas; copia del equipo para compatibilidad)
		SkillTries = {}, -- [skillId] = intentos fallidos de conseguir esa habilidad al absorber
		Created = false, -- true cuando el jugador ya ha creado el personaje de este slot
		Gear = {}, -- [gearId] = pieza de equipo (ver shared/EquipmentCatalog.luau)
		Equipment = {}, -- [huecoId] = gearId (lo que llevas puesto)
		HiddenVisuals = {}, -- [huecoId] = true (pieza escondida: se ve sin ella, pero suma atributos)
		NextGearId = 1,
		-- Equipped = weaponId (espada del hueco MainHand; copia para Combat y el Animator)
		-- Name = nombre del personaje (creador de personajes)
		-- Appearance = { Hair, HairColor, Face, ... } (ver shared/CharacterCatalog.luau)
		-- RebirthDone / AwakeningPending = cinemáticas de renacimiento (ver server/IntroFlags.luau).
		--   NO se añaden aquí a propósito: Reconcile() las escribiría en los perfiles existentes.
	}
end

local function defaultSettings()
	local settings = {}
	for _, setting in Config.Settings do
		settings[setting.Id] = true
	end
	return settings
end

local TEMPLATE = {
	Slots = { newSlot(), newSlot(), newSlot() },
	Settings = defaultSettings(),
}

-- Para la autocomprobación: un slot nuevo tal como lo crea la plantilla
PlayerData.NewSlotForTest = newSlot

local store = ProfileService.GetProfileStore("SlimeRebirth_v2", TEMPLATE) -- clave interna antigua: NO cambiar (se perderían las partidas)
local sessions = {} -- [Player] = { Profile = profile, SlotIndex = number?, Playing = boolean }
local rng = Random.new()

local GOLD = Color3.fromRGB(255, 215, 90)
local CYAN = Color3.fromRGB(120, 220, 255)
local PURPLE = Color3.fromRGB(200, 150, 255)
local WHITE = Color3.new(1, 1, 1)

local function notify(player, text, color)
	Remotes.Notify:FireClient(player, text, color)
end

local function fail(message)
	return { Ok = false, Message = message }
end

--------------------------------------------------------------------------------
-- Consultas
--------------------------------------------------------------------------------

-- Datos del slot con el que se está jugando ahora mismo (nil si está en el menú)
function PlayerData.Get(player)
	local session = sessions[player]
	if session and session.Playing then
		return session.Profile.Data.Slots[session.SlotIndex]
	end
	return nil
end

function PlayerData.GetRace(player)
	local slot = PlayerData.Get(player)
	return slot and Config.Races[slot.Race]
end

local function highestLevel(profile)
	local highest = 0
	for _, slot in profile.Data.Slots do
		highest = math.max(highest, slot.Level)
	end
	return highest
end

local function isUnlocked(profile, index)
	return highestLevel(profile) >= Config.Slots[index].RequiredLevel
end

local function isValidIndex(index)
	return type(index) == "number" and Config.Slots[index] ~= nil
end

local function summarize(profile, index)
	local slot = profile.Data.Slots[index]
	local unlocked = isUnlocked(profile, index)
	return {
		Index = index,
		Level = slot.Level,
		Gold = slot.Gold,
		Race = slot.Race,
		Spins = slot.Spins,
		Locked = not unlocked,
		Rebirth = IntroFlags.NeedsRebirth(slot, unlocked), -- toca la Parte A antes del creador
		Awakening = IntroFlags.NeedsAwakening(slot), -- toca la Parte B al entrar al mundo
		RequiredLevel = Config.Slots[index].RequiredLevel,
		Created = slot.Created == true,
		Name = slot.Name,
		Appearance = if slot.Created then CharacterCatalog.Sanitize(slot.Appearance) else nil,
	}
end

local function waitForSession(player)
	local deadline = os.clock() + 15
	while not sessions[player] and player.Parent and os.clock() < deadline do
		task.wait(0.1)
	end
	return sessions[player]
end

-- Modo prueba: en Studio, el dueño del juego o los UserId de Config.Testers
local function isTester(player)
	if RunService:IsStudio() then
		return true
	end
	if game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId then
		return true
	end
	return table.find(Config.Testers, player.UserId) ~= nil
end

--------------------------------------------------------------------------------
-- Atributos y estadísticas
--------------------------------------------------------------------------------

local function spentPoints(slot)
	local spent = 0
	for _, points in slot.StatPoints do
		spent += points
	end
	return spent
end

local function computeStats(slot)
	-- El equipo suma atributos SOLO desde EquipmentCatalog (nunca desde el aspecto ni los tintes)
	return Config.ComputeStats(slot.Level, slot.Race, slot.StatPoints, slot.Absorbed, EquipmentCatalog.StatBonus(slot))
end

-- Atributos actuales del jugador (Fuerza, Vitalidad...) mientras juega
function PlayerData.GetStats(player)
	local slot = PlayerData.Get(player)
	return slot and computeStats(slot)
end

-- El HUD del cliente lee estos atributos
local function updateAttributes(player, slot)
	local race = Config.Races[slot.Race]

	-- Atributos y puntos libres
	player:SetAttribute("Stats", Config.EncodeStats(computeStats(slot)))
	player:SetAttribute("StatPoints", Config.TotalStatPoints(slot.Level) - spentPoints(slot))
	player:SetAttribute("AbsorbTier", if race.CanAbsorb then Config.GetAbsorbTier(slot.Level).Name else "")
	local absorbed = {}
	for monsterId, count in slot.Absorbed do
		table.insert(absorbed, monsterId .. "=" .. count)
	end
	player:SetAttribute("Absorbed", table.concat(absorbed, ","))

	local skills = {}
	if race.CanAbsorb then
		for skillId in slot.Skills do
			table.insert(skills, skillId)
		end
		table.sort(skills)
	end

	player:SetAttribute("Level", slot.Level)
	player:SetAttribute("XP", slot.XP)
	player:SetAttribute("XPNeeded", Config.XPToNextLevel(slot.Level))
	player:SetAttribute("Gold", slot.Gold)
	player:SetAttribute("Race", slot.Race)
	player:SetAttribute("Form", Config.GetBody(slot.Race, slot.Level).Name)
	player:SetAttribute("Skills", table.concat(skills, ","))

	-- Inventario como texto: "HealthPotion=2,ManaPotion=1" (los atributos no admiten tablas)
	local items = {}
	for _, itemId in Config.ItemOrder do
		local count = slot.Inventory[itemId] or 0
		if count > 0 then
			table.insert(items, itemId .. "=" .. count)
		end
	end
	player:SetAttribute("Inventory", table.concat(items, ","))
	player:SetAttribute("Spins", slot.Spins)

	-- Armas
	local weapons = {}
	for _, weaponId in Config.WeaponOrder do
		if slot.Weapons[weaponId] then
			table.insert(weapons, weaponId)
		end
	end
	player:SetAttribute("Weapons", table.concat(weapons, ","))
	player:SetAttribute("Equipped", slot.Equipped or "")
	player:SetAttribute("AttackCooldown", Config.AttackCooldown(slot.Equipped))

	-- Equipo modular (texto, porque los atributos no admiten tablas):
	--   Gear = "g1:IronSword,g2:SteelSword" · EquipmentSlots = "MainHand=g1" · HiddenVisuals = "Head,Cape"
	local gearList, equippedList, hiddenList = {}, {}, {}
	for gearId, piece in slot.Gear or {} do
		if type(piece) == "table" and type(piece.Item) == "string" then
			table.insert(gearList, gearId .. ":" .. piece.Item)
		end
	end
	for _, equipSlot in EquipmentCatalog.Slots do
		local gearId = slot.Equipment and slot.Equipment[equipSlot.Id]
		if gearId then
			table.insert(equippedList, equipSlot.Id .. "=" .. gearId)
		end
		if slot.HiddenVisuals and slot.HiddenVisuals[equipSlot.Id] then
			table.insert(hiddenList, equipSlot.Id)
		end
	end
	table.sort(gearList)
	player:SetAttribute("Gear", table.concat(gearList, ","))
	player:SetAttribute("EquipmentSlots", table.concat(equippedList, ","))
	player:SetAttribute("HiddenVisuals", table.concat(hiddenList, ","))

	-- Misión activa (el HUD muestra el progreso arriba a la izquierda)
	local quest = slot.Quest and Config.GetQuest(slot.Quest.Id)
	player:SetAttribute("QuestId", if quest then quest.Id else "")
	player:SetAttribute("QuestKills", if quest then slot.Quest.Kills else 0)

	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		leaderstats.Level.Value = slot.Level
		leaderstats.Oro.Value = slot.Gold
	end
end

local function applyStats(player, slot, heal)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end

	local race = Config.Races[slot.Race]
	local stats = computeStats(slot)
	local maxHealth = Config.MaxHealth(stats, slot.Race, slot.Skills)
	local ratio = humanoid.Health / math.max(humanoid.MaxHealth, 1)
	humanoid.MaxHealth = maxHealth
	humanoid.Health = if heal then maxHealth else math.min(maxHealth, maxHealth * ratio)
	humanoid.WalkSpeed = Config.WalkSpeed(stats, slot.Race)
	humanoid.UseJumpPower = true
	humanoid.JumpPower = if race.CanAbsorb and slot.Skills.HighJump then Config.Skills.HighJump.JumpPower else 50

	-- Monsters lee esto para reducir el daño recibido
	character:SetAttribute("MagicResist", Config.MagicResist(stats, slot.Race))
	character:SetAttribute("PhysicalResist", Config.PhysicalResist(stats, slot.Race))
end

--------------------------------------------------------------------------------
-- Aspecto del personaje según la raza (avatares R6)
--------------------------------------------------------------------------------

local function weld(part, target)
	local constraint = Instance.new("WeldConstraint")
	constraint.Part0 = target
	constraint.Part1 = part
	constraint.Parent = part
end

local function makeExtraPart(name, size, cframe, color)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part:SetAttribute("RacePart", true)
	return part
end

-- Pega una pieza decorativa a la cabeza
local function addToHead(character, head, name, size, offset, color, shape)
	local part = makeExtraPart(name, size, head.CFrame * offset, color)
	if shape then
		part.Shape = shape
	end
	weld(part, head)
	part.Parent = character
	return part
end

-- Slime: esconde el avatar para que solo se vea el slime
local function hideHumanBody(instance)
	if instance:GetAttribute("RacePart") then
		return
	end
	if instance:IsA("Accessory") then
		task.defer(instance.Destroy, instance)
	elseif instance:IsA("BasePart") or instance:IsA("Decal") then
		instance.Transparency = 1
	end
end

-- Construye el Slime con el diseño compartido (shared/SlimeModel.luau).
-- Cada pieza va unida con un Weld para que el cliente pueda deformar el cuerpo
-- (rebotar, estirarse, aplastarse...). Ver client/SlimeAnimator.luau.
local function applySlimeBody(character, form)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not root then
		return
	end

	local old = character:FindFirstChild("SlimeBody")
	if old then
		old:Destroy()
	end

	local body = Instance.new("Model")
	body.Name = "SlimeBody"
	body:SetAttribute("RacePart", true)

	-- Altura del HumanoidRootPart sobre el suelo: en R15 depende del avatar (HipHeight),
	-- en R6 son 3 studs. Así el fondo del slime siempre toca el suelo.
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local rootHeight = 3
	if humanoid and humanoid.RigType == Enum.HumanoidRigType.R15 then
		rootHeight = humanoid.HipHeight + root.Size.Y / 2
	end
	local d = form.Size
	local center = CFrame.new(0, SlimeModel.CenterHeight(d) - rootHeight, 0)
	body:SetAttribute("Size", d)
	body:SetAttribute("Height", SlimeModel.Height(d))
	body:SetAttribute("Center", center)

	-- "Plates": la cara se dibuja en el cliente con expresiones (client/SlimeFace.luau)
	for _, piece in SlimeModel.Pieces(form, { Face = "Plates" }) do
		local part = SlimeModel.MakePart(piece, root.CFrame * center * piece.Offset)
		part:SetAttribute("RacePart", true)
		local joint = Instance.new("Weld")
		joint.Part0 = root
		joint.Part1 = part
		joint.C0 = center * piece.Offset
		joint:SetAttribute("BaseC0", joint.C0)
		joint.Parent = part
		part.Parent = body

		-- Luz interior suave
		if piece.Role == "Core" then
			local glow = Instance.new("PointLight")
			glow.Name = "CoreLight"
			glow.Color = piece.Color
			glow.Range = d * 2.5
			glow.Brightness = 0.6
			glow.Shadows = false
			glow.Parent = part
		end
	end

	-- Contorno azul clarito alrededor de la silueta
	local outline = Instance.new("Highlight")
	outline.Name = "SlimeOutline"
	outline.Adornee = body
	outline.FillTransparency = 1
	outline.OutlineColor = Color3.fromRGB(175, 232, 255)
	outline.OutlineTransparency = 0.1
	outline.DepthMode = Enum.HighlightDepthMode.Occluded
	outline.Parent = body

	body.Parent = character
end

-- Para la autocomprobación: construir el Slime sobre un personaje de prueba
PlayerData.BuildSlimeBodyForTest = function(character, form)
	applySlimeBody(character, form)
end

-- Elf y Major Elf: orejas puntiagudas
local function addElfEars(character, head, s)
	for _, side in { -1, 1 } do
		addToHead(
			character,
			head,
			"ElfEar",
			Vector3.new(0.15, 0.7, 0.3) * s,
			CFrame.new(side * 0.68 * s, 0.1 * s, 0) * CFrame.Angles(0, 0, -side * 0.6),
			head.Color
		)
	end
end

-- Major Elf: gorro verde puntiagudo con banda dorada y pluma
local function addElfHat(character, head, s)
	-- Quitar sombreros del avatar para que se vea el gorro
	for _, child in character:GetChildren() do
		if child:IsA("Accessory") and child.AccessoryType == Enum.AccessoryType.Hat then
			child:Destroy()
		end
	end

	local green = Color3.fromRGB(40, 150, 70)
	local gold = Color3.fromRGB(255, 200, 60)
	local up = CFrame.Angles(0, 0, math.rad(90)) -- los cilindros apuntan hacia arriba

	addToHead(
		character,
		head,
		"HatBrim",
		Vector3.new(0.12, 1.9, 1.9) * s,
		CFrame.new(0, 0.55 * s, 0) * up,
		green,
		Enum.PartType.Cylinder
	)
	addToHead(
		character,
		head,
		"HatBand",
		Vector3.new(0.18, 1.32, 1.32) * s,
		CFrame.new(0, 0.68 * s, 0) * up,
		gold,
		Enum.PartType.Cylinder
	)

	-- Cono hecho con cilindros cada vez más pequeños, inclinado hacia atrás
	local diameters = { 1.25, 1.0, 0.75, 0.5, 0.28 }
	for index, diameter in diameters do
		addToHead(
			character,
			head,
			"HatCone",
			Vector3.new(0.34, diameter, diameter) * s,
			CFrame.new(0, (0.75 + index * 0.3) * s, index * 0.09 * s) * up,
			green,
			Enum.PartType.Cylinder
		)
	end

	addToHead(
		character,
		head,
		"HatFeather",
		Vector3.new(0.1, 1.1, 0.3) * s,
		CFrame.new(0.6 * s, 1.1 * s, 0.1 * s) * CFrame.Angles(0, 0, -0.5),
		Color3.fromRGB(240, 240, 220)
	)
end

-- Ogre: cuernos pequeños y negros
local function addOgreHorns(character, head, s)
	for _, side in { -1, 1 } do
		addToHead(
			character,
			head,
			"OgreHorn",
			Vector3.new(0.5, 0.2, 0.2) * s,
			CFrame.new(side * 0.32 * s, 0.68 * s, -0.1 * s) * CFrame.Angles(0, 0, math.rad(90 - side * 20)),
			Color3.fromRGB(25, 22, 25),
			Enum.PartType.Cylinder
		)
		addToHead(
			character,
			head,
			"OgreHornTip",
			Vector3.new(0.22, 0.12, 0.12) * s,
			CFrame.new(side * 0.4 * s, 0.95 * s, -0.1 * s) * CFrame.Angles(0, 0, math.rad(90 - side * 35)),
			Color3.fromRGB(10, 10, 12),
			Enum.PartType.Cylinder
		)
	end
end

-- Invocado: capa del color de su elemento y magia en las manos
local function addSummonedLook(character, race)
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	if torso then
		local function piece(name, size, offset, color, material)
			local part = makeExtraPart(name, size, torso.CFrame * offset, color)
			part.Material = material or Enum.Material.Fabric
			weld(part, torso)
			part.Parent = character
		end
		local gold = Color3.fromRGB(255, 200, 70)
		piece(
			"Cape",
			Vector3.new(2.1, 3.2, 0.15),
			CFrame.new(0, -0.9, 0.62) * CFrame.Angles(math.rad(8), 0, 0),
			race.CapeColor
		)
		piece(
			"CapeLining",
			Vector3.new(1.9, 3, 0.05),
			CFrame.new(0, -0.9, 0.53) * CFrame.Angles(math.rad(8), 0, 0),
			race.Color
		)
		piece("Collar", Vector3.new(2.2, 0.35, 1.2), CFrame.new(0, 0.7, 0.05), race.CapeColor:Lerp(Color3.new(), 0.25))
		piece("Clasp", Vector3.new(0.35, 0.35, 0.1), CFrame.new(0, 0.6, -0.55), gold, Enum.Material.Neon)
	end

	-- Magia en las manos (R15: RightHand / LeftHand; R6: brazos)
	for _, handNames in { { "RightHand", "Right Arm" }, { "LeftHand", "Left Arm" } } do
		local arm = character:FindFirstChild(handNames[1]) or character:FindFirstChild(handNames[2])
		if arm then
			if race.Element == "Fire" then
				local fire = Instance.new("Fire")
				fire.Size = 2
				fire.Heat = 4
				fire.Color = Color3.fromRGB(255, 120, 30)
				fire.SecondaryColor = Color3.fromRGB(255, 220, 80)
				fire.Parent = arm
			else
				local attachment = Instance.new("Attachment")
				attachment.Position = Vector3.new(0, -arm.Size.Y / 2, 0)
				attachment.Parent = arm
				local particles = Instance.new("ParticleEmitter")
				particles.Color = ColorSequence.new(race.Color)
				particles.LightEmission = 0.6
				particles.Size = NumberSequence.new(0.35, 0)
				particles.Rate = 18
				particles.Lifetime = NumberRange.new(0.5, 0.9)
				particles.Speed = NumberRange.new(1, 2.5)
				particles.SpreadAngle = Vector2.new(180, 180)
				particles.Acceleration = if race.Element == "Water" then Vector3.new(0, -5, 0) else Vector3.new(0, 2, 0)
				particles.Parent = attachment
			end

			local light = Instance.new("PointLight")
			light.Color = race.Color
			light.Range = 8
			light.Parent = arm
		end
	end
end

-- Espada en la mano derecha. Cuanto mejor es el arma, más detalles tiene.
local function attachWeapon(character, weaponId)
	local old = character:FindFirstChild("EquippedWeapon")
	if old then
		old:Destroy()
	end
	local weapon = weaponId and Config.Weapons[weaponId]
	-- R15: la espada va en la mano (RightHand); R6: al final del brazo
	local arm = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not weapon or not arm then
		return
	end

	local look = weapon.Look
	local s = character:GetScale()
	local model = Instance.new("Model")
	model.Name = "EquippedWeapon"

	-- La empuñadura queda dentro del puño y la hoja sale hacia delante, un poco hacia arriba
	local gripOffset = if arm.Name == "RightHand" then 0 else -arm.Size.Y / 2 + 0.15 * s
	local hand = arm.CFrame * CFrame.new(0, gripOffset, 0) * CFrame.Angles(math.rad(10), 0, 0)
	local function piece(name, size, offset, color, props)
		local part = makeExtraPart(name, size * s, hand * CFrame.new(offset * s), color)
		for key, value in props or {} do
			part[key] = value
		end
		weld(part, arm)
		part.Parent = model
		return part
	end

	local length = look.Length
	piece("Grip", Vector3.new(0.28, 0.28, 1), Vector3.new(0, 0, 0), look.Handle, { Material = Enum.Material.Fabric })
	piece("Pommel", Vector3.one * 0.38, Vector3.new(0, 0, 0.62), look.Guard, { Shape = Enum.PartType.Ball })
	piece(
		"Guard",
		Vector3.new(1.3, 0.22, 0.25),
		Vector3.new(0, 0, -0.6),
		look.Guard,
		{ Material = Enum.Material.Metal }
	)
	local blade = piece(
		"Blade",
		Vector3.new(0.1, 0.42, length),
		Vector3.new(0, 0, -0.72 - length / 2),
		look.Blade,
		{ Material = Enum.Material.Metal, Reflectance = 0.15 }
	)
	piece(
		"Tip",
		Vector3.new(0.1, 0.24, 0.4),
		Vector3.new(0, 0, -0.92 - length),
		look.Blade,
		{ Material = Enum.Material.Metal }
	)

	-- Raro en adelante: gema en la guarda
	if look.Gem then
		piece("Gem", Vector3.one * 0.26, Vector3.new(0, 0, -0.6), look.Gem, {
			Shape = Enum.PartType.Ball,
			Material = Enum.Material.Neon,
		})
	end
	-- Épico en adelante: guarda con "alas" y filo brillante
	if look.Wings then
		for _, side in { -1, 1 } do
			piece(
				"Wing",
				Vector3.new(0.5, 0.15, 0.2),
				Vector3.new(side * 0.78, 0, -0.5),
				look.Guard,
				{ Material = Enum.Material.Metal }
			)
		end
	end
	if look.Glow then
		piece(
			"Edge",
			Vector3.new(0.12, 0.08, length * 0.9),
			Vector3.new(0, 0.18, -0.72 - length / 2),
			look.Gem or look.Blade,
			{
				Material = Enum.Material.Neon,
			}
		)
		local light = Instance.new("PointLight")
		light.Color = look.Gem or look.Blade
		light.Range = 8
		light.Brightness = 1.5
		light.Parent = blade
	end
	-- Legendario: hoja en llamas. Mítico: destellos.
	if look.Fire then
		local fire = Instance.new("Fire")
		fire.Size = 2.5
		fire.Heat = 3
		fire.Color = Color3.fromRGB(255, 120, 30)
		fire.SecondaryColor = Color3.fromRGB(255, 220, 80)
		fire.Parent = blade
	end
	if look.Sparkles then
		local sparkles = Instance.new("ParticleEmitter")
		sparkles.Color = ColorSequence.new(look.Gem, look.Blade)
		sparkles.LightEmission = 1
		sparkles.Size = NumberSequence.new(0.25, 0)
		sparkles.Rate = 20
		sparkles.Lifetime = NumberRange.new(0.4, 0.8)
		sparkles.Speed = NumberRange.new(0.5, 1.5)
		sparkles.SpreadAngle = Vector2.new(180, 180)
		sparkles.Parent = blade
	end

	model.Parent = character
end

-- Pone (o quita) el modelo 3D de un hueco de equipo en el personaje que está jugando.
-- Solo aspecto: respeta las piezas escondidas (HiddenVisuals) y no toca atributos.
local function equipmentVisualOn(character, slot, slotId)
	if not character or Config.Races[slot.Race].CanAbsorb then
		return
	end
	if slotId == "MainHand" then
		local hidden = slot.HiddenVisuals and slot.HiddenVisuals.MainHand
		attachWeapon(character, if hidden then nil else slot.Equipped)
	end
	-- Resto de huecos: sus modelos llegarán en las siguientes fases (shared/EquipmentVisuals)
end

local function refreshEquipmentVisual(player, slot, slotId)
	equipmentVisualOn(player.Character, slot, slotId)
end

-- Crea el personaje SIEMPRE en R15 (tiene codos y rodillas, necesarios para animaciones
-- naturales) con el aspecto del creador de personajes (el mismo cuerpo y la misma función
-- que la vista previa del menú: server/CharacterAssets + shared/CharacterAppearance),
-- sin el script "Animate" de Roblox: las animaciones las hace client/Animator.luau.
local function loadCharacter(player)
	local slot = PlayerData.Get(player)
	if not slot then
		return
	end

	CharacterAssets.WaitUntilReady(20)
	local ok, rig = pcall(function()
		-- Montaje en orden: complexión -> altura x escala de raza -> aspecto ajustado al cuerpo.
		-- (El Slime no usa el cuerpo humano: se queda a escala 1, como siempre.)
		local race = Config.Races[slot.Race]
		local built = CharacterAssets.BuildCharacter(
			slot.Appearance,
			if race then race.BodyScale else 1,
			if race and race.CanAbsorb then 1 else nil
		)
		if built then
			return built
		end
		-- Plan B (no debería pasar): cuerpo R15 vacío de Roblox
		warn("[Slime Ascension] Los cuerpos del creador no están listos: se usa un cuerpo vacío")
		return Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
	end)
	if not PlayerData.Get(player) then
		if ok and rig then
			rig:Destroy()
		end
		return -- volvió al menú mientras cargaba
	end
	if not ok or not rig then
		warn("[Slime Ascension] No se pudo crear el personaje R15, se usa el normal:", rig)
		player:LoadCharacter()
		return
	end

	local animate = rig:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	rig.Name = player.Name
	local humanoid = rig:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayName = slot.Name or player.DisplayName
		-- Sin la "explosión" de Roblox al morir: el cuerpo se queda entero para la animación
		humanoid.BreakJointsOnDeath = false
	end

	-- Aparecer en el punto de aparición del pueblo
	local spawnLocation = Workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	local spawnCFrame = if spawnLocation then spawnLocation.CFrame * CFrame.new(0, 3.2, 0) else CFrame.new(0, 5, 30)
	rig:PivotTo(spawnCFrame)

	if player.Character then
		player.Character:Destroy()
	end
	-- IMPORTANTE: primero meterlo en el mundo y luego asignarlo. Si se asigna antes,
	-- CharacterAdded se ejecuta con el personaje fuera del mundo y no se preparaba bien
	-- (por eso antes nunca se reaparecía al morir).
	rig.Parent = Workspace
	player.Character = rig
end

-- Reaparecer (lo pide el jugador con el botón de la pantalla de derrota).
-- El servidor comprueba que esté jugando y que de verdad esté muerto.
local lastRespawn = {} -- [Player] = tiempo
function PlayerData.Respawn(player)
	if not PlayerData.Get(player) then
		return
	end
	local now = os.clock()
	if now - (lastRespawn[player] or 0) < 2 then
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		return -- está vivo: no hace falta
	end
	lastRespawn[player] = now
	loadCharacter(player)
end

Players.PlayerRemoving:Connect(function(player)
	lastRespawn[player] = nil
end)

local function onCharacterAdded(player, character)
	local slot = PlayerData.Get(player)
	if not slot then
		return
	end
	local race = Config.Races[slot.Race]

	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid then
		return
	end
	if humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		warn("[Slime Ascension] El personaje no es R15: las animaciones no funcionarán bien")
	end
	humanoid.BreakJointsOnDeath = false
	-- Esperar a que esté en el mundo (por si se asignó antes de meterlo)
	if not character:IsDescendantOf(Workspace) then
		character.AncestryChanged:Wait()
	end

	if race.CanAbsorb then
		for _, descendant in character:GetDescendants() do
			hideHumanBody(descendant)
		end
		character.DescendantAdded:Connect(hideHumanBody)
		applySlimeBody(character, Config.GetForm(slot.Level))
	else
		-- Quitar el script de animación de Roblox si viniera (usamos el nuestro)
		local animate = character:FindFirstChild("Animate")
		if animate then
			animate:Destroy()
		end

		-- (La altura y la escala de la raza ya vienen aplicadas desde el montaje: loadCharacter)

		local head = character:FindFirstChild("Head")
		local s = character:GetScale()
		if head then
			if race.ElfEars then
				addElfEars(character, head, s)
			end
			if race.ElfHat then
				addElfHat(character, head, s)
			end
			if slot.Race == "Ogre" then
				addOgreHorns(character, head, s)
			end
		end
		if race.Element then
			addSummonedLook(character, race)
		end
		-- Equipo visible (de momento, la espada)
		for _, equipSlot in EquipmentCatalog.Slots do
			equipmentVisualOn(character, slot, equipSlot.Id)
		end
	end

	applyStats(player, slot, true)

	-- Al morir: el cuerpo se queda quieto donde cayó (el cliente anima la caída) y el
	-- jugador reaparece pulsando el botón de la pantalla de derrota (PlayerData.Respawn)
	humanoid.Died:Connect(function()
		humanoid.AutoRotate = false
		local root = character:FindFirstChild("HumanoidRootPart")
		if root then
			root.AssemblyLinearVelocity = Vector3.zero
			root.Anchored = true
		end
	end)
end

--------------------------------------------------------------------------------
-- Menú: slots, spins y jugar
--------------------------------------------------------------------------------

function PlayerData.GetMenu(player)
	local session = waitForSession(player)
	if not session then
		return nil
	end
	local slots = {}
	for index = 1, #Config.Slots do
		table.insert(slots, summarize(session.Profile, index))
	end
	return { Slots = slots }
end

function PlayerData.SelectSlot(player, index)
	local session = sessions[player]
	if not session or session.Playing or not isValidIndex(index) then
		return fail("No se puede seleccionar ese slot")
	end
	if not isUnlocked(session.Profile, index) then
		return fail("Slot bloqueado: requiere nivel " .. Config.Slots[index].RequiredLevel)
	end
	session.SlotIndex = index
	return { Ok = true, Slot = summarize(session.Profile, index) }
end

-- Filtro de texto de Roblox para el nombre (obligatorio para lo que ven otros jugadores)
local function filterName(player, name)
	local ok, result = pcall(function()
		local filtered = TextService:FilterStringAsync(name, player.UserId, Enum.TextFilterContext.PublicChat)
		return filtered:GetNonChatStringForBroadcastAsync()
	end)
	if not ok then
		return nil, "No se pudo comprobar el nombre. Inténtalo de nuevo."
	end
	if result ~= name then
		return nil, "Ese nombre no está permitido"
	end
	return name
end

local lastCreatorRequest = {} -- [Player] = tiempo (evita peticiones repetidas)
local function creatorCooldown(player)
	local now = os.clock()
	if now - (lastCreatorRequest[player] or 0) < 0.75 then
		return true
	end
	lastCreatorRequest[player] = now
	return false
end
Players.PlayerRemoving:Connect(function(player)
	lastCreatorRequest[player] = nil
end)

-- Crear el personaje de un slot vacío (creador de personajes)
function PlayerData.CreateCharacter(player, index, raceId, appearance, name)
	local session = sessions[player]
	if not session or session.Playing or not isValidIndex(index) then
		return fail("No se puede crear el personaje ahora")
	end
	if creatorCooldown(player) then
		return fail("Espera un momento")
	end
	if not isUnlocked(session.Profile, index) then
		return fail("Slot bloqueado: requiere nivel " .. Config.Slots[index].RequiredLevel)
	end
	local slot = session.Profile.Data.Slots[index]
	if slot.Created then
		return fail("Este slot ya tiene un personaje")
	end
	if type(raceId) ~= "string" or not Config.Races[raceId] or not CharacterCatalog.IsRaceCreatable(raceId) then
		return fail("Esa raza aún no está disponible")
	end
	local cleanName, problem = CharacterCatalog.CheckName(name)
	if not cleanName then
		return fail(problem)
	end
	cleanName, problem = filterName(player, cleanName)
	if not cleanName then
		return fail(problem)
	end
	-- (el jugador puede haber salido o cambiado de slot mientras se filtraba el nombre)
	if sessions[player] ~= session or session.Playing or slot.Created then
		return fail("No se puede crear el personaje ahora")
	end

	slot.Race = raceId
	slot.Name = cleanName
	slot.Appearance = CharacterCatalog.Sanitize(appearance)
	slot.Created = true
	IntroFlags.MarkCreated(slot) -- vida nueva: su Parte B (despertar) queda pendiente
	session.SlotIndex = index
	return { Ok = true, Slot = summarize(session.Profile, index) }
end

-- Cambiar el aspecto de un personaje ya creado (solo lo visual: no toca el progreso)
function PlayerData.SaveAppearance(player, index, appearance)
	local session = sessions[player]
	if not session or session.Playing or not isValidIndex(index) then
		return fail("No se puede guardar ahora")
	end
	if creatorCooldown(player) then
		return fail("Espera un momento")
	end
	local slot = session.Profile.Data.Slots[index]
	if not slot.Created or not isUnlocked(session.Profile, index) then
		return fail("Este slot no tiene personaje")
	end
	slot.Appearance = CharacterCatalog.Sanitize(appearance)
	return { Ok = true, Slot = summarize(session.Profile, index) }
end

function PlayerData.Spin(player)
	local session = sessions[player]
	if not session or session.Playing or not session.SlotIndex then
		return fail("Primero elige un slot")
	end
	local slot = session.Profile.Data.Slots[session.SlotIndex]
	if slot.Spins <= 0 then
		return fail("No te quedan spins")
	end

	slot.Spins -= 1
	slot.Race = Config.RollRace(rng)
	return { Ok = true, Race = slot.Race, Spins = slot.Spins }
end

-- Modo prueba: elegir raza sin gastar spins
function PlayerData.SetRace(player, raceId)
	if not isTester(player) then
		return fail("Solo disponible en modo prueba")
	end
	local session = sessions[player]
	if not session or session.Playing or not session.SlotIndex then
		return fail("Primero elige un slot")
	end
	if type(raceId) ~= "string" or not Config.Races[raceId] then
		return fail("Raza no válida")
	end

	local slot = session.Profile.Data.Slots[session.SlotIndex]
	slot.Race = Config.ResolveRace(raceId, rng) -- "Invocado" -> uno de sus tipos al azar
	return { Ok = true, Race = slot.Race, Spins = slot.Spins }
end

-- Mensaje de bienvenida al entrar al mundo (tras "delay" segundos). No se envía si entretanto
-- el jugador volvió al menú (PlayCount cambia) o salió del juego.
local function sendWelcome(player, session, delay)
	local playCount = session.PlayCount or 0
	task.delay(delay, function()
		if sessions[player] ~= session or not session.Playing or (session.PlayCount or 0) ~= playCount then
			return
		end
		local slot = PlayerData.Get(player)
		local race = slot and Config.Races[slot.Race]
		if not race then
			return
		end
		if race.CanAbsorb then
			notify(player, "¡Renaciste como Slime! Derrota monstruos y pulsa F para absorberlos.", CYAN)
		elseif #race.Abilities > 0 then
			notify(player, "¡Has entrado como " .. race.Name .. "! Usa tus ataques especiales (E).", CYAN)
		else
			notify(player, "¡Has entrado como " .. race.Name .. "! Derrota monstruos para subir de nivel.", CYAN)
		end
	end)
end

function PlayerData.Play(player)
	local session = sessions[player]
	if not session or session.Playing or not session.SlotIndex then
		return fail("Primero elige un slot")
	end
	local chosen = session.Profile.Data.Slots[session.SlotIndex]
	if not chosen.Created then
		return fail("Primero crea tu personaje")
	end
	if not isUnlocked(session.Profile, session.SlotIndex) then
		return fail("Slot bloqueado")
	end
	if type(chosen.Appearance) ~= "table" then
		chosen.Appearance = CharacterCatalog.Sanitize(nil)
	end
	-- Un personaje que ya tiene progreso nunca se queda "sin despertar"
	IntroFlags.ApplySafetyNet(chosen)
	local awakening = IntroFlags.NeedsAwakening(chosen)
	session.Playing = true

	local slot = PlayerData.Get(player)
	-- Datos antiguos: un "Invocado" sin tipo recibe uno al azar
	slot.Race = Config.ResolveRace(slot.Race, rng)
	updateAttributes(player, slot)
	task.spawn(loadCharacter, player)

	if awakening then
		-- El mensaje de bienvenida espera al final de la Parte B (PlayerData.AwakeningDone)
		session.WelcomePending = true
	else
		-- Pequeña espera para que el HUD ya esté visible cuando llegue el mensaje
		sendWelcome(player, session, 1)
	end
	return { Ok = true, Awakening = awakening }
end

function PlayerData.ReturnToMenu(player)
	local session = sessions[player]
	if not session or not session.Playing then
		return
	end
	session.Playing = false
	session.WelcomePending = false
	session.PlayCount = (session.PlayCount or 0) + 1 -- anula mensajes de bienvenida aún en espera
	if player.Character then
		player.Character:Destroy()
		player.Character = nil
	end
end

--------------------------------------------------------------------------------
-- Cinemáticas de renacimiento (reglas en server/IntroFlags.luau)
--------------------------------------------------------------------------------

local lastIntroRequest = {} -- [Player] = tiempo (evita peticiones repetidas)
local function introCooldown(player)
	local now = os.clock()
	if now - (lastIntroRequest[player] or 0) < 0.5 then
		return true
	end
	lastIntroRequest[player] = now
	return false
end
Players.PlayerRemoving:Connect(function(player)
	lastIntroRequest[player] = nil
end)

-- El cliente terminó (o saltó) la Parte A de un slot vacío. Solo puede marcar un slot
-- válido, desbloqueado y SIN personaje, y estando en el menú. Devuelve true si se marcó.
function PlayerData.RebirthDone(player, index)
	local session = sessions[player]
	if not session or session.Playing or not isValidIndex(index) then
		return false
	end
	if not isUnlocked(session.Profile, index) or introCooldown(player) then
		return false
	end
	return IntroFlags.MarkRebirthDone(session.Profile.Data.Slots[index])
end

-- El cliente terminó (o saltó) la Parte B del personaje con el que está jugando.
-- Llega entonces el mensaje de bienvenida que Play dejó en espera. Devuelve true si se borró.
function PlayerData.AwakeningDone(player)
	local session = sessions[player]
	if not session or not session.Playing or introCooldown(player) then
		return false
	end
	local cleared = IntroFlags.ClearAwakening(PlayerData.Get(player))
	if session.WelcomePending then
		session.WelcomePending = false
		sendWelcome(player, session, 0.5)
	end
	return cleared
end

--------------------------------------------------------------------------------
-- Progreso
--------------------------------------------------------------------------------

function PlayerData.AddXP(player, amount)
	local slot = PlayerData.Get(player)
	if not slot then
		return
	end

	local oldBody = Config.GetBody(slot.Race, slot.Level)
	local oldTier = Config.GetAbsorbTier(slot.Level)
	local oldAwakening = Config.GetAwakening(slot.Level)
	slot.XP += amount

	local leveledUp = false
	while slot.XP >= Config.XPToNextLevel(slot.Level) do
		slot.XP -= Config.XPToNextLevel(slot.Level)
		slot.Level += 1
		leveledUp = true
	end

	updateAttributes(player, slot)

	if leveledUp then
		local newBody = Config.GetBody(slot.Race, slot.Level)
		if Config.Races[slot.Race].CanAbsorb and newBody.Name ~= oldBody.Name then
			notify(player, "¡Has evolucionado a " .. newBody.Name .. "!", PURPLE)
			if player.Character then
				applySlimeBody(player.Character, newBody)
			end
		else
			notify(
				player,
				"¡Subiste de nivel! Nivel "
					.. slot.Level
					.. "  (+"
					.. Config.PointsPerLevel
					.. " puntos de atributo, pulsa M)",
				GOLD
			)
		end

		-- La habilidad de absorber mejora (Absorber -> Devorador -> Habilidad Única)
		local newTier = Config.GetAbsorbTier(slot.Level)
		if Config.Races[slot.Race].CanAbsorb and newTier ~= oldTier then
			local prefix = if newTier.Unique then "¡HABILIDAD ÚNICA despertada: " else "¡Tu habilidad evolucionó a "
			notify(player, prefix .. newTier.Name .. "!", Color3.fromRGB(255, 90, 160))
		end

		local newAwakening = Config.GetAwakening(slot.Level)
		if newAwakening and newAwakening ~= oldAwakening then
			notify(
				player,
				"¡" .. newAwakening.Name .. "! Todos tus atributos +" .. math.floor(newAwakening.Bonus * 100) .. "%",
				PURPLE
			)
		end
		applyStats(player, slot, true)
	end
end

-- Lo llama Monsters cuando un jugador derrota a un monstruo.
-- Da el oro (todas las razas) y la XP (todas menos Slime, que la gana al absorber).
-- Devuelve true si debe aparecer una esencia (solo para Slime).
function PlayerData.OnMonsterKilled(player, monsterId, level)
	local slot = PlayerData.Get(player)
	local def = Config.Monsters[monsterId]
	if not slot or not def then
		return false
	end

	local race = Config.Races[slot.Race]
	local gold = Config.GoldForKill(slot.Race, monsterId)
	slot.Gold += gold

	-- Progreso de la misión
	local quest = slot.Quest and Config.GetQuest(slot.Quest.Id)
	if quest and quest.Monster == monsterId and slot.Quest.Kills < quest.Count then
		slot.Quest.Kills += 1
		slot.Quest.BonusXP += Config.MonsterStats(monsterId, level).XP * Config.QuestKillBonus.XPMult
		slot.Quest.BonusGold += level * Config.QuestKillBonus.GoldPerLevel
		if slot.Quest.Kills >= quest.Count then
			notify(
				player,
				"¡Misión completada! Vuelve con " .. Config.QuestGiver.Name .. " para tu recompensa",
				Color3.fromRGB(255, 215, 90)
			)
		end
	end

	updateAttributes(player, slot)

	if race.CanAbsorb then
		return true
	end

	local xp = math.floor(Config.MonsterStats(monsterId, level).XP * race.XPMult + 0.5)
	notify(
		player,
		"Derrotaste a " .. def.DisplayName .. " Nv. " .. level .. "  +" .. xp .. " XP  +" .. gold .. " oro",
		WHITE
	)
	PlayerData.AddXP(player, xp)
	return false
end

function PlayerData.Absorb(player, monsterId, level)
	local slot = PlayerData.Get(player)
	local def = Config.Monsters[monsterId]
	if not slot or not def then
		return
	end

	local count = (slot.Absorbed[monsterId] or 0) + 1
	slot.Absorbed[monsterId] = count
	local tier = Config.GetAbsorbTier(slot.Level)
	local xp = math.floor(Config.MonsterStats(monsterId, level).XP * tier.XPMult)

	-- Habilidades de este monstruo: hay que llegar a X absorbidos (Required) y además
	-- superar una tirada (Config.SkillAcquireChance). Cada fallo sube la probabilidad.
	slot.SkillTries = slot.SkillTries or {}
	local learned, tried = false, false
	for _, skillId in Config.SkillOrder do
		local skill = Config.Skills[skillId]
		if skill.From == monsterId and count >= skill.Required and not slot.Skills[skillId] then
			tried = true
			local chance = Config.SkillAcquireChance(skillId, slot.Level, level, slot.SkillTries[skillId])
			if math.random() <= chance then
				slot.Skills[skillId] = true
				slot.SkillTries[skillId] = nil
				learned = true
				notify(player, "¡Habilidad obtenida: " .. skill.DisplayName .. "! " .. skill.Description, CYAN)
				Remotes.SkillAcquired:FireClient(player, skillId)
			else
				slot.SkillTries[skillId] = (slot.SkillTries[skillId] or 0) + 1
			end
		end
	end
	if not learned then
		local text = "Absorbiste " .. def.DisplayName .. " Nv. " .. level .. "  +" .. xp .. " XP"
		if tried then
			text ..= "  ·  No obtuviste su habilidad"
		end
		notify(player, text, WHITE)
	end

	PlayerData.AddXP(player, xp)
	updateAttributes(player, slot)
	applyStats(player, slot, false) -- los atributos ganados al absorber cuentan al momento
end

-- Repartir un punto libre en un atributo
function PlayerData.AllocateStat(player, statId)
	local slot = PlayerData.Get(player)
	if not slot then
		return fail("Entra al juego primero")
	end
	local valid = false
	for _, stat in Config.Stats do
		if stat.Id == statId then
			valid = true
		end
	end
	if not valid then
		return fail("Atributo no válido")
	end
	if Config.TotalStatPoints(slot.Level) - spentPoints(slot) <= 0 then
		return fail("No te quedan puntos libres")
	end

	slot.StatPoints[statId] = (slot.StatPoints[statId] or 0) + 1
	updateAttributes(player, slot)
	applyStats(player, slot, false)
	return { Ok = true }
end

-- Devuelve todos los puntos libres repartidos (objeto de la tienda o al bajar de nivel)
function PlayerData.ResetStatPoints(player)
	local slot = PlayerData.Get(player)
	if not slot then
		return
	end
	slot.StatPoints = {}
	updateAttributes(player, slot)
	applyStats(player, slot, false)
end

--------------------------------------------------------------------------------
-- Misiones del NPC
--------------------------------------------------------------------------------

local function questReward(slot)
	local quest = Config.GetQuest(slot.Quest.Id)
	return math.floor(quest.BaseXP + slot.Quest.BonusXP), math.floor(quest.BaseGold + slot.Quest.BonusGold)
end

local function isNearQuestGiver(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return false
	end
	return (root.Position - Config.QuestGiver.Position).Magnitude <= Config.QuestGiver.TalkDistance + 4
end

-- Estado de misiones para el diálogo del cliente
local function questState(slot)
	if not slot.Quest or not Config.GetQuest(slot.Quest.Id) then
		return { State = "None", Level = slot.Level }
	end
	local quest = Config.GetQuest(slot.Quest.Id)
	local xp, gold = questReward(slot)
	return {
		State = if slot.Quest.Kills >= quest.Count then "Done" else "Active",
		Level = slot.Level,
		QuestId = quest.Id,
		Kills = slot.Quest.Kills,
		RewardXP = xp,
		RewardGold = gold,
	}
end

-- action: "Get", "Accept" (questId), "Claim", "Abandon"
function PlayerData.QuestAction(player, action, questId)
	local slot = PlayerData.Get(player)
	if not slot then
		return fail("Entra al juego primero")
	end
	if action == "Get" then
		return { Ok = true, Quest = questState(slot) }
	end
	if not isNearQuestGiver(player) then
		return fail("Estás demasiado lejos de " .. Config.QuestGiver.Name)
	end

	if action == "Accept" then
		local quest = type(questId) == "string" and Config.GetQuest(questId)
		if not quest then
			return fail("Misión no válida")
		end
		if slot.Quest then
			return fail("Ya tienes una misión activa")
		end
		if not Config.IsQuestAvailable(quest) then
			return fail("Esta misión no está disponible ahora")
		end
		if slot.Level < quest.MinLevel then
			return fail("Necesitas nivel " .. quest.MinLevel)
		end
		slot.Quest = { Id = quest.Id, Kills = 0, BonusXP = 0, BonusGold = 0 }
		notify(player, "Misión aceptada: " .. quest.Title, Color3.fromRGB(255, 215, 90))
	elseif action == "Claim" then
		local quest = slot.Quest and Config.GetQuest(slot.Quest.Id)
		if not quest or slot.Quest.Kills < quest.Count then
			return fail("Todavía no has terminado la misión")
		end
		local xp, gold = questReward(slot)
		slot.Quest = nil
		slot.Gold += gold
		notify(player, "¡Recompensa: +" .. xp .. " XP y +" .. gold .. " oro!", Color3.fromRGB(255, 215, 90))
		PlayerData.AddXP(player, xp)
	elseif action == "Abandon" then
		slot.Quest = nil
		notify(player, "Misión abandonada", Color3.fromRGB(180, 180, 180))
	else
		return fail("Acción no válida")
	end

	updateAttributes(player, slot)
	return { Ok = true, Quest = questState(slot) }
end

--------------------------------------------------------------------------------
-- Tienda, inventario y ajustes
--------------------------------------------------------------------------------

local function isNearShop(player, shopId)
	local shop = Config.Shops[shopId]
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return shop ~= nil and root ~= nil and (root.Position - shop.Position).Magnitude <= Config.ShopTalkDistance + 6
end

-- Comprar en la tienda de Medicina (hay que estar cerca del NPC)
function PlayerData.Buy(player, itemId, amount)
	local slot = PlayerData.Get(player)
	local item = type(itemId) == "string" and Config.Items[itemId]
	if not slot or not item or not table.find(Config.Shops.Medicine.Items, itemId) then
		return fail("Objeto no válido")
	end
	if not isNearShop(player, "Medicine") then
		return fail("Acércate a la tienda de Medicina")
	end
	amount = if amount == 5 then 5 else 1
	local owned = slot.Inventory[itemId] or 0
	if owned + amount > Config.MaxItemStack then
		return fail("No puedes llevar más de " .. Config.MaxItemStack)
	end
	local cost = item.Price * amount
	if slot.Gold < cost then
		return fail("No tienes suficiente oro (" .. cost .. ")")
	end

	slot.Gold -= cost
	slot.Inventory[itemId] = owned + amount
	updateAttributes(player, slot)
	notify(
		player,
		"Compraste " .. amount .. "× " .. item.Name .. "  -" .. cost .. " oro",
		Color3.fromRGB(255, 215, 90)
	)
	return { Ok = true }
end

-- Comprar un arma en la Herrería (se equipa al momento)
function PlayerData.BuyWeapon(player, weaponId)
	local slot = PlayerData.Get(player)
	local weapon = type(weaponId) == "string" and Config.Weapons[weaponId]
	if not slot or not weapon then
		return fail("Arma no válida")
	end
	if not isNearShop(player, "Blacksmith") then
		return fail("Acércate a la Herrería")
	end
	if Config.Races[slot.Race].CanAbsorb then
		return fail("El Slime aún no tiene forma humana para usar espadas")
	end
	if slot.Weapons[weaponId] then
		return fail("Ya tienes esta arma")
	end
	if slot.Gold < weapon.Price then
		return fail("No tienes suficiente oro (" .. weapon.Price .. ")")
	end

	-- La espada es una pieza de equipo (hueco MainHand); Weapons/Equipped se actualizan solos
	local gearId = EquipmentService.AddGear(slot, weaponId, "Blacksmith")
	local equipped, problem = EquipmentService.Equip(slot, gearId, slot.Race, slot.Level)
	if not equipped then
		-- (no debería pasar: ya se comprobó la raza) se devuelve el oro y se quita la pieza
		slot.Gear[gearId] = nil
		EquipmentService.SyncLegacy(slot)
		return fail(problem)
	end
	slot.Gold -= weapon.Price
	refreshEquipmentVisual(player, slot, "MainHand")
	updateAttributes(player, slot)
	notify(player, "¡Compraste y equipaste " .. weapon.Name .. "!", Config.Rarities[weapon.Rarity].Color)
	return { Ok = true }
end

-- Después de cambiar el equipo: atributos (sin curar), datos para el HUD y modelo 3D
local function afterEquipmentChange(player, slot, slotId)
	refreshEquipmentVisual(player, slot, slotId)
	updateAttributes(player, slot)
	applyStats(player, slot, false)
end

-- Equipar un arma que ya tienes ("" para quitártela). Lo usa la ventana del personaje.
function PlayerData.Equip(player, weaponId)
	local slot = PlayerData.Get(player)
	if not slot then
		return fail("Entra al juego primero")
	end
	local ok, result
	if weaponId == "" then
		ok, result = EquipmentService.Unequip(slot, "MainHand")
	else
		local gearId = type(weaponId) == "string" and EquipmentService.FindGearByItem(slot, weaponId)
		if not gearId or not EquipmentCatalog.GetItem(weaponId) or not EquipmentCatalog.GetItem(weaponId).WeaponId then
			return fail("No tienes esa arma")
		end
		ok, result = EquipmentService.Equip(slot, gearId, slot.Race, slot.Level)
	end
	if not ok then
		return fail(result)
	end
	afterEquipmentChange(player, slot, "MainHand")
	return { Ok = true }
end

-- Equipo modular: equipar una pieza por su gearId
function PlayerData.EquipItem(player, gearId)
	local slot = PlayerData.Get(player)
	if not slot then
		return fail("Entra al juego primero")
	end
	local ok, result = EquipmentService.Equip(slot, gearId, slot.Race, slot.Level)
	if not ok then
		return fail(result)
	end
	afterEquipmentChange(player, slot, result)
	return { Ok = true, Slot = result }
end

-- Equipo modular: quitar lo que haya en un hueco
function PlayerData.UnequipSlot(player, slotId)
	local slot = PlayerData.Get(player)
	if not slot then
		return fail("Entra al juego primero")
	end
	local ok, result = EquipmentService.Unequip(slot, slotId)
	if not ok then
		return fail(result)
	end
	afterEquipmentChange(player, slot, slotId)
	return { Ok = true }
end

-- Esconder o mostrar el modelo de un hueco. Solo cambia el aspecto: los atributos no se
-- recalculan porque no dependen de esto.
function PlayerData.SetVisualHidden(player, slotId, hidden)
	local slot = PlayerData.Get(player)
	if not slot then
		return fail("Entra al juego primero")
	end
	local ok, result = EquipmentService.SetHidden(slot, slotId, hidden)
	if not ok then
		return fail(result)
	end
	refreshEquipmentVisual(player, slot, slotId)
	updateAttributes(player, slot)
	return { Ok = true }
end

-- Quita un objeto del inventario. Devuelve true si lo tenía.
function PlayerData.TakeItem(player, itemId)
	local slot = PlayerData.Get(player)
	if not slot or (slot.Inventory[itemId] or 0) <= 0 then
		return false
	end
	slot.Inventory[itemId] -= 1
	if slot.Inventory[itemId] <= 0 then
		slot.Inventory[itemId] = nil
	end
	updateAttributes(player, slot)
	return true
end

function PlayerData.AddSpins(player, amount)
	local slot = PlayerData.Get(player)
	if slot then
		slot.Spins += amount
		updateAttributes(player, slot)
	end
end

function PlayerData.SaveSetting(player, settingId, enabled)
	local session = sessions[player]
	if not session or type(settingId) ~= "string" or type(enabled) ~= "boolean" then
		return
	end
	for _, setting in Config.Settings do
		if setting.Id == settingId then
			session.Profile.Data.Settings[settingId] = enabled
			player:SetAttribute("Setting" .. settingId, enabled)
			return
		end
	end
end

--------------------------------------------------------------------------------
-- Modo prueba: subir o bajar niveles
--------------------------------------------------------------------------------

function PlayerData.DevChangeGold(player, delta)
	local slot = PlayerData.Get(player)
	if not slot or not isTester(player) or (delta ~= 500 and delta ~= -500) then
		return
	end
	slot.Gold = math.max(0, slot.Gold + delta)
	updateAttributes(player, slot)
	notify(player, "Modo prueba: " .. slot.Gold .. " oro", PURPLE)
end

function PlayerData.DevChangeLevel(player, delta)
	local slot = PlayerData.Get(player)
	if not slot or not isTester(player) or (delta ~= 5 and delta ~= -5) then
		return
	end

	local oldBody = Config.GetBody(slot.Race, slot.Level)
	slot.Level = math.max(1, slot.Level + delta)
	slot.XP = 0
	-- Si bajas de nivel y tenías más puntos repartidos de los que te tocan, se devuelven
	if spentPoints(slot) > Config.TotalStatPoints(slot.Level) then
		slot.StatPoints = {}
	end
	updateAttributes(player, slot)

	local newBody = Config.GetBody(slot.Race, slot.Level)
	if Config.Races[slot.Race].CanAbsorb and newBody.Name ~= oldBody.Name and player.Character then
		applySlimeBody(player.Character, newBody)
		notify(player, "Modo prueba: nivel " .. slot.Level .. " (" .. newBody.Name .. ")", PURPLE)
	else
		notify(player, "Modo prueba: nivel " .. slot.Level, PURPLE)
	end
	applyStats(player, slot, true)
end

-- La absorción falló: la esencia se pierde, pero da un poco de XP
function PlayerData.AbsorbFailed(player, monsterId, level, chance)
	local slot = PlayerData.Get(player)
	local def = Config.Monsters[monsterId]
	if not slot or not def then
		return
	end
	local xp = math.floor(Config.MonsterStats(monsterId, level).XP * 0.3)
	notify(
		player,
		"¡ABSORCIÓN FALLIDA! (" .. math.floor(chance * 100) .. "% de probabilidad)  +" .. xp .. " XP",
		Color3.fromRGB(255, 140, 140)
	)
	PlayerData.AddXP(player, xp)
end

--------------------------------------------------------------------------------
-- Cargar y guardar
--------------------------------------------------------------------------------

local function onPlayerAdded(player)
	local profile = store:LoadProfileAsync("Player_" .. player.UserId, "ForceLoad")
	if not profile then
		player:Kick("No se pudieron cargar tus datos. Vuelve a entrar.")
		return
	end

	profile:AddUserId(player.UserId)
	profile:Reconcile()
	-- Migraciones (con copia de seguridad, sobre una copia y comprobadas; ver DataMigrations)
	local migrated, migrationResult = DataMigrations.Run(profile.Data)
	if not migrated then
		warn("[Slime Ascension] No se migraron los datos de", player.Name, "-", migrationResult)
	elseif #migrationResult > 0 then
		print("[Slime Ascension] Datos de", player.Name, "migrados:", table.concat(migrationResult, " / "))
	end
	profile:ListenToRelease(function()
		sessions[player] = nil
		player:Kick("Tus datos se cargaron en otro servidor. Vuelve a entrar.")
	end)

	if player.Parent ~= Players then
		profile:Release() -- salió mientras cargaba
		return
	end

	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	for _, statName in { "Level", "Oro" } do
		local value = Instance.new("IntValue")
		value.Name = statName
		value.Parent = leaderstats
	end
	leaderstats.Parent = player

	player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)

	player:SetAttribute("IsTester", isTester(player))
	for _, setting in Config.Settings do
		player:SetAttribute("Setting" .. setting.Id, profile.Data.Settings[setting.Id] ~= false)
	end
	sessions[player] = { Profile = profile, SlotIndex = nil, Playing = false }
end

function PlayerData.Start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	Players.PlayerRemoving:Connect(function(player)
		local session = sessions[player]
		if session then
			session.Profile:Release()
		end
	end)
end

return PlayerData
