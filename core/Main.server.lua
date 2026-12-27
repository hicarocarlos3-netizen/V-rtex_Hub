-- ============================================================
-- Vórtex-Hub | Main (Script)
-- Local: ServerScriptService/VortexHubServer (renomeie este Script para "Main")
-- Os módulos ficam dentro deste Script, na pasta "Modules".
--
-- Servidor: cria os remotes, autoriza, limita frequência,
-- registra logs, salva configurações (DataStore com pcall),
-- distribui as ações para os módulos e roda o loop de automação.
-- ============================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")

local HubFolder = ReplicatedStorage:WaitForChild("VortexHub", 30)
if not HubFolder then
	warn("[Vórtex-Hub] Pasta ReplicatedStorage/VortexHub não encontrada. Veja o LEIA-ME.")
	return
end
local Config = require(HubFolder:WaitForChild("Config"))
local Themes = require(HubFolder:WaitForChild("Themes"))
local Bridge = require(HubFolder:WaitForChild("GameBridge"))

-- ------------------------------------------------------------
-- Remotes
-- ------------------------------------------------------------
local remotes = ReplicatedStorage:FindFirstChild("VortexHubRemotes")
if not remotes then
	remotes = Instance.new("Folder")
	remotes.Name = "VortexHubRemotes"
	remotes.Parent = ReplicatedStorage
end

local function ensureRemote(name: string, className: string): Instance
	local r = remotes:FindFirstChild(name)
	if r and r.ClassName == className then
		return r
	end
	if r then
		r:Destroy()
	end
	local n = Instance.new(className)
	n.Name = name
	n.Parent = remotes
	return n
end

local ActionRemote = ensureRemote("ActionRemote", "RemoteEvent") :: RemoteEvent
local StateRemote = ensureRemote("StateRemote", "RemoteFunction") :: RemoteFunction

-- ------------------------------------------------------------
-- Logs
-- ------------------------------------------------------------
local logs = {}
local function Log(player: Player?, action: string, detail: any)
	table.insert(logs, {
		time = os.time(),
		user = player and player.Name or "sistema",
		action = action,
		detail = tostring(detail or ""),
	})
	while #logs > Config.LogLimit do
		table.remove(logs, 1)
	end
	print(string.format("[Vórtex-Hub] %s | %s | %s", player and player.Name or "sistema", action, tostring(detail or "")))
end

-- ------------------------------------------------------------
-- Autorização
-- ------------------------------------------------------------
local gamepassCache: { [Player]: boolean } = {}

local function IsAdmin(player: Player): boolean
	if Config.AllowGameCreator and game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId then
		return true
	end
	for _, id in ipairs(Config.AdminUserIds) do
		if player.UserId == id then
			return true
		end
	end
	return false
end

local function IsAuthorized(player: Player): boolean
	if RunService:IsStudio() and Config.AllowAllInStudio then
		return true
	end
	if IsAdmin(player) then
		return true
	end
	if Config.RequireGamepass and Config.GamepassId > 0 then
		if gamepassCache[player] ~= nil then
			return gamepassCache[player]
		end
		local ok, owns = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, Config.GamepassId)
		end)
		gamepassCache[player] = ok and owns == true
		return gamepassCache[player]
	end
	return false
end

-- ------------------------------------------------------------
-- Sessões e configurações
-- ------------------------------------------------------------
local function defaultSettings()
	return {
		theme = Config.DefaultTheme,
		keybind = Config.DefaultKeybind,
		notifications = true,
		farm = {
			mode = "Nearest",
			selected = "",
			weapon = "",
			skill = "",
			combo = "M1,M1,M1",
			distance = Config.Combat.DefaultDistance,
			autoSwitch = true,
			autoResume = true,
		},
		seaNotifications = true,
		eventNotifications = true,
		favorites = {},
		customLocations = {},
	}
end

local sessions: { [Player]: any } = {}

