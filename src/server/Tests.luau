-- Autocomprobación del servidor (solo en Roblox Studio). Revisa que la configuración sea
-- coherente y que los modelos se construyan bien, y escribe el resultado en Output.
-- Si algo falla, sale en amarillo con "[Autocomprobación]".
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local SlimeModel = require(ReplicatedStorage.Shared.SlimeModel)

local MeshRig = require(script.Parent.MeshRig)

local Tests = {}

local function finite(number)
	return number == number and number ~= math.huge and number ~= -math.huge
end

function Tests.Run(modules)
	local passed, failed = 0, 0
	local function check(condition, message)
		if condition then
			passed += 1
		else
			failed += 1
			warn("[Autocomprobación] ✗ " .. message)
		end
	end

	-- Razas
	for raceId, race in Config.Races do
		check(Config.Rarities[race.Rarity] ~= nil, raceId .. ": rareza desconocida " .. tostring(race.Rarity))
		check(type(race.Name) == "string" and race.Name ~= "", raceId .. ": sin nombre")
		check(race.Stamina and race.Stamina.Max > 0 and race.Stamina.SpeedMult > 1, raceId .. ": stamina inválida")
		for _, stat in Config.Stats do
			check(type(race.Growth[stat.Id]) == "number", raceId .. ": falta crecimiento de " .. stat.Id)
		end
		for _, abilityId in race.Abilities do
			check(Config.Abilities[abilityId] ~= nil, raceId .. ": habilidad desconocida " .. abilityId)
		end
		if race.Variants then
			for _, variantId in race.Variants do
				check(Config.Races[variantId] ~= nil, raceId .. ": tipo desconocido " .. variantId)
			end
		end
	end
	-- Espada: crece como Fuerza; con espada cuenta Espada y sin arma, Fuerza
	do
		local base = Config.ComputeStats(10, "Human", {}, {})
		local swordBuild = Config.ComputeStats(10, "Human", { Sword = 6 }, {})
		check(base.Sword == base.Strength, "Espada: no crece igual que Fuerza")
		check(
			Config.AttackDamage(swordBuild, "Human", 10, {}, "IronSword")
				> Config.AttackDamage(base, "Human", 10, {}, "IronSword"),
			"Espada: los puntos en Espada no suben el daño con espada"
		)
		check(
			Config.AttackDamage(swordBuild, "Human", 10, {}, nil) == Config.AttackDamage(base, "Human", 10, {}, nil),
			"Espada: cambió el daño sin arma"
		)
	end

	for _, raceId in Config.DisplayOrder do
		check(Config.Races[raceId] ~= nil, "DisplayOrder: raza desconocida " .. raceId)
	end

	-- Creador de personajes: catálogo, validación de datos y nombres
	do
		local CharacterCatalog = require(ReplicatedStorage.Shared.CharacterCatalog)
		local default = CharacterCatalog.Sanitize(nil)
		for field, id in CharacterCatalog.Default do
			check(default[field] == id, "Creador: valor por defecto inválido en " .. field)
		end
		for _, entry in CharacterCatalog.Races do
			check(Config.Races[entry.Id] ~= nil, "Creador: raza desconocida " .. entry.Id)
		end
		check(CharacterCatalog.IsRaceCreatable("Human"), "Creador: Humano debe poder crearse")
		for _, hair in CharacterCatalog.Hairs do
			check(type(hair.AssetId) == "number" and hair.AssetId > 0, "Creador: peinado sin AssetId " .. hair.Id)
		end
		for _, face in CharacterCatalog.Faces do
			check(type(face.AssetId) == "number" and face.AssetId > 0, "Creador: cara sin AssetId " .. face.Id)
			check(CharacterCatalog.Get("Skin", face.Skin) ~= nil, "Creador: cara con piel desconocida " .. face.Id)
		end
		local forced = CharacterCatalog.Sanitize({ Face = "Diablo", Skin = "Deep" })
		check(forced.Skin == CharacterCatalog.Get("Face", "Diablo").Skin, "Creador: la cara no fija la piel")
		check(not CharacterCatalog.IsRaceCreatable("Slime"), "Creador: Slime aún no debe poder crearse")
		for _, outfit in CharacterCatalog.Outfits do
			check(
				CharacterCatalog.Find(CharacterCatalog.ClothColors, outfit.Main) ~= nil,
				"Creador: color principal de " .. outfit.Id
			)
			check(
				CharacterCatalog.Find(CharacterCatalog.ClothColors, outfit.Secondary) ~= nil,
				"Creador: color secundario de " .. outfit.Id
			)
		end
		-- ropa por capas: Ids únicos, piezas con AssetId y aspecto por defecto válido
		local clothingIds = {}
		for _, entry in CharacterCatalog.ClothingEntries() do
			check(not clothingIds[entry.Id], "Creador: prenda repetida " .. entry.Id)
			clothingIds[entry.Id] = true
			if entry.Pieces then
				check(#entry.Pieces == 2, "Creador: calzado sin sus 2 piezas " .. entry.Id)
			else
				check(type(entry.AssetId) == "number" and entry.AssetId > 0, "Creador: prenda sin AssetId " .. entry.Id)
			end
		end
		for _, list in { CharacterCatalog.Shirts, CharacterCatalog.Pants } do
			for _, entry in list do
				check(not clothingIds[entry.Id], "Creador: prenda 2D repetida " .. entry.Id)
				clothingIds[entry.Id] = true
				check(
					type(entry.Template) == "number" and entry.Template > 0,
					"Creador: prenda 2D sin plantilla " .. entry.Id
				)
			end
		end
		for _, field in { "Shirt", "Outer", "Cape", "Pants", "Shoes" } do
			check(
				CharacterCatalog.Get(field, CharacterCatalog.Default[field]) ~= nil,
				"Creador: prenda por defecto no existe " .. field
			)
		end
		check(
			CharacterCatalog.Sanitize({ Shoes = "TravelBoots" }).Shoes == CharacterCatalog.Default.Shoes,
			"Creador: calzado 3D antiguo no pasa al nuevo"
		)
		-- datos malos o tramposos del cliente
		local hacked = CharacterCatalog.Sanitize({ Hair = "NoExiste", Height = 50, Skin = 12, Outfit = "Mage" })
		check(hacked.Hair == CharacterCatalog.Default.Hair, "Creador: peinado inválido no se corrige")
		check(hacked.Height == CharacterCatalog.Height.Max, "Creador: altura fuera de límites no se corrige")
		check(hacked.Skin == CharacterCatalog.Default.Skin, "Creador: piel inválida no se corrige")
		check(
			hacked.Shirt == "sMage" and hacked.Pants == "pMage",
			"Creador: un atuendo antiguo no pasa a camiseta + pantalón"
		)
		check(
			CharacterCatalog.Sanitize({ Height = 0 / 0 }).Height == CharacterCatalog.Height.Default,
			"Creador: altura NaN"
		)
		check(CharacterCatalog.CheckName("Kaelen") == "Kaelen", "Creador: nombre válido rechazado")
		check(CharacterCatalog.CheckName("  Ana  María ") == "Ana María", "Creador: espacios del nombre")
		check(CharacterCatalog.CheckName("ab") == nil, "Creador: nombre demasiado corto aceptado")
		check(CharacterCatalog.CheckName(string.rep("a", 17)) == nil, "Creador: nombre demasiado largo aceptado")
		check(CharacterCatalog.CheckName("<b>hola</b>") == nil, "Creador: nombre con símbolos aceptado")
	end

	-- Equipo modular y migraciones de datos (con perfiles de prueba: nunca datos reales)
	do
		local DataMigrations = require(script.Parent.DataMigrations)
		local EquipmentCatalog = require(ReplicatedStorage.Shared.EquipmentCatalog)
		local EquipmentService = require(script.Parent.EquipmentService)
		local EquipmentVisuals = require(ReplicatedStorage.Shared.EquipmentVisuals)
		local copy = DataMigrations.DeepCopy

		local function deepEqual(a, b)
			if type(a) ~= "table" or type(b) ~= "table" then
				return a == b
			end
			for key, value in a do
				if not deepEqual(value, b[key]) then
					return false
				end
			end
			for key in b do
				if a[key] == nil then
					return false
				end
			end
			return true
		end

		for _, problem in EquipmentCatalog.Problems() do
			check(false, "Equipo: " .. problem)
		end
		for _, problem in EquipmentVisuals.Problems() do
			check(false, "Equipo (aspecto): " .. problem)
		end
		for _, weaponId in Config.WeaponOrder do
			local item = EquipmentCatalog.GetItem(weaponId)
			check(item ~= nil and item.Slot == "MainHand", "Equipo: falta la espada " .. weaponId)
		end

		-- Perfil antiguo de prueba (formato de antes del equipo)
		local function legacySlot(fields)
			local slot = {
				Level = 1,
				XP = 0,
				Gold = 0,
				Race = "Human",
				Spins = Config.StartingSpins,
				Skills = {},
				Absorbed = {},
				Inventory = {},
				StatPoints = {},
				Weapons = {},
				SkillTries = {},
			}
			for key, value in fields do
				slot[key] = value
			end
			return slot
		end
		local original = {
			Slots = {
				legacySlot({
					Level = 12,
					XP = 30,
					Gold = 500,
					Spins = 3,
					Inventory = { HealthPotion = 2 },
					StatPoints = { Strength = 4 },
					Weapons = { IronSword = true, SteelSword = true, OldAxe = true },
					Equipped = "SteelSword",
				}),
				legacySlot({}),
				legacySlot({
					Level = 7,
					Race = "Slime",
					Skills = { Dash = true },
					Absorbed = { Wolf = 3 },
					Created = true,
					Name = "Prueba",
					Appearance = { Hair = "Spiky" },
				}),
			},
			Settings = { DamageNumbers = true },
		}
		local data = copy(original)
		local ok, report = DataMigrations.Run(data)
		check(ok, "Migración: falló con un perfil antiguo: " .. tostring(if ok then "" else report))
		if ok then
			local s1, s2, s3 = data.Slots[1], data.Slots[2], data.Slots[3]
			check(data.DataVersion == DataMigrations.CurrentVersion, "Migración: no marca la versión")
			local backup = data.Backups and data.Backups.BeforeEquipment
			check(
				backup ~= nil and deepEqual(backup.Slots, original.Slots),
				"Migración: copia de seguridad incorrecta"
			)
			check(
				s1.Level == 12 and s1.Gold == 500 and s1.XP == 30 and s1.Spins == 3,
				"Migración: cambió el progreso"
			)
			check(deepEqual(s1.Inventory, { HealthPotion = 2 }), "Migración: cambió el inventario")
			check(
				s1.Weapons.IronSword and s1.Weapons.SteelSword and s1.Weapons.OldAxe,
				"Migración: se perdieron armas"
			)
			check(EquipmentService.FindGearByItem(s1, "IronSword") ~= nil, "Migración: espada de hierro sin pieza")
			check(EquipmentService.FindGearByItem(s1, "SteelSword") ~= nil, "Migración: espada de acero sin pieza")
			check(
				EquipmentService.FindGearByItem(s1, "OldAxe") == nil,
				"Migración: inventó una pieza de un arma desconocida"
			)
			local mainHand = s1.Equipment.MainHand and s1.Gear[s1.Equipment.MainHand]
			check(mainHand and mainHand.Item == "SteelSword", "Migración: no se equipó la espada que llevaba")
			check(s1.Equipped == "SteelSword", "Migración: cambió el arma equipada")
			check(s1.Created == true and type(s1.Appearance) == "table", "Migración: slot jugado sin personaje")
			check(s2.Created == false and next(s2.Gear) == nil, "Migración: slot vacío alterado")
			check(s3.Name == "Prueba" and s3.Appearance.Hair == "Spiky", "Migración: cambió un personaje creado")
			check(s3.Skills.Dash and s3.Absorbed.Wolf == 3, "Migración: cambió el progreso del Slime")
			check(deepEqual(data.Settings, original.Settings), "Migración: cambiaron los ajustes")
			check(next(s1.StatPoints) == nil, "Migración v3: no devolvió los puntos repartidos")
			local swordBackup = data.Backups and data.Backups.BeforeSwordStat
			check(
				swordBackup ~= nil and deepEqual(swordBackup.Slots[1].StatPoints, { Strength = 4 }),
				"Migración v3: copia de seguridad sin los puntos"
			)

			-- Segunda (y tercera) vez: no cambia nada
			local snapshot = copy(data)
			local again = DataMigrations.Run(data)
			DataMigrations.Run(data)
			check(again and deepEqual(snapshot, data), "Migración: no se puede repetir sin cambios")
		end

		-- Datos rotos: la migración se cancela y no toca nada
		local broken = { Slots = "roto", Settings = {} }
		local brokenOk = DataMigrations.Run(broken)
		check(not brokenOk and broken.Slots == "roto" and broken.DataVersion == nil, "Migración: tocó datos rotos")

		-- Arma equipada que no estaba en Weapons (datos antiguos raros): no se pierde
		local odd = { Slots = { legacySlot({ Level = 3, Equipped = "IronSword" }) }, Settings = {} }
		check(DataMigrations.Run(odd), "Migración: falló con un arma equipada sin Weapons")
		check(
			odd.Slots[1].Equipped == "IronSword" and odd.Slots[1].Weapons.IronSword,
			"Migración: perdió el arma equipada"
		)

		-- Equipar / quitar / esconder, con una armadura de prueba (no queda en el catálogo)
		EquipmentCatalog.Items.TestArmor = {
			Id = "TestArmor",
			Name = "Armadura de prueba",
			Slot = "Chest",
			Rarity = "Rare",
			LevelRequired = 5,
			Stats = { Defense = 4, Agility = 2 },
			Visual = "TestArmor",
		}
		EquipmentVisuals.Visuals.TestArmor = { Kind = "Rigid" }
		local testOk, testProblem = pcall(function()
			local slot = legacySlot({ Level = 6 })
			EquipmentService.EnsureFields(slot)
			local armor = EquipmentService.AddGear(slot, "TestArmor", "Test")
			local sword = EquipmentService.AddGear(slot, "IronSword", "Test")
			check(armor ~= sword and slot.Gear[armor] and slot.Gear[sword], "Equipo: ids de pieza repetidos")
			check(not EquipmentService.Equip(slot, "g999", "Human", 6), "Equipo: equipó una pieza que no existe")
			check(not EquipmentService.Equip(slot, armor, "Human", 4), "Equipo: ignoró el nivel necesario")
			check(not EquipmentService.Equip(slot, armor, "Slime", 6), "Equipo: el Slime pudo equiparse armadura")
			check(EquipmentService.Equip(slot, armor, "Human", 6), "Equipo: no se pudo equipar la armadura")
			check(EquipmentService.Equip(slot, sword, "Human", 6), "Equipo: no se pudo equipar la espada")
			check(
				slot.Equipped == "IronSword" and slot.Weapons.IronSword,
				"Equipo: la espada no llega al sistema antiguo"
			)

			local bonus = EquipmentCatalog.StatBonus(slot)
			check(bonus.Defense == 4 and bonus.Agility == 2 and bonus.Strength == 0, "Equipo: bonus de atributos")
			local before = Config.ComputeStats(slot.Level, "Human", {}, {}, bonus)
			local plain = Config.ComputeStats(slot.Level, "Human", {}, {})
			check(before.Defense == plain.Defense + 4, "Equipo: la armadura no suma Defensa")
			check(
				deepEqual(Config.ComputeStats(slot.Level, "Human", {}, {}, nil), plain),
				"Equipo: sin equipo los atributos cambiaron"
			)

			local shown = false
			for _, layer in EquipmentVisuals.VisibleLayers(slot) do
				shown = shown or layer.SlotId == "Chest"
			end
			check(shown, "Equipo: la armadura puesta no se ve")

			-- Separación estricta: aspecto, tintes y piezas escondidas no cambian atributos
			slot.Appearance = require(ReplicatedStorage.Shared.CharacterCatalog).Sanitize({
				Hair = "Braid",
				Skin = "Deep",
				Height = 1.08,
			})
			EquipmentService.SetHidden(slot, "Chest", true)
			EquipmentService.SetDye(slot, armor, "Primary", "Crimson")
			local after = Config.ComputeStats(slot.Level, "Human", {}, {}, EquipmentCatalog.StatBonus(slot))
			check(deepEqual(before, after), "Equipo: el aspecto o esconder una pieza cambió los atributos")
			local visible = {}
			for _, layer in EquipmentVisuals.VisibleLayers(slot) do
				visible[layer.SlotId] = true
			end
			check(not visible.Chest, "Equipo: una pieza escondida se sigue viendo")
			check(slot.Equipment.Chest == armor, "Equipo: esconder una pieza la quitó")
			check(not EquipmentService.SetDye(slot, armor, "Primary", "NoExiste"), "Equipo: aceptó un tinte inválido")
			check(not EquipmentService.SetHidden(slot, "Inventado", true), "Equipo: aceptó un hueco inválido")

			-- Datos tramposos: pieza en un hueco que no es el suyo, bonus no numéricos
			slot.Equipment.Head = armor
			slot.Gear[armor].Bonus = { Defense = 0 / 0, Magic = "9999", Inventado = 50 }
			local tricky = EquipmentCatalog.StatBonus(slot)
			check(tricky.Defense == 4 and tricky.Magic == 0, "Equipo: datos tramposos sumaron atributos")

			check(EquipmentService.Unequip(slot, "MainHand"), "Equipo: no se pudo quitar la espada")
			check(slot.Equipped == nil and slot.Weapons.IronSword, "Equipo: quitar la espada la borró")
		end)
		EquipmentCatalog.Items.TestArmor = nil
		EquipmentVisuals.Visuals.TestArmor = nil
		check(testOk, "Equipo: error en la prueba: " .. tostring(testProblem))
	end

	-- Cinemáticas de renacimiento: marcas por slot (con slots de prueba: nunca datos reales)
	do
		local DataMigrations = require(script.Parent.DataMigrations)
		local IntroFlags = require(script.Parent.IntroFlags)

		-- La plantilla NO trae las marcas (si no, Reconcile las escribiría en perfiles existentes)
		local fresh = modules.PlayerData.NewSlotForTest()
		check(
			fresh.RebirthDone == nil and fresh.AwakeningPending == nil,
			"Cinemática: la plantilla del slot trae marcas (Reconcile las añadiría a todos)"
		)

		-- Parte A: slot vacío y desbloqueado, una sola vez
		check(IntroFlags.NeedsRebirth(fresh, true), "Cinemática A: un slot vacío no la pide")
		check(not IntroFlags.NeedsRebirth(fresh, false), "Cinemática A: la pide un slot bloqueado")
		check(not IntroFlags.NeedsAwakening(fresh), "Cinemática B: la pide un slot vacío")
		check(IntroFlags.MarkRebirthDone(fresh), "Cinemática A: no se pudo marcar como vista")
		check(not IntroFlags.NeedsRebirth(fresh, true), "Cinemática A: se repite tras verla")
		check(not IntroFlags.MarkRebirthDone(fresh), "Cinemática A: se marcó dos veces")

		-- Crear el personaje: Parte B pendiente y la marca de la A ya no hace falta
		fresh.Created = true
		IntroFlags.MarkCreated(fresh)
		check(fresh.RebirthDone == nil, "Cinemática: la marca de la Parte A sigue tras crear")
		check(IntroFlags.NeedsAwakening(fresh), "Cinemática B: un personaje recién creado no la pide")
		check(not IntroFlags.NeedsRebirth(fresh, true), "Cinemática A: la pide un personaje creado")
		check(IntroFlags.ClearAwakening(fresh), "Cinemática B: no se pudo marcar como vista")
		check(fresh.AwakeningPending == nil, "Cinemática B: la marca no se borró (debe quedar nil)")
		check(not IntroFlags.NeedsAwakening(fresh), "Cinemática B: se repite tras verla")
		check(not IntroFlags.ClearAwakening(fresh), "Cinemática B: se borró dos veces")

		-- Personajes existentes: nunca ven ninguna parte ni se les añade nada
		local existing = { Created = true, Level = 7, XP = 40 }
		check(not IntroFlags.NeedsRebirth(existing, true), "Cinemática A: la pide un personaje existente")
		check(not IntroFlags.NeedsAwakening(existing), "Cinemática B: la pide un personaje existente")
		check(not IntroFlags.MarkRebirthDone(existing), "Cinemática A: se marcó en un personaje existente")
		check(existing.RebirthDone == nil, "Cinemática A: añadió una marca a un personaje existente")
		check(not IntroFlags.ApplySafetyNet(existing), "Cinemática: la red de seguridad tocó un personaje sin marca")
		check(existing.AwakeningPending == nil, "Cinemática B: añadió una marca a un personaje existente")
		check(not IntroFlags.NeedsRebirth(nil, true) and not IntroFlags.NeedsAwakening(nil), "Cinemática: slot nil")

		-- Red de seguridad: con progreso, nunca se queda "sin despertar"
		local newborn = { Created = true, Level = 1, XP = 0, AwakeningPending = true }
		check(not IntroFlags.ApplySafetyNet(newborn), "Cinemática B: la red de seguridad borró una sin progreso")
		check(IntroFlags.NeedsAwakening(newborn), "Cinemática B: se perdió sin progreso")
		local withXP = { Created = true, Level = 1, XP = 5, AwakeningPending = true }
		check(IntroFlags.ApplySafetyNet(withXP) and withXP.AwakeningPending == nil, "Cinemática B: sigue con XP")
		local leveled = { Created = true, Level = 2, XP = 0, AwakeningPending = true }
		check(IntroFlags.ApplySafetyNet(leveled) and leveled.AwakeningPending == nil, "Cinemática B: sigue con nivel")

		-- Migraciones: un perfil antiguo no recibe marcas, y las marcas sobreviven a las migraciones
		local oldProfile = {
			Slots = {
				{ Level = 3, XP = 10, Gold = 20, Race = Config.DefaultRace, Spins = 1 }, -- jugado (sin Created)
				{ Level = 1, XP = 0, Gold = 0, Race = Config.DefaultRace, Spins = Config.StartingSpins }, -- vacío
				{ Level = 1, XP = 0, Gold = 0, Race = Config.DefaultRace, Spins = Config.StartingSpins }, -- vacío
			},
		}
		for _, slot in oldProfile.Slots do
			slot.Inventory, slot.Skills, slot.Absorbed, slot.StatPoints = {}, {}, {}, {}
			slot.Weapons, slot.SkillTries = {}, {}
		end
		local migrated = DataMigrations.Run(oldProfile)
		check(migrated, "Cinemática: el perfil antiguo de prueba no migró")
		for index, slot in oldProfile.Slots do
			check(
				slot.RebirthDone == nil and slot.AwakeningPending == nil,
				"Cinemática: la migración añadió marcas al slot " .. index
			)
		end
		check(oldProfile.Slots[1].Created == true, "Cinemática: el slot jugado no cuenta como creado")
		check(not IntroFlags.NeedsAwakening(oldProfile.Slots[1]), "Cinemática B: la pide un personaje antiguo")
		check(not IntroFlags.NeedsRebirth(oldProfile.Slots[1], true), "Cinemática A: la pide un personaje antiguo")
		check(IntroFlags.NeedsRebirth(oldProfile.Slots[2], true), "Cinemática A: un slot vacío antiguo no la pide")

		oldProfile.Slots[2].RebirthDone = true
		oldProfile.Slots[3].Created = true
		oldProfile.Slots[3].Appearance = {}
		oldProfile.Slots[3].AwakeningPending = true
		local again = DataMigrations.Run(oldProfile)
		check(again, "Cinemática: la segunda migración de prueba falló")
		check(oldProfile.Slots[2].RebirthDone == true, "Cinemática A: la migración borró la marca")
		check(oldProfile.Slots[2].Created == false, "Cinemática A: la migración dio por creado un slot vacío")
		check(oldProfile.Slots[3].AwakeningPending == true, "Cinemática B: la migración borró la marca")
	end

	-- Habilidades: cada una tiene su código en Combat
	for abilityId, ability in Config.Abilities do
		check(modules.Combat.HasAbilityHandler(abilityId), abilityId .. ": no tiene código en Combat")
		check(ability.ManaCost >= 0 and ability.Cooldown > 0, abilityId .. ": coste o recarga inválidos")
	end
	for skillId, skill in Config.Skills do
		check(Config.Monsters[skill.From] ~= nil, skillId .. ": monstruo desconocido " .. tostring(skill.From))
		check(skill.Ability == nil or Config.Abilities[skill.Ability] ~= nil, skillId .. ": habilidad desconocida")
	end

	-- Absorción: duraciones de la secuencia y probabilidades de conseguir habilidades
	check(
		Config.AbsorbDuration(true) > Config.AbsorbSequence.Approach,
		"Absorber: la secuencia de éxito es demasiado corta"
	)
	check(
		Config.AbsorbDuration(false) > Config.AbsorbSequence.Approach,
		"Absorber: la secuencia de fallo es demasiado corta"
	)
	for _, tier in Config.AbsorbTiers do
		check(type(tier.SkillBonus) == "number", tier.Name .. ": falta SkillBonus")
	end
	for skillId, skill in Config.Skills do
		check(type(skill.AcquireChance) == "number", skillId .. ": falta AcquireChance")
		for _, levels in { { 1, 9 }, { 1, 1 }, { 40, 1 } } do
			local chance = Config.SkillAcquireChance(skillId, levels[1], levels[2], 0)
			check(chance >= 0.05 and chance <= 1, skillId .. ": probabilidad fuera de rango")
		end
		check(
			Config.SkillAcquireChance(skillId, 1, 1, 3) > Config.SkillAcquireChance(skillId, 1, 1, 0),
			skillId .. ": los intentos fallidos deberían subir la probabilidad"
		)
	end

	-- Monstruos
	for monsterId in Config.Monsters do
		check(modules.Monsters.HasBuilder(monsterId), monsterId .. ": no tiene diseño")
	end
	for _, zone in Config.Zones do
		check(#zone.Spawns > 0, zone.Name .. ": la tabla de aparición está vacía")
		for _, entry in zone.Spawns do
			check(
				Config.Monsters[entry.Monster] ~= nil,
				zone.Name .. ": monstruo desconocido " .. tostring(entry.Monster)
			)
			check(entry.Levels and entry.Levels[1] <= entry.Levels[2], zone.Name .. ": rango de niveles inválido")
			check(not Config.IsInSafeZone(zone.Center), zone.Name .. ": la zona está dentro de la zona segura")
		end
	end

	-- Goblin: rig R15 con su diseño y sus animaciones; murciélagos y lobos retirados
	local goblin = Config.Monsters.Goblin
	check(
		goblin ~= nil and goblin.Rig == "R15" and goblin.AnimSet ~= nil and goblin.FallbackAnimSet ~= nil,
		"Goblin: falta configurar su rig"
	)

	-- Monstruos de Blender: medidas completas y, si el modelo está importado, montarlo
	local R15 = {
		"LowerTorso",
		"UpperTorso",
		"Head",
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
	for monsterId, def in Config.Monsters do
		if def.MeshModel then
			local dataModule = script.Parent.MonsterRigs:FindFirstChild(def.MeshModel)
			check(dataModule ~= nil, monsterId .. ": faltan las medidas de su modelo 3D")
			if dataModule then
				local data = require(dataModule)
				for _, partName in R15 do
					check(data.Parts[partName] ~= nil, monsterId .. ": a su modelo le falta " .. partName)
				end
				check(#data.Joints == 15, monsterId .. ": su modelo debería tener 15 articulaciones")
			end
			if MeshRig.IsReady(def.MeshModel) then
				local model = Instance.new("Model")
				local root = Instance.new("Part")
				root.Name = "HumanoidRootPart"
				root.Anchored = true
				root.CFrame = CFrame.new(0, 500, 0)
				root.Parent = model
				local ok, parts = pcall(MeshRig.Build, def.MeshModel, root, 1, model)
				check(ok, monsterId .. ": no se pudo montar su modelo 3D: " .. tostring(parts))
				if ok then
					local motors = 0
					for _, descendant in model:GetDescendants() do
						if descendant:IsA("Motor6D") then
							motors += 1
						end
					end
					check(motors == 15, monsterId .. ": su modelo 3D debería tener 15 articulaciones")
					local function rel(name)
						return root.CFrame:PointToObjectSpace(parts[name].Position)
					end
					check(rel("Head").Y > rel("LowerTorso").Y + 1, monsterId .. ": la cabeza no queda arriba")
					check(rel("Head").Z < rel("LowerTorso").Z, monsterId .. ": no mira hacia delante")
					check(rel("RightHand").X > 0, monsterId .. ": la mano derecha queda a la izquierda")
					check(rel("LeftFoot").Y < rel("LowerTorso").Y - 0.6, monsterId .. ": los pies no quedan abajo")
				end
				model:Destroy()
				print("[Autocomprobación] · " .. monsterId .. ": se usa su modelo 3D de Blender")
			else
				print(
					"[Autocomprobación] · "
						.. monsterId
						.. ": modelo 3D no importado ("
						.. tostring(MeshRig.Problem(def.MeshModel))
						.. "); se usa el diseño de piezas"
				)
			end
		end
	end
	check(Config.IsMonsterActive("Goblin"), "Goblin: no aparece en ninguna zona")
	check(
		not Config.IsMonsterActive("Bat") and not Config.IsMonsterActive("Wolf"),
		"Murciélagos y lobos deberían estar retirados"
	)
	check(
		Config.Monsters.Bat ~= nil and Config.Monsters.Wolf ~= nil,
		"Los datos de murciélagos y lobos deben conservarse"
	)
	-- Física: jugadores y monstruos no chocan entre sí, pero sí con el mundo
	check(modules.Physics.IsConfigured(), "Los grupos de colisión no están bien configurados")

	-- Comportamiento de los monstruos que aparecen: valores coherentes
	for monsterId in Config.Monsters do
		if Config.IsMonsterActive(monsterId) then
			local def = Config.Monsters[monsterId]
			local function get(key)
				return Config.MonsterSetting(def, key)
			end
			local reach = Config.MonsterReach(def, def.Size)
			check(reach > 0 and reach < get("DetectionRange"), monsterId .. ": alcance de golpe raro")
			check(get("ChaseRange") >= get("DetectionRange"), monsterId .. ": deja de perseguir antes de lo que ve")
			check(get("TurnSpeed") > 0 and get("AttackWidth") > 0, monsterId .. ": giro o ancho de golpe inválidos")
			local window = def.AttackHitWindow or { get("AttackWindup"), get("AttackWindup") }
			check(window[1] <= window[2], monsterId .. ": la ventana del golpe está al revés")
			check(get("AttackCooldown") > window[2] + 0.15, monsterId .. ": ataca más rápido de lo que golpea")
			check(get("LeashRange") > get("WanderRadius") + 5, monsterId .. ": LeashRange demasiado pequeño")
			check(get("RespawnTime") >= get("CorpseTime"), monsterId .. ": reaparece antes de desaparecer su cuerpo")
			-- Varios ataques (Goblin Guerrero): golpes en orden y sin solaparse con el siguiente
			for moveName, move in def.Attacks or {} do
				local last = 0
				for _, hit in move.Hits do
					check(hit[1] >= last and hit[1] <= hit[2], monsterId .. "." .. moveName .. ": golpes desordenados")
					last = hit[2]
				end
				check(move.Cooldown > last + 0.15, monsterId .. "." .. moveName .. ": cooldown menor que el ataque")
				check(
					not move.Warning or move.Warning <= move.Hits[1][1],
					monsterId .. "." .. moveName .. ": el aviso acaba tarde"
				)
			end
			if def.Block then
				check(
					def.Block.Reduction > 0 and def.Block.Reduction < 1,
					monsterId .. ": reducción del escudo inválida"
				)
			end
			check(get("ChaseSpeed") > 0 and get("ReturnSpeed") > 0, monsterId .. ": velocidades inválidas")
		end
	end
	for _, zone in Config.Zones do
		local safe = Config.SafeZone
		local gap = (Vector3.new(zone.Center.X, 0, zone.Center.Z) - Vector3.new(safe.Center.X, 0, safe.Center.Z)).Magnitude
		check(gap + zone.Radius > safe.Radius + 20, zone.Name .. ": no hay sitio para aparecer fuera de la zona segura")
	end

	-- Recompensa: para el que más daño hizo (y sigue en el juego); empate, el último golpe
	local a, b, gone = { Parent = true }, { Parent = true }, { Parent = nil }
	local choose = modules.Monsters.ChooseRewardPlayer
	check(choose({ [a] = 20, [b] = 10 }, b) == a, "Recompensa: debería ser para quien más daño hizo")
	check(choose({ [a] = 10, [b] = 10 }, b) == b, "Recompensa: en empate, para el último golpe")
	check(choose({ [gone] = 50, [b] = 5 }, gone) == b, "Recompensa: no para alguien que se fue")
	check(choose({}, nil) == nil, "Recompensa: sin daño de jugadores no hay recompensa")

	local availableQuests = 0
	for _, quest in Config.Quests do
		if Config.IsQuestAvailable(quest) then
			availableQuests += 1
		end
	end
	check(availableQuests > 0, "No hay ninguna misión disponible")

	-- Tiendas, armas y misiones
	for _, itemId in Config.Shops.Medicine.Items do
		check(Config.Items[itemId] ~= nil, "Medicina: objeto desconocido " .. itemId)
	end
	for _, weaponId in Config.Shops.Blacksmith.Weapons do
		local weapon = Config.Weapons[weaponId]
		check(weapon ~= nil, "Herrería: arma desconocida " .. weaponId)
		check(weapon == nil or Config.Rarities[weapon.Rarity] ~= nil, weaponId .. ": rareza desconocida")
	end
	for _, quest in Config.Quests do
		check(Config.Monsters[quest.Monster] ~= nil, quest.Id .. ": monstruo desconocido")
	end

	-- Slime: el diseño tiene todas sus partes y la cara queda por fuera del cuerpo
	for _, form in Config.Forms do
		local pieces = SlimeModel.Pieces(form)
		local roles = {}
		for _, piece in pieces do
			roles[piece.Role] = (roles[piece.Role] or 0) + 1
			local position = piece.Offset.Position
			check(
				finite(position.X) and finite(position.Y) and finite(position.Z),
				form.Name .. ": posición inválida"
			)
			if piece.Role == "Eye" then
				check(position.Z < -form.Size * 0.3, form.Name .. ": un ojo queda dentro del cuerpo")
			end
		end
		check((roles.Body or 0) >= 1 and roles.Core == 1, form.Name .. ": faltan el cuerpo o la luz interior")
		check(roles.Eye == 6, form.Name .. ": los ojos deberían tener 6 trocitos")

		-- En el juego, la cara va en 3 placas (ojo derecho, izquierdo y boca) por fuera del cuerpo
		local faces = 0
		for _, piece in SlimeModel.Pieces(form, { Face = "Plates" }) do
			if piece.Role == "Face" then
				faces += 1
				check(piece.Offset.Position.Z < -form.Size * 0.3, form.Name .. ": la cara queda dentro del cuerpo")
			end
			check(piece.Role ~= "Eye", form.Name .. ": con placas no debería haber ojos de piezas")
		end
		check(faces == 2, form.Name .. ": deberían ser 2 placas de cara (los ojos, sin boca)")
	end

	-- Slime: construirlo de verdad sobre un personaje de prueba
	local dummy = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.Parent = dummy
	modules.PlayerData.BuildSlimeBodyForTest(dummy, Config.Forms[1])
	local body = dummy:FindFirstChild("SlimeBody")
	check(body ~= nil, "El Slime no se construyó")
	if body then
		local welds = 0
		for _, part in body:GetChildren() do
			local joint = part:IsA("BasePart") and part:FindFirstChildOfClass("Weld")
			if joint and joint:GetAttribute("BaseC0") then
				welds += 1
			end
		end
		check(welds == #SlimeModel.Pieces(Config.Forms[1], { Face = "Plates" }), "Al Slime le faltan uniones animables")
		check(body:FindFirstChild("FaceRightEye") ~= nil, "Al Slime le falta la placa de los ojos")
		check(body:FindFirstChild("FaceMouth") == nil, "El Slime no debería tener boca")
		check(body:GetAttribute("Center") ~= nil, "El Slime no tiene centro para animarlo")
	end
	dummy:Destroy()

	local total = passed + failed
	if failed == 0 then
		print(string.format("[Autocomprobación] ✓ Servidor: %d/%d comprobaciones correctas", passed, total))
	else
		warn(string.format("[Autocomprobación] Servidor: %d de %d comprobaciones fallaron", failed, total))
	end
end

-- Prueba en vivo (unos segundos después de empezar): los monstruos que han aparecido
-- están bien colocados, y uno muere y reaparece correctamente.
function Tests.RunLive(modules)
	local passed, failed = 0, 0
	local function check(condition, message)
		if condition then
			passed += 1
		else
			failed += 1
			warn("[Autocomprobación en vivo] ✗ " .. message)
		end
	end
	local Monsters = modules.Monsters
	local safe = Config.SafeZone

	local slots = Monsters.GetSlots()
	local living = 0
	for _, slot in slots do
		if slot.Model then
			living += 1
		end
	end
	check(living > 0, "No ha aparecido ningún monstruo")

	-- Cada monstruo vivo: en su grupo de colisión, controlado por el servidor, en el suelo,
	-- fuera de la zona segura y con un solo modelo por sitio
	local seen = {}
	for model, state in Monsters.GetActive() do
		local root = state.Root
		check(not seen[state.Slot], model.Name .. ": dos monstruos en el mismo sitio")
		seen[state.Slot] = true
		check(model.Parent ~= nil, model.Name .. ": está activo pero no en el mundo")
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") and part.CollisionGroup ~= modules.Physics.MONSTERS then
				check(false, model.Name .. ": la pieza " .. part.Name .. " no está en el grupo Monsters")
				break
			end
		end
		check(root:GetNetworkOwner() == nil, model.Name .. ": su física no la controla el servidor")
		check(root.Position.Y > -5 and root.Position.Y < 12, model.Name .. ": no está en el suelo")
		local gap = Vector3.new(root.Position.X - safe.Center.X, 0, root.Position.Z - safe.Center.Z).Magnitude
		check(gap > safe.Radius, model.Name .. ": está dentro de la zona segura")
		check(state.Humanoid:GetStateEnabled(Enum.HumanoidStateType.Seated) == false, model.Name .. ": puede sentarse")
	end
	for _, player in game:GetService("Players"):GetPlayers() do
		local rootPart = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if rootPart then
			check(rootPart.CollisionGroup == modules.Physics.PLAYERS, player.Name .. ": no está en el grupo Players")
		end
	end

	-- Muerte y reaparición: matar a uno (sin jugador, así no da recompensa a nadie)
	local victim, victimSlot
	for _, state in Monsters.GetActive() do
		if state.Mode == "Idle" then
			victim, victimSlot = state, state.Slot
			break
		end
	end
	if not victim then
		print("[Autocomprobación en vivo] · No había ningún monstruo tranquilo para probar la reaparición")
	else
		local def = victim.Def
		local diedCount = 0
		victim.Humanoid.Died:Connect(function()
			diedCount += 1
		end)
		local oldModel = victim.Model
		Monsters.Damage(victim, nil, victim.Humanoid.MaxHealth * 10)
		Monsters.Damage(victim, nil, 50) -- un golpe de más no debe hacer nada
		task.wait(0.2)
		check(victim.Dead and diedCount == 1, "Muerte: debería procesarse exactamente una vez")
		check(victimSlot.Model == nil, "Muerte: el sitio debería quedar libre")
		check(oldModel:GetAttribute("AIState") == "Dead", "Muerte: el monstruo sigue activo")
		check(oldModel:FindFirstChild("HealthBar", true) == nil, "Muerte: no debería haber barras de vida flotantes")
		check(#oldModel:GetDescendants() > 5, "Muerte: el cuerpo se rompió (explosión de Roblox)")

		task.wait(Config.MonsterSetting(def, "CorpseTime") + 0.3)
		check(oldModel.Parent == nil, "Muerte: el cuerpo no se ha borrado")

		local deadline = os.clock() + Config.MonsterSetting(def, "RespawnTime") + 6
		while os.clock() < deadline and not victimSlot.Model do
			task.wait(0.5)
		end
		check(victimSlot.Model ~= nil and victimSlot.Model ~= oldModel, "Reaparecer: no volvió a aparecer")
		if victimSlot.Model then
			local state = Monsters.GetActive()[victimSlot.Model]
			check(state ~= nil and state.Humanoid.Health == state.Humanoid.MaxHealth, "Reaparecer: sin la vida llena")
			check(state ~= nil and state.Target == nil and state.Mode == "Idle", "Reaparecer: no empezó tranquilo")
			check(
				victimSlot.Model:FindFirstChild("HealthBar", true) == nil,
				"Reaparecer: no debería tener barra flotante"
			)
			local home = victimSlot.Home
			local position = victimSlot.Model:GetPivot().Position
			check(
				Vector3.new(position.X - home.X, 0, position.Z - home.Z).Magnitude < 4,
				"Reaparecer: no salió en su sitio"
			)
		end
	end

	local total = passed + failed
	if failed == 0 then
		print(string.format("[Autocomprobación en vivo] ✓ Monstruos: %d/%d comprobaciones correctas", passed, total))
	else
		warn(string.format("[Autocomprobación en vivo] Monstruos: %d de %d comprobaciones fallaron", failed, total))
	end
end

return Tests
