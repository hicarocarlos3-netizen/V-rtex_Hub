-- ============================================================
-- Vórtex-Hub | TeleportModule (ModuleScript)
-- Local: ServerScriptService/VortexHubServer/Modules/TeleportModule
-- Teleport Hub: teletransportes validados no servidor para ilhas,
-- NPCs, missões, chefes, lojas, locais personalizados, favoritos
-- e retorno à posição anterior.
-- ============================================================

local TeleportModule = {}
local ctx

local lastTeleport: { [Player]: number } = {}

local CATEGORY_FOLDER = {
	Island = "Islands",
	NPC = "NPCs",
	Boss = "Bosses",
	Shop = "Shops",
	Raid = "Raids",
	Sea = "SeaEvents",
	Event = "Events",
	Training = "Training",
	Fruit = "Fruits",
}

local function findSaved(list, name: string)
	for _, loc in ipairs(list) do
		if loc.name == name then
			return loc
		end
	end
	return nil
end

-- Resolve o destino a partir de uma categoria e nome. Nunca aceita
-- coordenadas enviadas pelo cliente.
function TeleportModule.Resolve(player: Player, category: string, name: string): (Vector3?, string?)
	local Bridge = ctx.Bridge
	local s = ctx.GetSession(player)
	if category == "Quest" then
		local q = Bridge.GetQuest(name)
		if not q then
			return nil, "Missão não encontrada: " .. name
		end
		local pos = Bridge.GetPosition(q.instance)
		if not pos and q.giver then
			pos = Bridge.GetPosition(Bridge.FindInFolder("NPCs", q.giver))
		end
		if not pos and q.region then
			pos = Bridge.GetPosition(Bridge.FindInFolder("Islands", q.region))
		end
		if not pos then
			return nil, "A missão '" .. name .. "' não tem posição, NPC ou região localizável."
		end
		return pos, nil
	elseif category == "Custom" then
		local loc = findSaved(s.settings.customLocations, name)
		if not loc then
			return nil, "Local personalizado não encontrado: " .. name
		end
		return Vector3.new(loc.x, loc.y, loc.z), nil
	elseif category == "Favorite" then
		local loc = findSaved(s.settings.favorites, name)
		if not loc then
			return nil, "Favorito não encontrado: " .. name
		end
		return Vector3.new(loc.x, loc.y, loc.z), nil
	end
	local folderKey = CATEGORY_FOLDER[category]
	if not folderKey then
		return nil, "Categoria de teleporte inválida."
	end
	local inst = Bridge.FindInFolder(folderKey, name)
	if not inst then
		return nil, string.format("'%s' não encontrado em %s.", name, tostring(ctx.Config.Folders[folderKey]))
	end
	local pos = Bridge.GetPosition(inst)
	if not pos then
		return nil, "'" .. name .. "' não tem uma posição válida."
	end
	return pos, nil
end

function TeleportModule.TeleportTo(player: Player, position: Vector3, label: string, ignoreCooldown: boolean?): (boolean, string)
	local Bridge = ctx.Bridge
	local now = os.clock()
	if not ignoreCooldown and lastTeleport[player] and now - lastTeleport[player] < ctx.Config.TeleportCooldown then
		return false, "Aguarde um instante antes de teleportar de novo."
	end
	local root = Bridge.GetRoot(player)
	if not root or not Bridge.IsCharacterAlive(player) then
		return false, "Personagem indisponível para teleporte."
	end
	lastTeleport[player] = now
	local s = ctx.GetSession(player)
	s.previousPosition = root.Position
	local char = player.Character :: Model
	local ok, err = pcall(function()
		char:PivotTo(CFrame.new(position + Vector3.new(0, 4, 0)))
	end)
	if not ok then
		return false, "Falha ao teleportar: " .. tostring(err)
	end
	s.stats.teleports += 1
	ctx.Log(player, "Teleport", label)
	return true, "Teleportado para " .. label .. "."
end

-- Posiciona o jogador perto de um alvo (usado pelo Auto Farm, sem cooldown e sem gravar retorno)
function TeleportModule.MoveNear(player: Player, targetPos: Vector3, distance: number)
	local root = ctx.Bridge.GetRoot(player)
	if not root then
		return
	end
	local offset = root.Position - targetPos
	local flat = Vector3.new(offset.X, 0, offset.Z)
	if flat.Magnitude < 0.1 then
		flat = Vector3.new(0, 0, 1)
	end
	local desired = targetPos + flat.Unit * distance + Vector3.new(0, 2, 0)
	if (root.Position - desired).Magnitude > 2 then
		local char = player.Character
		if char then
			pcall(function()
				char:PivotTo(CFrame.lookAt(desired, Vector3.new(targetPos.X, desired.Y, targetPos.Z)))
			end)
		end
	end