local function newSession(player: Player)
	return {
		joinedAt = os.clock(),
		settings = defaultSettings(),
		settingsDirty = false,
		farm = {
			enabled = false,
			resumeWanted = false,
			mode = "Nearest",
			selected = "",
			weapon = "",
			skill = "",
			combo = "M1,M1,M1",
			distance = Config.Combat.DefaultDistance,
			autoSwitch = true,
			autoResume = true,
			status = "Parado",
			currentTarget = "—",
			targetInstance = nil,
			lastTargetName = nil,
			waitingSwitch = false,
			kills = 0,
			reason = "",
		},
		quest = {
			autoAccept = false,
			autoComplete = false,
			autoTurnIn = false,
			autoLevel = false,
			autoBoss = false,
			repeater = false,
			selected = "",
			region = "",
			npc = "",
			active = nil,
			cycle = 0,
			history = {},
		},
		combat = {
			autoAttack = false,
			autoSkill = false,
			skillPriority = "",
			target = "",
			bossTarget = "",
			training = false,
			arena = false,
			damage = 0,
			hits = 0,
			skillHits = 0,
			lastAttack = 0,
			lastSkill = 0,
			comboIndex = 0,
		},
		mastery = {
			training = false,
			target = "",
			gained = 0,
			lastSeen = {},
			killsByTool = {},
		},
		fruit = { selected = "", compare = "", skill = "", skillConfig = {} },
		raid = { selected = "", active = nil, kills = 0, goal = 0, completed = false, cycle = 0, history = {}, startedAt = 0 },
		sea = { selected = "", notifications = true },
		event = { selected = "", notifications = true },
		inventory = { filter = "Todos", search = "", selected = "" },
		shop = { selectedShop = "", category = "Todos", selectedItem = "", history = {} },
		stats = { kills = 0, bossKills = 0, damage = 0, questsCompleted = 0, purchases = 0, teleports = 0, drops = 0, fruitsCollected = 0 },
		progression = {},
		bossHistory = {},
		collectedItems = {},
		previousPosition = nil,
		locks = {},
		lastAction = 0,
	}
end

local function GetSession(player: Player)
	return sessions[player]
end

local function AddHistory(player: Player, _kind: string, text: string)
	local s = sessions[player]
	if not s then
		return
	end
	table.insert(s.progression, 1, os.date("%H:%M:%S") .. " - " .. text)
	while #s.progression > Config.HistoryLimit do
		table.remove(s.progression)
	end
end

-- Trava anti-duplicação. ttl opcional (segundos) permite reutilizar depois.
local function ClaimLock(player: Player, key: string, ttl: number?): boolean
	local s = sessions[player]
	if not s then
		return false
	end
	local now = os.clock()
	local existing = s.locks[key]
	if existing then
		if existing == true then
			return false
		end
		if typeof(existing) == "number" and now < existing then
			return false
		end
	end
	s.locks[key] = ttl and (now + ttl) or true
	return true
end

local function Notify(player: Player, title: string, text: string, kind: string?)
	local s = sessions[player]
	if s and not s.settings.notifications then
		return
	end
	ActionRemote:FireClient(player, "Notify", { title = title, text = text, kind = kind or "info" })
end

-- ------------------------------------------------------------
-- DataStore (protegido com pcall)
-- ------------------------------------------------------------
local store = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DataStoreName)
	end)
	if ok then
		store = result
	else
		warn("[Vórtex-Hub] DataStore indisponível: " .. tostring(result))
	end
end

local function sanitizeLocations(list: any): { any }
	local out = {}
	if typeof(list) ~= "table" then
		return out
	end
	for _, loc in ipairs(list) do
		if typeof(loc) == "table" and typeof(loc.name) == "string" and typeof(loc.x) == "number" and typeof(loc.y) == "number" and typeof(loc.z) == "number" then
			table.insert(out, { name = string.sub(loc.name, 1, 32), x = loc.x, y = loc.y, z = loc.z })
			if #out >= Config.MaxSavedLocations then
				break
			end
		end
	end
	return out
end

local function isAllowedKeybind(k: any): boolean
	if typeof(k) ~= "string" then
		return false
	end
	for _, a in ipairs(Config.AllowedKeybinds) do
		if a == k then
			return true
		end
	end
	return false
end

