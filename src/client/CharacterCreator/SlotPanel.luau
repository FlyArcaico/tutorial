-- Panel izquierdo: logo, los 3 slots de personaje (2 y 3 bloqueados por nivel), el botón
-- "Crear nuevo personaje" y un consejo con la mascota slime.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local CharacterCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CharacterCatalog"))
local Art = require(script.Parent.Art)
local Thumbnails = require(script.Parent.Thumbnails)
local Widgets = require(script.Parent.Widgets)

local SlotPanel = {}
SlotPanel.__index = SlotPanel

local Colors = Art.Colors
local create = Widgets.create

local CARD_W, CARD_H = 440, 112

-- callbacks: OnSelect(index), OnCreate()
function SlotPanel.new(parent, callbacks)
	local self = setmetatable({}, SlotPanel)
	self.Callbacks = callbacks
	self.Cards = {}
	self.Summaries = {}
	self.Selected = nil
	self.Mode = "select"

	local root = create("Frame", {
		Name = "SlotPanel",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 28, 0.5, 0),
		Size = UDim2.fromOffset(500, 1040),
		BackgroundTransparency = 1,
	}, parent)
	self.Scale = create("UIScale", {}, root)
	self.Root = root

	-- Logo con un halo suave
	create("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(250, 128),
		Size = UDim2.fromOffset(380, 380),
		BackgroundTransparency = 1,
		Image = Art.Images.SoftGlow,
		ImageColor3 = Color3.fromRGB(80, 190, 255),
		ImageTransparency = 0.55,
	}, root)
	self.Logo = create("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(250, 0),
		Size = UDim2.fromOffset(250, 250),
		BackgroundTransparency = 1,
		Image = Art.Images.Logo,
		ScaleType = Enum.ScaleType.Fit,
	}, root)

	-- Panel de slots
	local panel = Widgets.panel(root, {
		Position = UDim2.fromOffset(0, 286),
		Size = UDim2.fromOffset(500, 560),
	})
	self.Panel = panel
	Widgets.header(panel, "Personajes", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 14),
		Size = UDim2.fromOffset(470, 70),
	})

	local list = create("Frame", {
		Position = UDim2.fromOffset(30, 62),
		Size = UDim2.fromOffset(CARD_W, CARD_H * 3 + 24),
		BackgroundTransparency = 1,
	}, panel)
	create("UIListLayout", { Padding = UDim.new(0, 12), SortOrder = Enum.SortOrder.LayoutOrder }, list)
	self.List = list

	self.CreateButton = Widgets.secondaryButton(panel, "Crear nuevo personaje", {
		Name = "CreateButton",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -22),
		Size = UDim2.fromOffset(440, 104),
	})
	self.CreateButton.Activated:Connect(function()
		if self.CreateButton:GetAttribute("Disabled") then
			return
		end
		callbacks.OnCreate()
	end)

	-- Consejo con la mascota
	local tip = Widgets.panel(root, {
		Position = UDim2.fromOffset(0, 880),
		Size = UDim2.fromOffset(410, 120),
		SliceScale = 0.5,
	})
	Widgets.icon(tip, Art.Images.IconAlert, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 26, 0.5, 0),
		Size = UDim2.fromOffset(40, 40),
	})
	Widgets.text(tip, {
		Position = UDim2.fromOffset(78, 18),
		Size = UDim2.new(1, -100, 1, -36),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextSize = 20,
		RichText = true,
		Text = string.format(
			'<font color="#%s"><b>Consejo:</b></font> más razas llegarán en futuras actualizaciones. ¡Tu aventura empieza como Humano!',
			Colors.Gold:ToHex()
		),
	})
	local slime = create("ImageLabel", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromOffset(392, 1004),
		Size = UDim2.fromOffset(120, 80),
		BackgroundTransparency = 1,
		Image = Art.Images.Slime,
		ScaleType = Enum.ScaleType.Fit,
	}, root)
	self.Mascot = slime

	return self
end

local function cardText(card, props)
	return Widgets.text(card, props)
end

