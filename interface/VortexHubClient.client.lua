-- ============================================================
-- Vórtex-Hub | VortexHubClient (LocalScript)
-- Local: StarterPlayer/StarterPlayerScripts/VortexHubClient
--
-- O cliente SOMENTE desenha a interface e envia pedidos pelos
-- remotes ReplicatedStorage/VortexHubRemotes. Toda validação,
-- autorização e lógica acontecem no servidor.
-- Compatível com Android, iOS e PC.
-- ============================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local HubFolder = ReplicatedStorage:WaitForChild("VortexHub", 30)
local Remotes = ReplicatedStorage:WaitForChild("VortexHubRemotes", 30)
if not HubFolder or not Remotes then
	warn("[Vórtex-Hub] Pastas do hub não encontradas no ReplicatedStorage.")
	return
end

local Config = require(HubFolder:WaitForChild("Config"))
local Themes = require(HubFolder:WaitForChild("Themes"))
local ActionRemote = Remotes:WaitForChild("ActionRemote") :: RemoteEvent
local StateRemote = Remotes:WaitForChild("StateRemote") :: RemoteFunction

-- Verifica acesso antes de criar a interface
local access = nil
for _ = 1, 5 do
	local ok, res = pcall(function()
		return StateRemote:InvokeServer("CheckAccess")
	end)
	if ok and typeof(res) == "table" then
		access = res
		break
	end
	task.wait(1)
end
if not access or not access.authorized then
	return
end

-- ------------------------------------------------------------
-- Estado local da interface
-- ------------------------------------------------------------
local snapshot: any = nil
local currentThemeName = Config.DefaultTheme
local currentKeybind = Config.DefaultKeybind
local currentCategory = "Main"
local searchText = ""
local minimized = false
local requestCounter = 0
local pendingRequests: { [number]: boolean } = {}
local openDropdown: Frame? = nil

local themeBindings: { { inst: Instance, prop: string, token: string } } = {}
local controls: { any } = {}

local function theme()
	return (Themes.Get(currentThemeName))
end

local function bind(inst: Instance, prop: string, token: string)
	table.insert(themeBindings, { inst = inst, prop = prop, token = token })
	local t = theme()
	if t[token] then
		(inst :: any)[prop] = t[token]
	end
	return inst
end

local function applyTheme(name: string)
	currentThemeName = name
	local t = theme()
	for _, b in ipairs(themeBindings) do
		if b.inst.Parent ~= nil or b.inst:IsA("ScreenGui") then
			if t[b.token] then
				pcall(function()
					(b.inst :: any)[b.prop] = t[b.token]
				end)
			end
		end
	end
end

local function new(className: string, props: { [string]: any }?, children: { Instance }?): any
	local inst = Instance.new(className)
	if props then
		for k, v in pairs(props) do
			if k ~= "Parent" then
				(inst :: any)[k] = v
			end
		end
		if props.Parent then
			inst.Parent = props.Parent
		end
	end
	if children then
		for _, c in ipairs(children) do
			c.Parent = inst
		end
	end
	return inst
end

local function corner(inst: Instance, radius: number?)
	new("UICorner", { CornerRadius = UDim.new(0, radius or 8), Parent = inst })
end

local function stroke(inst: Instance)
	local s = new("UIStroke", { Thickness = 1, Transparency = 0.2, Parent = inst })
	bind(s, "Color", "Stroke")
	return s
end

-- ------------------------------------------------------------
-- ScreenGui e janela
-- ------------------------------------------------------------
local gui = new("ScreenGui", {
	Name = "VortexHub",
	ResetOnSpawn = false,
	IgnoreGuiInset = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	DisplayOrder = 50,
	Parent = playerGui,
})

local window = new("Frame", {
	Name = "Janela",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(720, 440),
	Parent = gui,
})
bind(window, "BackgroundColor3", "Background")
corner(window, 12)
stroke(window)

local uiScale = new("UIScale", { Parent = window })

local function updateScale()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local vp = cam.ViewportSize
	local sx = (vp.X - 16) / 720
	local sy = (vp.Y - 16) / 440
	uiScale.Scale = math.clamp(math.min(sx, sy), 0.4, 1)
end
updateScale()
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
end

-- Barra superior
local topBar = new("Frame", {
	Name = "BarraSuperior",
	Size = UDim2.new(1, 0, 0, 42),
	Parent = window,
})
bind(topBar, "BackgroundColor3", "TopBar")
corner(topBar, 12)
local topBarFix = new("Frame", { Size = UDim2.new(1, 0, 0, 12), Position = UDim2.new(0, 0, 1, -12), BorderSizePixel = 0, Parent = topBar })
bind(topBarFix, "BackgroundColor3", "TopBar")

local title = new("TextLabel", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(14, 0),
	Size = UDim2.new(0, 170, 1, 0),
	Font = Enum.Font.GothamBold,
	TextSize = 18,
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = Config.BrandName,
	Parent = topBar,
})
bind(title, "TextColor3", "Accent")

local searchBox = new("TextBox", {
	Name = "Pesquisa",
	PlaceholderText = "Pesquisar funções...",
	Text = "",
	ClearTextOnFocus = false,
	Position = UDim2.fromOffset(190, 7),
	Size = UDim2.new(1, -290, 0, 28),
	Font = Enum.Font.Gotham,
	TextSize = 14,
	Parent = topBar,
})
bind(searchBox, "BackgroundColor3", "Input")
bind(searchBox, "TextColor3", "Text")
bind(searchBox, "PlaceholderColor3", "SubText")
corner(searchBox, 6)

local minimizeBtn = new("TextButton", {
	Name = "Minimizar",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -10, 0.5, 0),
	Size = UDim2.fromOffset(36, 28),
	Font = Enum.Font.GothamBold,
	TextSize = 18,
	Text = "—",
	Parent = topBar,
})
bind(minimizeBtn, "BackgroundColor3", "Card")
bind(minimizeBtn, "TextColor3", "Text")
corner(minimizeBtn, 6)

-- Botão flutuante (mobile/PC) quando minimizado
local floatBtn = new("TextButton", {
	Name = "BotaoFlutuante",
	Position = UDim2.new(0, 16, 0.5, -24),
	Size = UDim2.fromOffset(52, 52),
	Font = Enum.Font.GothamBold,
	TextSize = 16,
	Text = "VH",
	Visible = false,
	Parent = gui,
})
bind(floatBtn, "BackgroundColor3", "Accent")
bind(floatBtn, "TextColor3", "AccentText")
corner(floatBtn, 26)
stroke(floatBtn)

-- Corpo
local body = new("Frame", {
	Name = "Corpo",
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(0, 42),
	Size = UDim2.new(1, 0, 1, -42),
	Parent = window,
})

