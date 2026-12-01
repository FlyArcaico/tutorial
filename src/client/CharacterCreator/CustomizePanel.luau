-- Panel derecho del creador: raza (solo Humano disponible por ahora), pestañas
-- Pelo / Cara / Cuerpo / Ropa / Calzado con sus opciones reales, paletas de color,
-- deslizador de altura y los botones Cancelar / Confirmar.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CharacterAppearance = require(Shared:WaitForChild("CharacterAppearance"))
local CharacterCatalog = require(Shared:WaitForChild("CharacterCatalog"))
local Config = require(Shared:WaitForChild("Config"))
local Art = require(script.Parent.Art)
local Thumbnails = require(script.Parent.Thumbnails)
local Widgets = require(script.Parent.Widgets)

local CustomizePanel = {}
CustomizePanel.__index = CustomizePanel

local Colors = Art.Colors
local create = Widgets.create

local CONTENT_W = 548
local BASE_HEIGHT_CM = 172 -- altura "normal" que se muestra (solo informativa)

CustomizePanel.Tabs = {
	{ Id = "Hair", Name = "Pelo", Icon = Art.Images.IconHair },
	{ Id = "Face", Name = "Cara", Icon = Art.Images.IconFace },
	{ Id = "Body", Name = "Cuerpo", Icon = Art.Images.IconBody },
	{ Id = "Clothes", Name = "Ropa", Icon = Art.Images.IconClothes },
	{ Id = "Shoes", Name = "Calzado", Icon = Art.Images.IconShoes },
}

-- callbacks: OnChange(field, value), OnConfirm(), OnCancel(), OnTab(tabId)
function CustomizePanel.new(parent, callbacks)
	local self = setmetatable({}, CustomizePanel)
	self.Callbacks = callbacks
	self.Appearance = CharacterCatalog.Sanitize(nil)
	self.Pages = {}
	self.TabButtons = {}
	self.Selectables = {} -- { Field, Id, Button } (tarjetas y colores que se marcan al elegirlos)
	self.Refreshers = {} -- funciones que actualizan miniaturas al cambiar colores
	self.Sliders = {}
	self.CurrentTab = nil
	self.HairFilter = "All"

	local root = create("Frame", {
		Name = "CustomizePanel",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -28, 0.5, 0),
		Size = UDim2.fromOffset(600, 1040),
		BackgroundTransparency = 1,
	}, parent)
	self.Scale = create("UIScale", {}, root)
	self.Root = root

	self:BuildRaceBox()
	self:BuildCustomizeBox()
	self:BuildButtons()
	self:SelectTab("Hair")
	return self
end

--------------------------------------------------------------------------------
-- Raza
--------------------------------------------------------------------------------

function CustomizePanel:BuildRaceBox()
	local box = Widgets.panel(self.Root, {
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.fromOffset(600, 196),
		SliceScale = 0.6,
	})
	Widgets.icon(box, Art.Images.IconRace, {
		Position = UDim2.fromOffset(30, 24),
		Size = UDim2.fromOffset(24, 24),
	})
	Widgets.goldText(Widgets.text(box, {
		Position = UDim2.fromOffset(62, 20),
		Size = UDim2.fromOffset(200, 30),
		FontFace = Art.Fonts.Title,
		TextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "Raza",
	}))
	self.RaceInfo = Widgets.text(box, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -30, 0, 22),
		Size = UDim2.fromOffset(320, 28),
		TextSize = 20,
		TextXAlignment = Enum.TextXAlignment.Right,
		RichText = true,
		Text = "",
	})

	local row = create("Frame", {
		Position = UDim2.fromOffset(28, 62),
		Size = UDim2.fromOffset(544, 106),
		BackgroundTransparency = 1,
	}, box)
	create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, row)

	for order, entry in CharacterCatalog.Races do
		local race = Config.Races[entry.Id]
		local rarity = Config.Rarities[race.Rarity]
		local card = Widgets.card(row, {
			Size = UDim2.fromOffset(102, 106),
			LayoutOrder = order,
		})
		local name = Widgets.text(card, {
			Position = UDim2.new(0, 4, 0, 52),
			Size = UDim2.new(1, -8, 0, 24),
			FontFace = Art.Fonts.Bold,
			TextSize = 17,
			Text = entry.Name,
		})
		create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 80),
			Size = UDim2.fromOffset(46, 3),
			BackgroundColor3 = rarity.Color,
			BorderSizePixel = 0,
		}, card)
		if entry.Available then
			Widgets.icon(card, Art.Images.IconRace, {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 14),
				Size = UDim2.fromOffset(34, 34),
				ImageColor3 = Colors.Text,
			})
			Widgets.setSelected(card, true)
		else
			card.ImageTransparency = 0.3
			name.TextColor3 = Colors.Dim
			Widgets.icon(card, Art.Images.IconLock, {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 16),
				Size = UDim2.fromOffset(28, 28),
				ImageColor3 = Color3.fromRGB(140, 155, 190),
			})
			Widgets.text(card, {
				Position = UDim2.new(0, 0, 1, -24),
				Size = UDim2.new(1, 0, 0, 18),
				TextSize = 14,
				TextColor3 = Colors.Dim,
				Text = "Próximamente",
			})
		end
		card.Activated:Connect(function()
			if not entry.Available then
				self.Callbacks.OnLockedRace(entry.Name)
			end
		end)
	end

	local human = Config.Races.Human
	local rarity = Config.Rarities[human.Rarity]
	self.RaceInfo.Text = string.format('Humano  <font color="#%s">◆ %s</font>', rarity.Color:ToHex(), rarity.Name)
