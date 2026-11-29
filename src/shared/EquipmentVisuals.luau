-- Catálogo de ASPECTO del equipo: qué modelo pone cada objeto y cómo se coloca.
-- No contiene ningún dato de juego (eso está en EquipmentCatalog.luau) y el cálculo de
-- atributos no lo lee nunca.
--
-- Tipos de visual (Kind):
--   "Weapon"  espada hecha con piezas (server/PlayerData.attachWeapon, Config.Weapons.Look)
--   Previstos para las fases siguientes (aún sin modelos):
--   "Layered" ropa por capas propia (Accessory con WrapLayer): Order = capa (más alto = encima)
--   "Rigid"   pieza rígida pegada a una parte del cuerpo (brazales, cinturones, grebas)
--   "UGC"     accesorio del catálogo de Roblox (AssetId), verificado antes de añadirlo
-- Campos comunes previstos: HidesHair ("Full"/"Partial"), DyeChannels, Offset/Scale.
--
-- Orden de montaje del personaje (shared/CharacterAppearance + server/CharacterAssets):
--   1. cuerpo (complexión)  2. altura y escala de raza  3. piel y cara
--   4. pelo y ropa base, ajustados al cuerpo ya escalado  5. equipo por capas (EquipOrder)
local EquipmentCatalog = require(script.Parent.EquipmentCatalog)

local EquipmentVisuals = {}

-- Orden en que se ponen las piezas (de dentro hacia fuera)
EquipmentVisuals.EquipOrder = { "Legs", "Feet", "Chest", "Waist", "Hands", "Neck", "Cape", "Head", "MainHand" }

EquipmentVisuals.Visuals = {}

-- Espadas: el modelo se construye con Config.Weapons[WeaponId].Look
for _, item in EquipmentCatalog.Items do
	if item.WeaponId then
		EquipmentVisuals.Visuals[item.Visual] = { Kind = "Weapon", WeaponId = item.WeaponId }
	end
end

function EquipmentVisuals.Get(visualId)
	return if type(visualId) == "string" then EquipmentVisuals.Visuals[visualId] else nil
end

-- Piezas que deben verse, en orden de montaje: { SlotId, GearId, ItemId, Visual, Dyes }.
-- Las piezas escondidas (HiddenVisuals) no salen aquí, pero siguen sumando atributos.
function EquipmentVisuals.VisibleLayers(slotData)
	local layers = {}
	local equipment = type(slotData) == "table" and slotData.Equipment or {}
	local gear = type(slotData) == "table" and slotData.Gear or {}
	local hidden = type(slotData) == "table" and slotData.HiddenVisuals or {}
	for _, slotId in EquipmentVisuals.EquipOrder do
		local gearId = equipment[slotId]
		local piece = gearId and gear[gearId]
		local item = type(piece) == "table" and EquipmentCatalog.GetItem(piece.Item)
		local visual = item and item.Slot == slotId and EquipmentVisuals.Get(item.Visual)
		if visual and not hidden[slotId] then
			table.insert(layers, {
				SlotId = slotId,
				GearId = gearId,
				ItemId = item.Id,
				Visual = visual,
				Dyes = if type(piece.Dyes) == "table" then piece.Dyes else {},
			})
		end
	end
	return layers
end

function EquipmentVisuals.Problems()
	local problems = {}
	for itemId, item in EquipmentCatalog.Items do
		if not EquipmentVisuals.Get(item.Visual) then
			table.insert(problems, itemId .. ": sin visual " .. tostring(item.Visual))
		end
	end
	for _, slotId in EquipmentVisuals.EquipOrder do
		if not EquipmentCatalog.IsSlot(slotId) then
			table.insert(problems, "EquipOrder: hueco desconocido " .. slotId)
		end
	end
	return problems
end

return EquipmentVisuals