local sidebar = new("ScrollingFrame", {
	Name = "MenuLateral",
	Position = UDim2.fromOffset(8, 8),
	Size = UDim2.new(0, 140, 1, -16),
	BackgroundTransparency = 0,
	BorderSizePixel = 0,
	ScrollBarThickness = 4,
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	Parent = body,
})
bind(sidebar, "BackgroundColor3", "Sidebar")
corner(sidebar, 8)
new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = sidebar })
new("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), Parent = sidebar })

local content = new("ScrollingFrame", {
	Name = "Conteudo",
	Position = UDim2.fromOffset(156, 8),
	Size = UDim2.new(1, -164, 1, -16),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 5,
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	Parent = body,
})
new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = content })
new("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), Parent = content })

-- Camada de notificações
local toastHolder = new("Frame", {
	Name = "Notificacoes",
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -12, 1, -12),
	Size = UDim2.fromOffset(260, 300),
	BackgroundTransparency = 1,
	Parent = gui,
})
new("UIListLayout", { Padding = UDim.new(0, 6), VerticalAlignment = Enum.VerticalAlignment.Bottom, SortOrder = Enum.SortOrder.LayoutOrder, Parent = toastHolder })

local toastOrder = 0
local function toast(titleText: string, text: string, kind: string?)
	toastOrder += 1
	local frame = new("Frame", { Size = UDim2.new(1, 0, 0, 54), LayoutOrder = toastOrder, Parent = toastHolder })
	bind(frame, "BackgroundColor3", "Card")
	corner(frame, 8)
	local st = stroke(frame)
	if kind == "success" then
		bind(st, "Color", "Success")
	elseif kind == "error" then
		bind(st, "Color", "Danger")
	elseif kind == "warning" then
		bind(st, "Color", "Warning")
	else
		bind(st, "Color", "Accent")
	end
	local t1 = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 4), Size = UDim2.new(1, -20, 0, 20), Font = Enum.Font.GothamBold, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, Text = titleText, Parent = frame })
	bind(t1, "TextColor3", "Accent")
	local t2 = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 24), Size = UDim2.new(1, -20, 0, 26), Font = Enum.Font.Gotham, TextSize = 13, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = text, Parent = frame })
	bind(t2, "TextColor3", "Text")
	task.delay(4, function()
		if frame.Parent then
			local tw = TweenService:Create(frame, TweenInfo.new(0.3), { BackgroundTransparency = 1 })
			tw:Play()
			task.wait(0.35)
			frame:Destroy()
		end
	end)
end

-- ------------------------------------------------------------
-- Comunicação com o servidor
-- ------------------------------------------------------------
local refreshSoon = false

local function sendAction(action: string, payload: any?)
	requestCounter += 1
	pendingRequests[requestCounter] = true
	ActionRemote:FireServer(action, payload or {}, requestCounter)
end

local function fetchSnapshot()
	local ok, res = pcall(function()
		return StateRemote:InvokeServer("GetSnapshot")
	end)
	if ok and typeof(res) == "table" and res.authorized then
		snapshot = res
		return true
	end
	return false
end

-- ------------------------------------------------------------
-- Leitura de caminhos no snapshot ("farm.mode")
-- ------------------------------------------------------------
local function getPath(path: string?): any
	if not path or not snapshot then
		return nil
	end
	local cur: any = snapshot
	for key in string.gmatch(path, "[^%.]+") do
		if typeof(cur) ~= "table" then
			return nil
		end
		cur = cur[key]
	end
	return cur
end

local function valueToText(v: any): string
	if v == nil then
		return "—"
	end
	if typeof(v) == "boolean" then
		return v and "Sim" or "Não"
	end
	if typeof(v) == "table" then
		if #v == 0 then
			local parts = {}
			for k, val in pairs(v) do
				table.insert(parts, tostring(k) .. ": " .. tostring(val))
			end
			table.sort(parts)
			if #parts == 0 then
				return "Nenhum"
			end
			return table.concat(parts, "\n")
		end
		local parts = {}
		for _, item in ipairs(v) do
			if typeof(item) == "table" then
				table.insert(parts, tostring(item.name or "") .. (item.active ~= nil and (item.active and ": LIGADO" or ": DESLIGADO") or ""))
			else
				table.insert(parts, "• " .. tostring(item))
			end
		end
		return table.concat(parts, "\n")
	end
	return tostring(v)
end

-- ------------------------------------------------------------
-- Construtores de componentes
-- ------------------------------------------------------------
local layoutOrder = 0
local function nextOrder()
	layoutOrder += 1
	return layoutOrder
end

local function makeRow(height: number): Frame
	local row = new("Frame", { Size = UDim2.new(1, 0, 0, height), LayoutOrder = nextOrder(), Parent = content })
	bind(row, "BackgroundColor3", "Card")
	corner(row, 8)
	return row
end

local function makeLabel(parent: Instance, text: string, sub: boolean?): TextLabel
	local l = new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(0.55, -12, 1, 0),
		Font = sub and Enum.Font.Gotham or Enum.Font.GothamMedium,
		TextSize = 14,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = text,
		Parent = parent,
	})
	bind(l, "TextColor3", sub and "SubText" or "Text")
	return l
end

local localSelections: { [string]: string } = {}

local function register(ctrl)
	table.insert(controls, ctrl)
end

local builders = {}

builders.header = function(def)
	local row = new("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 28),
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = def.label,
		LayoutOrder = nextOrder(),
		Parent = content,
	})
	bind(row, "TextColor3", "Accent")
	register({ def = def, frame = row })
end

builders.toggle = function(def)
	local row = makeRow(40)
	makeLabel(row, def.label)
	local btn = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(84, 28),
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		Text = "OFF",
		AutoButtonColor = true,
		Parent = row,
	})
	bind(btn, "TextColor3", "AccentText")
	corner(btn, 14)
	local ctrl = { def = def, frame = row, button = btn }
	btn.Activated:Connect(function()
		local current = getPath(def.state) == true
		sendAction(def.action, { value = not current })
	end)
	ctrl.update = function()
		local on = getPath(def.state) == true
		btn.Text = on and "ON" or "OFF"
		local t = theme()
		btn.BackgroundColor3 = on and t.ToggleOn or t.ToggleOff
	end
	register(ctrl)
end

builders.button = function(def)
	local row = makeRow(40)
	makeLabel(row, def.label)
	local btn = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(130, 28),
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		Text = def.buttonText or "Executar",
		Parent = row,
	})
	bind(btn, "BackgroundColor3", def.danger and "Danger" or "Accent")
	bind(btn, "TextColor3", "AccentText")
	corner(btn, 6)
	btn.Activated:Connect(function()
		local payload = {}
		if def.payload then
			for k, v in pairs(def.payload) do
				payload[k] = v
			end
		end
		if def.valueFrom then
			if string.sub(def.valueFrom, 1, 6) == "local." then
				payload.value = localSelections[string.sub(def.valueFrom, 7)]
			else
				payload.value = getPath(def.valueFrom)
			end
		end
		if def.inputId then
			for _, c in ipairs(controls) do
				if c.def.id == def.inputId and c.box then
					payload.value = c.box.Text
				end
			end
		end
		if def.localCall then
			def.localCall()
			return
		end
		sendAction(def.action, payload)
	end)
	register({ def = def, frame = row })
end

