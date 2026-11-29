-- Piezas de interfaz reutilizables del menú de personajes (paneles, cabeceras, botones,
-- tarjetas, pestañas, muestras de color y deslizadores) con animaciones al pasar el ratón.
-- Todo se diseña a 1920x1080 y se escala con UIScale (ver Widgets.AutoScale).
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Art = require(script.Parent.Art)

local Widgets = {}
local Colors = Art.Colors
local Images = Art.Images

local FAST = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local SLICE = Rect.new(64, 64, 192, 192)

function Widgets.create(className, props, parent)
	local instance = Instance.new(className)
	for key, value in props do
		instance[key] = value
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end
local create = Widgets.create

function Widgets.tween(instance, props, info)
	local tween = TweenService:Create(instance, info or FAST, props)
	tween:Play()
	return tween
end

function Widgets.corner(parent, radius)
	return create(
		"UICorner",
		{ CornerRadius = if typeof(radius) == "UDim" then radius else UDim.new(0, radius) },
		parent
	)
end

function Widgets.text(parent, props)
	local settings = {
		BackgroundTransparency = 1,
		FontFace = Art.Fonts.Body,
		TextSize = 21,
		TextColor3 = Colors.Text,
		TextWrapped = true,
	}
	for key, value in props do
		settings[key] = value
	end
	return create("TextLabel", settings, parent)
end

-- Texto dorado con degradado (títulos)
function Widgets.goldText(label)
	create("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 244, 200)),
			ColorSequenceKeypoint.new(0.55, Color3.fromRGB(255, 214, 120)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(214, 150, 60)),
		}),
		Rotation = 90,
	}, label)
	create("UIStroke", { Color = Color3.fromRGB(30, 16, 6), Thickness = 1.6, Transparency = 0.25 }, label)
	return label
end

-- Escala la interfaz según la pantalla (diseño a 1920x1080, sin estirarla)
function Widgets.AutoScale(uiScale, designWidth, designHeight)
	local camera = Workspace.CurrentCamera
	local function update()
		local size = camera.ViewportSize
		local scale = math.min(size.Y / designHeight, size.X / designWidth)
		uiScale.Scale = math.clamp(scale, 0.45, 1.6)
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	update()
	return update
end

--------------------------------------------------------------------------------
-- Paneles y cabeceras
--------------------------------------------------------------------------------

-- Panel de cristal con borde de oro y gemas en las esquinas (9-slice)
function Widgets.panel(parent, props)
	local settings = {
		BackgroundTransparency = 1,
		Image = Images.PanelFrame,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = SLICE,
		SliceScale = 0.7,
		ImageTransparency = 0.02,
	}
	for key, value in props do
		settings[key] = value
	end
	return create("ImageLabel", settings, parent)
end

-- Placa de título con filigranas (el texto es dorado)
function Widgets.header(parent, text, props)
	local settings = {
		BackgroundTransparency = 1,
		Image = Images.HeaderPlate,
		ScaleType = Enum.ScaleType.Fit,
		Size = UDim2.fromOffset(520, 76),
	}
	for key, value in props or {} do
		settings[key] = value
	end
	local plate = create("ImageLabel", settings, parent)
	local label = Widgets.text(plate, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = UDim2.fromScale(0.56, 0.5),
		FontFace = Art.Fonts.Title,
		TextScaled = true,
		TextColor3 = Color3.new(1, 1, 1),
		Text = text,
	})
	create("UITextSizeConstraint", { MaxTextSize = 26 }, label)
	Widgets.goldText(label)
	return plate, label
end

-- Línea dorada con rombo en el centro
function Widgets.divider(parent, props)
	local settings = {
		BackgroundTransparency = 1,
		Image = Images.Divider,
		ScaleType = Enum.ScaleType.Stretch,
		Size = UDim2.new(1, 0, 0, 16),
	}
	for key, value in props or {} do
		settings[key] = value
	end
	return create("ImageLabel", settings, parent)
end

