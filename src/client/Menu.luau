-- Menú al entrar: selección de personaje y creador de personajes de Slime Ascension.
--   · Izquierda: 3 slots (el 2 y el 3 se desbloquean por nivel), crear personaje, consejo.
--   · Centro: el personaje en 3D sobre una plataforma mágica (se gira y se acerca).
--   · Derecha: datos del personaje (Entrar al mundo / Personalizar) o el creador con
--     pestañas Pelo, Cara, Cuerpo, Ropa y Calzado.
-- Las piezas están en client/CharacterCreator/. El servidor valida y guarda todo
-- (server/PlayerData.luau: CreateCharacter, SaveAppearance, Play).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CharacterCatalog = require(Shared:WaitForChild("CharacterCatalog"))
local Config = require(Shared:WaitForChild("Config"))

local Creator = script.Parent:WaitForChild("CharacterCreator")
local Art = require(Creator:WaitForChild("Art"))
local CustomizePanel = require(Creator:WaitForChild("CustomizePanel"))
local Preview = require(Creator:WaitForChild("Preview"))
local SlotPanel = require(Creator:WaitForChild("SlotPanel"))
local Stage = require(Creator:WaitForChild("Stage"))
local Widgets = require(Creator:WaitForChild("Widgets"))

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local getMenuRemote = remotes:WaitForChild("GetMenu")
local selectSlotRemote = remotes:WaitForChild("SelectSlot")
local createCharacterRemote = remotes:WaitForChild("CreateCharacter")
local saveAppearanceRemote = remotes:WaitForChild("SaveAppearance")
local playRemote = remotes:WaitForChild("Play")

local player = Players.LocalPlayer
local Colors = Art.Colors
local create = Widgets.create

local Menu = {}

local onPlay = nil -- se llama al entrar al mundo
-- Ganchos opcionales (los pone client/init.client.luau, ver Menu.Init):
--   BeforeCreate(summary, prepare): Parte A de la cinemática antes del creador
--   OnReady(): el menú ya decidió adónde ir (se quita el telón del arranque)
local hooks = {}
local summaries = {} -- [index] = resumen del slot (viene del servidor)
local selected = nil -- slot elegido
local mode = "select" -- "select" | "create" | "edit"
local draft = nil -- aspecto que se está editando
local busy = false

--------------------------------------------------------------------------------
-- Base
--------------------------------------------------------------------------------

local gui = create("ScreenGui", {
	Name = "Menu",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 10,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Enabled = false,
}, player:WaitForChild("PlayerGui"))

-- Viñeta suave para dar profundidad y que los paneles se lean bien
create("ImageLabel", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Image = Art.Images.Vignette,
	ImageColor3 = Color3.fromRGB(4, 10, 30),
	ImageTransparency = 0.25,
	ScaleType = Enum.ScaleType.Stretch,
}, gui)
-- degradado oscuro abajo (barra inferior)
local shade = create("Frame", {
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.fromScale(0, 1),
	Size = UDim2.fromScale(1, 0.32),
	BackgroundColor3 = Color3.fromRGB(4, 8, 24),
	BorderSizePixel = 0,
}, gui)
create("UIGradient", {
	Transparency = NumberSequence.new(1, 0.35),
	Rotation = 90,
}, shade)

local slotPanel -- se crean más abajo (necesitan las funciones de acción)
local customizePanel
local scales = {}

--------------------------------------------------------------------------------
-- Mensajes
--------------------------------------------------------------------------------

local toastLabel = Widgets.text(gui, {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 34),
	Size = UDim2.fromOffset(760, 44),
	FontFace = Art.Fonts.Bold,
	TextSize = 22,
	TextColor3 = Colors.Red,
	TextTransparency = 1,
	TextStrokeTransparency = 1,
	ZIndex = 20,
	Text = "",
})
local toastStroke =
	create("UIStroke", { Color = Color3.fromRGB(10, 4, 10), Thickness = 2, Transparency = 1 }, toastLabel)
