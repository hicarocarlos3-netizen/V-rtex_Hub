-- ============================================================
-- Vórtex-Hub | GameBridge (ModuleScript)
-- Local: ReplicatedStorage/VortexHub/GameBridge
--
-- Camada de adaptação entre o hub e o SEU mapa.
-- Descobre pastas reais do Workspace, stats (leaderstats ou
-- Attributes) e lê atributos dos objetos. Se algo ainda não
-- existir no mapa, devolve listas vazias e uma mensagem clara.
--
-- Para conectar o hub ao seu mapa, normalmente basta ajustar
-- os nomes em Config.lua.
-- ============================================================

local Workspace = game:GetService("Workspace")
local ServerStorage = game:GetService("ServerStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local RunService = game:GetService("RunService")

local Config = require(script.Parent:WaitForChild("Config"))

local GameBridge = {}

-- ------------------------------------------------------------
-- Utilidades
-- ------------------------------------------------------------
local function readAttr(inst: Instance?, names: { string }): any
	if not inst then
		return nil
	end
	for _, n in ipairs(names) do
		local v = inst:GetAttribute(n)
		if v ~= nil then
			return v
		end
	end
	-- Também aceita Values filhos (IntValue, NumberValue, StringValue, BoolValue)
	for _, n in ipairs(names) do
		local child = inst:FindFirstChild(n)
		if child and child:IsA("ValueBase") then
			return (child :: any).Value
		end
	end
	return nil
end

function GameBridge.ReadAttribute(inst: Instance?, key: string): any
	local names = Config.Attributes[key]
	if not names then
		return nil
	end
	return readAttr(inst, names)
end

local function toNumber(v: any): number?
	if typeof(v) == "number" then
		return v
	end
	if typeof(v) == "string" then
		return tonumber(v)
	end
	return nil
end

GameBridge.ToNumber = toNumber

-- ------------------------------------------------------------
-- Pastas do Workspace
-- ------------------------------------------------------------
local folderCache: { [string]: Instance } = {}

function GameBridge.GetFolder(key: string): Instance?
	local cached = folderCache[key]
	if cached and cached:IsDescendantOf(Workspace) then
		return cached
	end
	folderCache[key] = nil

	local names = Config.FolderAliases[key] or { Config.Folders[key] }
	-- 1) filho direto do Workspace
	for _, name in ipairs(names) do
		local direct = Workspace:FindFirstChild(name)
		if direct then
			folderCache[key] = direct
			return direct
		end
	end
	-- 2) qualquer nível dentro do Workspace
	for _, name in ipairs(names) do
		local deep = Workspace:FindFirstChild(name, true)
		if deep then
			folderCache[key] = deep
			return deep
		end
	end
	return nil
end