function SlotPanel:BuildCard(summary)
	local card = Widgets.card(self.List, {
		Name = "Slot" .. summary.Index,
		Size = UDim2.fromOffset(CARD_W, CARD_H),
		LayoutOrder = summary.Index,
	})
	local portrait = create("Frame", {
		Position = UDim2.fromOffset(16, 14),
		Size = UDim2.fromOffset(84, 84),
		BackgroundColor3 = Color3.fromRGB(6, 12, 30),
		BackgroundTransparency = 0.2,
	}, card)
	Widgets.corner(portrait, 12)
	create("UIStroke", { Color = Colors.GoldDeep, Thickness = 1.2, Transparency = 0.35 }, portrait)

	local title = cardText(card, {
		Position = UDim2.fromOffset(118, 20),
		Size = UDim2.fromOffset(270, 34),
		FontFace = Art.Fonts.Title,
		TextSize = 26,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "Slot " .. summary.Index,
	})
	local subtitle = cardText(card, {
		Position = UDim2.fromOffset(118, 58),
		Size = UDim2.fromOffset(290, 30),
		TextSize = 21,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Colors.Muted,
		Text = "",
	})
	local arrow = Widgets.icon(card, Art.Images.IconArrow, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -18, 0.5, 0),
		Size = UDim2.fromOffset(28, 28),
		ImageTransparency = 1,
	})

	if summary.Locked then
		title.TextColor3 = Colors.Dim
		subtitle.Text = "Requiere nivel " .. summary.RequiredLevel
		subtitle.TextColor3 = Colors.Dim
		Widgets.icon(portrait, Art.Images.IconLock, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(42, 42),
			ImageColor3 = Color3.fromRGB(150, 165, 200),
		})
		card.ImageTransparency = 0.25
	elseif summary.Created then
		local race = Config.Races[summary.Race]
		title.Text = summary.Name or ("Slot " .. summary.Index)
		Widgets.goldText(title)
		subtitle.RichText = true
		subtitle.Text = string.format(
			"Slot %d · %s · Nv. %d",
			summary.Index,
			CharacterCatalog.RaceName(summary.Race, race and race.Name or "?"),
			summary.Level
		)
		local rig = Thumbnails.Rig(summary.Appearance)
		if rig then
			Thumbnails.Viewport(portrait, rig, "Head", { Size = UDim2.fromScale(1, 1) })
		end
	else
		Widgets.goldText(title)
		subtitle.Text = "Vacío · Crea tu personaje"
		subtitle.TextColor3 = Colors.Aqua
		cardText(portrait, {
			Size = UDim2.fromScale(1, 1),
			FontFace = Art.Fonts.Title,
			TextSize = 46,
			TextColor3 = Colors.Aqua,
			Text = "+",
		})
	end

	card.Activated:Connect(function()
		self.Callbacks.OnSelect(summary.Index)
	end)
	self.Cards[summary.Index] = { Card = card, Arrow = arrow, Summary = summary }
end

function SlotPanel:SetSlots(summaries)
	for _, child in self.List:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
	table.clear(self.Cards)
	self.Summaries = summaries
	for _, summary in summaries do
		self:BuildCard(summary)
	end
	self:SetSelected(self.Selected)
end

function SlotPanel:SetSelected(index)
	self.Selected = index
	for i, entry in self.Cards do
		local on = i == index
		Widgets.setSelected(entry.Card, on)
		Widgets.tween(entry.Arrow, { ImageTransparency = if on then 0 else 1 })
	end
	self:Refresh()
end

-- "select" = eligiendo slot · "create"/"edit" = creador abierto (el panel se atenúa)
function SlotPanel:SetMode(mode)
	self.Mode = mode
	self:Refresh()
end

function SlotPanel:Refresh()
	local summary = self.Selected and self.Summaries[self.Selected]
	local canCreate = self.Mode == "select" and summary ~= nil and not summary.Locked and not summary.Created
	Widgets.setEnabled(self.CreateButton, canCreate)
	Widgets.tween(self.Panel, { ImageTransparency = if self.Mode == "select" then 0.02 else 0.15 })
end

-- Sacudida corta (al tocar un slot bloqueado)
function SlotPanel:Shake(index)
	local entry = self.Cards[index]
	if not entry then
		return
	end
	local card = entry.Card
	task.spawn(function()
		-- (las tarjetas las coloca un UIListLayout, así que se agitan girando un poco)
		for _, angle in { -2.5, 2.5, -2, 2, -1, 0 } do
			card.Rotation = angle
			task.wait(0.04)
		end
	end)
end

return SlotPanel