--------------------------------------------------------------------------------
-- Interacción: crecer al pasar el ratón, encogerse al pulsar
--------------------------------------------------------------------------------

function Widgets.hover(button, grow, onHover)
	local scale = button:FindFirstChildOfClass("UIScale") or create("UIScale", {}, button)
	local hovering = false
	local function refresh(pressed)
		local target = if pressed then 0.97 elseif hovering then (grow or 1.04) else 1
		Widgets.tween(scale, { Scale = target })
	end
	button.MouseEnter:Connect(function()
		hovering = true
		refresh(false)
		if onHover then
			onHover(true)
		end
	end)
	button.MouseLeave:Connect(function()
		hovering = false
		refresh(false)
		if onHover then
			onHover(false)
		end
	end)
	button.MouseButton1Down:Connect(function()
		refresh(true)
	end)
	button.MouseButton1Up:Connect(function()
		refresh(false)
	end)
	return scale
end

--------------------------------------------------------------------------------
-- Botones
--------------------------------------------------------------------------------

local function plateButton(parent, image, text, props, textSize)
	local settings = {
		BackgroundTransparency = 1,
		Image = image,
		ScaleType = Enum.ScaleType.Fit,
		AutoButtonColor = false,
	}
	for key, value in props or {} do
		settings[key] = value
	end
	local button = create("ImageButton", settings, parent)
	local label = Widgets.text(button, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.62, 0.42),
		FontFace = Art.Fonts.Title,
		TextScaled = true,
		Text = text,
	})
	create("UITextSizeConstraint", { MaxTextSize = textSize }, label)
	create("UIStroke", { Color = Color3.fromRGB(6, 14, 40), Thickness = 1.5, Transparency = 0.2 }, label)
	Widgets.hover(button, 1.04, function(on)
		if button:GetAttribute("Disabled") then
			return
		end
		Widgets.tween(
			button,
			{ ImageColor3 = if on then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(225, 232, 245) }
		)
	end)
	button.ImageColor3 = Color3.fromRGB(225, 232, 245)
	return button, label
end

-- Botón grande dorado/azul (Confirmar, Entrar al mundo)
function Widgets.primaryButton(parent, text, props)
	local button, label = plateButton(parent, Images.ButtonPrimary, text, props, 30)
	label.TextColor3 = Color3.new(1, 1, 1)
	Widgets.goldText(label)
	return button, label
end

-- Botón secundario oscuro (Atrás, Cancelar, Personalizar)
function Widgets.secondaryButton(parent, text, props)
	local button, label = plateButton(parent, Images.ButtonSecondary, text, props, 22)
	label.TextColor3 = Colors.Text
	return button, label
end

function Widgets.setEnabled(button, enabled)
	button:SetAttribute("Disabled", not enabled)
	button.Active = enabled
	Widgets.tween(button, {
		ImageColor3 = if enabled then Color3.fromRGB(225, 232, 245) else Color3.fromRGB(110, 115, 130),
		ImageTransparency = if enabled then 0 else 0.25,
	})
end

--------------------------------------------------------------------------------
-- Tarjetas (slots y opciones)
--------------------------------------------------------------------------------

function Widgets.card(parent, props)
	local settings = {
		BackgroundTransparency = 1,
		Image = Images.CardNormal,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = SLICE,
		SliceScale = 0.45,
		AutoButtonColor = false,
	}
	for key, value in props do
		settings[key] = value
	end
	local card = create("ImageButton", settings, parent)
	card:SetAttribute("Selected", false)
	local function refresh(hovering)
		local selected = card:GetAttribute("Selected")
		card.Image = if selected then Images.CardSelected else Images.CardNormal
		Widgets.tween(card, {
			ImageColor3 = if selected or hovering then Color3.new(1, 1, 1) else Color3.fromRGB(215, 222, 238),
		})
	end
	card:GetAttributeChangedSignal("Selected"):Connect(function()
		refresh(false)
	end)
	Widgets.hover(card, 1.03, refresh)
	refresh(false)
	return card
end

function Widgets.setSelected(card, selected)
	card:SetAttribute("Selected", selected == true)
