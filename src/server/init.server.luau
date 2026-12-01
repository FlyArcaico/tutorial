-- Punto de entrada del servidor: construye el mundo, inicia monstruos, datos, combate y el menú.
local Players = game:GetService("Players")

-- El personaje no aparece hasta que el jugador pulsa "Jugar" en el menú
Players.CharacterAutoLoads = false

local CharacterAssets = require(script.CharacterAssets)
local Combat = require(script.Combat)
local Monsters = require(script.Monsters)
local Physics = require(script.Physics)
local PlayerData = require(script.PlayerData)
local Remotes = require(script.Remotes)
local World = require(script.World)

Physics.Setup()
CharacterAssets.Start() -- pelos y cuerpos del creador de personajes (en segundo plano)
World.Build()
Monsters.SetKillHandler(PlayerData.OnMonsterKilled)
Monsters.Start()
PlayerData.Start()
Combat.Start()

-- En Studio: autocomprobación (el resultado sale en Output)
if game:GetService("RunService"):IsStudio() then
	task.defer(function()
		local ok, problem = pcall(require(script.Tests).Run, {
			Combat = Combat,
			Monsters = Monsters,
			PlayerData = PlayerData,
			Physics = Physics,
		})
		if not ok then
			warn("[Autocomprobación] Error al ejecutar las pruebas del servidor:", problem)
		end
	end)
	-- Prueba en vivo de los monstruos cuando ya han aparecido (tarda unos 25 segundos)
	task.delay(10, function()
		local ok, problem = pcall(require(script.Tests).RunLive, {
			Monsters = Monsters,
			Physics = Physics,
		})
		if not ok then
			warn("[Autocomprobación en vivo] Error al ejecutar la prueba:", problem)
		end
	end)
end

-- Menú
Remotes.GetMenu.OnServerInvoke = function(player)
	return PlayerData.GetMenu(player)
end

Remotes.SelectSlot.OnServerInvoke = function(player, index)
	return PlayerData.SelectSlot(player, index)
end

Remotes.Spin.OnServerInvoke = function(player)
	return PlayerData.Spin(player)
end

Remotes.SetRace.OnServerInvoke = function(player, raceId)
	return PlayerData.SetRace(player, raceId)
end

Remotes.CreateCharacter.OnServerInvoke = function(player, index, raceId, appearance, name)
	return PlayerData.CreateCharacter(player, index, raceId, appearance, name)
end

Remotes.SaveAppearance.OnServerInvoke = function(player, index, appearance)
	return PlayerData.SaveAppearance(player, index, appearance)
end

Remotes.Play.OnServerInvoke = function(player)
	return PlayerData.Play(player)
end

Remotes.ReturnToMenu.OnServerEvent:Connect(function(player)
	PlayerData.ReturnToMenu(player)
end)

-- Cinemáticas de renacimiento: el cliente avisa al terminar (o saltar) cada parte
Remotes.RebirthDone.OnServerEvent:Connect(function(player, index)
	PlayerData.RebirthDone(player, index)
end)

Remotes.AwakeningDone.OnServerEvent:Connect(function(player)
	PlayerData.AwakeningDone(player)
end)

-- Misiones del NPC
Remotes.Quest.OnServerInvoke = function(player, action, questId)
	return PlayerData.QuestAction(player, action, questId)
end

-- Tienda y ajustes (usar objetos está en Combat, porque toca vida/maná/stamina)
Remotes.Buy.OnServerInvoke = function(player, itemId, amount)
	return PlayerData.Buy(player, itemId, amount)
end

Remotes.BuyWeapon.OnServerInvoke = function(player, weaponId)
	return PlayerData.BuyWeapon(player, weaponId)
end

Remotes.Equip.OnServerInvoke = function(player, weaponId)
	return PlayerData.Equip(player, weaponId)
end

-- Equipo modular (el servidor valida todo: que tengas la pieza, el hueco, el nivel y la raza)
local lastEquipRequest = {} -- [Player] = tiempo (evita que se pidan cambios a lo loco)
local function equipCooldown(player)
	local now = os.clock()
	if now - (lastEquipRequest[player] or 0) < 0.2 then
		return true
	end
	lastEquipRequest[player] = now
	return false
end
Players.PlayerRemoving:Connect(function(player)
	lastEquipRequest[player] = nil
end)
local BUSY = { Ok = false, Message = "Espera un momento" }

Remotes.EquipItem.OnServerInvoke = function(player, gearId)
	if equipCooldown(player) then
		return BUSY
	end
	return PlayerData.EquipItem(player, gearId)
end

Remotes.UnequipSlot.OnServerInvoke = function(player, slotId)
	if equipCooldown(player) then
		return BUSY
	end
	return PlayerData.UnequipSlot(player, slotId)
end

Remotes.SetVisualHidden.OnServerInvoke = function(player, slotId, hidden)
	if equipCooldown(player) then
		return BUSY
	end
	return PlayerData.SetVisualHidden(player, slotId, hidden)
end

Remotes.AllocateStat.OnServerInvoke = function(player, statId)
	return PlayerData.AllocateStat(player, statId)
end

Remotes.SaveSetting.OnServerEvent:Connect(function(player, settingId, enabled)
	PlayerData.SaveSetting(player, settingId, enabled)
end)

-- Reaparecer tras morir (el servidor comprueba que de verdad estés muerto)
Remotes.Respawn.OnServerEvent:Connect(function(player)
	PlayerData.Respawn(player)
end)

-- Modo prueba: +500 / -500 de oro
Remotes.DevGold.OnServerEvent:Connect(function(player, delta)
	PlayerData.DevChangeGold(player, delta)
end)

-- Modo prueba: +5 / -5 niveles
Remotes.DevLevel.OnServerEvent:Connect(function(player, delta)
	PlayerData.DevChangeLevel(player, delta)
end)