end

local function cleanName(v: any): string?
	if typeof(v) ~= "string" then
		return nil
	end
	v = string.gsub(v, "^%s+", "")
	v = string.gsub(v, "%s+$", "")
	if v == "" then
		return nil
	end
	if #v > 32 then
		v = string.sub(v, 1, 32)
	end
	return v
end

local function saveLocation(player: Player, listKey: string, payload)
	local s = ctx.GetSession(player)
	local name = cleanName(payload and payload.value)
	if not name then
		return { ok = false, message = "Digite um nome para o local." }
	end
	local root = ctx.Bridge.GetRoot(player)
	if not root then
		return { ok = false, message = "Personagem indisponível." }
	end
	local list = s.settings[listKey]
	local existing = findSaved(list, name)
	local p = root.Position
	if existing then
		existing.x, existing.y, existing.z = p.X, p.Y, p.Z
	else
		if #list >= ctx.Config.MaxSavedLocations then
			return { ok = false, message = "Limite de locais salvos atingido." }
		end
		table.insert(list, { name = name, x = p.X, y = p.Y, z = p.Z })
	end
	ctx.MarkSettingsDirty(player)
	ctx.Log(player, "Teleport.Save", listKey .. ": " .. name)
	return { ok = true, message = "Local salvo: " .. name }
end

local function removeLocation(player: Player, listKey: string, payload)
	local s = ctx.GetSession(player)
	local name = payload and payload.value
	if typeof(name) ~= "string" then
		return { ok = false, message = "Selecione um local." }
	end
	local list = s.settings[listKey]
	for i, loc in ipairs(list) do
		if loc.name == name then
			table.remove(list, i)
			ctx.MarkSettingsDirty(player)
			return { ok = true, message = "Local removido: " .. name }
		end
	end
	return { ok = false, message = "Local não encontrado: " .. name }
end

TeleportModule.Actions = {}

TeleportModule.Actions["Teleport.Go"] = function(player, payload)
	if typeof(payload) ~= "table" or typeof(payload.category) ~= "string" then
		return { ok = false, message = "Pedido de teleporte inválido." }
	end
	local name = payload.value
	if typeof(name) ~= "string" or name == "" then
		return { ok = false, message = "Selecione um destino." }
	end
	local pos, err = TeleportModule.Resolve(player, payload.category, name)
	if not pos then
		return { ok = false, message = err or "Destino inválido." }
	end
	local ok, msg = TeleportModule.TeleportTo(player, pos, name)
	return { ok = ok, message = msg }
end

TeleportModule.Actions["Teleport.Return"] = function(player, _payload)
	local s = ctx.GetSession(player)
	if not s.previousPosition then
		return { ok = false, message = "Nenhuma posição anterior registrada." }
	end
	local prev = s.previousPosition
	local ok, msg = TeleportModule.TeleportTo(player, prev, "posição anterior")
	return { ok = ok, message = msg }
end

TeleportModule.Actions["Teleport.SaveCustom"] = function(player, payload)
	return saveLocation(player, "customLocations", payload)
end
TeleportModule.Actions["Teleport.RemoveCustom"] = function(player, payload)
	return removeLocation(player, "customLocations", payload)
end
TeleportModule.Actions["Teleport.SaveFavorite"] = function(player, payload)
	return saveLocation(player, "favorites", payload)
end
TeleportModule.Actions["Teleport.RemoveFavorite"] = function(player, payload)
	return removeLocation(player, "favorites", payload)
end

function TeleportModule.GetState(player: Player)
	local Bridge = ctx.Bridge
	local s = ctx.GetSession(player)
	local function names(list)
		local out = {}
		for _, loc in ipairs(list) do
			table.insert(out, loc.name)
		end
		return out
	end
	local questNames = {}
	for _, q in ipairs(Bridge.ListQuests()) do
		table.insert(questNames, q.name)
	end
	return {
		islands = Bridge.UniqueNames(Bridge.ListIslands()),
		npcs = Bridge.UniqueNames(Bridge.ListNPCs()),
		quests = questNames,
		bosses = Bridge.UniqueNames(Bridge.ListBosses(false)),
		shops = Bridge.UniqueNames(Bridge.ListShops()),
		customLocations = names(s.settings.customLocations),
		favorites = names(s.settings.favorites),
		hasPrevious = s.previousPosition ~= nil,
	}
end

function TeleportModule.Cleanup(player: Player)
	lastTeleport[player] = nil
end

function TeleportModule.Init(context)
	ctx = context
end

return TeleportModule
