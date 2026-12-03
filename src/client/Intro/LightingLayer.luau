-- Capa de iluminación temporal para las cinemáticas: guarda TODO lo que toca de Lighting
-- (propiedades, Atmosphere, Sky y si cada efecto estaba encendido) y lo deja exactamente
-- igual al quitarla. Se apilan: el mundo -> el escenario del creador -> la cinemática.
--
--   local layer = LightingLayer.Push()     -- guarda y apaga los efectos que hubiera
--   layer.Atmosphere / layer.Sky           -- se pueden cambiar libremente
--   layer:Effect("BloomEffect", {...})      -- efectos propios (se borran al quitar la capa)
--   layer:Pop()                             -- todo vuelve a como estaba (se puede llamar 2 veces)
local Lighting = game:GetService("Lighting")

local LightingLayer = {}

local LIGHT_PROPS = {
	"ClockTime",
	"Brightness",
	"Ambient",
	"OutdoorAmbient",
	"ExposureCompensation",
	"EnvironmentDiffuseScale",
	"EnvironmentSpecularScale",
	"ColorShift_Top",
	"ColorShift_Bottom",
	"GeographicLatitude",
	"GlobalShadows",
}
local ATMOSPHERE_PROPS = { "Density", "Offset", "Color", "Decay", "Glare", "Haze" }
local SKY_PROPS = {
	"StarCount",
	"CelestialBodiesShown",
	"SunAngularSize",
	"MoonAngularSize",
	"SkyboxBk",
	"SkyboxDn",
	"SkyboxFt",
	"SkyboxLf",
	"SkyboxRt",
	"SkyboxUp",
}

local function snapshot(instance, props)
	local values = {}
	for _, prop in props do
		local ok, value = pcall(function()
			return instance[prop]
		end)
		if ok then
			values[prop] = value
		end
	end
	return values
end

local function restore(instance, values)
	for prop, value in values do
		pcall(function()
			instance[prop] = value
		end)
	end
end

function LightingLayer.Push()
	local layer = { Owned = {} }
	local saved = { Lighting = snapshot(Lighting, LIGHT_PROPS), Effects = {} }

	for _, child in Lighting:GetChildren() do
		if child:IsA("PostEffect") then
			saved.Effects[child] = child.Enabled
			child.Enabled = false
		end
	end

	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		saved.Atmosphere = { Instance = atmosphere, Values = snapshot(atmosphere, ATMOSPHERE_PROPS) }
	else
		atmosphere = Instance.new("Atmosphere")
		atmosphere.Name = "IntroAtmosphere"
		atmosphere.Parent = Lighting
		table.insert(layer.Owned, atmosphere)
	end
	layer.Atmosphere = atmosphere

	local sky = Lighting:FindFirstChildOfClass("Sky")
	if sky then
		saved.Sky = { Instance = sky, Values = snapshot(sky, SKY_PROPS) }
	else
		sky = Instance.new("Sky")
		sky.Name = "IntroSky"
		sky.Parent = Lighting
		table.insert(layer.Owned, sky)
	end
	layer.Sky = sky

	function layer:Effect(className, props)
		local effect = Instance.new(className)
		effect.Name = "Intro" .. className
		for key, value in props do
			effect[key] = value
		end
		effect.Parent = Lighting
		table.insert(self.Owned, effect)
		return effect
	end

	local popped = false
	function layer:Pop()
		if popped then
			return
		end
		popped = true
		for _, instance in self.Owned do
			instance:Destroy()
		end
		table.clear(self.Owned)
		restore(Lighting, saved.Lighting)
		for child, enabled in saved.Effects do
			if child.Parent then
				child.Enabled = enabled
			end
		end
		if saved.Atmosphere and saved.Atmosphere.Instance.Parent then
			restore(saved.Atmosphere.Instance, saved.Atmosphere.Values)
		end
		if saved.Sky and saved.Sky.Instance.Parent then
			restore(saved.Sky.Instance, saved.Sky.Values)
		end
	end

	return layer
end

return LightingLayer