builders.input = function(def)
	local row = makeRow(40)
	makeLabel(row, def.label)
	local box = new("TextBox", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(def.action and 0.72 or 1, def.action and 0 or -10, 0.5, 0),
		Size = UDim2.new(def.action and 0.27 or 0.42, def.action and 0 or 0, 0, 28),
		PlaceholderText = def.placeholder or "",
		Text = "",
		ClearTextOnFocus = false,
		Font = Enum.Font.Gotham,
		TextSize = 13,
		Parent = row,
	})
	bind(box, "BackgroundColor3", "Input")
	bind(box, "TextColor3", "Text")
	bind(box, "PlaceholderColor3", "SubText")
	corner(box, 6)
	local ctrl = { def = def, frame = row, box = box, focused = false }
	box.Focused:Connect(function()
		ctrl.focused = true
	end)
	box.FocusLost:Connect(function()
		ctrl.focused = false
		if def.action then
			sendAction(def.action, { value = box.Text })
		end
	end)
	if def.action then
		-- botão de confirmar (útil no celular)
		box.Size = UDim2.new(0.25, 0, 0, 28)
		box.Position = UDim2.new(0.70, 0, 0.5, 0)
		local ok = new("TextButton", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.new(0.05, 22, 0, 28),
			Font = Enum.Font.GothamBold,
			TextSize = 14,
			Text = "✓",
			Parent = row,
		})
		bind(ok, "BackgroundColor3", "Accent")
		bind(ok, "TextColor3", "AccentText")
		corner(ok, 6)
		ok.Activated:Connect(function()
			sendAction(def.action, { value = box.Text })
		end)
	end
	ctrl.update = function()
		if def.state and not ctrl.focused then
			local v = getPath(def.state)
			if v ~= nil and box.Text ~= tostring(v) and not def.keepText then
				box.Text = tostring(v)
			end
		end
	end
	register(ctrl)
end

builders.slider = function(def)
	local row = makeRow(46)
	local label = makeLabel(row, def.label)
	label.Size = UDim2.new(0.45, -12, 1, 0)
	local valueLabel = new("TextLabel", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(44, 28),
		Font = Enum.Font.GothamBold,
		TextSize = 13,
		Text = "-",
		Parent = row,
	})
	bind(valueLabel, "TextColor3", "Accent")
	local bar = new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -62, 0.5, 0),
		Size = UDim2.new(0.32, 0, 0, 10),
		Parent = row,
	})
	bind(bar, "BackgroundColor3", "ToggleOff")
	corner(bar, 5)
	local fill = new("Frame", { Size = UDim2.fromScale(0, 1), Parent = bar })
	bind(fill, "BackgroundColor3", "Accent")
	corner(fill, 5)

	local minV = def.min or 0
	local maxV = def.max or 100
	local current = minV
	local dragging = false

	local function setVisual(v)
		current = v
		local alpha = (v - minV) / math.max(1e-6, maxV - minV)
		fill.Size = UDim2.fromScale(math.clamp(alpha, 0, 1), 1)
		valueLabel.Text = def.decimals and string.format("%." .. def.decimals .. "f", v) or tostring(math.floor(v))
	end

	local function fromInput(x: number)
		local rel = (x - bar.AbsolutePosition.X) / math.max(1, bar.AbsoluteSize.X)
		local v = minV + math.clamp(rel, 0, 1) * (maxV - minV)
		local step = def.step or 1
		v = math.floor(v / step + 0.5) * step
		setVisual(math.clamp(v, minV, maxV))
	end

	bar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			fromInput(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			fromInput(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			dragging = false
			sendAction(def.action, { value = current })
		end
	end)

	register({
		def = def,
		frame = row,
		update = function()
			if dragging then
				return
			end
			local v = tonumber(getPath(def.state))
			if v then
				setVisual(v)
			end
		end,
	})
end

builders.dropdown = function(def)
	local row = makeRow(40)
	makeLabel(row, def.label)
	local btn = new("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.new(0.42, 0, 0, 28),
		Font = Enum.Font.Gotham,
		TextSize = 13,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = "Selecionar ▾",
		Parent = row,
	})
	bind(btn, "BackgroundColor3", "Dropdown")
	bind(btn, "TextColor3", "Text")
	corner(btn, 6)

	local list = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		ClipsDescendants = true,
		LayoutOrder = 0,
		Parent = content,
	})
	new("UIListLayout", { Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })
	new("UIPadding", { PaddingLeft = UDim.new(0.3, 0), Parent = list })

	local ctrl = { def = def, frame = row, list = list, options = {} }

	local function closeList()
		list.Visible = false
		if openDropdown == list then
			openDropdown = nil
		end
	end

	local function rebuildOptions()
		for _, c in ipairs(list:GetChildren()) do
			if c:IsA("TextButton") then
				c:Destroy()
			end
		end
		local options = {}
		if def.options then
			options = def.options
		elseif def.optionsFrom then
			local src = getPath(def.optionsFrom)
			if typeof(src) == "table" then
				options = src
			end
		end
		local labels = def.optionLabels or (def.labelsFrom and getPath(def.labelsFrom)) or nil
		if def.allowEmpty then
			local empty = new("TextButton", { Size = UDim2.new(1, 0, 0, 28), Font = Enum.Font.Gotham, TextSize = 13, Text = def.emptyLabel or "Nenhum / Todos", LayoutOrder = 0, Parent = list })
			bind(empty, "BackgroundColor3", "Card")
			bind(empty, "TextColor3", "SubText")
			corner(empty, 6)
			empty.Activated:Connect(function()
				closeList()
				sendAction(def.action, { value = "" })
			end)
		end
		if #options == 0 then
			local none = new("TextButton", { Size = UDim2.new(1, 0, 0, 28), Font = Enum.Font.Gotham, TextSize = 13, Text = def.emptyMessage or "Nenhuma opção disponível", AutoButtonColor = false, LayoutOrder = 1, Parent = list })
			bind(none, "BackgroundColor3", "Card")
			bind(none, "TextColor3", "SubText")
			corner(none, 6)
		end
		for i, opt in ipairs(options) do
			local text = labels and labels[opt] or tostring(opt)
			local ob = new("TextButton", { Size = UDim2.new(1, 0, 0, 28), Font = Enum.Font.Gotham, TextSize = 13, Text = text, LayoutOrder = i + 1, Parent = list })
			bind(ob, "BackgroundColor3", "CardHover")
			bind(ob, "TextColor3", "Text")
			corner(ob, 6)
			ob.Activated:Connect(function()
				closeList()
				if def.localSet then
					def.localSet(opt)
				else
					sendAction(def.action, { value = opt })
				end
			end)
		end
	end

	btn.Activated:Connect(function()
		if list.Visible then
			closeList()
			return
		end
		if openDropdown and openDropdown ~= list then
			openDropdown.Visible = false
		end
		rebuildOptions()
		list.LayoutOrder = row.LayoutOrder
		list.Visible = true
		openDropdown = list
	end)

	ctrl.update = function()
		local v
		if def.localGet then
			v = def.localGet()
		else
			v = getPath(def.state)
		end
		local labels = def.optionLabels or (def.labelsFrom and getPath(def.labelsFrom)) or nil
		if v == nil or v == "" then
			btn.Text = (def.emptyLabel or "Selecionar") .. " ▾"
		else
			btn.Text = tostring(labels and labels[v] or v) .. " ▾"
		end
		if list.Visible then
			rebuildOptions()
		end
	end
	register(ctrl)
	ctrl.listFrame = list
