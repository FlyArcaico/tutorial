-- Catálogo de EQUIPO: solo datos de juego (hueco, rareza, nivel, atributos, arma).
-- Lo que se VE de cada objeto está en EquipmentVisuals.luau y nunca se mezcla con esto:
-- las estadísticas se calculan solo desde aquí (EquipmentCatalog.StatBonus), así que
-- cambiar aspecto, tintes o esconder una pieza no puede tocar los atributos.
--
-- Datos de cada personaje (slot de ProfileService), ver server/EquipmentService.luau:
--   Gear          = { [gearId] = { Item, Rarity, Obtained, Bonus = {stat=n}, Dyes = {} } }
--   Equipment     = { [huecoId] = gearId }
--   HiddenVisuals = { [huecoId] = true }   (se esconde el modelo, los atributos siguen)
--   NextGearId    = número para el próximo gearId ("g1", "g2"...)
local Config = require(script.Parent.Config)

local EquipmentCatalog = {}

-- Huecos de equipo, en el orden en que se muestran
EquipmentCatalog.Slots = {
	{ Id = "Head", Name = "Cabeza" },
	{ Id = "Neck", Name = "Cuello" },
	{ Id = "Chest", Name = "Pecho" },
	{ Id = "Cape", Name = "Capa" },
	{ Id = "Hands", Name = "Brazos y manos" },
	{ Id = "Waist", Name = "Cintura" },
	{ Id = "Legs", Name = "Piernas" },
	{ Id = "Feet", Name = "Pies" },
	{ Id = "MainHand", Name = "Arma" },
}

local SLOT_IDS = {}
for _, slot in EquipmentCatalog.Slots do
	SLOT_IDS[slot.Id] = true
end

local STAT_IDS = {}
for _, stat in Config.Stats do
	STAT_IDS[stat.Id] = true
end

--------------------------------------------------------------------------------
-- Objetos
--------------------------------------------------------------------------------
-- Campos de cada objeto:
--   Name, Slot, Rarity (Config.Rarities), LevelRequired, Description
--   Stats = { Defense = 4, Agility = 2 }  (atributos de Config.Stats que suma)
--   WeaponId = id de Config.Weapons (solo armas: daño, velocidad y pasiva siguen allí)
--   Visual = id en EquipmentVisuals (puede compartirse entre varios objetos)
--
-- Ejemplo de armadura futura (aún no hay modelos, así que no hay ninguna activa):
--   RogueHood = { Name = "Capucha del pícaro", Slot = "Head", Rarity = "Rare",
--                 LevelRequired = 5, Stats = { Agility = 3 }, Visual = "RogueHood" },
EquipmentCatalog.Items = {}

-- Las espadas de la Herrería son objetos del hueco "MainHand"
for _, weaponId in Config.WeaponOrder do
	local weapon = Config.Weapons[weaponId]
	EquipmentCatalog.Items[weaponId] = {
		Name = weapon.Name,
		Slot = "MainHand",
		Rarity = weapon.Rarity,
		LevelRequired = 1,
		Description = weapon.Description,
		Stats = {},
		WeaponId = weaponId,
		Visual = weaponId,
	}
end

for itemId, item in EquipmentCatalog.Items do
	item.Id = itemId
end

--------------------------------------------------------------------------------
-- Consultas
--------------------------------------------------------------------------------

function EquipmentCatalog.IsSlot(slotId)
	return type(slotId) == "string" and SLOT_IDS[slotId] == true
end

function EquipmentCatalog.IsStat(statId)
	return type(statId) == "string" and STAT_IDS[statId] == true
end

function EquipmentCatalog.GetItem(itemId)
	return if type(itemId) == "string" then EquipmentCatalog.Items[itemId] else nil
end

-- ¿Puede este personaje equiparse el objeto? Devuelve true o false y el motivo.
function EquipmentCatalog.CanEquip(item, raceId, level)
	if not item then
		return false, "Objeto desconocido"
	end
	local race = Config.Races[raceId]
	if not race then
		return false, "Raza desconocida"
	end
	if race.CanAbsorb then
		return false, "El Slime aún no tiene forma humana para usar equipo"
	end
	if (level or 1) < (item.LevelRequired or 1) then
		return false, "Necesitas nivel " .. item.LevelRequired
	end
	return true
end

local function finiteNumber(value)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- Atributos que suma el equipo puesto. SOLO lee Equipment y, de cada pieza, su Item y su
-- Bonus: nunca el aspecto, los tintes ni las piezas escondidas.
function EquipmentCatalog.StatBonus(slotData)
	local bonus = {}
	for _, stat in Config.Stats do
		bonus[stat.Id] = 0
	end
	local equipment = type(slotData) == "table" and slotData.Equipment
	local gear = type(slotData) == "table" and slotData.Gear
	if type(equipment) ~= "table" or type(gear) ~= "table" then
		return bonus
	end
	for slotId, gearId in equipment do
		local piece = gear[gearId]
		local item = type(piece) == "table" and EquipmentCatalog.GetItem(piece.Item)
		-- Una pieza solo cuenta en su hueco (datos raros o antiguos no suman nada)
		if item and item.Slot == slotId then
			for statId, value in item.Stats or {} do
				if STAT_IDS[statId] and finiteNumber(value) then
					bonus[statId] += value
				end
			end
			if type(piece.Bonus) == "table" then
				for statId, value in piece.Bonus do
					if STAT_IDS[statId] and finiteNumber(value) then
						bonus[statId] += value
					end
				end
			end
		end
	end
	return bonus
end

-- Id del arma (Config.Weapons) del hueco MainHand, o nil
function EquipmentCatalog.EquippedWeaponId(slotData)
	local gearId = slotData.Equipment and slotData.Equipment.MainHand
	local piece = gearId and slotData.Gear and slotData.Gear[gearId]
	local item = piece and EquipmentCatalog.GetItem(piece.Item)
	return item and item.WeaponId
end

-- Problemas del catálogo (lo usan las autocomprobaciones)
function EquipmentCatalog.Problems()
	local problems = {}
	for itemId, item in EquipmentCatalog.Items do
		if not SLOT_IDS[item.Slot] then
			table.insert(problems, itemId .. ": hueco desconocido " .. tostring(item.Slot))
		end
		if not Config.Rarities[item.Rarity] then
			table.insert(problems, itemId .. ": rareza desconocida " .. tostring(item.Rarity))
		end
		for statId, value in item.Stats or {} do
			if not STAT_IDS[statId] or not finiteNumber(value) then
				table.insert(problems, itemId .. ": atributo inválido " .. tostring(statId))
			end
		end
		if item.WeaponId and not Config.Weapons[item.WeaponId] then
			table.insert(problems, itemId .. ": arma desconocida " .. item.WeaponId)
		end
		if item.WeaponId and item.Slot ~= "MainHand" then
			table.insert(problems, itemId .. ": un arma debe ir en MainHand")
		end
	end
	return problems
end

return EquipmentCatalog
