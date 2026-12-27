-- ============================================================
-- Vórtex-Hub | QuestModule (ModuleScript)
-- Local: ServerScriptService/VortexHubServer/Modules/QuestModule
-- Quest Hub: aceitar, acompanhar, completar e entregar missões,
-- com trava contra entrega duplicada de recompensas.
-- ============================================================

local QuestModule = {}
local ctx

local function questState(player: Player)
	local s = ctx.GetSession(player)
	return s, s.quest
end

-- Filtra missões por região e NPC selecionados
local function filteredQuests(player: Player)
	local _, q = questState(player)
	local out = {}
	for _, info in ipairs(ctx.Bridge.ListQuests()) do
		local okRegion = q.region == "" or info.region == q.region
		local okNpc = q.npc == "" or info.giver == q.npc
		if okRegion and okNpc then
			table.insert(out, info)
		end
	end
	return out
end

-- Escolhe a melhor missão para o nível do jogador
local function bestLevelQuest(player: Player, bossOnly: boolean)
	local level = ctx.Bridge.ToNumber(ctx.Bridge.GetStat(player, "Level")) or 1
	local best, bestLevel = nil, -1
	local fallback = nil
	for _, info in ipairs(filteredQuests(player)) do
		if (not bossOnly) or info.isBoss then
			if info.minLevel <= level then
				if info.minLevel >= bestLevel then
					bestLevel = info.minLevel
					best = info
				end
			end
			if not fallback then
				fallback = info
			end
		end
	end
	return best or fallback
end

function QuestModule.Accept(player: Player, questName: string): (boolean, string)
	local Bridge = ctx.Bridge
	local s, q = questState(player)
	local info = Bridge.GetQuest(questName)
	if not info then
		return false, "Missão não encontrada: " .. tostring(questName)
	end
	local level = Bridge.ToNumber(Bridge.GetStat(player, "Level")) or 0
	if info.minLevel > 0 and level > 0 and level < info.minLevel then
		return false, string.format("Nível insuficiente para '%s' (requer %d).", info.name, info.minLevel)
	end
	if q.active and q.active.name == info.name and not q.active.turnedIn then
		return false, "Essa missão já está ativa."
	end

	-- Integração opcional com o sistema de missões do jogo
	local hooked = Bridge.CallHook("AcceptQuest", player, info.name)

	q.cycle += 1
	q.active = {
		name = info.name,
		target = info.target,
		targetCount = math.max(1, info.targetCount),
		progress = 0,
		isBoss = info.isBoss,
		giver = info.giver,
		region = info.region,
		rewardMoney = info.rewardMoney,
		rewardXP = info.rewardXP,
		rewardFragments = info.rewardFragments,
		completed = false,
		turnedIn = false,
		cycle = q.cycle,
		external = hooked,
		startedAt = os.time(),
	}
	q.selected = info.name
	ctx.Log(player, "Quest.Accept", info.name)
	return true, "Missão aceita: " .. info.name
end

-- Chamado pelo loop de combate quando o jogador derrota um NPC
function QuestModule.OnKill(player: Player, enemyName: string, isBoss: boolean)
	local _, q = questState(player)
	local a = q.active
	if not a or a.completed or a.turnedIn then
		return
	end
	local matches = false
	if a.target and a.target ~= "" then
		matches = string.lower(a.target) == string.lower(enemyName)
	else
		-- Missão sem alvo definido: conta qualquer NPC (ou só chefes, se for missão de chefe)
		matches = (not a.isBoss) or isBoss
	end
	if matches then
		a.progress += 1
		if a.progress >= a.targetCount then
			a.progress = a.targetCount
			a.completed = true
			ctx.Notify(player, "Missão", "Objetivo concluído: " .. a.name, "success")
		end
	end
end

function QuestModule.Complete(player: Player): (boolean, string)
	local _, q = questState(player)
	local a = q.active
	if not a then
		return false, "Nenhuma missão ativa."
	end
	if a.turnedIn then
		return false, "A missão já foi entregue."
	end
	if a.completed then
		return true, "Missão pronta para entrega: " .. a.name
	end
	return false, string.format("Progresso: %d/%d", a.progress, a.targetCount)
end