end

builders.info = function(def)
	local row = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = nextOrder(), Parent = content })
	bind(row, "BackgroundColor3", "Card")
	corner(row, 8)
	new("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), Parent = row })
	new("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder, Parent = row })
	local l1 = new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18), Font = Enum.Font.GothamBold, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, Text = def.label, LayoutOrder = 1, Parent = row })
	bind(l1, "TextColor3", "SubText")
	local l2 = new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Font = Enum.Font.Gotham, TextSize = 14, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, Text = "—", LayoutOrder = 2, Parent = row })
	bind(l2, "TextColor3", "Text")
	register({
		def = def,
		frame = row,
		update = function()
			if def.localGet then
				l2.Text = def.localGet()
			else
				l2.Text = valueToText(getPath(def.state))
			end
		end,
	})
end

local logsCache = 'Clique em Ver logs para carregar.'

-- ------------------------------------------------------------
-- Definição das categorias e controles
-- ------------------------------------------------------------
local CATEGORIES = {
	{ id = "Main", label = "Principal" },
	{ id = "Farm", label = "Farm" },
	{ id = "Quest", label = "Missões" },
	{ id = "Fruit", label = "Frutas" },
	{ id = "Combat", label = "Combate" },
	{ id = "Boss", label = "Chefes" },
	{ id = "Teleport", label = "Teleporte" },
	{ id = "Mastery", label = "Maestria" },
	{ id = "Raid", label = "Raids" },
	{ id = "Sea", label = "Mar" },
	{ id = "Inventory", label = "Inventário" },
	{ id = "Shop", label = "Loja" },
	{ id = "Player", label = "Jogador" },
	{ id = "Event", label = "Eventos" },
	{ id = "Settings", label = "Configurações" },
}

local MODE_LABELS = {
	Level = "Nível", NPC = "NPC", Selected = "Selecionado", Nearest = "Mais próximo",
	HighestLevel = "Maior nível", Boss = "Chefe", Mastery = "Maestria", Weapon = "Arma",
	Fruit = "Fruta", Materials = "Materiais", Money = "Dinheiro", Fragments = "Fragmentos", Drops = "Drops",
}