end

--------------------------------------------------------------------------------
-- Pestañas y páginas
--------------------------------------------------------------------------------

function CustomizePanel:BuildCustomizeBox()
	local box = Widgets.panel(self.Root, {
		Position = UDim2.fromOffset(0, 226),
		Size = UDim2.fromOffset(600, 650),
	})
	self.Box = box
	Widgets.header(box, "Personalizar", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 12),
		Size = UDim2.fromOffset(520, 72),
	})

	local tabs = create("Frame", {
		Position = UDim2.fromOffset(26, 56),
		Size = UDim2.fromOffset(548, 82),
		BackgroundTransparency = 1,
	}, box)
	create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, tabs)
	for order, tab in CustomizePanel.Tabs do
		local button = create("ImageButton", {
			Name = "Tab" .. tab.Id,
			Size = UDim2.fromOffset(106, 82),
			BackgroundTransparency = 1,
			Image = Art.Images.TabActive,
			ImageTransparency = 1,
			ScaleType = Enum.ScaleType.Slice,
			SliceCenter = Rect.new(48, 40, 144, 56),
			SliceScale = 0.5,
			AutoButtonColor = false,
			LayoutOrder = order,
		}, tabs)
		local icon = Widgets.icon(button, tab.Icon, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 12),
			Size = UDim2.fromOffset(30, 30),
			ImageColor3 = Colors.Muted,
		})
		local label = Widgets.text(button, {
			Position = UDim2.new(0, 0, 0, 46),
			Size = UDim2.new(1, 0, 0, 24),
			FontFace = Art.Fonts.Bold,
			TextSize = 20,
			TextColor3 = Colors.Muted,
			Text = tab.Name,
		})
		Widgets.hover(button, 1.05)
		button.Activated:Connect(function()
			self:SelectTab(tab.Id)
		end)
		self.TabButtons[tab.Id] = { Button = button, Icon = icon, Label = label }
	end
	Widgets.divider(box, {
		Position = UDim2.fromOffset(40, 140),
		Size = UDim2.fromOffset(520, 16),
	})

	self.Content = create("Frame", {
		Position = UDim2.fromOffset(26, 160),
		Size = UDim2.fromOffset(CONTENT_W + 10, 462),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
	}, box)
end

function CustomizePanel:SelectTab(tabId)
	self.CurrentTab = tabId
	for id, entry in self.TabButtons do
		local on = id == tabId
		Widgets.tween(entry.Button, { ImageTransparency = if on then 0 else 1 })
		Widgets.tween(entry.Icon, { ImageColor3 = if on then Color3.new(1, 1, 1) else Colors.Muted })
		Widgets.tween(entry.Label, { TextColor3 = if on then Color3.new(1, 1, 1) else Colors.Muted })
	end
	if not self.Pages[tabId] and Thumbnails.IsReady() then
		self:BuildPage(tabId)
	end
	for id, page in self.Pages do
		page.Visible = id == tabId
	end
	if self.Callbacks.OnTab then
		self.Callbacks.OnTab(tabId)
	end