local toastToken = 0
local function toast(text, color)
	toastToken += 1
	local token = toastToken
	toastLabel.Text = text
	toastLabel.TextColor3 = color or Colors.Red
	toastLabel.TextTransparency = 0
	toastStroke.Transparency = 0.2
	task.delay(2.8, function()
		if token == toastToken then
			Widgets.tween(toastLabel, { TextTransparency = 1 }, TweenInfo.new(0.5))
			Widgets.tween(toastStroke, { Transparency = 1 }, TweenInfo.new(0.5))
		end
	end)
end

local banner = Widgets.text(gui, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.2),
	Size = UDim2.fromOffset(900, 70),
	FontFace = Art.Fonts.Title,
	TextSize = 52,
	TextTransparency = 1,
	ZIndex = 20,
	Text = "",
})
Widgets.goldText(banner)
local bannerStroke = banner:FindFirstChildOfClass("UIStroke")
local function showBanner(text)
	banner.Text = text
	banner.TextTransparency = 0
	bannerStroke.Transparency = 0.25
	banner.Size = UDim2.fromOffset(900, 40)
	Widgets.tween(banner, { Size = UDim2.fromOffset(900, 70) }, TweenInfo.new(0.4, Enum.EasingStyle.Back))
	task.delay(2.2, function()
		Widgets.tween(banner, { TextTransparency = 1 }, TweenInfo.new(0.6))
		Widgets.tween(bannerStroke, { Transparency = 1 }, TweenInfo.new(0.6))
	end)
end

local loadingLabel = Widgets.text(gui, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.45),
	Size = UDim2.fromOffset(600, 40),
	FontFace = Art.Fonts.Fantasy,
	TextSize = 26,
	TextColor3 = Colors.Muted,
	Text = "Preparando tu aventura...",
	Visible = false,
})

--------------------------------------------------------------------------------
-- Centro abajo: nombre, raza/nivel, resumen de lo elegido y controles de giro
--------------------------------------------------------------------------------

local center = create("Frame", {
	Name = "Center",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -12),
	Size = UDim2.fromOffset(720, 250),
	BackgroundTransparency = 1,
}, gui)
table.insert(scales, create("UIScale", {}, center))

local namePlate = create("ImageLabel", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromOffset(360, 0),
	Size = UDim2.fromOffset(560, 82),
	BackgroundTransparency = 1,
	Image = Art.Images.HeaderPlate,
	ScaleType = Enum.ScaleType.Fit,
}, center)
local nameLabel = Widgets.text(namePlate, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.52),
	Size = UDim2.fromScale(0.58, 0.56),
	FontFace = Art.Fonts.Title,
	TextScaled = true,
	Text = "",
})
create("UITextSizeConstraint", { MaxTextSize = 30 }, nameLabel)
Widgets.goldText(nameLabel)
local nameBox = create("TextBox", {
	Name = "NameBox",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.52),
	Size = UDim2.fromScale(0.58, 0.5),
	BackgroundTransparency = 1,
	FontFace = Art.Fonts.Title,
	TextSize = 26,
	TextColor3 = Colors.Gold,
	PlaceholderText = "Escribe el nombre...",
	PlaceholderColor3 = Color3.fromRGB(150, 160, 190),
	ClearTextOnFocus = false,
	Text = "",
	Visible = false,
}, namePlate)
local nameHint = Widgets.icon(namePlate, Art.Images.IconCheck, {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0.8, 0, 0.52, 0),
	Size = UDim2.fromOffset(20, 20),
	ImageColor3 = Colors.Green,
	ImageTransparency = 1,
})
nameBox:GetPropertyChangedSignal("Text"):Connect(function()
	local text = nameBox.Text
	if utf8.len(text) and utf8.len(text) > CharacterCatalog.Name.Max then
		local cut = utf8.offset(text, CharacterCatalog.Name.Max + 1)
		nameBox.Text = string.sub(text, 1, cut - 1)
		return
	end
	nameHint.ImageTransparency = if CharacterCatalog.CheckName(text) then 0 else 1
end)