local DEFS = {
	-- PRINCIPAL
	{ cat = "Main", kind = "header", label = "Informações do jogador" },
	{ cat = "Main", kind = "info", label = "Jogador", state = "player.displayName" },
	{ cat = "Main", kind = "info", label = "Nível atual", state = "player.level" },
	{ cat = "Main", kind = "info", label = "XP", state = "player.xp" },
	{ cat = "Main", kind = "info", label = "Dinheiro (Beli)", state = "player.money" },
	{ cat = "Main", kind = "info", label = "Fragmentos", state = "player.fragments" },
	{ cat = "Main", kind = "info", label = "Fruta equipada", state = "player.fruit" },
	{ cat = "Main", kind = "info", label = "Maestria", state = "player.mastery" },
	{ cat = "Main", kind = "info", label = "Região atual", state = "player.region" },
	{ cat = "Main", kind = "header", label = "Status dos módulos" },
	{ cat = "Main", kind = "info", label = "Módulos", state = "player.modules" },
	{ cat = "Main", kind = "header", label = "Sessão" },
	{ cat = "Main", kind = "info", label = "Tempo de sessão", state = "player.session.time" },
	{ cat = "Main", kind = "info", label = "Abates na sessão", state = "player.session.kills" },
	{ cat = "Main", kind = "info", label = "Dano causado na sessão", state = "player.session.damage" },
	{ cat = "Main", kind = "button", label = "Atualizar informações", buttonText = "Atualizar", action = "Player.Refresh" },
	{ cat = "Main", kind = "header", label = "Pastas detectadas no mapa" },
	{ cat = "Main", kind = "info", label = "Status das pastas", localGet = function()
		local fs = snapshot and snapshot.folderStatus
		if typeof(fs) ~= "table" then return "—" end
		local lines = {}
		for key, st in pairs(fs) do
			table.insert(lines, (st.found and "✔ " or "✖ ") .. key .. ": " .. tostring(st.message))
		end
		table.sort(lines)
		return table.concat(lines, "\n")
	end },

	-- FARM
	{ cat = "Farm", kind = "header", label = "Auto Farm" },
	{ cat = "Farm", kind = "toggle", label = "Auto Farm", action = "Farm.SetEnabled", state = "farm.enabled" },
	{ cat = "Farm", kind = "dropdown", label = "Modo de farm", action = "Farm.SetMode", state = "farm.mode", optionsFrom = "farm.modes", optionLabels = MODE_LABELS },
	{ cat = "Farm", kind = "dropdown", label = "Alvo selecionado", action = "Farm.SetSelected", state = "farm.selected", optionsFrom = "farm.targets", allowEmpty = true },
	{ cat = "Farm", kind = "dropdown", label = "Arma", action = "Farm.SetWeapon", state = "farm.weapon", optionsFrom = "farm.weapons", allowEmpty = true, emptyLabel = "Arma equipada" },
	{ cat = "Farm", kind = "dropdown", label = "Habilidade", action = "Farm.SetSkill", state = "farm.skill", optionsFrom = "farm.skills", allowEmpty = true },
	{ cat = "Farm", kind = "input", label = "Combo (ex.: M1,M1,Z)", action = "Farm.SetCombo", state = "farm.combo", placeholder = "M1,M1,M1" },
	{ cat = "Farm", kind = "slider", label = "Distância do alvo", action = "Farm.SetDistance", state = "farm.distance", min = 3, max = 30 },
	{ cat = "Farm", kind = "toggle", label = "Troca automática de alvos", action = "Farm.SetAutoSwitch", state = "farm.autoSwitch" },
	{ cat = "Farm", kind = "toggle", label = "Retomada automática após renascer", action = "Farm.SetAutoResume", state = "farm.autoResume" },
	{ cat = "Farm", kind = "button", label = "Próximo alvo", buttonText = "Trocar alvo", action = "Farm.NextTarget" },
	{ cat = "Farm", kind = "button", label = "Parar todas as automações", buttonText = "Parar", action = "Farm.Stop", danger = true },
	{ cat = "Farm", kind = "info", label = "Status do farm", state = "farm.status" },
	{ cat = "Farm", kind = "info", label = "Alvo atual", state = "farm.currentTarget" },
	{ cat = "Farm", kind = "info", label = "Abates do farm", state = "farm.kills" },
	{ cat = "Farm", kind = "info", label = "Inimigos vivos / drops no mapa", localGet = function()
		local f = snapshot and snapshot.farm
		if not f then return "—" end
		return string.format("%s inimigos vivos | %s drops", tostring(f.enemiesAlive), tostring(f.drops))
	end },

	-- MISSÕES
	{ cat = "Quest", kind = "header", label = "Automação de missões" },
	{ cat = "Quest", kind = "toggle", label = "Auto aceitar missão", action = "Quest.SetAutoAccept", state = "quest.autoAccept" },
	{ cat = "Quest", kind = "toggle", label = "Auto completar missão", action = "Quest.SetAutoComplete", state = "quest.autoComplete" },
	{ cat = "Quest", kind = "toggle", label = "Auto entregar missão", action = "Quest.SetAutoTurnIn", state = "quest.autoTurnIn" },
	{ cat = "Quest", kind = "toggle", label = "Auto missão de nível", action = "Quest.SetAutoLevel", state = "quest.autoLevel" },
	{ cat = "Quest", kind = "toggle", label = "Auto missão de chefe", action = "Quest.SetAutoBoss", state = "quest.autoBoss" },
	{ cat = "Quest", kind = "toggle", label = "Repetidor de missão", action = "Quest.SetRepeater", state = "quest.repeater" },
	{ cat = "Quest", kind = "header", label = "Seleção" },
	{ cat = "Quest", kind = "dropdown", label = "Selecionar missão", action = "Quest.Select", state = "quest.selected", optionsFrom = "quest.available", allowEmpty = true },
	{ cat = "Quest", kind = "dropdown", label = "Região", action = "Quest.SelectRegion", state = "quest.region", optionsFrom = "quest.regions", allowEmpty = true, emptyLabel = "Todas" },
	{ cat = "Quest", kind = "dropdown", label = "NPC da missão", action = "Quest.SelectNPC", state = "quest.npc", optionsFrom = "quest.npcs", allowEmpty = true, emptyLabel = "Todos" },
	{ cat = "Quest", kind = "button", label = "Aceitar missão selecionada", buttonText = "Aceitar", action = "Quest.Accept", valueFrom = "quest.selected" },
	{ cat = "Quest", kind = "button", label = "Verificar conclusão", buttonText = "Verificar", action = "Quest.Complete" },
	{ cat = "Quest", kind = "button", label = "Entregar missão", buttonText = "Entregar", action = "Quest.TurnIn" },
	{ cat = "Quest", kind = "button", label = "Ir até a missão", buttonText = "Teleportar", action = "Quest.GoToGiver" },
	{ cat = "Quest", kind = "button", label = "Abandonar missão", buttonText = "Abandonar", action = "Quest.Abandon", danger = true },
	{ cat = "Quest", kind = "header", label = "Acompanhamento" },
	{ cat = "Quest", kind = "info", label = "Missão ativa", state = "quest.activeName" },
	{ cat = "Quest", kind = "info", label = "Alvo da missão", state = "quest.activeTarget" },
	{ cat = "Quest", kind = "info", label = "Progresso", state = "quest.progressText" },
	{ cat = "Quest", kind = "info", label = "Status", state = "quest.status" },
	{ cat = "Quest", kind = "info", label = "Missões detectadas (filtro atual)", state = "quest.detected" },
	{ cat = "Quest", kind = "info", label = "Histórico de missões", state = "quest.history" },

	-- FRUTAS
	{ cat = "Fruit", kind = "header", label = "Frutas" },
	{ cat = "Fruit", kind = "dropdown", label = "Selecionar fruta", action = "Fruit.Select", state = "world.fruit.selected", optionsFrom = "world.fruit.names", allowEmpty = true },
	{ cat = "Fruit", kind = "info", label = "Informações da fruta", state = "world.fruit.info" },
	{ cat = "Fruit", kind = "info", label = "Fruta equipada", state = "world.fruit.equipped" },
	{ cat = "Fruit", kind = "info", label = "Maestria da fruta", state = "world.fruit.mastery" },
	{ cat = "Fruit", kind = "dropdown", label = "Habilidade", action = "Fruit.SelectSkill", state = "world.fruit.skill", optionsFrom = "world.fruit.skills", allowEmpty = true },
	{ cat = "Fruit", kind = "slider", label = "Multiplicador da habilidade", action = "Fruit.SetSkillMultiplier", state = "world.fruit.skillMultiplier", min = 1, max = 10, step = 0.5, decimals = 1 },
	{ cat = "Fruit", kind = "button", label = "Coletar fruta selecionada (perto dela)", buttonText = "Coletar", action = "Fruit.Collect", valueFrom = "world.fruit.selected" },
	{ cat = "Fruit", kind = "button", label = "Guardar fruta selecionada", buttonText = "Guardar", action = "Fruit.Store", valueFrom = "world.fruit.selected" },
	{ cat = "Fruit", kind = "button", label = "Equipar fruta selecionada", buttonText = "Equipar", action = "Fruit.Equip", valueFrom = "world.fruit.selected" },
	{ cat = "Fruit", kind = "button", label = "Ir até a fruta selecionada", buttonText = "Teleportar", action = "Fruit.Teleport" },
	{ cat = "Fruit", kind = "info", label = "Inventário de frutas", state = "world.fruit.inventory" },
	{ cat = "Fruit", kind = "info", label = "Frutas guardadas", state = "world.fruit.storage" },
	{ cat = "Fruit", kind = "info", label = "Frutas no mapa", state = "world.fruit.world" },
	{ cat = "Fruit", kind = "info", label = "Frutas coletadas na sessão", state = "world.fruit.collected" },
	{ cat = "Fruit", kind = "header", label = "Comparação" },
	{ cat = "Fruit", kind = "dropdown", label = "Comparar com", action = "Fruit.Compare", state = "world.fruit.compare", optionsFrom = "world.fruit.names", allowEmpty = true },
	{ cat = "Fruit", kind = "info", label = "Comparação de frutas", state = "world.fruit.comparison" },

	-- COMBATE
	{ cat = "Combat", kind = "header", label = "Combate" },
	{ cat = "Combat", kind = "toggle", label = "Auto ataque", action = "Combat.SetAutoAttack", state = "combat.autoAttack" },
	{ cat = "Combat", kind = "toggle", label = "Auto habilidade", action = "Combat.SetAutoSkill", state = "combat.autoSkill" },
	{ cat = "Combat", kind = "dropdown", label = "Prioridade de habilidade", action = "Combat.SetSkillPriority", state = "combat.skillPriority", optionsFrom = "combat.skills", allowEmpty = true },
	{ cat = "Combat", kind = "input", label = "Criador de combo (ex.: M1,M1,Z,X)", action = "Combat.SetCombo", state = "combat.combo" },
	{ cat = "Combat", kind = "dropdown", label = "Selecionar arma", action = "Combat.SetWeapon", state = "combat.weapon", optionsFrom = "combat.weapons" },
	{ cat = "Combat", kind = "dropdown", label = "Selecionar alvo", action = "Combat.SetTarget", state = "combat.target", optionsFrom = "combat.targets", allowEmpty = true },
	{ cat = "Combat", kind = "toggle", label = "Treino de combate", action = "Combat.SetTraining", state = "combat.training" },
	{ cat = "Combat", kind = "toggle", label = "Treino de arena", action = "Combat.SetArena", state = "combat.arena" },
	{ cat = "Combat", kind = "header", label = "Estatísticas de dano" },
	{ cat = "Combat", kind = "info", label = "Dano total", state = "combat.damage" },
	{ cat = "Combat", kind = "info", label = "Golpes", state = "combat.hits" },
	{ cat = "Combat", kind = "info", label = "Golpes de habilidade", state = "combat.skillHits" },
	{ cat = "Combat", kind = "info", label = "Dano médio por golpe", state = "combat.avgDamage" },
	{ cat = "Combat", kind = "button", label = "Zerar estatísticas de dano", buttonText = "Zerar", action = "Combat.ResetStats" },

	-- CHEFES
	{ cat = "Boss", kind = "header", label = "Chefes" },
	{ cat = "Boss", kind = "dropdown", label = "Selecionar chefe", action = "Combat.SetBoss", state = "combat.bossTarget", optionsFrom = "combat.bosses", allowEmpty = true },
	{ cat = "Boss", kind = "info", label = "Informações do chefe", state = "combat.bossInfo" },
	{ cat = "Boss", kind = "toggle", label = "Auto missão de chefe", action = "Boss.AutoQuest", state = "combat.autoBossQuest" },
	{ cat = "Boss", kind = "button", label = "Iniciar farm do chefe", buttonText = "Iniciar", action = "Boss.StartFarm", valueFrom = "combat.bossTarget" },
	{ cat = "Boss", kind = "button", label = "Ir até o chefe", buttonText = "Teleportar", action = "Boss.Teleport" },
	{ cat = "Boss", kind = "info", label = "Rastreador de chefes", state = "combat.bossTracker" },
	{ cat = "Boss", kind = "info", label = "Rastreador de respawn", state = "combat.bossRespawns" },
	{ cat = "Boss", kind = "info", label = "Recompensas dos chefes", state = "combat.bossRewards" },
	{ cat = "Boss", kind = "info", label = "Histórico de chefes", state = "combat.bossHistory" },

	-- TELEPORTE
	{ cat = "Teleport", kind = "header", label = "Teleporte" },
	{ cat = "Teleport", kind = "dropdown", label = "Ilha", action = "Teleport.Go", payload = { category = "Island" }, optionsFrom = "teleport.islands", localState = "tpIsland" },
	{ cat = "Teleport", kind = "dropdown", label = "NPC", action = "Teleport.Go", payload = { category = "NPC" }, optionsFrom = "teleport.npcs", localState = "tpNPC" },
	{ cat = "Teleport", kind = "dropdown", label = "Missão", action = "Teleport.Go", payload = { category = "Quest" }, optionsFrom = "teleport.quests", localState = "tpQuest" },
	{ cat = "Teleport", kind = "dropdown", label = "Chefe", action = "Teleport.Go", payload = { category = "Boss" }, optionsFrom = "teleport.bosses", localState = "tpBoss" },
	{ cat = "Teleport", kind = "dropdown", label = "Loja", action = "Teleport.Go", payload = { category = "Shop" }, optionsFrom = "teleport.shops", localState = "tpShop" },
	{ cat = "Teleport", kind = "header", label = "Locais personalizados" },
	{ cat = "Teleport", kind = "input", id = "customName", label = "Nome do local atual", placeholder = "Ex.: Base" },
	{ cat = "Teleport", kind = "button", label = "Salvar posição atual como local", buttonText = "Salvar local", action = "Teleport.SaveCustom", inputId = "customName" },
	{ cat = "Teleport", kind = "dropdown", label = "Ir para local personalizado", action = "Teleport.Go", payload = { category = "Custom" }, optionsFrom = "teleport.customLocations", localState = "tpCustom" },
	{ cat = "Teleport", kind = "button", label = "Remover local personalizado selecionado", buttonText = "Remover", action = "Teleport.RemoveCustom", valueFrom = "local.tpCustom", danger = true },
	{ cat = "Teleport", kind = "header", label = "Favoritos" },
	{ cat = "Teleport", kind = "input", id = "favName", label = "Nome do favorito", placeholder = "Ex.: Farm" },
	{ cat = "Teleport", kind = "button", label = "Salvar posição atual como favorito", buttonText = "Favoritar", action = "Teleport.SaveFavorite", inputId = "favName" },
	{ cat = "Teleport", kind = "dropdown", label = "Ir para favorito", action = "Teleport.Go", payload = { category = "Favorite" }, optionsFrom = "teleport.favorites", localState = "tpFav" },
	{ cat = "Teleport", kind = "button", label = "Remover favorito selecionado", buttonText = "Remover", action = "Teleport.RemoveFavorite", valueFrom = "local.tpFav", danger = true },
	{ cat = "Teleport", kind = "header", label = "Retorno" },
	{ cat = "Teleport", kind = "button", label = "Voltar à posição anterior", buttonText = "Voltar", action = "Teleport.Return" },
	{ cat = "Teleport", kind = "info", label = "Posição anterior registrada", state = "teleport.hasPrevious" },

	-- MAESTRIA
	{ cat = "Mastery", kind = "header", label = "Maestria" },
	{ cat = "Mastery", kind = "info", label = "Maestria geral", state = "combat.mastery.general" },
	{ cat = "Mastery", kind = "info", label = "Maestria de frutas", state = "combat.mastery.fruit" },
	{ cat = "Mastery", kind = "info", label = "Maestria de armas", state = "combat.mastery.weapon" },
	{ cat = "Mastery", kind = "info", label = "Maestria de estilos de luta", state = "combat.mastery.style" },
	{ cat = "Mastery", kind = "info", label = "Maestria ganha observada", state = "combat.mastery.gained" },
	{ cat = "Mastery", kind = "info", label = "Abates na sessão", state = "combat.mastery.kills" },
	{ cat = "Mastery", kind = "dropdown", label = "Alvo de treino", action = "Mastery.SetTarget", state = "combat.mastery.target", optionsFrom = "combat.targets", allowEmpty = true },
	{ cat = "Mastery", kind = "toggle", label = "Treino de maestria", action = "Mastery.SetTraining", state = "combat.mastery.training" },

	-- RAIDS
	{ cat = "Raid", kind = "header", label = "Raids" },
	{ cat = "Raid", kind = "dropdown", label = "Selecionar raid", action = "Raid.Select", state = "world.raid.selected", optionsFrom = "world.raid.names", allowEmpty = true },
	{ cat = "Raid", kind = "info", label = "Informações da raid", state = "world.raid.info" },
	{ cat = "Raid", kind = "info", label = "Recompensas da raid", state = "world.raid.rewards" },
	{ cat = "Raid", kind = "button", label = "Iniciar raid selecionada", buttonText = "Iniciar", action = "Raid.Start" },
	{ cat = "Raid", kind = "button", label = "Encerrar raid", buttonText = "Encerrar", action = "Raid.Finish" },
	{ cat = "Raid", kind = "button", label = "Ir até a raid", buttonText = "Teleportar", action = "Raid.Teleport" },
	{ cat = "Raid", kind = "info", label = "Raid ativa", state = "world.raid.active" },
	{ cat = "Raid", kind = "info", label = "Progresso da raid", state = "world.raid.progress" },
	{ cat = "Raid", kind = "info", label = "Grupo na raid", state = "world.raid.party" },
	{ cat = "Raid", kind = "info", label = "Todas as raids", state = "world.raid.all" },
	{ cat = "Raid", kind = "info", label = "Histórico de raids", state = "world.raid.history" },

	-- MAR
	{ cat = "Sea", kind = "header", label = "Mar" },
	{ cat = "Sea", kind = "dropdown", label = "Selecionar evento marítimo", action = "Sea.Select", state = "world.sea.selected", optionsFrom = "world.sea.names", allowEmpty = true },
	{ cat = "Sea", kind = "info", label = "Informações do evento", state = "world.sea.info" },
	{ cat = "Sea", kind = "button", label = "Explorar / ir até o evento", buttonText = "Ir até lá", action = "Sea.Teleport", valueFrom = "world.sea.selected" },
	{ cat = "Sea", kind = "toggle", label = "Notificações de eventos do mar", action = "Sea.SetNotifications", state = "world.sea.notifications" },
	{ cat = "Sea", kind = "info", label = "Eventos marítimos", state = "world.sea.events" },
	{ cat = "Sea", kind = "info", label = "Bestas marinhas", state = "world.sea.beasts" },
	{ cat = "Sea", kind = "info", label = "Eventos da marinha", state = "world.sea.marine" },
	{ cat = "Sea", kind = "info", label = "Rastreador de chefes marítimos", state = "world.sea.bosses" },

	-- INVENTÁRIO
	{ cat = "Inventory", kind = "header", label = "Inventário" },
	{ cat = "Inventory", kind = "dropdown", label = "Filtro", action = "Inventory.SetFilter", state = "world.inventory.filter", options = { "Todos", "Arma", "Fruta", "Estilo de Luta", "Acessório", "Material" } },
	{ cat = "Inventory", kind = "input", label = "Buscar item", action = "Inventory.Search", state = "world.inventory.search", placeholder = "Nome do item" },
	{ cat = "Inventory", kind = "dropdown", label = "Selecionar item", action = "Inventory.Select", state = "world.inventory.selected", optionsFrom = "world.inventory.names", allowEmpty = true },
	{ cat = "Inventory", kind = "button", label = "Equipar item selecionado", buttonText = "Equipar", action = "Inventory.Equip" },
	{ cat = "Inventory", kind = "info", label = "Informações do equipamento", state = "world.inventory.equipInfo" },
	{ cat = "Inventory", kind = "info", label = "Itens", state = "world.inventory.items" },
	{ cat = "Inventory", kind = "info", label = "Estatísticas do inventário", state = "world.inventory.stats" },

	-- LOJA
	{ cat = "Shop", kind = "header", label = "Loja" },
	{ cat = "Shop", kind = "dropdown", label = "Selecionar loja", action = "Shop.SelectShop", state = "world.shop.selectedShop", optionsFrom = "world.shop.shops", allowEmpty = true, emptyLabel = "Todas" },
	{ cat = "Shop", kind = "dropdown", label = "Categoria", action = "Shop.SetCategory", state = "world.shop.category", options = { "Todos", "Fruta", "Arma", "Estilo de Luta", "Geral" } },
	{ cat = "Shop", kind = "dropdown", label = "Selecionar item", action = "Shop.SelectItem", state = "world.shop.selectedItem", optionsFrom = "world.shop.items", allowEmpty = true },
	{ cat = "Shop", kind = "info", label = "Informações do item", state = "world.shop.itemInfo" },
	{ cat = "Shop", kind = "button", label = "Comprar item selecionado", buttonText = "Comprar", action = "Shop.Buy", valueFrom = "world.shop.selectedItem" },
	{ cat = "Shop", kind = "info", label = "Seu saldo", state = "world.shop.balance" },
	{ cat = "Shop", kind = "info", label = "Catálogo", state = "world.shop.catalog" },
	{ cat = "Shop", kind = "info", label = "Histórico de compras", state = "world.shop.history" },

	-- JOGADOR
	{ cat = "Player", kind = "header", label = "Personagem" },
	{ cat = "Player", kind = "info", label = "Nome", state = "player.name" },
	{ cat = "Player", kind = "info", label = "Vida", state = "player.health" },
	{ cat = "Player", kind = "info", label = "Equipamento atual", state = "player.equippedTool" },
	{ cat = "Player", kind = "info", label = "Raça", state = "player.race" },
	{ cat = "Player", kind = "info", label = "Armas", state = "player.weapons" },
	{ cat = "Player", kind = "info", label = "Frutas", state = "player.fruits" },
	{ cat = "Player", kind = "info", label = "Estilos de luta", state = "player.styles" },
	{ cat = "Player", kind = "header", label = "Estatísticas" },
	{ cat = "Player", kind = "info", label = "Todos os stats", state = "player.rawStats" },
	{ cat = "Player", kind = "info", label = "Atributos", state = "player.attributes" },
	{ cat = "Player", kind = "header", label = "Build" },
	{ cat = "Player", kind = "info", label = "Build atual", state = "player.build" },
	{ cat = "Player", kind = "dropdown", label = "Selecionar build", action = "Player.SetBuild", optionsFrom = "player.builds", emptyMessage = "Nenhuma pasta 'Builds' no jogador" },
	{ cat = "Player", kind = "header", label = "Progressão" },
	{ cat = "Player", kind = "info", label = "Histórico de progressão", state = "player.progression" },
	{ cat = "Player", kind = "info", label = "Missões entregues", state = "player.session.quests" },
	{ cat = "Player", kind = "info", label = "Chefes derrotados", state = "player.session.bossKills" },

	-- EVENTOS
	{ cat = "Event", kind = "header", label = "Eventos" },
	{ cat = "Event", kind = "dropdown", label = "Selecionar evento", action = "Event.Select", state = "world.event.selected", optionsFrom = "world.event.names", allowEmpty = true },
	{ cat = "Event", kind = "info", label = "Rastreador do evento", state = "world.event.info" },
	{ cat = "Event", kind = "info", label = "Progresso do evento", state = "world.event.progress" },
	{ cat = "Event", kind = "info", label = "Recompensas do evento", state = "world.event.rewards" },
	{ cat = "Event", kind = "button", label = "Ir até o evento", buttonText = "Teleportar", action = "Event.Teleport", valueFrom = "world.event.selected" },
	{ cat = "Event", kind = "toggle", label = "Notificações de eventos", action = "Event.SetNotifications", state = "world.event.notifications" },
	{ cat = "Event", kind = "info", label = "Todos os eventos", state = "world.event.all" },
	{ cat = "Event", kind = "info", label = "Eventos por tempo limitado", state = "world.event.limited" },

	-- CONFIGURAÇÕES
	{ cat = "Settings", kind = "header", label = "Aparência e atalhos" },
	{ cat = "Settings", kind = "dropdown", label = "Tema", action = "Settings.SetTheme", state = "settings.theme", optionsFrom = "settings.themes", labelsFrom = "settings.themeLabels" },
	{ cat = "Settings", kind = "dropdown", label = "Atalho para abrir/fechar (PC)", action = "Settings.SetKeybind", state = "settings.keybind", optionsFrom = "settings.keybinds" },
	{ cat = "Settings", kind = "toggle", label = "Notificações", action = "Settings.SetNotifications", state = "settings.notifications" },
	{ cat = "Settings", kind = "button", label = "Salvar configurações", buttonText = "Salvar", action = "Settings.Save" },
	{ cat = "Settings", kind = "button", label = "Restaurar configurações padrão", buttonText = "Restaurar", action = "Settings.Reset", danger = true },
	{ cat = "Settings", kind = "header", label = "Logs do servidor" },
	{ cat = "Settings", kind = "button", label = "Atualizar logs", buttonText = "Ver logs", localCall = function()
		local ok, res = pcall(function()
			return StateRemote:InvokeServer("GetLogs")
		end)
		if ok and typeof(res) == "table" and res.ok then
			logsCache = (#res.logs > 0) and table.concat(res.logs, "\n") or "Nenhum log ainda."
		else
			logsCache = (typeof(res) == "table" and res.message) or "Não foi possível carregar os logs."
		end
	end },
	{ cat = "Settings", kind = "info", label = "Logs", localGet = function() return logsCache end },
	{ cat = "Settings", kind = "info", label = "Versão", localGet = function() return Config.BrandName .. " v" .. Config.Version end },
}

-- ------------------------------------------------------------
-- Menu lateral
-- ------------------------------------------------------------
local categoryButtons: { [string]: TextButton } = {}

local function refreshVisibility()
	local searching = searchText ~= ""
	local needle = string.lower(searchText)
	for _, ctrl in ipairs(controls) do
		local def = ctrl.def
		local visible
		if searching then
			visible = string.find(string.lower(def.label), needle, 1, true) ~= nil
		else
			visible = def.cat == currentCategory
		end
		ctrl.frame.Visible = visible
		if ctrl.listFrame and not visible then
			ctrl.listFrame.Visible = false
		end
	end
	for id, btn in pairs(categoryButtons) do
		local t = theme()
		local active = (not searching) and id == currentCategory
		btn.BackgroundColor3 = active and t.Accent or t.Card
		btn.TextColor3 = active and t.AccentText or t.Text
	end
end

for i, cat in ipairs(CATEGORIES) do
	local btn = new("TextButton", {
		Size = UDim2.new(1, 0, 0, 32),
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		Text = cat.label,
		LayoutOrder = i,
		Parent = sidebar,
	})
	corner(btn, 6)
	categoryButtons[cat.id] = btn
	btn.Activated:Connect(function()
		currentCategory = cat.id
		if searchText ~= "" then
			searchText = ""
			searchBox.Text = ""
		end
		content.CanvasPosition = Vector2.new(0, 0)
		refreshVisibility()
	end)
end

searchBox:GetPropertyChangedSignal("Text"):Connect(function()
	searchText = searchBox.Text
	refreshVisibility()
end)

-- ------------------------------------------------------------
-- Construção dos controles
-- ------------------------------------------------------------
for _, def in ipairs(DEFS) do
	local builder = builders[def.kind]
	if builder then
		builder(def)
	end
end

-- Dropdowns de teleporte: guardam a escolha localmente e enviam a categoria
for _, ctrl in ipairs(controls) do
	local def = ctrl.def
	if def.localState then
		def.localGet = function()
			return localSelections[def.localState]
		end
		def.localSet = function(opt)
			localSelections[def.localState] = opt
			local payload = { value = opt }
			if def.payload then
				for k, v in pairs(def.payload) do
					payload[k] = v
				end
			end
			sendAction(def.action, payload)
			ctrl.update()
		end
	end
end

local function updateAll()
	if not snapshot then
		return
	end
	if snapshot.settings then
		if typeof(snapshot.settings.theme) == "string" and snapshot.settings.theme ~= currentThemeName then
			applyTheme(snapshot.settings.theme)
		end
		if typeof(snapshot.settings.keybind) == "string" then
			currentKeybind = snapshot.settings.keybind
		end
	end
	for _, ctrl in ipairs(controls) do
		if ctrl.update then
			local ok, err = pcall(ctrl.update)
			if not ok then
				warn("[Vórtex-Hub] Erro ao atualizar '" .. tostring(ctrl.def.label) .. "': " .. tostring(err))
			end
		end
	end
	refreshVisibility()
end

-- ------------------------------------------------------------
-- Minimizar / maximizar, arrastar e atalho
-- ------------------------------------------------------------
local function setMinimized(value: boolean)
	minimized = value
	window.Visible = not value
	floatBtn.Visible = value
end

minimizeBtn.Activated:Connect(function()
	setMinimized(true)
end)

local function makeDraggable(handle: GuiObject, target: GuiObject, onClick: (() -> ())?)
	local dragging = false
	local moved = false
	local dragStart = Vector3.new()
	local startPos = UDim2.new()
	handle.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			moved = false
			dragStart = input.Position
			startPos = target.Position
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = input.Position - dragStart
			if delta.Magnitude > 6 then
				moved = true
			end
			target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if dragging and not moved and onClick then
				onClick()
			end
			dragging = false
		end
	end)
