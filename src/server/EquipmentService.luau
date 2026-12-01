-- Lógica del equipo sobre los datos de un slot (sin jugadores ni instancias: así se puede
-- probar con datos de prueba). PlayerData la usa y añade las comprobaciones de sesión,
-- los atributos del jugador y el modelo 3D.
--
-- Campos del slot que maneja: Gear, Equipment, HiddenVisuals, NextGearId.
-- Y mantiene sincronizados los campos antiguos de las espadas (Weapons, Equipped), que
-- siguen usando Combat, el Animator y la tienda, y que permiten volver a una versión
-- anterior del juego sin perder nada.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterCatalog = require(ReplicatedStorage.Shared.CharacterCatalog)
local Config = require(ReplicatedStorage.Shared.Config)
local EquipmentCatalog = require(ReplicatedStorage.Shared.EquipmentCatalog)

local EquipmentService = {}

-- Crea los campos que falten (no toca los que ya existen)
function EquipmentService.EnsureFields(slot)
	if type(slot.Gear) ~= "table" then
		slot.Gear = {}
	end
	if type(slot.Equipment) ~= "table" then
		slot.Equipment = {}
	end
	if type(slot.HiddenVisuals) ~= "table" then
		slot.HiddenVisuals = {}
	end
	if type(slot.NextGearId) ~= "number" or slot.NextGearId < 1 then
		-- el siguiente número libre (por si hay piezas pero falta el contador)
		local highest = 0
		for gearId in slot.Gear do
			local n = tonumber(string.match(tostring(gearId), "^g(%d+)$"))
			if n and n > highest then
				highest = n
			end
		end
		slot.NextGearId = highest + 1
	end
end

-- Añade una pieza nueva al inventario de equipo. Devuelve su gearId (texto "g<n>").
function EquipmentService.AddGear(slot, itemId, source)
	local item = EquipmentCatalog.GetItem(itemId)
	assert(item, "Objeto desconocido: " .. tostring(itemId))
	EquipmentService.EnsureFields(slot)
	local gearId = "g" .. slot.NextGearId
	while slot.Gear[gearId] do -- (nunca debería pasar, pero no se pisa nada)
		slot.NextGearId += 1
		gearId = "g" .. slot.NextGearId
	end
	slot.NextGearId += 1
	slot.Gear[gearId] = {
		Item = itemId,
		Rarity = item.Rarity,
		Obtained = os.time(),
		Source = source or "Unknown",
		Bonus = {},
		Dyes = {},
	}
	return gearId
end

-- Primera pieza de este objeto, o nil
function EquipmentService.FindGearByItem(slot, itemId)
	local found = nil
	for gearId, piece in slot.Gear or {} do
		if type(piece) == "table" and piece.Item == itemId then
			-- el gearId más bajo, para que el resultado no dependa del orden de la tabla
			if not found or (tonumber(string.sub(gearId, 2)) or 0) < (tonumber(string.sub(found, 2)) or 0) then
				found = gearId
			end
		end
	end
	return found
end

-- Equipar una pieza que ya tienes. Devuelve true, huecoId  o  false, motivo.
function EquipmentService.Equip(slot, gearId, raceId, level)
	EquipmentService.EnsureFields(slot)
	if type(gearId) ~= "string" then
		return false, "Pieza no válida"
	end
	local piece = slot.Gear[gearId]
	if type(piece) ~= "table" then
		return false, "No tienes esa pieza"
	end
	local item = EquipmentCatalog.GetItem(piece.Item)
	local ok, reason = EquipmentCatalog.CanEquip(item, raceId, level)
	if not ok then
		return false, reason
	end
	slot.Equipment[item.Slot] = gearId
	EquipmentService.SyncLegacy(slot)
	return true, item.Slot
end

function EquipmentService.Unequip(slot, slotId)
	EquipmentService.EnsureFields(slot)
	if not EquipmentCatalog.IsSlot(slotId) then
		return false, "Hueco no válido"
	end
	slot.Equipment[slotId] = nil
	EquipmentService.SyncLegacy(slot)
	return true, slotId
end

-- Esconder (o volver a mostrar) el modelo de un hueco. No toca el equipo ni los atributos.
function EquipmentService.SetHidden(slot, slotId, hidden)
	EquipmentService.EnsureFields(slot)
	if not EquipmentCatalog.IsSlot(slotId) or type(hidden) ~= "boolean" then
		return false, "Hueco no válido"
	end
	slot.HiddenVisuals[slotId] = if hidden then true else nil
	return true, slotId
end

-- Tinte de una pieza (solo aspecto; se valida contra la paleta de ropa del creador)
function EquipmentService.SetDye(slot, gearId, channel, colorId)
	local piece = type(gearId) == "string" and slot.Gear and slot.Gear[gearId]
	if type(piece) ~= "table" then
		return false, "No tienes esa pieza"
	end
	if type(channel) ~= "string" or not string.match(channel, "^%a+$") or #channel > 16 then
		return false, "Canal no válido"
	end
	if colorId ~= nil and not CharacterCatalog.Find(CharacterCatalog.ClothColors, colorId) then
		return false, "Color no válido"
	end
	piece.Dyes = if type(piece.Dyes) == "table" then piece.Dyes else {}
	piece.Dyes[channel] = colorId
	return true
end

-- Campos antiguos de las espadas a partir del equipo nuevo:
--   Weapons[id] = true por cada espada que tengas · Equipped = espada del hueco MainHand
function EquipmentService.SyncLegacy(slot)
	if type(slot.Weapons) ~= "table" then
		slot.Weapons = {}
	end
	for _, piece in slot.Gear or {} do
		local item = type(piece) == "table" and EquipmentCatalog.GetItem(piece.Item)
		if item and item.WeaponId then
			slot.Weapons[item.WeaponId] = true
		end
	end
	slot.Equipped = EquipmentCatalog.EquippedWeaponId(slot)
end

-- Convierte las espadas guardadas con el sistema antiguo en piezas de equipo.
-- Se puede ejecutar todas las veces que haga falta: nunca duplica ni borra nada.
function EquipmentService.MigrateLegacyWeapons(slot)
	EquipmentService.EnsureFields(slot)
	local changed = false
	if type(slot.Weapons) == "table" then
		-- orden fijo (el de la Herrería) para que los gearId salgan siempre iguales
		for _, weaponId in Config.WeaponOrder do
			if slot.Weapons[weaponId] and not EquipmentService.FindGearByItem(slot, weaponId) then
				EquipmentService.AddGear(slot, weaponId, "Migrated")
				changed = true
			end
		end
	end
	-- Un arma equipada que (por datos antiguos) no estaba en Weapons: también la tenía
	if
		type(slot.Equipped) == "string"
		and EquipmentCatalog.GetItem(slot.Equipped)
		and not EquipmentService.FindGearByItem(slot, slot.Equipped)
	then
		EquipmentService.AddGear(slot, slot.Equipped, "Migrated")
		changed = true
	end
	if type(slot.Equipped) == "string" and slot.Equipment.MainHand == nil then
		local gearId = EquipmentService.FindGearByItem(slot, slot.Equipped)
		if gearId then
			slot.Equipment.MainHand = gearId
			changed = true
		end
	end
	return changed
end

return EquipmentService