end

-- Si los recursos tardaron en llegar, construir la página que se está viendo
function CustomizePanel:EnsurePage()
	local tabId = self.CurrentTab
	if tabId and not self.Pages[tabId] and Thumbnails.IsReady() then
		self:BuildPage(tabId)
		self.Pages[tabId].Visible = true
	end
end

--------------------------------------------------------------------------------
-- Bloques de contenido
--------------------------------------------------------------------------------

local function newPage(self, tabId)
	local page = create("ScrollingFrame", {
		Name = tabId,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		CanvasSize = UDim2.new(),
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = Colors.GoldDeep,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Visible = false,
	}, self.Content)
	local layout = create("UIListLayout", { Padding = UDim.new(0, 14), SortOrder = Enum.SortOrder.LayoutOrder }, page)
	create("UIPadding", { PaddingBottom = UDim.new(0, 12), PaddingRight = UDim.new(0, 10) }, page)
	-- Altura del contenido calculada a mano: AutomaticCanvasSize se equivoca con UIScale
	-- (el contenido medido ya va escalado y el CanvasSize se vuelve a escalar)
	local function fit()
		local scale = math.max(self.Scale.Scale, 0.01)
		page.CanvasSize = UDim2.fromOffset(0, layout.AbsoluteContentSize.Y / scale + 16)
	end
	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit)
	self.Scale:GetPropertyChangedSignal("Scale"):Connect(fit)
	fit()
	self.Pages[tabId] = page
	return page
end

local function section(page, title, order)
	local holder = create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = order,
	}, page)
	create("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, holder)
	if title then
		local label = Widgets.text(holder, {
			Size = UDim2.new(1, 0, 0, 26),
			FontFace = Art.Fonts.Title,
			TextSize = 22,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = title,
			LayoutOrder = 0,
		})
		Widgets.goldText(label)
	end
	return holder
end

local function grid(parent, cell, padding, order)
	local frame = create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = order or 1,
	}, parent)
	create("UIGridLayout", {
		CellSize = cell,
		CellPadding = UDim2.fromOffset(padding, padding),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, frame)
	return frame
end

function CustomizePanel:Track(field, id, button)
	table.insert(self.Selectables, { Field = field, Id = id, Button = button })
	button:SetAttribute("Selected", self.Appearance[field] == id)
end

-- Casilla con miniatura + nombre debajo
function CustomizePanel:Tile(parent, field, entry, order)
	local card = Widgets.card(parent, { LayoutOrder = order })
	card.Name = field .. "_" .. entry.Id
	local caption = Widgets.text(card, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.new(1, -10, 0, 20),
		FontFace = Art.Fonts.Bold,
		TextSize = 17,
		TextColor3 = Colors.Text,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = entry.Name,
	})
	local check = Widgets.icon(card, Art.Images.IconCheck, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 8),
		Size = UDim2.fromOffset(18, 18),
		ImageTransparency = 1,
		ZIndex = 3,
	})
	card:GetAttributeChangedSignal("Selected"):Connect(function()
		Widgets.tween(check, { ImageTransparency = if card:GetAttribute("Selected") then 0 else 1 })
	end)
	card.Activated:Connect(function()
		self:Choose(field, entry.Id)
	end)
	self:Track(field, entry.Id, card)
	return card, caption
end

function CustomizePanel:Palette(parent, field, list, order)
	local frame = grid(parent, UDim2.fromOffset(36, 36), 7, order)
	for index, entry in list do
		local swatch = Widgets.swatch(frame, entry.Color, 36, index)
		swatch.Name = field .. "_" .. entry.Id
		swatch.Activated:Connect(function()
			self:Choose(field, entry.Id)
		end)
		self:Track(field, entry.Id, swatch)
	end
	return frame
end

--------------------------------------------------------------------------------
-- Páginas
--------------------------------------------------------------------------------