end

--------------------------------------------------------------------------------
-- Muestra de color (círculo) con anillo dorado al elegirla
--------------------------------------------------------------------------------

function Widgets.swatch(parent, color, size, order)
	local holder = create("TextButton", {
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = order or 0,
	}, parent)
	local ring = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
	}, holder)
	Widgets.corner(ring, UDim.new(1, 0))
	local ringStroke = create("UIStroke", { Color = Colors.Gold, Thickness = 2.5, Transparency = 1 }, ring)
	local dot = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -8, 1, -8),
		BackgroundColor3 = color,
	}, holder)
	Widgets.corner(dot, UDim.new(1, 0))
	create("UIStroke", { Color = Color3.fromRGB(4, 8, 20), Thickness = 1.5, Transparency = 0.2 }, dot)
	-- brillo de gema
	create("UIGradient", {
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(150, 150, 160)),
		Rotation = 60,
	}, dot)
	Widgets.hover(holder, 1.12)
	holder:GetAttributeChangedSignal("Selected"):Connect(function()
		local selected = holder:GetAttribute("Selected")
		Widgets.tween(ringStroke, { Transparency = if selected then 0 else 1 })
	end)
	return holder
end

--------------------------------------------------------------------------------
-- Deslizador con tirador de gema
--------------------------------------------------------------------------------

function Widgets.slider(parent, options)
	local holder = create("Frame", {
		Size = options.Size or UDim2.new(1, 0, 0, 36),
		BackgroundTransparency = 1,
		LayoutOrder = options.LayoutOrder or 0,
	}, parent)
	local track = create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -28, 0, 6),
		BackgroundColor3 = Color3.fromRGB(10, 18, 40),
	}, holder)
	Widgets.corner(track, 3)
	create("UIStroke", { Color = Color3.fromRGB(90, 110, 150), Thickness = 1, Transparency = 0.5 }, track)
	local fill = create("Frame", {
		Size = UDim2.fromScale(0.5, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
	}, track)
	Widgets.corner(fill, 3)
	create("UIGradient", {
		Color = ColorSequence.new(Color3.fromRGB(214, 150, 60), Color3.fromRGB(255, 232, 160)),
	}, fill)
	local thumb = create("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(34, 34),
		BackgroundTransparency = 1,
		Image = Images.SliderThumb,
		ZIndex = 3,
	}, track)
	local hit = create("TextButton", {
		Size = UDim2.new(1, 0, 1, 0),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 4,
	}, holder)

	local min, max, step = options.Min, options.Max, options.Step or 0.01
	local value = options.Value or min
	local slider = {}

	local function show()
		local alpha = (value - min) / (max - min)
		fill.Size = UDim2.fromScale(alpha, 1)
		thumb.Position = UDim2.fromScale(alpha, 0.5)
	end

	function slider.Set(newValue, silent)
		newValue = math.clamp(math.round(newValue / step) * step, min, max)
		local changed = math.abs(newValue - value) > step * 0.1
		value = newValue
		show()
		if changed and not silent and options.OnChanged then
			options.OnChanged(value)
		end
	end

	function slider.Get()
		return value
	end

	local dragging = false
	local function fromX(x)
		local alpha = math.clamp((x - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1)
		slider.Set(min + alpha * (max - min))
	end
	hit.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = true
			fromX(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if
			dragging
			and (
				input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch
			)
		then
			fromX(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = false
		end
	end)
	Widgets.hover(hit, 1)
	show()
	slider.Holder = holder
	return slider
end

--------------------------------------------------------------------------------
-- Icono (imagen blanca teñida)
--------------------------------------------------------------------------------

function Widgets.icon(parent, image, props)
	local settings = {
		BackgroundTransparency = 1,
		Image = image,
		ScaleType = Enum.ScaleType.Fit,
		ImageColor3 = Colors.Gold,
	}
	for key, value in props or {} do
		settings[key] = value
	end
	return create("ImageLabel", settings, parent)
end

return Widgets