local function applyLoadedSettings(s, data)
	if typeof(data) ~= "table" then
		return
	end
	local st = s.settings
	if typeof(data.theme) == "string" and Themes.List[data.theme] then
		st.theme = data.theme
	end
	if isAllowedKeybind(data.keybind) then
		st.keybind = data.keybind
	end
	if typeof(data.notifications) == "boolean" then
		st.notifications = data.notifications
	end
	if typeof(data.farm) == "table" then
		local f = data.farm
		if typeof(f.mode) == "string" then st.farm.mode = f.mode end
		if typeof(f.selected) == "string" then st.farm.selected = string.sub(f.selected, 1, 64) end
		if typeof(f.weapon) == "string" then st.farm.weapon = string.sub(f.weapon, 1, 64) end
		if typeof(f.skill) == "string" then st.farm.skill = string.sub(f.skill, 1, 64) end
		if typeof(f.combo) == "string" then st.farm.combo = string.sub(f.combo, 1, 120) end
		if typeof(f.distance) == "number" then
			st.farm.distance = math.clamp(math.floor(f.distance), Config.Combat.MinDistance, Config.Combat.MaxDistance)
		end
		if typeof(f.autoSwitch) == "boolean" then st.farm.autoSwitch = f.autoSwitch end
		if typeof(f.autoResume) == "boolean" then st.farm.autoResume = f.autoResume end
	end
	if typeof(data.seaNotifications) == "boolean" then st.seaNotifications = data.seaNotifications end
	if typeof(data.eventNotifications) == "boolean" then st.eventNotifications = data.eventNotifications end
	st.favorites = sanitizeLocations(data.favorites)
	st.customLocations = sanitizeLocations(data.customLocations)

	-- aplica nas configurações de execução (sem ligar automações)
	for k, v in pairs(st.farm) do
		s.farm[k] = v
	end
	s.sea.notifications = st.seaNotifications
	s.event.notifications = st.eventNotifications
end

local function syncSettingsFromRuntime(s)
	local st = s.settings
	st.farm.mode = s.farm.mode
	st.farm.selected = s.farm.selected
	st.farm.weapon = s.farm.weapon
	st.farm.skill = s.farm.skill
	st.farm.combo = s.farm.combo
	st.farm.distance = s.farm.distance
	st.farm.autoSwitch = s.farm.autoSwitch
	st.farm.autoResume = s.farm.autoResume
	st.seaNotifications = s.sea.notifications
	st.eventNotifications = s.event.notifications
end

local function LoadSettings(player: Player)
	local s = sessions[player]
	if not s or not store then
		return
	end
	local ok, data = pcall(function()
		return store:GetAsync("u_" .. player.UserId)
	end)
	if ok then
		if sessions[player] == s then
			applyLoadedSettings(s, data)
		end
	else
		Log(player, "DataStore.Load", "falhou: " .. tostring(data))
	end
end

local function SaveSettings(player: Player): (boolean, string)
	local s = sessions[player]
	if not s then
		return false, "Sessão não encontrada."
	end
	syncSettingsFromRuntime(s)
	if not store then
		return false, "DataStore indisponível (ative o acesso a API Services). Configurações mantidas nesta sessão."
	end
	local snapshot = s.settings
	local ok, err = pcall(function()
		store:SetAsync("u_" .. player.UserId, snapshot)
	end)
	s.settingsDirty = false
	if ok then
		return true, "Configurações salvas."
	end
	Log(player, "DataStore.Save", "falhou: " .. tostring(err))
	return false, "Não foi possível salvar agora (DataStore). As configurações continuam valendo nesta sessão."
end

local function MarkSettingsDirty(player: Player)
	local s = sessions[player]
	if s then
		s.settingsDirty = true
	end
end

-- ------------------------------------------------------------
-- Módulos
-- ------------------------------------------------------------
local ModulesFolder = script:WaitForChild("Modules", 10)
if not ModulesFolder then
	warn("[Vórtex-Hub] Pasta Modules não encontrada dentro do Script Main.")
	return
end

local ctx: any = {
	Config = Config,
	Themes = Themes,
	Bridge = Bridge,
	Log = Log,
	Notify = Notify,
	GetSession = GetSession,
	AddHistory = AddHistory,
	ClaimLock = ClaimLock,
	MarkSettingsDirty = MarkSettingsDirty,
	IsAdmin = IsAdmin,
	IsAuthorized = IsAuthorized,
	Modules = {},
}

local moduleNames = { "PlayerInfoModule", "AutoFarmModule", "QuestModule", "CombatBossModule", "TeleportModule", "WorldSystemsModule" }
for _, name in ipairs(moduleNames) do
	local m = ModulesFolder:FindFirstChild(name)
	if m and m:IsA("ModuleScript") then
		local ok, result = pcall(require, m)
		if ok then
			ctx.Modules[name] = result
		else
			warn("[Vórtex-Hub] Erro ao carregar " .. name .. ": " .. tostring(result))
		end
	else
		warn("[Vórtex-Hub] Módulo ausente: " .. name)
	end
end
for _, name in ipairs(moduleNames) do
	local mod = ctx.Modules[name]
	if mod and mod.Init then
		mod.Init(ctx)
	end