function QuestModule.TurnIn(player: Player): (boolean, string)
	local Bridge = ctx.Bridge
	local Config = ctx.Config
	local s, q = questState(player)
	local a = q.active
	if not a then
		return false, "Nenhuma missão ativa."
	end
	if not a.completed then
		return false, string.format("Missão incompleta (%d/%d).", a.progress, a.targetCount)
	end
	-- Trava anti-duplicação: cada ciclo de missão só pode ser entregue uma vez
	local lockKey = "quest:" .. a.name .. ":" .. tostring(a.cycle)
	if not ctx.ClaimLock(player, lockKey) then
		return false, "Recompensa desta missão já foi entregue."
	end
	a.turnedIn = true

	local hooked, hookResult = Bridge.CallHook("TurnInQuest", player, a.name)
	local rewardText = ""
	if hooked then
		rewardText = " (recompensa entregue pelo sistema do jogo)"
	elseif Config.Rewards.GrantQuestRewards then
		local money = a.rewardMoney or Config.Rewards.QuestBeli
		local xp = a.rewardXP or Config.Rewards.QuestXP
		local frags = a.rewardFragments or 0
		local rewardHooked = Bridge.CallHook("GiveReward", player, { Money = money, XP = xp, Fragments = frags })
		if not rewardHooked then
			if money > 0 then
				Bridge.AddStat(player, "Money", money)
			end
			if xp > 0 then
				Bridge.AddStat(player, "XP", xp)
			end
			if frags > 0 then
				Bridge.AddStat(player, "Fragments", frags)
			end
		end
		rewardText = string.format(" (+%d dinheiro, +%d XP%s)", money, xp, frags > 0 and (", +" .. frags .. " fragmentos") or "")
	end
	s.stats.questsCompleted += 1
	table.insert(q.history, 1, { name = a.name, time = os.time() })
	while #q.history > Config.HistoryLimit do
		table.remove(q.history)
	end
	ctx.AddHistory(player, "progression", "Missão entregue: " .. a.name)
	ctx.Log(player, "Quest.TurnIn", a.name)

	local finishedName = a.name
	local wasBoss = a.isBoss
	q.active = nil

	-- Repetidor: aceita novamente a mesma missão
	if q.repeater then
		task.delay(0.5, function()
			if player.Parent and q.repeater and not q.active then
				QuestModule.Accept(player, finishedName)
			end
		end)
	elseif q.autoLevel or q.autoBoss then
		task.delay(0.5, function()
			if player.Parent and not q.active and (q.autoLevel or q.autoBoss) then
				local nextQuest = bestLevelQuest(player, q.autoBoss and not q.autoLevel)
				if nextQuest then
					QuestModule.Accept(player, nextQuest.name)
				end
			end
		end)
	end
	local _ = wasBoss
	return true, "Missão entregue: " .. finishedName .. rewardText
end

-- Passo automático chamado pelo loop principal do servidor
function QuestModule.AutoStep(player: Player)
	local _, q = questState(player)
	local a = q.active

	if not a and (q.autoAccept or q.autoLevel or q.autoBoss) then
		local choice = nil
		if q.autoBoss then
			choice = bestLevelQuest(player, true)
		end
		if not choice and q.autoLevel then
			choice = bestLevelQuest(player, false)
		end
		if not choice and q.autoAccept then
			if q.selected ~= "" and ctx.Bridge.GetQuest(q.selected) then
				choice = ctx.Bridge.GetQuest(q.selected)
			else
				choice = bestLevelQuest(player, false)
			end
		end
		if choice then
			local ok, msg = QuestModule.Accept(player, choice.name)
			if ok then
				ctx.Notify(player, "Missão", msg, "info")
			end
		end
		return
	end

	if a and a.completed and not a.turnedIn and q.autoTurnIn then
		local ok, msg = QuestModule.TurnIn(player)
		if ok then
			ctx.Notify(player, "Missão", msg, "success")
		end
	end
end

-- Informa ao Auto Farm qual alvo a missão ativa precisa (se Auto Complete estiver ligado)
function QuestModule.GetFarmTarget(player: Player): (string?, boolean)
	local _, q = questState(player)
	local a = q.active
	if q.autoComplete and a and not a.completed then
		return a.target, a.isBoss
	end
	return nil, false
end

QuestModule.Actions = {}

local function setQuestFlag(key: string, label: string)
	return function(player, payload)
		local _, q = questState(player)
		local v = payload and payload.value
		if typeof(v) ~= "boolean" then
			return { ok = false, message = "Valor inválido." }
		end
		q[key] = v
		ctx.Log(player, "Quest." .. key, tostring(v))
		return { ok = true, message = label .. (v and ": LIGADO" or ": DESLIGADO") }
	end
end

QuestModule.Actions["Quest.SetAutoAccept"] = setQuestFlag("autoAccept", "Auto Aceitar")
QuestModule.Actions["Quest.SetAutoComplete"] = setQuestFlag("autoComplete", "Auto Completar")
QuestModule.Actions["Quest.SetAutoTurnIn"] = setQuestFlag("autoTurnIn", "Auto Entregar")
QuestModule.Actions["Quest.SetAutoLevel"] = setQuestFlag("autoLevel", "Auto Missão de Nível")
QuestModule.Actions["Quest.SetAutoBoss"] = setQuestFlag("autoBoss", "Auto Missão de Chefe")
QuestModule.Actions["Quest.SetRepeater"] = setQuestFlag("repeater", "Repetidor de Missão")

