-- ============================================================
-- Vórtex-Hub | WorldSystemsModule (ModuleScript)
-- Local: ServerScriptService/VortexHubServer/Modules/WorldSystemsModule
-- Fruit Hub, Raid Hub, Sea Hub, Inventory Hub, Shop Hub, Event Hub.
-- Todas as listas vêm do GameBridge (objetos reais do mapa).
-- ============================================================

local Players = game:GetService("Players")

local WorldSystemsModule = {}
local ctx

-- ------------------------------------------------------------
-- Utilidades
-- ------------------------------------------------------------
local function storageFolder(player: Player, name: string): Folder
	local f = player:FindFirstChild(name)
	if f and f:IsA("Folder") then
		return f
	end
	local nf = Instance.new("Folder")
	nf.Name = name
	nf.Parent = player
	return nf
end

local function pushHistory(list, entry, limit)
	table.insert(list, 1, entry)
	while #list > limit do
		table.remove(list)
	end
end

local function attrText(inst: Instance, key: string): string?
	local v = ctx.Bridge.ReadAttribute(inst, key)
	if v == nil then
		return nil
	end
	return tostring(v)
end

local function fruitInfoLine(inst: Instance): string
	local Bridge = ctx.Bridge
	local parts = { inst.Name }
	local rarity = attrText(inst, "Rarity")
	local damage = attrText(inst, "Damage")
	local mastery = attrText(inst, "Mastery")
	local price = attrText(inst, "Price")
	if rarity then table.insert(parts, "Raridade: " .. rarity) end
	if damage then table.insert(parts, "Dano: " .. damage) end
	if mastery then table.insert(parts, "Maestria: " .. mastery) end
	if price then table.insert(parts, "Preço: " .. price) end
	if inst:IsA("Tool") then table.insert(parts, "Tipo: Tool") end
	local _ = Bridge
	return table.concat(parts, " | ")
end

local function findFruitInstance(name: string): Instance?
	return ctx.Bridge.FindInFolder("Fruits", name)
end

-- ------------------------------------------------------------
-- Raids / eventos: progresso por abates durante a raid ativa
-- ------------------------------------------------------------
function WorldSystemsModule.OnKill(player: Player, _target: Instance, _isBoss: boolean)
	local s = ctx.GetSession(player)
	if s.raid.active then
		s.raid.kills += 1
		local goal = s.raid.goal
		if goal > 0 and s.raid.kills >= goal and not s.raid.completed then
			s.raid.completed = true
			ctx.Notify(player, "Raid", "Objetivo da raid concluído: " .. s.raid.active, "success")
		end
	end
end

-- ------------------------------------------------------------
-- Ações: Fruit Hub
-- ------------------------------------------------------------
WorldSystemsModule.Actions = {}