end

-- Ações de configurações
local SettingsActions = {}

SettingsActions["Settings.SetTheme"] = function(player, payload)
	local s = sessions[player]
	local v = payload and payload.value
	if typeof(v) ~= "string" or not Themes.List[v] then
		return { ok = false, message = "Tema inválido." }
	end
	s.settings.theme = v
	MarkSettingsDirty(player)
	return { ok = true, message = "Tema: " .. (Themes.Labels[v] or v) }
end

SettingsActions["Settings.SetKeybind"] = function(player, payload)
	local s = sessions[player]
	local v = payload and payload.value
	if not isAllowedKeybind(v) then
		return { ok = false, message = "Tecla inválida." }
	end
	s.settings.keybind = v
	MarkSettingsDirty(player)
	return { ok = true, message = "Atalho: " .. v }
end

SettingsActions["Settings.SetNotifications"] = function(player, payload)
	local s = sessions[player]
	local v = payload and payload.value
	if typeof(v) ~= "boolean" then
		return { ok = false, message = "Valor inválido." }
	end
	s.settings.notifications = v
	MarkSettingsDirty(player)
	return { ok = true, message = "Notificações" .. (v and ": LIGADAS" or ": DESLIGADAS") }
end

SettingsActions["Settings.Save"] = function(player, _payload)
	local ok, msg = SaveSettings(player)
	Log(player, "Settings.Save", msg)
	return { ok = ok, message = msg }
end

SettingsActions["Settings.Reset"] = function(player, _payload)
	local s = sessions[player]
	local fav, custom = s.settings.favorites, s.settings.customLocations
	s.settings = defaultSettings()
	s.settings.favorites = fav
	s.settings.customLocations = custom
	for k, v in pairs(s.settings.farm) do
		s.farm[k] = v
	end
	s.sea.notifications = true
	s.event.notifications = true
	MarkSettingsDirty(player)
	Log(player, "Settings.Reset", "")
	return { ok = true, message = "Configurações restauradas para o padrão." }
end

local function findAction(action: string)
	if SettingsActions[action] then
		return SettingsActions[action]
	end
	for _, name in ipairs(moduleNames) do
		local mod = ctx.Modules[name]
		if mod and mod.Actions and mod.Actions[action] then
			return mod.Actions[action]
		end
	end
	return nil
end

-- ------------------------------------------------------------
-- Recepção de ações
-- ------------------------------------------------------------
local function rateLimited(player: Player): boolean
	local s = sessions[player]
	if not s then
		return true
	end
	local now = os.clock()
	if now - s.lastAction < Config.ActionCooldown then
		return true
	end
	s.lastAction = now
	return false
end

ActionRemote.OnServerEvent:Connect(function(player: Player, action: any, payload: any, requestId: any)
	if typeof(action) ~= "string" or #action > 64 then
		return
	end
	if payload ~= nil and typeof(payload) ~= "table" then
		return
	end
	if not IsAuthorized(player) then
		Log(player, "Negado", action)
		ActionRemote:FireClient(player, "ActionResult", requestId, { ok = false, message = "Você não tem permissão para usar o Vórtex-Hub." })
		return
	end
	if not sessions[player] then
		return
	end
	if rateLimited(player) then
		ActionRemote:FireClient(player, "ActionResult", requestId, { ok = false, message = "Muitas ações em sequência, aguarde." })
		return
	end
	local handler = findAction(action)
	if not handler then
		Log(player, "Ação desconhecida", action)
		ActionRemote:FireClient(player, "ActionResult", requestId, { ok = false, message = "Ação desconhecida: " .. action })
		return
	end
	local ok, result = pcall(handler, player, payload or {})
	if not ok then
		Log(player, "Erro", action .. ": " .. tostring(result))
		result = { ok = false, message = "Erro interno ao executar: " .. action }
	end
	if typeof(result) ~= "table" then
		result = { ok = true, message = "OK" }
	end
	ActionRemote:FireClient(player, "ActionResult", requestId, result)
end)

local function safeState(modName: string, player: Player)
	local mod = ctx.Modules[modName]
	if not mod or not mod.GetState then
		return {}
	end
	local ok, result = pcall(mod.GetState, player)
	if ok then
		return result
	end
	Log(player, "Erro de estado", modName .. ": " .. tostring(result))
	return { error = "Falha ao ler " .. modName }
end