function CustomizePanel:BuildPage(tabId)
	local page = newPage(self, tabId)
	if tabId == "Hair" then
		self:BuildHairPage(page)
	elseif tabId == "Face" then
		self:BuildFacePage(page)
	elseif tabId == "Body" then
		self:BuildBodyPage(page)
	elseif tabId == "Clothes" then
		self:BuildClothesPage(page)
	elseif tabId == "Shoes" then
		self:BuildShoesPage(page)
	end
	self:RefreshSelection()
end

function CustomizePanel:BuildHairPage(page)
	local styles = section(page, "Peinado", 1)
	-- Filtro corto / medio / largo
	local filters = create("Frame", {
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
	}, styles)
	create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, filters)
	local filterButtons = {}
	local tiles = {}
	local options = { { Id = "All", Name = "Todos" } }
	for _, length in CharacterCatalog.HairLengths do
		table.insert(options, length)
	end
	local function applyFilter()
		for id, button in filterButtons do
			local on = id == self.HairFilter
			Widgets.tween(button, {
				BackgroundColor3 = if on then Color3.fromRGB(52, 100, 200) else Color3.fromRGB(16, 28, 62),
				TextColor3 = if on then Color3.new(1, 1, 1) else Colors.Muted,
			})
		end
		for _, tile in tiles do
			tile.Card.Visible = self.HairFilter == "All" or tile.Length == self.HairFilter
		end
	end
	for order, option in options do
		local button = create("TextButton", {
			Size = UDim2.fromOffset(100, 32),
			BackgroundColor3 = Color3.fromRGB(16, 28, 62),
			FontFace = Art.Fonts.Bold,
			TextSize = 17,
			TextColor3 = Colors.Muted,
			Text = option.Name,
			AutoButtonColor = false,
			LayoutOrder = order,
		}, filters)
		Widgets.corner(button, UDim.new(1, 0))
		create("UIStroke", {
			Color = Colors.GoldDeep,
			Thickness = 1,
			Transparency = 0.4,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}, button)
		Widgets.hover(button, 1.05)
		button.Activated:Connect(function()
			self.HairFilter = option.Id
			applyFilter()
		end)
		filterButtons[option.Id] = button
	end

	local tileGrid = grid(styles, UDim2.fromOffset(128, 138), 11, 2)
	for order, hair in CharacterCatalog.Hairs do
		local card = self:Tile(tileGrid, "Hair", hair, order)
		local rig = Thumbnails.Rig({
			Hair = hair.Id,
			HairColor = self.Appearance.HairColor,
			Skin = self.Appearance.Skin,
			Face = self.Appearance.Face,
			EyeColor = self.Appearance.EyeColor,
		}, { NoClothes = true })
		local viewport = Thumbnails.Viewport(card, rig, "Head", {
			Position = UDim2.fromOffset(8, 6),
			Size = UDim2.new(1, -16, 1, -34),
		})
		viewport.ZIndex = 2
		table.insert(tiles, { Card = card, Length = hair.Length, Rig = rig })
	end
	applyFilter()
	table.insert(self.Refreshers, function(field)
		if field ~= "HairColor" then
			return
		end
		local hairColor = CharacterCatalog.Get("HairColor", self.Appearance.HairColor).Color
		for _, tile in tiles do
			if tile.Rig then
				for _, child in tile.Rig:GetChildren() do
					if child:IsA("Accessory") and child:GetAttribute("CreatorHair") then
						CharacterAppearance.TintHair(child, hairColor)
					end
				end
			end
		end
	end)

	local colors = section(page, "Color de pelo", 2)
	self:Palette(colors, "HairColor", CharacterCatalog.HairColors, 1)
end

function CustomizePanel:BuildFacePage(page)
	local faces = section(page, "Cara", 1)
	local faceGrid = grid(faces, UDim2.fromOffset(128, 138), 11, 1)
	for order, face in CharacterCatalog.Faces do
		local card = self:Tile(faceGrid, "Face", face, order)
		local rig = Thumbnails.Rig({
			Face = face.Id,
			Hair = self.Appearance.Hair,
			HairColor = self.Appearance.HairColor,
		}, { NoClothes = true })
		local viewport = Thumbnails.Viewport(card, rig, "Face", {
			Position = UDim2.fromOffset(8, 6),
			Size = UDim2.new(1, -16, 1, -34),
		})
		viewport.ZIndex = 2
	end
	Widgets.text(faces, {
		Size = UDim2.new(1, 0, 0, 20),
		TextSize = 17,
		TextColor3 = Colors.Dim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "Cada cara trae su color de ojos y su tono de piel.",
		LayoutOrder = 2,
	})
