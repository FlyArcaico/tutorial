-- Migraciones de los datos guardados (ProfileService), con red de seguridad:
--   · Versionadas: Data.DataVersion dice qué migraciones ya se hicieron.
--   · Copia de seguridad dentro del perfil ANTES de la primera migración de equipo
--     (Data.Backups.BeforeEquipment = copia exacta de los slots).
--   · Se trabaja sobre una COPIA: si algo falla o la comprobación final encuentra una
--     diferencia en el progreso, los datos originales no se tocan.
--   · Se pueden ejecutar todas las veces que haga falta: nunca duplican ni borran nada.
-- Se prueban con perfiles de prueba en server/Tests.luau.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterCatalog = require(ReplicatedStorage.Shared.CharacterCatalog)
local Config = require(ReplicatedStorage.Shared.Config)
local EquipmentService = require(script.Parent.EquipmentService)

local DataMigrations = {}

DataMigrations.CurrentVersion = 3
-- Versiones:
--   1 (o sin DataVersion): slots con Weapons/Equipped (espadas) y Appearance del creador
--   2: equipo modular (Gear, Equipment, HiddenVisuals, NextGearId); espadas = piezas MainHand
--   3: nuevo atributo Espada (el daño con espada deja de depender de Fuerza): se devuelven
--      UNA vez los puntos libres repartidos para que cada jugador los vuelva a repartir.
--      Es lo único que esta migración puede cambiar de StatPoints, y nunca resta puntos.

local function deepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, inner in value do
		copy[deepCopy(key)] = deepCopy(inner)
	end
	return copy
end
DataMigrations.DeepCopy = deepCopy

-- Un slot "sin estrenar": como recién creado por la plantilla (nunca se ha jugado ni girado)
local function isUntouched(slot)
	return slot.Level == 1
		and (slot.XP or 0) == 0
		and (slot.Gold or 0) == 0
		and slot.Race == Config.DefaultRace
		and (slot.Spins or Config.StartingSpins) == Config.StartingSpins
		and next(slot.Inventory or {}) == nil
		and next(slot.Skills or {}) == nil
		and next(slot.Weapons or {}) == nil
end

-- Creador de personajes: los slots ya jugados cuentan como creados (aspecto por defecto)
local function migrateCreator(slot)
	if slot.Created == nil or (slot.Created == false and not isUntouched(slot)) then
		slot.Created = not isUntouched(slot)
	end
	if slot.Created and type(slot.Appearance) ~= "table" then
		slot.Appearance = CharacterCatalog.Sanitize(nil)
	end
end

local function migrate(data, report)
	local version = tonumber(data.DataVersion) or 1
	if type(data.Slots) ~= "table" then
		error("El perfil no tiene Slots")
	end

	-- Copia de seguridad antes de la primera migración de equipo (solo una vez)
	if version < 2 then
		data.Backups = if type(data.Backups) == "table" then data.Backups else {}
		if data.Backups.BeforeEquipment == nil then
			data.Backups.BeforeEquipment = {
				FromVersion = version,
				Time = os.time(),
				Slots = deepCopy(data.Slots),
			}
			table.insert(report, "Copia de seguridad BeforeEquipment")
		end
	end

	-- v3: copia de seguridad y devolución de los puntos repartidos (solo una vez)
	if version < 3 then
		data.Backups = if type(data.Backups) == "table" then data.Backups else {}
		if data.Backups.BeforeSwordStat == nil then
			data.Backups.BeforeSwordStat = { FromVersion = version, Time = os.time(), Slots = deepCopy(data.Slots) }
			table.insert(report, "Copia de seguridad BeforeSwordStat")
		end
		for index, slot in data.Slots do
			if type(slot) == "table" and type(slot.StatPoints) == "table" and next(slot.StatPoints) ~= nil then
				slot.StatPoints = {}
				table.insert(
					report,
					"Slot " .. tostring(index) .. ": puntos de atributo devueltos (nuevo atributo Espada)"
				)
			end
		end
	end

	-- Pasos seguros en cada carga (no hacen nada si ya están hechos)
	for index, slot in data.Slots do
		if type(slot) == "table" then
			migrateCreator(slot)
			EquipmentService.EnsureFields(slot)
			if EquipmentService.MigrateLegacyWeapons(slot) then
				table.insert(report, "Slot " .. tostring(index) .. ": espadas convertidas en equipo")
			end
			EquipmentService.SyncLegacy(slot)
		end
	end

	if version < DataMigrations.CurrentVersion then
		table.insert(report, "Versión " .. version .. " -> " .. DataMigrations.CurrentVersion)
	end
	data.DataVersion = math.max(version, DataMigrations.CurrentVersion)
end

local function sameTable(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for key, value in a do
		if not sameTable(value, b[key]) then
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

-- Comprueba que la migración no ha cambiado nada del progreso
local PROTECTED =
	{ "Level", "XP", "Gold", "Race", "Spins", "Inventory", "Skills", "Absorbed", "StatPoints", "SkillTries", "Name" }
local function verify(before, after)
	if type(after.Slots) ~= "table" or #after.Slots ~= #before.Slots then
		return "Cambió el número de slots"
	end
	for index, old in before.Slots do
		local new = after.Slots[index]
		if type(old) == "table" then
			-- v3 puede devolver los puntos repartidos (StatPoints vacío): nada más
			local refundOk = (tonumber(before.DataVersion) or 1) < 3
				and type(new.StatPoints) == "table"
				and next(new.StatPoints) == nil
			for _, key in PROTECTED do
				if not (key == "StatPoints" and refundOk) and not sameTable(old[key], new[key]) then
					return "Slot " .. index .. ": cambió " .. key
				end
			end
			for weaponId in old.Weapons or {} do
				if not (new.Weapons and new.Weapons[weaponId]) then
					return "Slot " .. index .. ": se perdió el arma " .. tostring(weaponId)
				end
			end
			if old.Created == true and new.Created ~= true then
				return "Slot " .. index .. ": se perdió el personaje creado"
			end
			if type(old.Appearance) == "table" and not sameTable(old.Appearance, new.Appearance) then
				return "Slot " .. index .. ": cambió el aspecto"
			end
			if old.Equipped and new.Equipped ~= old.Equipped then
				return "Slot " .. index .. ": cambió el arma equipada"
			end
		end
	end
	if not sameTable(before.Settings, after.Settings) then
		return "Cambiaron los ajustes"
	end
	return nil
end

-- Migra los datos de un perfil. Devuelve true y la lista de pasos hechos, o false y el
-- motivo (en ese caso los datos se quedan EXACTAMENTE como estaban).
function DataMigrations.Run(data)
	local working = deepCopy(data)
	local report = {}
	local ok, problem = pcall(migrate, working, report)
	if not ok then
		return false, "Error al migrar: " .. tostring(problem)
	end
	local difference = verify(data, working)
	if difference then
		return false, "Migración cancelada: " .. difference
	end
	for key, value in working do
		data[key] = value
	end
	return true, report
end

return DataMigrations