local subLabel = Widgets.text(center, {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromOffset(360, 80),
	Size = UDim2.fromOffset(600, 26),
	TextSize = 21,
	TextColor3 = Colors.Muted,
	RichText = true,
	Text = "",
})

-- Resumen de lo elegido (iconos + nombre de cada opción)
local summaryRow = create("Frame", {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromOffset(360, 112),
	Size = UDim2.fromOffset(720, 30),
	BackgroundTransparency = 1,
	Visible = false,
}, center)
create("UIListLayout", {
	FillDirection = Enum.FillDirection.Horizontal,
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	VerticalAlignment = Enum.VerticalAlignment.Center,
	Padding = UDim.new(0, 14),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, summaryRow)
local summaryItems = {}
for index = 1, 5 do
	local item = create("Frame", {
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		LayoutOrder = index,
	}, summaryRow)
	create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 5),
	}, item)
	local icon = Widgets.icon(item, "", { Size = UDim2.fromOffset(18, 18), LayoutOrder = 1 })
	local text = Widgets.text(item, {
		Size = UDim2.fromOffset(0, 24),
		AutomaticSize = Enum.AutomaticSize.X,
		TextSize = 18,
		TextColor3 = Colors.Text,
		TextWrapped = false,
		LayoutOrder = 2,
	})
	summaryItems[index] = { Icon = icon, Text = text }
end

local function updateSummary()
	if not draft then
		return
	end
	for index, entry in CustomizePanel.Summary(draft) do
		summaryItems[index].Icon.Image = entry.Icon
		summaryItems[index].Text.Text = entry.Text
	end
end

-- Barra de giro: ◄  [ratón] Arrastra para girar · Rueda para acercar  ►   (+) (−)
local rotateBar = Widgets.panel(center, {
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromOffset(330, 160),
	Size = UDim2.fromOffset(520, 78),
	SliceScale = 0.42,
})
local function arrowButton(x, flip)
	local button = create("ImageButton", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(x, 0, 0.5, 0),
		Size = UDim2.fromOffset(34, 34),
		BackgroundTransparency = 1,
		Image = Art.Images.IconArrow,
		ImageColor3 = Colors.Gold,
		Rotation = if flip then 180 else 0,
	}, rotateBar)
	Widgets.hover(button, 1.15)
	return button
end
local leftArrow = arrowButton(0.09, true)
local rightArrow = arrowButton(0.91, false)
Widgets.icon(rotateBar, Art.Images.IconMouse, {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0.18, 0, 0.5, 0),
	Size = UDim2.fromOffset(26, 26),
	ImageColor3 = Colors.Text,
})
Widgets.text(rotateBar, {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0.25, 0, 0.5, 0),
	Size = UDim2.new(0.58, 0, 0, 40),
	TextSize = 20,
	TextXAlignment = Enum.TextXAlignment.Left,
	RichText = true,
	Text = string.format(
		'<b>Girar personaje</b>\n<font color="#%s" size="16">Arrastra · Rueda del ratón para acercar</font>',
		Colors.Muted:ToHex()
	),
})
leftArrow.Activated:Connect(function()
	Preview.Rotate(-math.pi / 4)
end)
rightArrow.Activated:Connect(function()
	Preview.Rotate(math.pi / 4)
end)
local function zoomButton(y, text, delta)
	local button = create("TextButton", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 610, 0, y),
		Size = UDim2.fromOffset(38, 38),
		BackgroundColor3 = Color3.fromRGB(16, 28, 62),
		FontFace = Art.Fonts.Bold,
		TextSize = 22,
		TextColor3 = Colors.Gold,
		Text = text,
		AutoButtonColor = false,
	}, center)
	Widgets.corner(button, UDim.new(1, 0))
	create("UIStroke", {
		Color = Colors.GoldDeep,
		Thickness = 1.2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, button)
	Widgets.hover(button, 1.12)
	button.Activated:Connect(function()
		Preview.SetZoom(Preview.GetZoom() + delta)
	end)
end
zoomButton(178, "+", 0.34)
zoomButton(222, "−", -0.34)

--------------------------------------------------------------------------------
-- Derecha (modo "select"): datos del personaje del slot elegido
--------------------------------------------------------------------------------

local info = create("Frame", {
	Name = "CharacterInfo",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -28, 0.5, 0),
	Size = UDim2.fromOffset(600, 1040),
	BackgroundTransparency = 1,
}, gui)
table.insert(scales, create("UIScale", {}, info))