end

function CustomizePanel:BuildBodyPage(page)
	local builds = section(page, "Complexión", 1)
	local buildGrid = grid(builds, UDim2.fromOffset(172, 150), 12, 1)
	for order, build in CharacterCatalog.Builds do
		local card = self:Tile(buildGrid, "Build", build, order)
		Widgets.icon(card, Art.Images.IconBody, {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 16),
			Size = UDim2.fromOffset(math.floor(84 * build.Width), 90),
			ScaleType = Enum.ScaleType.Stretch,
			ImageColor3 = Colors.Text,
			ZIndex = 2,
		})
	end

	local heightSection = section(page, "Altura", 2)
	local row = create("Frame", {
		Size = UDim2.new(1, 0, 0, 52),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
	}, heightSection)
	Widgets.icon(row, Art.Images.IconBody, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 4, 1, -6),
		Size = UDim2.fromOffset(22, 30),
		ImageColor3 = Colors.Muted,
	})
	Widgets.icon(row, Art.Images.IconBody, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(1, -150, 1, -2),
		Size = UDim2.fromOffset(30, 44),
		ImageColor3 = Colors.Muted,
	})
	local limits = CharacterCatalog.Height
	local valueLabel = Widgets.text(row, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(104, 34),
		FontFace = Art.Fonts.Title,
		TextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
	})
	Widgets.goldText(valueLabel)
	local slider
	slider = Widgets.slider(row, {
		Min = limits.Min,
		Max = limits.Max,
		Step = limits.Step,
		Value = self.Appearance.Height,
		OnChanged = function(value)
			valueLabel.Text = math.round(BASE_HEIGHT_CM * value) .. " cm"
			self:Choose("Height", value)
		end,
	})
	slider.Holder.Position = UDim2.fromOffset(32, 8)
	slider.Holder.Size = UDim2.new(1, -190, 0, 36)
	valueLabel.Text = math.round(BASE_HEIGHT_CM * self.Appearance.Height) .. " cm"
	self.Sliders.Height = function(value)
		slider.Set(value, true)
		valueLabel.Text = math.round(BASE_HEIGHT_CM * value) .. " cm"
	end
	Widgets.text(heightSection, {
		Size = UDim2.new(1, 0, 0, 20),
		TextSize = 17,
		TextColor3 = Colors.Dim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "Más bajo o más alto dentro de unos límites (no afecta al combate).",
		LayoutOrder = 2,
	})

	-- La piel la marca la cara (sus caras traen la piel pintada): aquí solo se informa
	local skin = section(page, "Tono de piel", 3)
	local skinLabel = Widgets.text(skin, {
		Size = UDim2.new(1, 0, 0, 22),
		TextSize = 17,
		TextColor3 = Colors.Muted,
		TextXAlignment = Enum.TextXAlignment.Left,
		RichText = true,
		Text = "",
		LayoutOrder = 1,
	})
	local function refreshSkin()
		local tone = CharacterCatalog.Get("Skin", self.Appearance.Skin)
		skinLabel.Text =
			string.format("<b>%s</b> · la marca la cara elegida (pestaña Cara)", tone and tone.Name or "?")
	end
	refreshSkin()
	table.insert(self.Refreshers, function(field)
		if field == "Face" or field == "Skin" then
			refreshSkin()
		end
	end)
end