local function setSelection(key: string, label: string, validator: ((string) -> boolean)?)
	return function(player, payload)
		local _, q = questState(player)
		local v = payload and payload.value
		if typeof(v) ~= "string" then
			return { ok = false, message = "Seleção inválida." }
		end
		if v ~= "" and validator and not validator(v) then
			return { ok = false, message = label .. " não encontrado: " .. v }
		end
		q[key] = v
		return { ok = true, message = label .. ": " .. (v == "" and "Todos" or v) }
	end
end

QuestModule.Actions["Quest.Select"] = setSelection("selected", "Missão", function(v)
	return ctx.Bridge.GetQuest(v) ~= nil
end)
QuestModule.Actions["Quest.SelectRegion"] = setSelection("region", "Região")
QuestModule.Actions["Quest.SelectNPC"] = setSelection("npc", "NPC")

QuestModule.Actions["Quest.Accept"] = function(player, payload)
	local _, q = questState(player)
	local name = (payload and typeof(payload.value) == "string" and payload.value ~= "") and payload.value or q.selected
	if name == "" then
		local best = bestLevelQuest(player, false)
		if not best then
			return { ok = false, message = "Nenhuma missão disponível." }
		end
		name = best.name
	end
	local ok, msg = QuestModule.Accept(player, name)
	return { ok = ok, message = msg }
end

QuestModule.Actions["Quest.Complete"] = function(player, _payload)
	local ok, msg = QuestModule.Complete(player)
	return { ok = ok, message = msg }
end

QuestModule.Actions["Quest.TurnIn"] = function(player, _payload)
	local ok, msg = QuestModule.TurnIn(player)
	return { ok = ok, message = msg }
end

QuestModule.Actions["Quest.Abandon"] = function(player, _payload)
	local _, q = questState(player)
	if not q.active then
		return { ok = false, message = "Nenhuma missão ativa." }
	end
	local name = q.active.name
	q.active = nil
	ctx.Log(player, "Quest.Abandon", name)
	return { ok = true, message = "Missão abandonada: " .. name }
end

QuestModule.Actions["Quest.GoToGiver"] = function(player, _payload)
	local _, q = questState(player)
	local name = (q.active and q.active.name) or q.selected
	if name == "" then
		return { ok = false, message = "Selecione uma missão." }
	end
	local Teleport = ctx.Modules.TeleportModule
	local pos, err = Teleport.Resolve(player, "Quest", name)
	if not pos then
		return { ok = false, message = err }
	end
	local ok, msg = Teleport.TeleportTo(player, pos, name)
	return { ok = ok, message = msg }
end

function QuestModule.GetState(player: Player)
	local Bridge = ctx.Bridge
	local _, q = questState(player)
	local all = Bridge.ListQuests()
	local names, regions, npcs = {}, {}, {}
	local seenR, seenN = {}, {}
	for _, info in ipairs(all) do
		table.insert(names, info.name)
		if info.region and not seenR[info.region] then
			seenR[info.region] = true
			table.insert(regions, info.region)
		end
		if info.giver and not seenN[info.giver] then
			seenN[info.giver] = true
			table.insert(npcs, info.giver)
		end
	end
	-- Regiões também podem vir das ilhas
	for _, isl in ipairs(Bridge.ListIslands()) do
		if not seenR[isl.name] then
			seenR[isl.name] = true
			table.insert(regions, isl.name)
		end
	end
	table.sort(regions)
	table.sort(npcs)

	local detected = {}
	for _, info in ipairs(filteredQuests(player)) do
		table.insert(detected, string.format("%s | Nv. mín %d | Alvo: %s x%d%s", info.name, info.minLevel, info.target or "qualquer", info.targetCount, info.isBoss and " | Chefe" or ""))
	end

	local a = q.active
	local history = {}
	for _, h in ipairs(q.history) do
		table.insert(history, h.name)
	end

	return {
		available = names,
		regions = regions,
		npcs = npcs,
		detected = detected,
		selected = q.selected,
		region = q.region,
		npc = q.npc,
		autoAccept = q.autoAccept,
		autoComplete = q.autoComplete,
		autoTurnIn = q.autoTurnIn,
		autoLevel = q.autoLevel,
		autoBoss = q.autoBoss,
		repeater = q.repeater,
		activeName = a and a.name or "Nenhuma",
		activeTarget = a and (a.target or "Qualquer NPC") or "—",
		progress = a and a.progress or 0,
		targetCount = a and a.targetCount or 0,
		progressText = a and string.format("%d/%d (%.0f%%)", a.progress, a.targetCount, (a.progress / a.targetCount) * 100) or "Sem missão ativa",
		status = a and (a.turnedIn and "Entregue" or (a.completed and "Pronta para entregar" or "Em andamento")) or "Sem missão ativa",
		history = history,
		folderFound = Bridge.GetFolder("Quests") ~= nil or Bridge.GetFolder("NPCs") ~= nil,
	}
end

function QuestModule.Init(context)
	ctx = context
end

return QuestModule