local infoPanel = Widgets.panel(info, {
	Position = UDim2.fromOffset(0, 226),
	Size = UDim2.fromOffset(600, 560),
})
local _, infoHeader = Widgets.header(infoPanel, "Tu personaje", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0, 12),
	Size = UDim2.fromOffset(520, 72),
})
local infoBody = create("Frame", {
	Position = UDim2.fromOffset(40, 70),
	Size = UDim2.new(1, -80, 1, -100),
	BackgroundTransparency = 1,
}, infoPanel)
create("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, infoBody)
local function infoText(order, props)
	local settings = {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		RichText = true,
		LayoutOrder = order,
		Text = "",
	}
	for key, value in props do
		settings[key] = value
	end
	return Widgets.text(infoBody, settings)
end
local infoName = infoText(1, { FontFace = Art.Fonts.Title, TextSize = 34 })
Widgets.goldText(infoName)
local infoRace = infoText(2, { TextSize = 22 })
Widgets.divider(infoBody, { LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 14) })
local infoStats = infoText(4, { TextSize = 22 })
local infoDescription = infoText(5, { TextSize = 20, TextColor3 = Colors.Muted })

local playButton = Widgets.primaryButton(info, "Entrar al mundo", {
	Name = "PlayButton",
	Position = UDim2.fromOffset(212, 900),
	Size = UDim2.fromOffset(392, 128),
})
local customizeButton = Widgets.secondaryButton(info, "Personalizar", {
	Name = "CustomizeButton",
	Position = UDim2.fromOffset(0, 922),
	Size = UDim2.fromOffset(212, 84),
})

--------------------------------------------------------------------------------
-- Cambiar de modo
--------------------------------------------------------------------------------

local function slideIn(frame)
	frame.Visible = true
	frame.Position = UDim2.new(1, 40, 0.5, 0)
	Widgets.tween(frame, { Position = UDim2.new(1, -28, 0.5, 0) }, TweenInfo.new(0.35, Enum.EasingStyle.Quint))
end

local function showInfo(summary)
	local race = Config.Races[summary.Race] or Config.Races.Human
	local rarity = Config.Rarities[race.Rarity]
	if summary.Created then
		infoHeader.Text = "Tu personaje"
		infoName.Text = summary.Name or ("Personaje " .. summary.Index)
		infoRace.Text = string.format(
			'%s  <font color="#%s">◆ %s</font>',
			CharacterCatalog.RaceName(summary.Race, race.Name),
			rarity.Color:ToHex(),
			rarity.Name
		)
		infoStats.Text = string.format(
			'Nivel <b>%d</b>     <font color="#%s">Oro <b>%d</b></font>',
			summary.Level,
			Colors.Gold:ToHex(),
			summary.Gold or 0
		)
		infoDescription.Text = race.Description
		playButton.Visible = true
		customizeButton.Visible = true
		Widgets.setEnabled(customizeButton, not race.CanAbsorb) -- el Slime no usa el aspecto humano
	else
		infoHeader.Text = "Slot vacío"
		infoName.Text = "Slot " .. summary.Index
		infoRace.Text =
			string.format('<font color="#%s">Aún no hay ningún personaje aquí</font>', Colors.Aqua:ToHex())
		infoStats.Text = ""
		infoDescription.Text =
			"Crea tu personaje: elige su peinado, su cara, su cuerpo, su ropa y su calzado. Por ahora todas las aventuras empiezan como Humano."
		playButton.Visible = true
		customizeButton.Visible = false
	end