-- Botones de filtro (Todo / Tensura / ...) en fila. onPick(id) al pulsar uno.
local function filterRow(parent, options, current, onPick)
	local row = create("Frame", {
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundTransparency = 1,
		LayoutOrder = 1,
	}, parent)
	create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, row)
	local buttons = {}
	local function paint(selected)
		for id, button in buttons do
			local on = id == selected
			Widgets.tween(button, {
				BackgroundColor3 = if on then Color3.fromRGB(52, 100, 200) else Color3.fromRGB(16, 28, 62),
				TextColor3 = if on then Color3.new(1, 1, 1) else Colors.Muted,
			})
		end
	end
	for order, option in options do
		local button = create("TextButton", {
			Size = UDim2.fromOffset(100, 32),
			BackgroundColor3 = Color3.fromRGB(16, 28, 62),
			FontFace = Art.Fonts.Bold,
			TextSize = 17,
			TextColor3 = Colors.Muted,
			Text = option.Name,
			AutoButtonColor = false,
			LayoutOrder = order,
		}, row)
		Widgets.corner(button, UDim.new(1, 0))
		create("UIStroke", {
			Color = Colors.GoldDeep,
			Thickness = 1,
			Transparency = 0.4,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}, button)
		Widgets.hover(button, 1.05)
		button.Activated:Connect(function()
			paint(option.Id)
			onPick(option.Id)
		end)
		buttons[option.Id] = button
	end
	paint(current)
	return row
end

-- Casilla de prenda con la imagen del catálogo de Roblox
function CustomizePanel:ClothingTile(parent, field, entry, order)
	local card = self:Tile(parent, field, entry, order)
	if entry.Template and not entry.CatalogId then
		-- plantilla propia: maniquí 3D con la prenda puesta (se tiñe con el color elegido)
		local a = table.clone(self.Appearance)
		a[field] = entry.Id
		local colorField = CharacterCatalog.ClothingColorField[field]
		if colorField and entry.Color then
			a[colorField] = entry.Color
		end
		local viewport = Thumbnails.Viewport(card, Thumbnails.Rig(a, { NoClothes = true }), "Torso", {
			Position = UDim2.fromOffset(6, 4),
			Size = UDim2.new(1, -12, 1, -32),
		})
		viewport.ZIndex = 2
	elseif entry.CatalogId or entry.AssetId or entry.Pieces then
		create("ImageLabel", {
			Position = UDim2.fromOffset(10, 8),
			Size = UDim2.new(1, -20, 1, -38),
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			Image = Thumbnails.CatalogImage(entry),
			ZIndex = 2,
		}, card)
	else
		-- "Sin capa" / "Descalzo"
		Widgets.icon(card, if field == "Shoes" then Art.Images.IconShoes else Art.Images.IconLock, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.42),
			Size = UDim2.fromOffset(40, 40),
			ImageColor3 = Colors.Muted,
			ZIndex = 2,
		})
	end
	return card
end

-- Sección con una lista de prendas (con filtro por grupos si hay más de un grupo) y, debajo,
-- la paleta de su color, que solo aparece si la prenda elegida se puede teñir.
function CustomizePanel:ClothingSection(page, title, field, list, order)
	local holder = section(page, title, order * 10)
	local groups = {}
	local seen = {}
	for _, entry in list do
		if entry.Group and not seen[entry.Group] then
			seen[entry.Group] = true
		end
	end
	for _, group in CharacterCatalog.ClothingGroups do
		if group.Id == "All" or seen[group.Id] then
			table.insert(groups, group)
		end
	end
	local tiles = {}
	local tileGrid = grid(holder, UDim2.fromOffset(128, 138), 11, 2)
	for index, entry in list do
		local card = self:ClothingTile(tileGrid, field, entry, index)
		table.insert(tiles, { Card = card, Group = entry.Group })
	end
	if #groups > 2 then
		filterRow(holder, groups, "All", function(groupId)
			for _, tile in tiles do
				tile.Card.Visible = groupId == "All" or tile.Group == groupId or tile.Group == nil
			end
		end)
	end
	local colorField = CharacterCatalog.ClothingColorField[field]
	if colorField then
		local colors = section(page, "Color · " .. string.lower(title), order * 10 + 1)
		self:Palette(colors, colorField, CharacterCatalog.ClothColors, 1)
		local function refresh()
			local entry = CharacterCatalog.Get(field, self.Appearance[field])
			colors.Visible = entry ~= nil and entry.Tint == true
		end
		refresh()
		table.insert(self.Refreshers, function(changed)
			if changed == field then
				refresh()
			end
		end)
	end
end

function CustomizePanel:BuildClothesPage(page)
	self:ClothingSection(page, "Camiseta interior", "Shirt", CharacterCatalog.Shirts, 1)
	self:ClothingSection(page, "Exterior", "Outer", CharacterCatalog.Outers, 2)
	self:ClothingSection(page, "Capa", "Cape", CharacterCatalog.Capes, 3)
	self:ClothingSection(page, "Pantalón", "Pants", CharacterCatalog.Pants, 4)