end

makeDraggable(topBar, window)
makeDraggable(floatBtn, floatBtn, function()
	setMinimized(false)
end)

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.UserInputType == Enum.UserInputType.Keyboard then
		local ok, key = pcall(function()
			return Enum.KeyCode[currentKeybind]
		end)
		if ok and key and input.KeyCode == key then
			setMinimized(not minimized)
		end
	end
end)

-- ------------------------------------------------------------
-- Resultados e notificações do servidor
-- ------------------------------------------------------------
ActionRemote.OnClientEvent:Connect(function(kind: any, a: any, b: any)
	if kind == "ActionResult" then
		pendingRequests[a] = nil
		if typeof(b) == "table" then
			toast(b.ok and "Vórtex-Hub" or "Atenção", tostring(b.message or ""), b.ok and "success" or "error")
		end
		refreshSoon = true
	elseif kind == "Notify" then
		if typeof(a) == "table" then
			toast(tostring(a.title or "Vórtex-Hub"), tostring(a.text or ""), a.kind)
		end
	end
end)

-- ------------------------------------------------------------
-- Inicialização e atualização periódica
-- ------------------------------------------------------------
applyTheme(currentThemeName)
refreshVisibility()

if fetchSnapshot() then
	updateAll()
end
toast(Config.BrandName, "Painel carregado. Use o atalho " .. currentKeybind .. " no PC ou o botão VH.", "info")

task.spawn(function()
	while gui.Parent do
		task.wait(refreshSoon and 0.15 or 1.5)
		refreshSoon = false
		if fetchSnapshot() then
			updateAll()
		end
	end
end)