end

local function setPlayButtonText(text)
	local label = playButton:FindFirstChildOfClass("TextLabel")
	if label then
		label.Text = text
	end
end

local function setMode(newMode)
	mode = newMode
	local creating = newMode ~= "select"
	slotPanel:SetMode(newMode)
	customizePanel:SetMode(newMode)
	if creating then
		info.Visible = false
		slideIn(customizePanel.Root)
	else
		customizePanel.Root.Visible = false
		slideIn(info)
	end
	summaryRow.Visible = creating
	nameBox.Visible = newMode == "create"
	nameLabel.Visible = newMode ~= "create"
	nameHint.Visible = newMode == "create"
end

local function showSelected()
	local summary = selected and summaries[selected]
	if not summary then
		return
	end
	local race = Config.Races[summary.Race] or Config.Races.Human
	if summary.Created then
		nameLabel.Text = summary.Name or ("Slot " .. summary.Index)
		subLabel.Text =
			string.format("%s · Nivel %d", CharacterCatalog.RaceName(summary.Race, race.Name), summary.Level)
		Preview.Show(summary.Appearance)
		Preview.SetSilhouette(false)
		setPlayButtonText("Entrar al mundo")
	else
		nameLabel.Text = "Slot " .. summary.Index .. " · vacío"
		subLabel.Text = string.format('<font color="#%s">Pulsa «Crear nuevo personaje»</font>', Colors.Aqua:ToHex())
		Preview.Show(CharacterCatalog.Default)
		Preview.SetSilhouette(true)
		setPlayButtonText("Crear personaje")
	end
	showInfo(summary)
end

--------------------------------------------------------------------------------
-- Acciones
--------------------------------------------------------------------------------

local function selectSlot(index)
	local summary = summaries[index]
	if busy or mode ~= "select" or not summary then
		return
	end
	if summary.Locked then
		slotPanel:Shake(index)
		toast("Slot " .. index .. " bloqueado: requiere nivel " .. summary.RequiredLevel)
		return
	end
	busy = true
	local ok, result = pcall(selectSlotRemote.InvokeServer, selectSlotRemote, index)
	busy = false
	if not ok or not result or not result.Ok then
		toast(if ok and result then result.Message else "No se pudo abrir el slot")
		return
	end
	summaries[index] = result.Slot
	selected = index
	slotPanel:SetSelected(index)
	showSelected()
end

local function openCreator(summary, editMode)
	draft = CharacterCatalog.Sanitize(if editMode then summary.Appearance else CharacterCatalog.Default)
	customizePanel:SetAppearance(draft)
	customizePanel:SelectTab("Hair")
	customizePanel:SetBusy(false)
	Preview.SetSilhouette(false)
	Preview.Show(draft)
	nameBox.Text = ""
	nameLabel.Text = summary.Name or ""
	subLabel.Text = "Humano · Nivel " .. summary.Level
	updateSummary()
	setMode(if editMode then "edit" else "create")
	if not editMode then
		task.delay(0.4, function()
			if mode == "create" then
				nameBox:CaptureFocus()
			end
		end)
	end
end

