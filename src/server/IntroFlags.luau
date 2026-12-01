-- Reglas de las cinemáticas de renacimiento, POR SLOT (cada personaje nuevo es una vida nueva):
--   · Parte A "Rebirth" (antes del creador): la ve un slot vacío y desbloqueado que aún no la vio.
--   · Parte B "Awakening" (al entrar al mundo por primera vez): la ve un personaje recién creado.
--
-- Claves OPCIONALES del slot (no están en la plantilla: así ProfileService:Reconcile() no las
-- escribe en los perfiles que ya existen, y ningún personaje existente ve nunca una cinemática):
--   RebirthDone = true        -> la Parte A ya se mostró en este slot vacío
--   AwakeningPending = true   -> el personaje se creó y aún no ha despertado (Parte B pendiente)
-- Cuando no hacen falta se BORRAN (nil), nunca se dejan en false.
--
-- Funciones puras sobre la tabla del slot (se prueban en server/Tests.luau).
local IntroFlags = {}

-- Parte A: slot vacío, desbloqueado y sin haberla visto
function IntroFlags.NeedsRebirth(slot, unlocked)
	return type(slot) == "table" and unlocked == true and slot.Created ~= true and slot.RebirthDone ~= true
end

-- Parte B: personaje creado que aún no ha despertado
function IntroFlags.NeedsAwakening(slot)
	return type(slot) == "table" and slot.Created == true and slot.AwakeningPending == true
end

-- Fin (o salto) de la Parte A. Solo vale para un slot vacío. Devuelve true si cambió algo.
function IntroFlags.MarkRebirthDone(slot)
	if type(slot) ~= "table" or slot.Created == true or slot.RebirthDone == true then
		return false
	end
	slot.RebirthDone = true
	return true
end

-- Se llama justo al crear el personaje (en el mismo paso que Created = true):
-- su Parte B queda pendiente y la marca de la Parte A ya no hace falta.
function IntroFlags.MarkCreated(slot)
	slot.RebirthDone = nil
	slot.AwakeningPending = true
end

-- Fin (o salto) de la Parte B. Devuelve true si cambió algo.
function IntroFlags.ClearAwakening(slot)
	if type(slot) ~= "table" or slot.AwakeningPending == nil then
		return false
	end
	slot.AwakeningPending = nil
	return true
end

-- Red de seguridad: un personaje que ya tiene progreso no puede seguir "sin despertar"
-- (p. ej. si el aviso de fin de la Parte B nunca llegó). Devuelve true si cambió algo.
function IntroFlags.ApplySafetyNet(slot)
	if type(slot) ~= "table" or slot.AwakeningPending == nil then
		return false
	end
	if (tonumber(slot.XP) or 0) > 0 or (tonumber(slot.Level) or 1) > 1 then
		slot.AwakeningPending = nil
		return true
	end
	return false
end

return IntroFlags