StateRemote.OnServerInvoke = function(player: Player, request: any)
	if typeof(request) ~= "string" then
		return { authorized = false, message = "Pedido inválido." }
	end
	if request == "CheckAccess" then
		return { authorized = IsAuthorized(player), brand = Config.BrandName, version = Config.Version }
	end
	if not IsAuthorized(player) then
		return { authorized = false, message = "Você não tem permissão para usar o Vórtex-Hub." }
	end
	local s = sessions[player]
	if not s then
		sessions[player] = newSession(player)
		s = sessions[player]
	end
	if request == "GetSnapshot" then
		local folderStatus = {}
		local okF, fs = pcall(Bridge.GetFolderStatus)
		if okF then
			folderStatus = fs
		end
		return {
			authorized = true,
			isAdmin = IsAdmin(player) or (RunService:IsStudio() and Config.AllowAllInStudio),
			brand = Config.BrandName,
			version = Config.Version,
			settings = {
				theme = s.settings.theme,
				keybind = s.settings.keybind,
				notifications = s.settings.notifications,
				themes = Themes.Order,
				themeLabels = Themes.Labels,
				keybinds = Config.AllowedKeybinds,
			},
			player = safeState("PlayerInfoModule", player),
			farm = safeState("AutoFarmModule", player),
			quest = safeState("QuestModule", player),
			combat = safeState("CombatBossModule", player),
			teleport = safeState("TeleportModule", player),
			world = safeState("WorldSystemsModule", player),
			folderStatus = folderStatus,
		}
	elseif request == "GetLogs" then
		if not (IsAdmin(player) or (RunService:IsStudio() and Config.AllowAllInStudio)) then
			return { ok = false, message = "Apenas administradores." }
		end
		local out = {}
		for i = #logs, math.max(1, #logs - 40), -1 do
			local l = logs[i]
			table.insert(out, string.format("%s | %s | %s | %s", os.date("%H:%M:%S", l.time), l.user, l.action, l.detail))
		end
		return { ok = true, logs = out }
	end
	return { ok = false, message = "Pedido desconhecido." }
end

-- ------------------------------------------------------------
-- Jogadores
-- ------------------------------------------------------------
local function onCharacter(player: Player)
	local farmMod = ctx.Modules.AutoFarmModule
	if farmMod and farmMod.OnCharacter then
		task.defer(function()
			local char = player.Character
			if char then
				char:WaitForChild("HumanoidRootPart", 10)
			end
			farmMod.OnCharacter(player)
		end)
	end
end

local function onPlayerAdded(player: Player)
	if sessions[player] then
		return
	end
	sessions[player] = newSession(player)
	task.spawn(LoadSettings, player)
	player.CharacterAdded:Connect(function()
		onCharacter(player)
	end)
	if player.Character then
		onCharacter(player)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, p)
end

Players.PlayerRemoving:Connect(function(player)
	local s = sessions[player]
	if s and s.settingsDirty then
		SaveSettings(player)
	end
	for _, name in ipairs(moduleNames) do
		local mod = ctx.Modules[name]
		if mod and mod.Cleanup then
			pcall(mod.Cleanup, player)
		end
	end
	sessions[player] = nil
	gamepassCache[player] = nil
end)

game:BindToClose(function()
	for player, s in pairs(sessions) do
		if s.settingsDirty then
			SaveSettings(player)
		end
	end
end)

-- ------------------------------------------------------------
-- Loop de automação
-- ------------------------------------------------------------
task.spawn(function()
	local notifyTimer = 0
	while true do
		task.wait(Config.Combat.LoopInterval)
		local farmMod = ctx.Modules.AutoFarmModule
		for player, _ in pairs(sessions) do
			if player.Parent and farmMod and IsAuthorized(player) then
				local ok, err = pcall(farmMod.Step, player)
				if not ok then
					Log(player, "Erro no loop", err)
				end
			end
		end
		notifyTimer += Config.Combat.LoopInterval
		if notifyTimer >= 5 then
			notifyTimer = 0
			local world = ctx.Modules.WorldSystemsModule
			if world and world.CheckNotifications then
				pcall(world.CheckNotifications)
			end
		end
	end
end)

-- Salvamento periódico das configurações alteradas
task.spawn(function()
	while true do
		task.wait(120)
		for player, s in pairs(sessions) do
			if s.settingsDirty then
				SaveSettings(player)
			end
		end
	end
end)

Log(nil, "Iniciado", Config.BrandName .. " v" .. Config.Version)