local function startCreator(editMode)
	local summary = selected and summaries[selected]
	if busy or not summary or summary.Locked then
		return
	end
	if editMode and not summary.Created then
		return
	end
	if not editMode and summary.Created then
		return
	end
	-- Vida nueva: primero la Parte A de la cinemática (client/Intro). El menú se esconde y el
	-- creador se prepara DEBAJO de su pantalla oscura, justo antes de devolver la imagen.
	if not editMode and summary.Rebirth and hooks.BeforeCreate then
		busy = true
		gui.Enabled = false
		local opened = false
		local function prepare()
			if opened then
				return
			end
			opened = true
			gui.Enabled = true
			openCreator(summary, false)
		end
		local ok, problem = pcall(hooks.BeforeCreate, summary, prepare)
		if not ok then
			warn("[Menú] Error en la cinemática antes del creador:", problem)
		end
		prepare() -- (por si la cinemática falló antes de prepararlo: nunca se queda escondido)
		busy = false
		return
	end
	openCreator(summary, editMode)
end

local function cancelCreator()
	draft = nil
	setMode("select")
	Preview.SetZoom(0)
	showSelected()
end

local function confirmCreator()
	local summary = selected and summaries[selected]
	if busy or not summary or not draft then
		return
	end
	if mode == "create" then
		local name, problem = CharacterCatalog.CheckName(nameBox.Text)
		if not name then
			toast(problem)
			nameBox:CaptureFocus()
			return
		end
		busy = true
		customizePanel:SetBusy(true)
		local ok, result =
			pcall(createCharacterRemote.InvokeServer, createCharacterRemote, selected, "Human", draft, name)
		busy = false
		customizePanel:SetBusy(false)
		if not ok or not result or not result.Ok then
			toast(if ok and result then result.Message else "No se pudo crear el personaje")
			return
		end
		summaries[selected] = result.Slot
		showBanner("¡" .. result.Slot.Name .. " ha nacido!")
	else
		busy = true
		customizePanel:SetBusy(true)
		local ok, result = pcall(saveAppearanceRemote.InvokeServer, saveAppearanceRemote, selected, draft)
		busy = false
		customizePanel:SetBusy(false)
		if not ok or not result or not result.Ok then
			toast(if ok and result then result.Message else "No se pudieron guardar los cambios")
			return
		end
		summaries[selected] = result.Slot
		toast("Cambios guardados", Colors.Green)
	end
	draft = nil
	slotPanel:SetSlots(summaries)
	setMode("select")
	Preview.SetZoom(0)
	showSelected()
end

local function play()
	local summary = selected and summaries[selected]
	if busy or not summary then
		return
	end
	if not summary.Created then
		startCreator(false)
		return
	end
	busy = true
	local ok, result = pcall(playRemote.InvokeServer, playRemote)
	busy = false
	if ok and result and result.Ok then
		Menu.Close()
		if onPlay then
			onPlay(result) -- (result.Awakening: personaje recién creado -> Parte B de la cinemática)
		end
	else
		toast(if ok and result then result.Message else "Error al entrar")
	end
end

playButton.Activated:Connect(play)
customizeButton.Activated:Connect(function()
	if not customizeButton:GetAttribute("Disabled") then
		startCreator(true)
	end
end)

slotPanel = SlotPanel.new(gui, {
	OnSelect = selectSlot,
	OnCreate = function()
		startCreator(false)
	end,
})
table.insert(scales, slotPanel.Scale)

customizePanel = CustomizePanel.new(gui, {
	OnChange = function(field, _, appearance)
		draft = table.clone(appearance)
		Preview.Show(draft)
		updateSummary()
		if field == "Shoes" or field == "ShoesColor" then
			Preview.FocusFeet()
		end
	end,
	OnConfirm = confirmCreator,
	OnCancel = cancelCreator,
	OnTab = function(tabId)
		if mode == "select" then
			return -- (al construir el panel o volver al menú no se mueve la cámara)
		end
		if tabId == "Hair" or tabId == "Face" then
			Preview.SetZoom(0.7)
		elseif tabId == "Shoes" then
			Preview.FocusFeet()
		else
			Preview.SetZoom(0)
		end
	end,
	OnLockedRace = function(raceName)
		toast(raceName .. ": raza bloqueada. ¡Llegará en una futura actualización!", Colors.Gold)
	end,
})
customizePanel.Root.Visible = false
table.insert(scales, customizePanel.Scale)