function GameBridge.GetFolderStatus(): { [string]: { found: boolean, path: string, count: number, message: string } }
	local status = {}
	for key, name in pairs(Config.Folders) do
		local folder = GameBridge.GetFolder(key)
		if folder then
			status[key] = {
				found = true,
				path = folder:GetFullName(),
				count = #folder:GetChildren(),
				message = string.format("%s encontrada (%d itens)", folder.Name, #folder:GetChildren()),
			}
		else
			status[key] = {
				found = false,
				path = "",
				count = 0,
				message = string.format("Pasta '%s' não encontrada no Workspace", tostring(name)),
			}
		end
	end
	return status
end

-- ------------------------------------------------------------
-- Posição de objetos
-- ------------------------------------------------------------
function GameBridge.GetPosition(inst: Instance?): Vector3?
	if not inst then
		return nil
	end
	if inst:IsA("BasePart") then
		return inst.Position
	end
	if inst:IsA("Model") then
		local root = inst:FindFirstChild("HumanoidRootPart") or inst.PrimaryPart
		if root and root:IsA("BasePart") then
			return root.Position
		end
		local ok, pivot = pcall(function()
			return inst:GetPivot()
		end)
		if ok and pivot then
			return pivot.Position
		end
	end
	if inst:IsA("Attachment") then
		return inst.WorldPosition
	end
	local part = inst:FindFirstChildWhichIsA("BasePart", true)
	if part then
		return part.Position
	end
	-- Pasta: usa posição de um filho
	for _, child in ipairs(inst:GetChildren()) do
		if child:IsA("BasePart") or child:IsA("Model") then
			local p = GameBridge.GetPosition(child)
			if p then
				return p
			end
		end
	end
	return nil
end

-- ------------------------------------------------------------
-- Vida de NPCs (Humanoid ou Attribute)
-- ------------------------------------------------------------
function GameBridge.GetHealth(model: Instance): (number?, number?, Humanoid?)
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum then
		return hum.Health, hum.MaxHealth, hum
	end
	local h = toNumber(GameBridge.ReadAttribute(model, "Health"))
	if h then
		return h, nil, nil
	end
	return nil, nil, nil
end

function GameBridge.IsAlive(model: Instance): boolean
	if not model.Parent then
		return false
	end
	local h = GameBridge.GetHealth(model)
	if h == nil then
		-- Sem vida detectável: considera presente (não atacável por dano)
		return true
	end
	return h > 0
end

-- Aplica dano no servidor. Retorna o dano realmente aplicado.
function GameBridge.ApplyDamage(model: Instance, amount: number): number
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum then
		if hum.Health <= 0 then
			return 0
		end
		local before = hum.Health
		hum:TakeDamage(amount)
		return math.max(0, before - hum.Health)
	end
	-- NPC sem Humanoid: usa Attribute de vida, se existir
	for _, n in ipairs(Config.Attributes.Health) do
		local v = toNumber(model:GetAttribute(n))
		if v then
			local newValue = math.max(0, v - amount)
			model:SetAttribute(n, newValue)
			return v - newValue
		end
	end
	return 0
end

-- ------------------------------------------------------------
-- Listagem de objetos de uma pasta
-- ------------------------------------------------------------
export type Entry = {
	name: string,
	path: string,
	level: number?,
	position: Vector3?,
	alive: boolean,
	health: number?,
	maxHealth: number?,
	instance: Instance,
}

local function listFolder(key: string, onlyAlive: boolean?): { Entry }
	local result: { Entry } = {}
	local folder = GameBridge.GetFolder(key)
	if not folder then
		return result
	end
	for _, child in ipairs(folder:GetChildren()) do
		if child:IsA("Model") or child:IsA("BasePart") or child:IsA("Folder") or child:IsA("Tool") or child:IsA("Configuration") then
			-- Ignora personagens de jogadores que estejam dentro da pasta
			local isPlayerChar = child:IsA("Model") and game:GetService("Players"):GetPlayerFromCharacter(child) ~= nil
			if not isPlayerChar then
				local alive = GameBridge.IsAlive(child)
				if (not onlyAlive) or alive then
					local h, mh = GameBridge.GetHealth(child)
					table.insert(result, {
						name = child.Name,
						path = child:GetFullName(),
						level = toNumber(GameBridge.ReadAttribute(child, "Level")),
						position = GameBridge.GetPosition(child),
						alive = alive,
						health = h,
						maxHealth = mh,
						instance = child,
					})
				end
			end
		end
	end
	return result
end

function GameBridge.ListEnemies(onlyAlive: boolean?): { Entry }
	return listFolder("Enemies", onlyAlive)
end
function GameBridge.ListBosses(onlyAlive: boolean?): { Entry }
	return listFolder("Bosses", onlyAlive)
end
function GameBridge.ListIslands(): { Entry }
	return listFolder("Islands", false)
end
function GameBridge.ListNPCs(): { Entry }
	return listFolder("NPCs", false)
end
function GameBridge.ListShops(): { Entry }
	return listFolder("Shops", false)
end
function GameBridge.ListFruits(): { Entry }
	return listFolder("Fruits", false)
end
function GameBridge.ListRaids(): { Entry }
	return listFolder("Raids", false)
end
function GameBridge.ListSeaEvents(): { Entry }
	return listFolder("SeaEvents", false)
end
function GameBridge.ListEvents(): { Entry }
	return listFolder("Events", false)
end
function GameBridge.ListDrops(): { Entry }
	return listFolder("Drops", false)
end
function GameBridge.ListTrainingAreas(): { Entry }
	return listFolder("Training", false)
end

-- Nomes únicos (para dropdowns)
function GameBridge.UniqueNames(entries: { Entry }): { string }
	local seen = {}
	local names = {}
	for _, e in ipairs(entries) do
		if not seen[e.name] then
			seen[e.name] = true
			table.insert(names, e.name)
		end
	end
	table.sort(names)
	return names
end

-- Encontra um objeto pelo nome dentro de uma pasta
function GameBridge.FindInFolder(key: string, name: string): Instance?
	local folder = GameBridge.GetFolder(key)
	if not folder then
		return nil
	end
	return folder:FindFirstChild(name)
end

-- ------------------------------------------------------------
-- Missões
-- ------------------------------------------------------------
export type QuestInfo = {
	name: string,
	giver: string?,
	region: string?,
	target: string?,
	targetCount: number,
	minLevel: number,
	isBoss: boolean,
	rewardMoney: number?,
	rewardXP: number?,
	rewardFragments: number?,
	instance: Instance,
}

function GameBridge.ListQuests(): { QuestInfo }
	local quests: { QuestInfo } = {}
	local folder = GameBridge.GetFolder("Quests")
	local sources: { Instance } = {}
	if folder then
		for _, c in ipairs(folder:GetChildren()) do
			table.insert(sources, c)
		end
	end
	-- Também detecta missões definidas como filhos "Quest" ou atributo Quest em NPCs
	local npcs = GameBridge.GetFolder("NPCs")
	if npcs then
		for _, npc in ipairs(npcs:GetChildren()) do
			local q = npc:FindFirstChild("Quest") or npc:FindFirstChild("Quests")
			if q then
				if q:IsA("Folder") or q:IsA("Model") then
					for _, sub in ipairs(q:GetChildren()) do
						table.insert(sources, sub)
					end
				else
					table.insert(sources, q)
				end
			elseif npc:GetAttribute("Quest") ~= nil or npc:GetAttribute("QuestTarget") ~= nil then
				table.insert(sources, npc)
			end
		end
	end

	local seen = {}
	for _, inst in ipairs(sources) do
		local name = inst.Name
		if inst:IsA("StringValue") and inst.Value ~= "" then
			name = inst.Value
		end
		local attrQuest = inst:GetAttribute("Quest")
		if typeof(attrQuest) == "string" and attrQuest ~= "" then
			name = attrQuest
		end
		if not seen[name] then
			seen[name] = true
			local giver = GameBridge.ReadAttribute(inst, "Giver")
			if giver == nil and inst.Parent and inst.Parent.Parent and npcs and inst.Parent.Parent == npcs then
				giver = inst.Parent.Parent.Name
			end
			if giver == nil and npcs and inst.Parent == npcs then
				giver = inst.Name
			end
			local target = GameBridge.ReadAttribute(inst, "Target") or inst:GetAttribute("QuestTarget")
			local isBossAttr = GameBridge.ReadAttribute(inst, "IsBoss")
			local isBoss = isBossAttr == true
			if not isBoss and typeof(target) == "string" and GameBridge.FindInFolder("Bosses", target) then
				isBoss = true
			end
			table.insert(quests, {
				name = name,
				giver = giver and tostring(giver) or nil,
				region = (function()
					local r = GameBridge.ReadAttribute(inst, "Region")
					return r and tostring(r) or nil
				end)(),
				target = target and tostring(target) or nil,
				targetCount = toNumber(GameBridge.ReadAttribute(inst, "TargetCount")) or Config.Rewards.DefaultQuestTargetCount,
				minLevel = toNumber(GameBridge.ReadAttribute(inst, "MinLevel")) or 0,
				isBoss = isBoss,
				rewardMoney = toNumber(GameBridge.ReadAttribute(inst, "RewardMoney")),
				rewardXP = toNumber(GameBridge.ReadAttribute(inst, "RewardXP")),
				rewardFragments = toNumber(GameBridge.ReadAttribute(inst, "RewardFragments")),
				instance = inst,
			})
		end
	end
	table.sort(quests, function(a, b)
		if a.minLevel == b.minLevel then
			return a.name < b.name
		end
		return a.minLevel < b.minLevel
	end)
	return quests
end

function GameBridge.GetQuest(name: string): QuestInfo?
	for _, q in ipairs(GameBridge.ListQuests()) do
		if q.name == name then
			return q
		end
	end
	return nil
end

-- ------------------------------------------------------------
-- Lojas e itens
-- ------------------------------------------------------------
export type ShopItem = {
	name: string,
	shop: string,
	price: number?,
	currency: string?,
	stock: number?,
	category: string,
	instance: Instance,
}

local function inferCategory(inst: Instance, shopName: string): string
	local c = GameBridge.ReadAttribute(inst, "Category")
	if typeof(c) == "string" and c ~= "" then
		return c
	end
	local lower = string.lower(inst.Name .. " " .. shopName)
	if string.find(lower, "fruit") or string.find(lower, "fruta") then
		return "Fruta"
	end
	if string.find(lower, "style") or string.find(lower, "estilo") or string.find(lower, "fight") or string.find(lower, "lut") then
		return "Estilo de Luta"
	end
	if string.find(lower, "sword") or string.find(lower, "espada") or string.find(lower, "weapon") or string.find(lower, "arma") or string.find(lower, "gun") then
		return "Arma"
	end
	if inst:IsA("Tool") then
		return "Arma"
	end
	return "Geral"
end

function GameBridge.ListShopItems(shopFilter: string?): { ShopItem }
	local items: { ShopItem } = {}
	local folder = GameBridge.GetFolder("Shops")
	if not folder then
		return items
	end
	for _, shop in ipairs(folder:GetChildren()) do
		if (not shopFilter) or shopFilter == "" or shop.Name == shopFilter then
			local children = shop:GetChildren()
			-- Se a loja não tem filhos, ela mesma pode ser um item (ex.: Tool solto)
			if #children == 0 and (shop:IsA("Tool") or GameBridge.ReadAttribute(shop, "Price") ~= nil) then
				children = { shop }
			end
			for _, item in ipairs(children) do
				if not item:IsA("BasePart") or GameBridge.ReadAttribute(item, "Price") ~= nil then
					if not (item:IsA("Script") or item:IsA("LocalScript") or item:IsA("ModuleScript")) then
						table.insert(items, {
							name = item.Name,
							shop = shop.Name,
							price = toNumber(GameBridge.ReadAttribute(item, "Price")),
							currency = (function()
								local c = GameBridge.ReadAttribute(item, "Currency")
								return c and tostring(c) or nil
							end)(),
							stock = toNumber(GameBridge.ReadAttribute(item, "Stock")),
							category = inferCategory(item, shop.Name),
							instance = item,
						})
					end
				end
			end
		end
	end
	return items
end

-- ------------------------------------------------------------
-- Stats do jogador
-- ------------------------------------------------------------
local function findStatValue(player: Player, key: string): ValueBase?
	local ls = player:FindFirstChild("leaderstats")
	local names = Config.StatNames[key] or {}
	for _, n in ipairs(names) do
		if ls then
			local v = ls:FindFirstChild(n)
			if v and v:IsA("ValueBase") then
				return v
			end
		end
		local direct = player:FindFirstChild(n)
		if direct and direct:IsA("ValueBase") then
			return direct
		end
		-- stats dentro de uma pasta "Data" / "Stats" / "PlayerData"
		for _, folderName in ipairs({ "Data", "Stats", "PlayerData", "Dados" }) do
			local f = player:FindFirstChild(folderName)
			if f then
				local v = f:FindFirstChild(n)
				if v and v:IsA("ValueBase") then
					return v
				end
			end
		end
	end
	return nil
end

function GameBridge.GetStat(player: Player, key: string): any
	local v = findStatValue(player, key)
	if v then
		return (v :: any).Value
	end
	for _, n in ipairs(Config.StatNames[key] or {}) do
		local a = player:GetAttribute(n)
		if a ~= nil then
			return a
		end
	end
	return nil
end

-- Soma um valor a um stat existente. Retorna true se conseguiu.
function GameBridge.AddStat(player: Player, key: string, amount: number): boolean
	local v = findStatValue(player, key)
	if v and (v:IsA("IntValue") or v:IsA("NumberValue")) then
		(v :: any).Value = (v :: any).Value + amount
		return true
	end
	for _, n in ipairs(Config.StatNames[key] or {}) do
		local a = player:GetAttribute(n)
		if typeof(a) == "number" then
			player:SetAttribute(n, a + amount)
			return true
		end
	end
	return false
end

function GameBridge.SetStat(player: Player, key: string, amount: number): boolean
	local v = findStatValue(player, key)
	if v and (v:IsA("IntValue") or v:IsA("NumberValue")) then
		(v :: any).Value = amount
		return true
	end
	for _, n in ipairs(Config.StatNames[key] or {}) do
		local a = player:GetAttribute(n)
		if typeof(a) == "number" then
			player:SetAttribute(n, amount)
			return true
		end
	end
	return false
end

function GameBridge.GetAllStats(player: Player): { [string]: any }
	local out = {}
	for key in pairs(Config.StatNames) do
		out[key] = GameBridge.GetStat(player, key)
	end
	-- lista completa de leaderstats para exibição
	local raw = {}
	local ls = player:FindFirstChild("leaderstats")
	if ls then
		for _, v in ipairs(ls:GetChildren()) do
			if v:IsA("ValueBase") then
				raw[v.Name] = (v :: any).Value
			end
		end
	end
	for name, value in pairs(player:GetAttributes()) do
		if typeof(value) ~= "table" then
			raw["@" .. name] = value
		end
	end
	out.Raw = raw
	return out
end

-- ------------------------------------------------------------
-- Personagem, ferramentas e inventário
-- ------------------------------------------------------------
function GameBridge.GetRoot(player: Player): BasePart?
	local char = player.Character
	if not char then
		return nil
	end
	local root = char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

function GameBridge.GetHumanoid(player: Player): Humanoid?
	local char = player.Character
	return char and char:FindFirstChildOfClass("Humanoid") or nil
end

function GameBridge.IsCharacterAlive(player: Player): boolean
	local hum = GameBridge.GetHumanoid(player)
	return hum ~= nil and hum.Health > 0 and GameBridge.GetRoot(player) ~= nil
end

local function classifyTool(tool: Tool): string
	local c = GameBridge.ReadAttribute(tool, "Category")
	if typeof(c) == "string" and c ~= "" then
		return c
	end
	if GameBridge.ReadAttribute(tool, "Fruit") == true then
		return "Fruta"
	end
	local lower = string.lower(tool.Name)
	if string.find(lower, "fruit") or string.find(lower, "fruta") or tool:GetAttribute("FruitName") ~= nil then
		return "Fruta"
	end
	if string.find(lower, "style") or string.find(lower, "estilo") or string.find(lower, "fist") or string.find(lower, "combat") then
		return "Estilo de Luta"
	end
	if tool:GetAttribute("Accessory") == true or string.find(lower, "accessory") or string.find(lower, "acessorio") then
		return "Acessório"
	end
	if tool:GetAttribute("Material") == true or string.find(lower, "material") then
		return "Material"
	end
	return "Arma"
end

GameBridge.ClassifyTool = classifyTool

function GameBridge.GetTools(player: Player): { { name: string, category: string, equipped: boolean, damage: number?, mastery: number?, tool: Tool } }
	local list = {}
	local seen = {}
	local function scan(container: Instance?, equipped: boolean)
		if not container then
			return
		end
		for _, t in ipairs(container:GetChildren()) do
			if t:IsA("Tool") and not seen[t] then
				seen[t] = true
				table.insert(list, {
					name = t.Name,
					category = classifyTool(t),
					equipped = equipped,
					damage = toNumber(GameBridge.ReadAttribute(t, "Damage")),
					mastery = toNumber(GameBridge.ReadAttribute(t, "Mastery")),
					tool = t,
				})
			end
		end
	end
	scan(player.Character, true)
	scan(player:FindFirstChildOfClass("Backpack"), false)
	return list
end

function GameBridge.FindTool(player: Player, name: string): Tool?
	for _, info in ipairs(GameBridge.GetTools(player)) do
		if info.name == name then
			return info.tool
		end
	end
	return nil
end

function GameBridge.GetEquippedTool(player: Player): Tool?
	local char = player.Character
	return char and char:FindFirstChildOfClass("Tool") or nil
end

function GameBridge.EquipTool(player: Player, name: string): (boolean, string)
	local hum = GameBridge.GetHumanoid(player)
	if not hum or hum.Health <= 0 then
		return false, "Personagem indisponível."
	end
	local tool = GameBridge.FindTool(player, name)
	if not tool then
		return false, "Você não possui: " .. name
	end
	hum:EquipTool(tool)
	return true, "Equipado: " .. name
end

function GameBridge.GetEquippedFruit(player: Player): string?
	local attr = player:GetAttribute("EquippedFruit") or player:GetAttribute("Fruit") or player:GetAttribute("Fruta")
	if typeof(attr) == "string" and attr ~= "" then
		return attr
	end
	for _, container in ipairs({ player, player:FindFirstChild("Data") }) do
		if container then
			for _, n in ipairs({ "Fruit", "EquippedFruit", "Fruta" }) do
				local v = container:FindFirstChild(n)
				if v and v:IsA("StringValue") and v.Value ~= "" then
					return v.Value
				end
			end
		end
	end
	for _, info in ipairs(GameBridge.GetTools(player)) do
		if info.category == "Fruta" then
			return info.name
		end
	end
	return nil
end

-- Maestria de uma ferramenta: atributo da Tool, ou stat com nome "<Tool>Mastery", ou stat Mastery
function GameBridge.GetToolMastery(player: Player, toolName: string): number?
	local tool = GameBridge.FindTool(player, toolName)
	if tool then
		local m = toNumber(GameBridge.ReadAttribute(tool, "Mastery"))
		if m then
			return m
		end
	end
	for _, container in ipairs({ player, player:FindFirstChild("leaderstats"), player:FindFirstChild("Data"), player:FindFirstChild("Mastery"), player:FindFirstChild("Masteries") }) do
		if container then
			for _, n in ipairs({ toolName .. "Mastery", toolName .. " Mastery", toolName }) do
				local v = container:FindFirstChild(n)
				if v and (v:IsA("IntValue") or v:IsA("NumberValue")) then
					return (v :: any).Value
				end
			end
			local a = container:GetAttribute(toolName .. "Mastery")
			if typeof(a) == "number" then
				return a
			end
		end
	end
	return nil
end

-- ------------------------------------------------------------
-- Região atual (ilha mais próxima)
-- ------------------------------------------------------------
function GameBridge.GetCurrentRegion(player: Player): string
	local root = GameBridge.GetRoot(player)
	if not root then
		return "Desconhecida"
	end
	local regionAttr = player:GetAttribute("Region") or player:GetAttribute("Island")
	local best, bestDist = nil, math.huge
	for _, island in ipairs(GameBridge.ListIslands()) do
		if island.position then
			local d = (island.position - root.Position).Magnitude
			if d < bestDist then
				bestDist = d
				best = island.name
			end
		end
	end
	if best then
		return best
	end
	if typeof(regionAttr) == "string" then
		return regionAttr
	end
	return "Sem ilhas cadastradas"
end

-- ------------------------------------------------------------
-- Hooks opcionais para sistemas existentes
-- ------------------------------------------------------------
function GameBridge.CallHook(hookKey: string, ...: any): (boolean, any)
	local hookName = Config.Hooks[hookKey]
	if typeof(hookName) ~= "string" or hookName == "" then
		return false, nil
	end
	if not RunService:IsServer() then
		return false, nil
	end
	local hook = ServerStorage:FindFirstChild(hookName, true) or ServerScriptService:FindFirstChild(hookName, true)
	if hook and hook:IsA("BindableFunction") then
		local args = table.pack(...)
		local ok, res = pcall(function()
			return hook:Invoke(table.unpack(args, 1, args.n))
		end)
		if ok then
			return true, res
		end
		warn("[Vórtex-Hub] Erro no hook " .. hookKey .. ": " .. tostring(res))
		return false, nil
	end
	warn("[Vórtex-Hub] Hook '" .. hookName .. "' não encontrado ou não é BindableFunction.")
	return false, nil
end

return GameBridge