end

function CustomizePanel:BuildShoesPage(page)
	self:ClothingSection(page, "Calzado", "Shoes", CharacterCatalog.Shoes, 1)
end

--------------------------------------------------------------------------------
-- Botones inferiores
--------------------------------------------------------------------------------

function CustomizePanel:BuildButtons()
	self.CancelButton = Widgets.secondaryButton(self.Root, "Cancelar", {
		Name = "CancelButton",
		Position = UDim2.fromOffset(0, 922),
		Size = UDim2.fromOffset(212, 84),
	})
	self.ConfirmButton, self.ConfirmLabel = Widgets.primaryButton(self.Root, "Confirmar personaje", {
		Name = "ConfirmButton",
		Position = UDim2.fromOffset(212, 900),
		Size = UDim2.fromOffset(392, 128),
	})
	self.CancelButton.Activated:Connect(function()
		if not self.Busy then
			self.Callbacks.OnCancel()
		end
	end)
	self.ConfirmButton.Activated:Connect(function()
		if not self.Busy then
			self.Callbacks.OnConfirm()
		end
	end)
end

--------------------------------------------------------------------------------
-- Estado
--------------------------------------------------------------------------------

function CustomizePanel:RefreshSelection()
	for _, entry in self.Selectables do
		entry.Button:SetAttribute("Selected", self.Appearance[entry.Field] == entry.Id)
	end
	if self.Sliders.Height then
		self.Sliders.Height(self.Appearance.Height)
	end
end

function CustomizePanel:Choose(field, value)
	if self.Busy or self.Appearance[field] == value then
		return
	end
	self.Appearance[field] = value
	-- Al cambiar de prenda propia se pone su color recomendado (luego se puede cambiar)
	local colorField = CharacterCatalog.ClothingColorField[field]
	local entry = colorField and CharacterCatalog.Get(field, value)
	if entry and entry.Color then
		self.Appearance[colorField] = entry.Color
	end
	-- La cara fija el tono de piel
	if field == "Face" then
		self.Appearance = CharacterCatalog.Sanitize(self.Appearance)
	end
	self:RefreshSelection()
	for _, refresher in self.Refreshers do
		refresher(field)
		if field == "Face" then
			refresher("Skin")
		end
	end
	self.Callbacks.OnChange(field, value, self.Appearance)
end

function CustomizePanel:SetAppearance(appearance)
	self.Appearance = CharacterCatalog.Sanitize(appearance)
	self:RefreshSelection()
	for _, refresher in self.Refreshers do
		for _, field in { "HairColor", "Skin", "Face", "Shirt", "Outer", "Pants", "Shoes" } do
			refresher(field)
		end
	end
end

function CustomizePanel:SetMode(mode)
	self.ConfirmLabel.Text = if mode == "edit" then "Guardar cambios" else "Confirmar personaje"
end

function CustomizePanel:SetBusy(busy)
	self.Busy = busy
	Widgets.setEnabled(self.ConfirmButton, not busy)
end

-- Texto corto con lo elegido (para la barra de abajo)
function CustomizePanel.Summary(appearance)
	local a = CharacterCatalog.Sanitize(appearance)
	return {
		{ Icon = Art.Images.IconHair, Text = CharacterCatalog.Get("Hair", a.Hair).Name },
		{ Icon = Art.Images.IconFace, Text = CharacterCatalog.Get("Face", a.Face).Name },
		{
			Icon = Art.Images.IconBody,
			Text = CharacterCatalog.Get("Build", a.Build).Name
				.. " · "
				.. math.round(BASE_HEIGHT_CM * a.Height)
				.. " cm",
		},
		{
			Icon = Art.Images.IconClothes,
			Text = if a.Outer ~= "None"
				then CharacterCatalog.Get("Outer", a.Outer).Name
				else CharacterCatalog.Get("Shirt", a.Shirt).Name,
		},
		{ Icon = Art.Images.IconShoes, Text = CharacterCatalog.Get("Shoes", a.Shoes).Name },
	}
end

return CustomizePanel