WorldSystemsModule.Actions["Fruit.Select"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	if typeof(v) ~= "string" or #v > 64 then
		return { ok = false, message = "Seleção inválida." }
	end
	s.fruit.selected = v
	return { ok = true, message = "Fruta selecionada: " .. (v == "" and "Nenhuma" or v) }
end

WorldSystemsModule.Actions["Fruit.Compare"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	if typeof(v) ~= "string" or #v > 64 then
		return { ok = false, message = "Seleção inválida." }
	end
	s.fruit.compare = v
	return { ok = true, message = "Comparar com: " .. (v == "" and "Nenhuma" or v) }
end

WorldSystemsModule.Actions["Fruit.SelectSkill"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	if typeof(v) ~= "string" or #v > 64 then
		return { ok = false, message = "Seleção inválida." }
	end
	if v ~= "" and not ctx.Bridge.FindTool(player, v) then
		return { ok = false, message = "Você não possui: " .. v }
	end
	s.fruit.skill = v
	s.farm.skill = v
	ctx.MarkSettingsDirty(player)
	return { ok = true, message = "Habilidade da fruta: " .. (v == "" and "Nenhuma" or v) }
end

WorldSystemsModule.Actions["Fruit.SetSkillMultiplier"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = tonumber(payload and payload.value)
	if not v then
		return { ok = false, message = "Valor inválido." }
	end
	v = math.clamp(math.floor(v * 10) / 10, 1, 10)
	local skillName = s.fruit.skill
	if skillName == "" then
		return { ok = false, message = "Selecione uma habilidade primeiro." }
	end
	local tool = ctx.Bridge.FindTool(player, skillName)
	if not tool then
		return { ok = false, message = "Habilidade não encontrada: " .. skillName }
	end
	-- Guarda a configuração na sessão (não altera a Tool do jogo)
	s.fruit.skillConfig[skillName] = v
	ctx.MarkSettingsDirty(player)
	return { ok = true, message = string.format("Multiplicador de %s: %.1fx", skillName, v) }
end

WorldSystemsModule.Actions["Fruit.Collect"] = function(player, payload)
	local Bridge = ctx.Bridge
	local s = ctx.GetSession(player)
	local name = (payload and typeof(payload.value) == "string" and payload.value ~= "") and payload.value or s.fruit.selected
	if name == "" then
		return { ok = false, message = "Selecione uma fruta." }
	end
	local inst = findFruitInstance(name)
	if not inst then
		return { ok = false, message = "Fruta não encontrada no mapa: " .. name }
	end
	local root = Bridge.GetRoot(player)
	local pos = Bridge.GetPosition(inst)
	if not root or not pos then
		return { ok = false, message = "Não foi possível localizar a fruta ou o personagem." }
	end
	if (root.Position - pos).Magnitude > ctx.Config.Combat.CollectDistance then
		return { ok = false, message = "Chegue mais perto da fruta (use o Teleport Hub) para coletar." }
	end
	if not ctx.ClaimLock(player, "fruit:" .. tostring(inst), 5) then
		return { ok = false, message = "Essa fruta já foi coletada." }
	end
	local backpack = player:FindFirstChildOfClass("Backpack")
	if inst:IsA("Tool") and backpack then
		inst.Parent = backpack
	else
		local store = storageFolder(player, "VortexFruitStorage")
		local clone = inst:Clone()
		clone.Parent = store
		inst:Destroy()
	end
	s.stats.fruitsCollected += 1
	ctx.Log(player, "Fruit.Collect", name)
	return { ok = true, message = "Fruta coletada: " .. name }
end

WorldSystemsModule.Actions["Fruit.Store"] = function(player, payload)
	local Bridge = ctx.Bridge
	local s = ctx.GetSession(player)
	local name = (payload and typeof(payload.value) == "string" and payload.value ~= "") and payload.value or s.fruit.selected
	if name == "" then
		name = Bridge.GetEquippedFruit(player) or ""
	end
	if name == "" then
		return { ok = false, message = "Selecione uma fruta para guardar." }
	end
	local tool = Bridge.FindTool(player, name)
	local store = storageFolder(player, "VortexFruitStorage")
	if tool then
		tool.Parent = store
		ctx.Log(player, "Fruit.Store", name)
		return { ok = true, message = "Fruta guardada: " .. name }
	end
	if store:FindFirstChild(name) then
		return { ok = false, message = "Essa fruta já está guardada." }
	end
	return { ok = false, message = "Você não possui a fruta: " .. name }
end

WorldSystemsModule.Actions["Fruit.Equip"] = function(player, payload)
	local Bridge = ctx.Bridge
	local s = ctx.GetSession(player)
	local name = (payload and typeof(payload.value) == "string" and payload.value ~= "") and payload.value or s.fruit.selected
	if name == "" then
		return { ok = false, message = "Selecione uma fruta." }
	end
	local store = player:FindFirstChild("VortexFruitStorage")
	local backpack = player:FindFirstChildOfClass("Backpack")
	if store and backpack then
		local stored = store:FindFirstChild(name)
		if stored and stored:IsA("Tool") then
			stored.Parent = backpack
		end
	end
	local tool = Bridge.FindTool(player, name)
	if tool then
		local ok, msg = Bridge.EquipTool(player, name)
		if ok then
			player:SetAttribute("EquippedFruit", name)
			ctx.Log(player, "Fruit.Equip", name)
		end
		return { ok = ok, message = msg }
	end
	if store and store:FindFirstChild(name) then
		-- fruta guardada que não é Tool: marca como equipada
		player:SetAttribute("EquippedFruit", name)
		ctx.Log(player, "Fruit.Equip", name)
		return { ok = true, message = "Fruta equipada: " .. name }
	end
	return { ok = false, message = "Você não possui a fruta: " .. name }
end

WorldSystemsModule.Actions["Fruit.Teleport"] = function(player, _payload)
	local s = ctx.GetSession(player)
	if s.fruit.selected == "" then
		return { ok = false, message = "Selecione uma fruta." }
	end
	local pos, err = ctx.Modules.TeleportModule.Resolve(player, "Fruit", s.fruit.selected)
	if not pos then
		return { ok = false, message = err }
	end
	local ok, msg = ctx.Modules.TeleportModule.TeleportTo(player, pos, s.fruit.selected)
	return { ok = ok, message = msg }
end

-- ------------------------------------------------------------
-- Ações: Raid Hub
-- ------------------------------------------------------------
WorldSystemsModule.Actions["Raid.Select"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	if typeof(v) ~= "string" or #v > 64 then
		return { ok = false, message = "Seleção inválida." }
	end
	if v ~= "" and not ctx.Bridge.FindInFolder("Raids", v) then
		return { ok = false, message = "Raid não encontrada: " .. v }
	end
	s.raid.selected = v
	return { ok = true, message = "Raid selecionada: " .. (v == "" and "Nenhuma" or v) }
end

WorldSystemsModule.Actions["Raid.Start"] = function(player, _payload)
	local Bridge = ctx.Bridge
	local s = ctx.GetSession(player)
	if s.raid.selected == "" then
		return { ok = false, message = "Selecione uma raid." }
	end
	local inst = Bridge.FindInFolder("Raids", s.raid.selected)
	if not inst then
		return { ok = false, message = "Raid não encontrada: " .. s.raid.selected }
	end
	local minLevel = Bridge.ToNumber(Bridge.ReadAttribute(inst, "MinLevel")) or 0
	local level = Bridge.ToNumber(Bridge.GetStat(player, "Level")) or 0
	if minLevel > 0 and level > 0 and level < minLevel then
		return { ok = false, message = string.format("Nível insuficiente para a raid (requer %d).", minLevel) }
	end
	if s.raid.active then
		return { ok = false, message = "Você já está em uma raid: " .. s.raid.active }
	end
	s.raid.active = inst.Name
	s.raid.kills = 0
	s.raid.completed = false
	s.raid.goal = Bridge.ToNumber(Bridge.ReadAttribute(inst, "TargetCount")) or 0
	s.raid.startedAt = os.clock()
	s.raid.cycle += 1
	local pos = Bridge.GetPosition(inst)
	if pos then
		ctx.Modules.TeleportModule.TeleportTo(player, pos, "raid " .. inst.Name, true)
	end
	ctx.Log(player, "Raid.Start", inst.Name)
	return { ok = true, message = "Raid iniciada: " .. inst.Name }
end

WorldSystemsModule.Actions["Raid.Finish"] = function(player, _payload)
	local Bridge = ctx.Bridge
	local s = ctx.GetSession(player)
	if not s.raid.active then
		return { ok = false, message = "Nenhuma raid ativa." }
	end
	local name = s.raid.active
	local rewardText = ""
	if s.raid.completed or s.raid.goal == 0 then
		local lockKey = "raid:" .. name .. ":" .. tostring(s.raid.cycle)
		if ctx.ClaimLock(player, lockKey) then
			local inst = Bridge.FindInFolder("Raids", name)
			local frags = inst and Bridge.ToNumber(Bridge.ReadAttribute(inst, "RewardFragments")) or nil
			if frags and frags > 0 then
				Bridge.AddStat(player, "Fragments", frags)
				rewardText = string.format(" (+%d fragmentos)", frags)
			end
		end
	end
	pushHistory(s.raid.history, { name = name, kills = s.raid.kills, completed = s.raid.completed, time = os.time() }, ctx.Config.HistoryLimit)
	s.raid.active = nil
	ctx.Log(player, "Raid.Finish", name)
	return { ok = true, message = "Raid encerrada: " .. name .. rewardText }
end

WorldSystemsModule.Actions["Raid.Teleport"] = function(player, _payload)
	local s = ctx.GetSession(player)
	if s.raid.selected == "" then
		return { ok = false, message = "Selecione uma raid." }
	end
	local pos, err = ctx.Modules.TeleportModule.Resolve(player, "Raid", s.raid.selected)
	if not pos then
		return { ok = false, message = err }
	end
	local ok, msg = ctx.Modules.TeleportModule.TeleportTo(player, pos, s.raid.selected)
	return { ok = ok, message = msg }
end

-- ------------------------------------------------------------
-- Ações: Sea Hub / Event Hub
-- ------------------------------------------------------------
local function teleportCategory(category: string, label: string)
	return function(player, payload)
		local v = payload and payload.value
		if typeof(v) ~= "string" or v == "" then
			return { ok = false, message = "Selecione " .. label .. "." }
		end
		local pos, err = ctx.Modules.TeleportModule.Resolve(player, category, v)
		if not pos then
			return { ok = false, message = err }
		end
		local ok, msg = ctx.Modules.TeleportModule.TeleportTo(player, pos, v)
		return { ok = ok, message = msg }
	end
end

WorldSystemsModule.Actions["Sea.Select"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	if typeof(v) ~= "string" or #v > 64 then
		return { ok = false, message = "Seleção inválida." }
	end
	if v ~= "" and not ctx.Bridge.FindInFolder("SeaEvents", v) then
		return { ok = false, message = "Evento marítimo não encontrado: " .. v }
	end
	s.sea.selected = v
	return { ok = true, message = "Evento marítimo: " .. (v == "" and "Nenhum" or v) }
end

WorldSystemsModule.Actions["Sea.Teleport"] = function(player, payload)
	local s = ctx.GetSession(player)
	local p = { value = (payload and payload.value) or s.sea.selected }
	if typeof(p.value) ~= "string" or p.value == "" then
		p.value = s.sea.selected
	end
	return teleportCategory("Sea", "um evento marítimo")(player, p)
end

WorldSystemsModule.Actions["Sea.SetNotifications"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	if typeof(v) ~= "boolean" then
		return { ok = false, message = "Valor inválido." }
	end
	s.sea.notifications = v
	ctx.MarkSettingsDirty(player)
	return { ok = true, message = "Notificações do mar" .. (v and ": LIGADAS" or ": DESLIGADAS") }
end

WorldSystemsModule.Actions["Event.Select"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	if typeof(v) ~= "string" or #v > 64 then
		return { ok = false, message = "Seleção inválida." }
	end
	if v ~= "" and not ctx.Bridge.FindInFolder("Events", v) then
		return { ok = false, message = "Evento não encontrado: " .. v }
	end
	s.event.selected = v
	return { ok = true, message = "Evento selecionado: " .. (v == "" and "Nenhum" or v) }
end

WorldSystemsModule.Actions["Event.Teleport"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	if typeof(v) ~= "string" or v == "" then
		v = s.event.selected
	end
	return teleportCategory("Event", "um evento")(player, { value = v })
end

WorldSystemsModule.Actions["Event.SetNotifications"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	if typeof(v) ~= "boolean" then
		return { ok = false, message = "Valor inválido." }
	end
	s.event.notifications = v
	ctx.MarkSettingsDirty(player)
	return { ok = true, message = "Notificações de eventos" .. (v and ": LIGADAS" or ": DESLIGADAS") }
end

-- ------------------------------------------------------------
-- Ações: Inventory Hub
-- ------------------------------------------------------------
WorldSystemsModule.Actions["Inventory.SetFilter"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	local allowed = { Todos = true, Arma = true, Fruta = true, ["Estilo de Luta"] = true, ["Acessório"] = true, Material = true }
	if typeof(v) ~= "string" or not allowed[v] then
		return { ok = false, message = "Filtro inválido." }
	end
	s.inventory.filter = v
	return { ok = true, message = "Filtro do inventário: " .. v }
end

WorldSystemsModule.Actions["Inventory.Search"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	if typeof(v) ~= "string" or #v > 64 then
		return { ok = false, message = "Busca inválida." }
	end
	s.inventory.search = v
	return { ok = true, message = v == "" and "Busca limpa." or ("Buscando: " .. v) }
end

WorldSystemsModule.Actions["Inventory.Select"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	if typeof(v) ~= "string" or #v > 64 then
		return { ok = false, message = "Seleção inválida." }
	end
	s.inventory.selected = v
	return { ok = true, message = "Item selecionado: " .. (v == "" and "Nenhum" or v) }
end

WorldSystemsModule.Actions["Inventory.Equip"] = function(player, _payload)
	local s = ctx.GetSession(player)
	if s.inventory.selected == "" then
		return { ok = false, message = "Selecione um item." }
	end
	local ok, msg = ctx.Bridge.EquipTool(player, s.inventory.selected)
	return { ok = ok, message = msg }
end

-- ------------------------------------------------------------
-- Ações: Shop Hub
-- ------------------------------------------------------------
local lastPurchase: { [Player]: number } = {}
local purchaseBusy: { [Player]: boolean } = {}

WorldSystemsModule.Actions["Shop.SelectShop"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	if typeof(v) ~= "string" or #v > 64 then
		return { ok = false, message = "Seleção inválida." }
	end
	if v ~= "" and not ctx.Bridge.FindInFolder("Shops", v) then
		return { ok = false, message = "Loja não encontrada: " .. v }
	end
	s.shop.selectedShop = v
	s.shop.selectedItem = ""
	return { ok = true, message = "Loja: " .. (v == "" and "Todas" or v) }
end

WorldSystemsModule.Actions["Shop.SetCategory"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	local allowed = { Todos = true, Fruta = true, Arma = true, ["Estilo de Luta"] = true, Geral = true }
	if typeof(v) ~= "string" or not allowed[v] then
		return { ok = false, message = "Categoria inválida." }
	end
	s.shop.category = v
	return { ok = true, message = "Categoria da loja: " .. v }
end

WorldSystemsModule.Actions["Shop.SelectItem"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	if typeof(v) ~= "string" or #v > 128 then
		return { ok = false, message = "Seleção inválida." }
	end
	s.shop.selectedItem = v
	return { ok = true, message = "Item: " .. (v == "" and "Nenhum" or v) }
end

local function shopItemsFor(player: Player)
	local s = ctx.GetSession(player)
	local out = {}
	for _, item in ipairs(ctx.Bridge.ListShopItems(s.shop.selectedShop ~= "" and s.shop.selectedShop or nil)) do
		if s.shop.category == "Todos" or item.category == s.shop.category then
			table.insert(out, item)
		end
	end
	return out
end

-- O item é identificado por "Loja/Item" para evitar ambiguidade
local function itemKey(item): string
	return item.shop .. "/" .. item.name
end

WorldSystemsModule.Actions["Shop.Buy"] = function(player, payload)
	local Bridge = ctx.Bridge
	local s = ctx.GetSession(player)
	local key = (payload and typeof(payload.value) == "string" and payload.value ~= "") and payload.value or s.shop.selectedItem
	if key == "" then
		return { ok = false, message = "Selecione um item." }
	end
	local now = os.clock()
	if purchaseBusy[player] then
		return { ok = false, message = "Compra em andamento, aguarde." }
	end
	if lastPurchase[player] and now - lastPurchase[player] < ctx.Config.PurchaseCooldown then
		return { ok = false, message = "Aguarde antes de comprar novamente." }
	end

	local chosen = nil
	for _, item in ipairs(Bridge.ListShopItems(nil)) do
		if itemKey(item) == key or item.name == key then
			chosen = item
			break
		end
	end
	if not chosen then
		return { ok = false, message = "Item não encontrado na loja: " .. key }
	end
	if chosen.stock ~= nil and chosen.stock <= 0 then
		return { ok = false, message = "Item esgotado: " .. chosen.name }
	end
	local price = chosen.price
	if price == nil then
		return { ok = false, message = "O item '" .. chosen.name .. "' não tem preço definido (atributo Price)." }
	end
	if price < 0 then
		return { ok = false, message = "Preço inválido." }
	end

	local currencyKey = ctx.Config.ShopCurrency
	if chosen.currency then
		local c = string.lower(chosen.currency)
		if string.find(c, "frag") then
			currencyKey = "Fragments"
		end
	end
	local balance = Bridge.ToNumber(Bridge.GetStat(player, currencyKey))
	if balance == nil then
		return { ok = false, message = "Moeda do jogador não encontrada (leaderstats)." }
	end
	if balance < price then
		return { ok = false, message = string.format("Saldo insuficiente: precisa de %d, você tem %d.", price, balance) }
	end

	purchaseBusy[player] = true
	lastPurchase[player] = now
	local success, message = false, ""
	local ok, err = pcall(function()
		-- Integração opcional com a loja do próprio jogo
		local hooked, hookResult = Bridge.CallHook("Purchase", player, chosen.shop, chosen.name)
		if hooked then
			if hookResult == false then
				message = "A loja do jogo recusou a compra."
				return
			end
			success = true
			message = "Compra realizada pela loja do jogo: " .. chosen.name
			return
		end
		if not Bridge.AddStat(player, currencyKey, -price) then
			message = "Não foi possível descontar a moeda."
			return
		end
		local delivered = false
		local backpack = player:FindFirstChildOfClass("Backpack")
		if chosen.instance:IsA("Tool") and backpack then
			local clone = chosen.instance:Clone()
			clone.Parent = backpack
			delivered = true
		else
			local template = chosen.instance:FindFirstChildWhichIsA("Tool")
			if template and backpack then
				local clone = template:Clone()
				clone.Parent = backpack
				delivered = true
			end
		end
		if not delivered then
			local owned = storageFolder(player, "VortexInventory")
			local entry = owned:FindFirstChild(chosen.name)
			if entry and entry:IsA("IntValue") then
				entry.Value += 1
			else
				local nv = Instance.new("IntValue")
				nv.Name = chosen.name
				nv.Value = 1
				nv:SetAttribute("Category", chosen.category)
				nv.Parent = owned
			end
			delivered = true
		end
		if chosen.stock ~= nil then
			for _, n in ipairs(ctx.Config.Attributes.Stock) do
				local sv = chosen.instance:GetAttribute(n)
				if typeof(sv) == "number" then
					chosen.instance:SetAttribute(n, math.max(0, sv - 1))
					break
				end
			end
		end
		success = delivered
		message = string.format("Comprado: %s por %d", chosen.name, price)
	end)
	purchaseBusy[player] = nil
	if not ok then
		return { ok = false, message = "Erro na compra: " .. tostring(err) }
	end
	if success then
		s.stats.purchases += 1
		pushHistory(s.shop.history, { item = chosen.name, shop = chosen.shop, price = price, time = os.time() }, ctx.Config.HistoryLimit)
		ctx.Log(player, "Shop.Buy", itemKey(chosen) .. " por " .. tostring(price))
	end
	return { ok = success, message = message }
end

-- ------------------------------------------------------------
-- Notificações de surgimento (mar / eventos)
-- ------------------------------------------------------------
local lastSeenActive: { [string]: boolean } = {}

function WorldSystemsModule.CheckNotifications()
	local Bridge = ctx.Bridge
	local function scan(list, prefix: string, title: string, flag: string)
		for _, e in ipairs(list) do
			local active = Bridge.ReadAttribute(e.instance, "Active")
			local isActive = active == true or (active == nil and e.alive)
			local key = prefix .. e.name
			if lastSeenActive[key] ~= nil and isActive and not lastSeenActive[key] then
				for _, plr in ipairs(Players:GetPlayers()) do
					local s = ctx.GetSession(plr)
					if s and s[flag].notifications and ctx.IsAuthorized(plr) then
						ctx.Notify(plr, title, e.name .. " apareceu!", "warning")
					end
				end
			end
			lastSeenActive[key] = isActive
		end
	end
	scan(Bridge.ListSeaEvents(), "sea:", "Evento marítimo", "sea")
	scan(Bridge.ListEvents(), "event:", "Evento", "event")
end

-- ------------------------------------------------------------
-- Estado
-- ------------------------------------------------------------
local function describeInstance(inst: Instance): string
	local parts = { inst.Name }
	for _, key in ipairs({ "Level", "MinLevel", "Rarity", "Reward", "RewardFragments", "TargetCount", "RespawnTime" }) do
		local v = attrText(inst, key)
		if v then
			table.insert(parts, key .. ": " .. v)
		end
	end
	local active = ctx.Bridge.ReadAttribute(inst, "Active")
	if active ~= nil then
		table.insert(parts, active == true and "Ativo" or "Inativo")
	end
	return table.concat(parts, " | ")
end

function WorldSystemsModule.GetState(player: Player)
	local Bridge = ctx.Bridge
	local s = ctx.GetSession(player)

	-- Frutas
	local worldFruits = Bridge.ListFruits()
	local fruitNames = Bridge.UniqueNames(worldFruits)
	local fruitInventory, fruitStorage = {}, {}
	for _, t in ipairs(Bridge.GetTools(player)) do
		if t.category == "Fruta" then
			table.insert(fruitInventory, t.name .. (t.equipped and " (equipada)" or "") .. (t.mastery and (" | Maestria " .. t.mastery) or ""))
			if not table.find(fruitNames, t.name) then
				table.insert(fruitNames, t.name)
			end
		end
	end
	local store = player:FindFirstChild("VortexFruitStorage")
	if store then
		for _, f in ipairs(store:GetChildren()) do
			table.insert(fruitStorage, f.Name)
			if not table.find(fruitNames, f.Name) then
				table.insert(fruitNames, f.Name)
			end
		end
	end
	table.sort(fruitNames)

	local selectedFruitInfo = "Selecione uma fruta"
	if s.fruit.selected ~= "" then
		local inst = findFruitInstance(s.fruit.selected) or Bridge.FindTool(player, s.fruit.selected) or (store and store:FindFirstChild(s.fruit.selected))
		selectedFruitInfo = inst and fruitInfoLine(inst) or (s.fruit.selected .. " | sem informações no mapa")
	end
	local comparison = "Escolha duas frutas para comparar"
	if s.fruit.selected ~= "" and s.fruit.compare ~= "" then
		local a = findFruitInstance(s.fruit.selected) or Bridge.FindTool(player, s.fruit.selected)
		local b = findFruitInstance(s.fruit.compare) or Bridge.FindTool(player, s.fruit.compare)
		local la = a and fruitInfoLine(a) or s.fruit.selected
		local lb = b and fruitInfoLine(b) or s.fruit.compare
		comparison = la .. "   ⇄   " .. lb
	end
	local fruitSkills = {}
	for _, t in ipairs(Bridge.GetTools(player)) do
		if t.category == "Fruta" or Bridge.ReadAttribute(t.tool, "Skill") ~= nil then
			table.insert(fruitSkills, t.name)
		end
	end
	local fruitMastery = "—"
	local eqFruit = Bridge.GetEquippedFruit(player)
	if eqFruit then
		local m = Bridge.GetToolMastery(player, eqFruit)
		fruitMastery = m and tostring(m) or "sem dado"
	end
	local worldFruitList = {}
	for _, f in ipairs(worldFruits) do
		table.insert(worldFruitList, fruitInfoLine(f.instance))
	end

	-- Raids
	local raidNames, raidInfos = {}, {}
	for _, r in ipairs(Bridge.ListRaids()) do
		table.insert(raidNames, r.name)
		table.insert(raidInfos, describeInstance(r.instance))
	end
	local raidInfo = "Selecione uma raid"
	if s.raid.selected ~= "" then
		local inst = Bridge.FindInFolder("Raids", s.raid.selected)
		raidInfo = inst and describeInstance(inst) or "Raid não encontrada"
	end
	local raidRewards = "—"
	if s.raid.selected ~= "" then
		local inst = Bridge.FindInFolder("Raids", s.raid.selected)
		if inst then
			raidRewards = attrText(inst, "Reward") or attrText(inst, "RewardFragments") or "definida pelo jogo"
		end
	end
	local raidHistory = {}
	for _, h in ipairs(s.raid.history) do
		table.insert(raidHistory, string.format("%s | abates %d | %s", h.name, h.kills, h.completed and "concluída" or "encerrada"))
	end
	local party = {}
	if s.raid.active then
		for _, plr in ipairs(Players:GetPlayers()) do
			local os_ = ctx.GetSession(plr)
			if os_ and os_.raid.active == s.raid.active then
				table.insert(party, plr.Name)
			end
		end
	end

	-- Mar
	local seaNames, seaList, seaBeasts, marine, seaBosses = {}, {}, {}, {}, {}
	for _, e in ipairs(Bridge.ListSeaEvents()) do
		table.insert(seaNames, e.name)
		local line = describeInstance(e.instance)
		table.insert(seaList, line)
		local lower = string.lower(e.name)
		if string.find(lower, "beast") or string.find(lower, "besta") or string.find(lower, "kraken") or string.find(lower, "serp") then
			table.insert(seaBeasts, line)
		end
		if string.find(lower, "marine") or string.find(lower, "marinha") or string.find(lower, "navy") then
			table.insert(marine, line)
		end
	end
	for _, b in ipairs(Bridge.ListBosses(false)) do
		local lower = string.lower(b.name)
		local seaAttr = b.instance:GetAttribute("Sea") == true
		if seaAttr or string.find(lower, "sea") or string.find(lower, "beast") or string.find(lower, "mar") then
			table.insert(seaBosses, b.name .. ": " .. (b.alive and "Vivo" or "Derrotado"))
		end
	end
	local seaSelectedInfo = "Selecione um evento marítimo"
	if s.sea.selected ~= "" then
		local inst = Bridge.FindInFolder("SeaEvents", s.sea.selected)
		seaSelectedInfo = inst and describeInstance(inst) or "Não encontrado"
	end

	-- Inventário
	local invAll, invNames = {}, {}
	local counts = { Arma = 0, Fruta = 0, ["Estilo de Luta"] = 0, ["Acessório"] = 0, Material = 0 }
	local search = string.lower(s.inventory.search)
	for _, t in ipairs(Bridge.GetTools(player)) do
		counts[t.category] = (counts[t.category] or 0) + 1
		local passFilter = s.inventory.filter == "Todos" or t.category == s.inventory.filter
		local passSearch = search == "" or string.find(string.lower(t.name), search, 1, true) ~= nil
		if passFilter and passSearch then
			table.insert(invAll, string.format("%s | %s%s%s", t.name, t.category, t.equipped and " | equipado" or "", t.damage and (" | dano " .. t.damage) or ""))
			table.insert(invNames, t.name)
		end
	end
	local owned = player:FindFirstChild("VortexInventory")
	if owned then
		for _, v in ipairs(owned:GetChildren()) do
			if v:IsA("IntValue") then
				local cat = tostring(v:GetAttribute("Category") or "Geral")
				local passSearch = search == "" or string.find(string.lower(v.Name), search, 1, true) ~= nil
				if passSearch and (s.inventory.filter == "Todos" or s.inventory.filter == cat) then
					table.insert(invAll, string.format("%s x%d | %s | comprado", v.Name, v.Value, cat))
				end
			end
		end
	end
	-- Acessórios equipados no personagem
	if player.Character then
		for _, acc in ipairs(player.Character:GetChildren()) do
			if acc:IsA("Accessory") then
				counts["Acessório"] += 1
				if s.inventory.filter == "Todos" or s.inventory.filter == "Acessório" then
					if search == "" or string.find(string.lower(acc.Name), search, 1, true) then
						table.insert(invAll, acc.Name .. " | Acessório | equipado")
					end
				end
			end
		end
	end
	local equipInfo = "Selecione um item"
	if s.inventory.selected ~= "" then
		local tool = Bridge.FindTool(player, s.inventory.selected)
		if tool then
			equipInfo = string.format("%s | %s | dano %s | maestria %s", tool.Name, Bridge.ClassifyTool(tool), tostring(Bridge.ReadAttribute(tool, "Damage") or "—"), tostring(Bridge.GetToolMastery(player, tool.Name) or "—"))
		else
			equipInfo = s.inventory.selected .. " | não está na mochila"
		end
	end

	-- Loja
	local shopNames = Bridge.UniqueNames(Bridge.ListShops())
	local catalog, itemKeys = {}, {}
	for _, item in ipairs(shopItemsFor(player)) do
		local avail = "disponível"
		if item.stock ~= nil then
			avail = item.stock > 0 and ("estoque " .. item.stock) or "esgotado"
		end
		table.insert(catalog, string.format("%s | %s | preço %s | %s", itemKey(item), item.category, item.price and tostring(item.price) or "?", avail))
		table.insert(itemKeys, itemKey(item))
	end
	local selectedItemInfo = "Selecione um item"
	if s.shop.selectedItem ~= "" then
		for _, item in ipairs(Bridge.ListShopItems(nil)) do
			if itemKey(item) == s.shop.selectedItem or item.name == s.shop.selectedItem then
				selectedItemInfo = string.format("%s | preço %s %s | %s", item.name, tostring(item.price or "?"), item.currency or "", (item.stock == nil or item.stock > 0) and "disponível" or "esgotado")
			end
		end
	end
	local purchaseHistory = {}
	for _, h in ipairs(s.shop.history) do
		table.insert(purchaseHistory, string.format("%s/%s | %d | %s", h.shop, h.item, h.price, os.date("%H:%M:%S", h.time)))
	end
	local balance = Bridge.GetStat(player, ctx.Config.ShopCurrency)

	-- Eventos
	local eventNames, eventList, limited = {}, {}, {}
	for _, e in ipairs(Bridge.ListEvents()) do
		table.insert(eventNames, e.name)
		table.insert(eventList, describeInstance(e.instance))
		if e.instance:GetAttribute("Limited") == true or e.instance:GetAttribute("LimitedTime") ~= nil then
			table.insert(limited, describeInstance(e.instance))
		end
	end
	local eventInfo, eventRewards, eventProgress = "Selecione um evento", "—", "—"
	if s.event.selected ~= "" then
		local inst = Bridge.FindInFolder("Events", s.event.selected)
		if inst then
			eventInfo = describeInstance(inst)
			eventRewards = attrText(inst, "Reward") or "definida pelo jogo"
			local prog = inst:GetAttribute("Progress")
			eventProgress = prog ~= nil and tostring(prog) or (Bridge.ReadAttribute(inst, "Active") == true and "Em andamento" or "Sem progresso informado")
		end
	end

	return {
		fruit = {
			names = fruitNames,
			selected = s.fruit.selected,
			compare = s.fruit.compare,
			skill = s.fruit.skill,
			skills = fruitSkills,
			skillMultiplier = s.fruit.skill ~= "" and (s.fruit.skillConfig[s.fruit.skill] or ctx.Config.Combat.SkillMultiplier) or ctx.Config.Combat.SkillMultiplier,
			info = selectedFruitInfo,
			comparison = comparison,
			inventory = fruitInventory,
			storage = fruitStorage,
			world = worldFruitList,
			equipped = eqFruit or "Nenhuma",
			mastery = fruitMastery,
			collected = s.stats.fruitsCollected,
			folder = Bridge.GetFolder("Fruits") ~= nil,
		},
		raid = {
			names = raidNames,
			selected = s.raid.selected,
			info = raidInfo,
			all = raidInfos,
			rewards = raidRewards,
			active = s.raid.active or "Nenhuma",
			progress = s.raid.active and (s.raid.goal > 0 and string.format("%d/%d abates", s.raid.kills, s.raid.goal) or string.format("%d abates", s.raid.kills)) or "Sem raid ativa",
			history = raidHistory,
			party = party,
			folder = Bridge.GetFolder("Raids") ~= nil,
		},
		sea = {
			names = seaNames,
			selected = s.sea.selected,
			info = seaSelectedInfo,
			events = seaList,
			beasts = seaBeasts,
			marine = marine,
			bosses = seaBosses,
			notifications = s.sea.notifications,
			folder = Bridge.GetFolder("SeaEvents") ~= nil,
		},
		inventory = {
			items = invAll,
			names = invNames,
			filter = s.inventory.filter,
			search = s.inventory.search,
			selected = s.inventory.selected,
			equipInfo = equipInfo,
			stats = string.format("Armas %d | Frutas %d | Estilos %d | Acessórios %d | Materiais %d", counts.Arma, counts.Fruta, counts["Estilo de Luta"], counts["Acessório"], counts.Material),
		},
		shop = {
			shops = shopNames,
			selectedShop = s.shop.selectedShop,
			category = s.shop.category,
			selectedItem = s.shop.selectedItem,
			catalog = catalog,
			items = itemKeys,
			itemInfo = selectedItemInfo,
			history = purchaseHistory,
			balance = balance ~= nil and tostring(balance) or "—",
			folder = Bridge.GetFolder("Shops") ~= nil,
		},
		event = {
			names = eventNames,
			selected = s.event.selected,
			info = eventInfo,
			all = eventList,
			limited = limited,
			rewards = eventRewards,
			progress = eventProgress,
			notifications = s.event.notifications,
			folder = Bridge.GetFolder("Events") ~= nil,
		},
	}
end

function WorldSystemsModule.Cleanup(player: Player)
	lastPurchase[player] = nil
	purchaseBusy[player] = nil
end

function WorldSystemsModule.Init(context)
	ctx = context
end

return WorldSystemsModule