-- Misma escala para todos los grupos (diseño a 1920x1080)
local function updateScales()
	local size = Workspace.CurrentCamera.ViewportSize
	local scale = math.clamp(math.min(size.Y / 1080, size.X / 1920), 0.4, 1.6)
	for _, uiScale in scales do
		uiScale.Scale = scale
	end
end
Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScales)
updateScales()

--------------------------------------------------------------------------------
-- Cada fotograma: escenario, personaje y cámara
--------------------------------------------------------------------------------

RunService.RenderStepped:Connect(function(dt)
	if not gui.Enabled then
		return
	end
	Stage.Update(os.clock())
	Preview.Update(dt)
	local ready = Preview.IsReady()
	loadingLabel.Visible = not ready
	if ready then
		customizePanel:EnsurePage()
	end
end)

--------------------------------------------------------------------------------
-- Cargar los slots
--------------------------------------------------------------------------------

local function loadSlots()
	selected = nil
	local ok, data = pcall(getMenuRemote.InvokeServer, getMenuRemote)
	if not ok or not data then
		toast("No se pudieron cargar tus datos. Vuelve a entrar.")
		if hooks.OnReady then
			hooks.OnReady() -- (que el telón no tape el aviso)
		end
		return
	end
	summaries = {}
	for _, summary in data.Slots do
		summaries[summary.Index] = summary
	end
	-- Esperar a los cuerpos y pelos del creador (para retratos y vista previa)
	local deadline = os.clock() + 15
	while not Preview.IsReady() and os.clock() < deadline do
		task.wait(0.1)
	end
	slotPanel:SetSlots(summaries)
	-- Elegir el primer slot disponible
	for index = 1, #summaries do
		if summaries[index] and not summaries[index].Locked then
			selectSlot(index)
			break
		end
	end
	-- Jugador sin ningún personaje: directo al creador, sin pasar por la selección de slots
	-- (si a ese slot le toca, antes se ve la Parte A de la cinemática)
	local hasCharacter = false
	for _, summary in summaries do
		if summary.Created then
			hasCharacter = true
		end
	end
	local chosen = selected and summaries[selected]
	if not hasCharacter and chosen and not chosen.Created then
		startCreator(false)
	end
	if hooks.OnReady then
		hooks.OnReady()
	end
end

--------------------------------------------------------------------------------
-- API (la usa client/init.client.luau)
--------------------------------------------------------------------------------

-- onPlayCallback(result): al entrar al mundo. menuHooks (opcional): ver "hooks" arriba.
function Menu.Init(onPlayCallback, menuHooks)
	onPlay = onPlayCallback
	hooks = menuHooks or {}
end

-- true mientras el menú está abierto (también durante la Parte A, con su interfaz escondida)
local isOpen = false
function Menu.IsOpen()
	return isOpen
end

function Menu.Open()
	isOpen = true
	gui.Enabled = true
	mode = "select"
	draft = nil
	customizePanel.Root.Visible = false
	info.Visible = true
	slotPanel:SetMode("select")
	summaryRow.Visible = false
	nameBox.Visible = false
	nameLabel.Visible = true
	Stage.Enter()
	Preview.Enabled = true
	Preview.SetZoom(0)
	Workspace.CurrentCamera.CameraType = Enum.CameraType.Scriptable
	task.spawn(loadSlots)
end

function Menu.Close()
	isOpen = false
	gui.Enabled = false
	Preview.Enabled = false
	Preview.Destroy()
	Stage.Exit()
	local camera = Workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Custom
	camera.FieldOfView = 70
	-- Si el personaje llegó mientras el menú seguía abierto (antes que la respuesta de "Play"),
	-- la cámara no lo siguió entonces (client/init.client.luau): se le asigna ahora
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
end

return Menu
