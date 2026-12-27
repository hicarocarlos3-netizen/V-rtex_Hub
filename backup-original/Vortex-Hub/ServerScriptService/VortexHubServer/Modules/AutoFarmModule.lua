-- ============================================================
-- Vórtex-Hub | AutoFarmModule (ModuleScript)
-- Local: ServerScriptService/VortexHubServer/Modules/AutoFarmModule
-- Loop de automação autoritativo no servidor: Auto Farm (todos os
-- modos), Auto Ataque, Auto Habilidade, combos, treino, coleta de
-- drops e retomada após renascer. Trava anti-duplicação por morte.
-- ============================================================

local AutoFarmModule = {}
local ctx

local MODES = {
	"Level", "NPC", "Selected", "Nearest", "HighestLevel", "Boss", "Mastery",
	"Weapon", "Fruit", "Materials", "Money", "Fragments", "Drops",
}
local MODE_SET = {}
for _, m in ipairs(MODES) do
	MODE_SET[m] = true
end

AutoFarmModule.Modes = MODES

-- Registro de mortes já processadas (anti-duplicação): [Instance] = true
local processedDeaths: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function playerLevel(player: Player): number
	return ctx.Bridge.ToNumber(ctx.Bridge.GetStat(player, "Level")) or 1
end

local function distanceTo(player: Player, entry): number
	local root = ctx.Bridge.GetRoot(player)
	if not root or not entry.position then
		return math.huge
	end
	return (root.Position - entry.position).Magnitude
end

local function nearest(player: Player, list)
	local best, bestD = nil, math.huge
	for _, e in ipairs(list) do
		if e.alive and e.position then
			local d = distanceTo(player, e)
			if d < bestD and d <= ctx.Config.Combat.SearchRadius then
				bestD = d
				best = e
			end
		end
	end
	return best
end

local function filterByName(list, name: string)
	local out = {}
	for _, e in ipairs(list) do
		if e.name == name then
			table.insert(out, e)
		end
	end
	return out
end

local function attrNumber(inst: Instance, key: string): number
	return ctx.Bridge.ToNumber(ctx.Bridge.ReadAttribute(inst, key)) or 0
end

-- Escolhe o alvo de acordo com o modo
function AutoFarmModule.ChooseTarget(player: Player, mode: string, selectedName: string, questTarget: string?, questBoss: boolean)
	local Bridge = ctx.Bridge
	local enemies = Bridge.ListEnemies(true)
	local bosses = Bridge.ListBosses(true)

	if questTarget and questTarget ~= "" then
		local pool = {}
		for _, e in ipairs(enemies) do
			table.insert(pool, e)
		end
		for _, b in ipairs(bosses) do
			table.insert(pool, b)
		end
		return nearest(player, filterByName(pool, questTarget)), "missão"
	end
	if questBoss then
		return nearest(player, bosses), "missão de chefe"
	end

	if mode == "Boss" or mode == "Fragments" then
		local t = nearest(player, bosses)
		if t then
			return t, "chefe"
		end
		if mode == "Fragments" then
			-- sem chefes: inimigo com maior recompensa de fragmentos
			local best, bestV = nil, -1
			for _, e in ipairs(enemies) do
				local v = attrNumber(e.instance, "RewardFragments")
				if v > bestV and e.alive then
					bestV = v
					best = e
				end
			end
			return best or nearest(player, enemies), "fragmentos"
		end
		return nil, "nenhum chefe vivo"
	elseif mode == "Selected" or mode == "Mastery" then
		if selectedName ~= "" then
			local pool = filterByName(enemies, selectedName)
			for _, b in ipairs(filterByName(bosses, selectedName)) do
				table.insert(pool, b)
			end
			return nearest(player, pool), "selecionado"
		end
		return nearest(player, enemies), "mais próximo"
	elseif mode == "HighestLevel" then
		local best, bestL = nil, -1
		for _, e in ipairs(enemies) do
			local l = e.level or 0
			if e.alive and (l > bestL or (l == bestL and best and distanceTo(player, e) < distanceTo(player, best))) then
				bestL = l
				best = e
			end
		end
		return best, "maior nível"
	elseif mode == "Level" then
		local lvl = playerLevel(player)
		local best, bestScore = nil, math.huge
		for _, e in ipairs(enemies) do
			if e.alive then
				local l = e.level or lvl
				-- prefere inimigos até o nível do jogador, mais próximos do nível dele
				local score = (l <= lvl) and (lvl - l) or (l - lvl) * 3 + 100
				score += distanceTo(player, e) / 1000
				if score < bestScore then
					bestScore = score
					best = e
				end
			end
		end
		return best, "nível"
	elseif mode == "Money" then
		local best, bestV = nil, -1
		for _, e in ipairs(enemies) do
			if e.alive then
				local v = attrNumber(e.instance, "RewardMoney")
				if v > bestV or (v == bestV and best and distanceTo(player, e) < distanceTo(player, best)) then
					bestV = v
					best = e
				end
			end
		end
		return best, "dinheiro"
	elseif mode == "Materials" then
		local pool = {}
		for _, e in ipairs(enemies) do
			if Bridge.ReadAttribute(e.instance, "MaterialDrop") ~= nil then
				table.insert(pool, e)
			end
		end
		if #pool > 0 then
			return nearest(player, pool), "materiais"
		end
		return nearest(player, enemies), "materiais (sem marcação, usando mais próximo)"
	end
	-- NPC, Nearest, Weapon, Fruit e padrão
	return nearest(player, enemies), "mais próximo"
end

-- ------------------------------------------------------------
-- Dano
-- ------------------------------------------------------------
local function parseCombo(text: string): { string }
	local steps = {}
	for token in string.gmatch(text or "", "[^,]+") do
		local t = string.upper((string.gsub(token, "%s+", "")))
		if t ~= "" then
			table.insert(steps, t)
		end
		if #steps >= 12 then
			break
		end
	end
	if #steps == 0 then
		steps = { "M1" }
	end
	return steps
end

local function weaponDamage(player: Player, weaponName: string): number
	local Bridge = ctx.Bridge
	local tool = nil
	if weaponName ~= "" then
		tool = Bridge.FindTool(player, weaponName)
	end
	tool = tool or Bridge.GetEquippedTool(player)
	if tool then
		local d = Bridge.ToNumber(Bridge.ReadAttribute(tool, "Damage"))
		if d and d > 0 then
			return d
		end
	end
	return ctx.Config.Combat.DefaultDamage
end

local function skillMultiplier(player: Player, skillName: string): number
	if skillName ~= "" then
		local sess = ctx.GetSession(player)
		local configured = sess and sess.fruit and sess.fruit.skillConfig[skillName]
		if typeof(configured) == "number" and configured > 0 then
			return configured
		end
		local tool = ctx.Bridge.FindTool(player, skillName)
		if tool then
			local m = ctx.Bridge.ToNumber(tool:GetAttribute("SkillMultiplier"))
			if m and m > 0 then
				return m
			end
			local d = ctx.Bridge.ToNumber(ctx.Bridge.ReadAttribute(tool, "Damage"))
			if d and d > 0 then
				return math.max(1, d / math.max(1, ctx.Config.Combat.DefaultDamage))
			end
		end
	end
	return ctx.Config.Combat.SkillMultiplier
end

local function isBossInstance(inst: Instance): boolean
	local folder = ctx.Bridge.GetFolder("Bosses")
	return folder ~= nil and inst:IsDescendantOf(folder)
end

local function onKill(player: Player, target: Instance, isBoss: boolean)
	local Bridge = ctx.Bridge
	local Config = ctx.Config
	local s = ctx.GetSession(player)
	if processedDeaths[target] then
		return
	end
	processedDeaths[target] = true
	-- libera o registro quando o NPC for removido ou reviver
	task.delay(1, function()
		if not target.Parent then
			processedDeaths[target] = nil
		end
	end)

	s.stats.kills += 1
	if isBoss then
		s.stats.bossKills += 1
	end
	s.farm.kills += 1

	if ctx.Modules.QuestModule then
		ctx.Modules.QuestModule.OnKill(player, target.Name, isBoss)
	end
	if ctx.Modules.CombatBossModule then
		ctx.Modules.CombatBossModule.OnKill(player, target, isBoss)
	end
	if ctx.Modules.WorldSystemsModule then
		ctx.Modules.WorldSystemsModule.OnKill(player, target, isBoss)
	end

	if Config.Rewards.GrantFarmRewards then
		local lockKey = "kill:" .. target:GetFullName() .. ":" .. tostring(target)
		if ctx.ClaimLock(player, lockKey, 3) then
			local money = Bridge.ToNumber(Bridge.ReadAttribute(target, "RewardMoney")) or Config.Rewards.BeliPerKill
			local xp = Bridge.ToNumber(Bridge.ReadAttribute(target, "RewardXP")) or Config.Rewards.XPPerKill
			local frags = isBoss and (Bridge.ToNumber(Bridge.ReadAttribute(target, "RewardFragments")) or Config.Rewards.FragmentsPerBoss) or 0
			local hooked = Bridge.CallHook("GiveReward", player, { Money = money, XP = xp, Fragments = frags })
			if not hooked then
				Bridge.AddStat(player, "Money", money)
				Bridge.AddStat(player, "XP", xp)
				if frags > 0 then
					Bridge.AddStat(player, "Fragments", frags)
				end
			end
		end
	end
	ctx.Log(player, "Kill", target.Name)
end

local function dealDamage(player: Player, target: Instance, amount: number, kind: string)
	local s = ctx.GetSession(player)
	local dealt = ctx.Bridge.ApplyDamage(target, amount)
	if dealt > 0 then
		s.stats.damage += dealt
		s.combat.damage += dealt
		s.combat.hits += 1
		if kind == "skill" then
			s.combat.skillHits += 1
		end
	end
	local h = ctx.Bridge.GetHealth(target)
	if h ~= nil and h <= 0 then
		onKill(player, target, isBossInstance(target))
	end
end

-- ------------------------------------------------------------
-- Coleta de drops / materiais
-- ------------------------------------------------------------
local collected: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function collectNearestDrop(player: Player, materialsOnly: boolean): string?
	local Bridge = ctx.Bridge
	local root = Bridge.GetRoot(player)
	if not root then
		return nil
	end
	local best, bestD = nil, math.huge
	for _, d in ipairs(Bridge.ListDrops()) do
		local inst = d.instance
		if not collected[inst] and d.position then
			local isMaterial = Bridge.ReadAttribute(inst, "MaterialDrop") ~= nil or Bridge.ReadAttribute(inst, "Category") == "Material"
			if (not materialsOnly) or isMaterial then
				local dist = (root.Position - d.position).Magnitude
				if dist < bestD then
					bestD = dist
					best = d
				end
			end
		end
	end
	if not best then
		return nil
	end
	if bestD > ctx.Config.Combat.CollectDistance then
		if ctx.Config.Combat.MovePlayer then
			ctx.Modules.TeleportModule.MoveNear(player, best.position, 2)
		end
		return "Indo até o drop: " .. best.name
	end
	if not ctx.ClaimLock(player, "drop:" .. tostring(best.instance), 5) then
		return nil
	end
	collected[best.instance] = true
	local inst = best.instance
	local backpack = player:FindFirstChildOfClass("Backpack")
	if inst:IsA("Tool") and backpack then
		inst.Parent = backpack
	else
		-- registra o item coletado no inventário do hub
		local s = ctx.GetSession(player)
		s.collectedItems[best.name] = (s.collectedItems[best.name] or 0) + 1
		inst:Destroy()
	end
	ctx.GetSession(player).stats.drops += 1
	ctx.Log(player, "Collect", best.name)
	return "Coletado: " .. best.name
end

-- ------------------------------------------------------------
-- Loop por jogador
-- ------------------------------------------------------------
function AutoFarmModule.Step(player: Player)
	local Bridge = ctx.Bridge
	local Config = ctx.Config
	local s = ctx.GetSession(player)
	if not s then
		return
	end

	if ctx.Modules.QuestModule then
		ctx.Modules.QuestModule.AutoStep(player)
	end

	local farm = s.farm
	local combat = s.combat
	local mastery = s.mastery

	local wantsFarm = farm.enabled or mastery.training or combat.training or combat.arena
	local wantsAttack = combat.autoAttack or combat.autoSkill
	if not wantsFarm and not wantsAttack then
		farm.currentTarget = "—"
		return
	end

	if not Bridge.IsCharacterAlive(player) then
		farm.status = "Aguardando renascer"
		return
	end

	-- Modos de coleta
	if farm.enabled and (farm.mode == "Drops" or farm.mode == "Materials") then
		local msg = collectNearestDrop(player, farm.mode == "Materials")
		if msg then
			farm.status = msg
			farm.currentTarget = msg
			return
		elseif farm.mode == "Drops" then
			farm.status = "Nenhum drop disponível"
			farm.currentTarget = "—"
			return
		end
	end

	-- Requisitos de modo
	if farm.enabled and farm.mode == "Weapon" and not Bridge.GetEquippedTool(player) then
		farm.status = "Equipe uma arma para o modo Arma"
		return
	end
	if farm.enabled and farm.mode == "Fruit" and not Bridge.GetEquippedFruit(player) then
		farm.status = "Equipe uma fruta para o modo Fruta"
		return
	end

	-- Equipar arma selecionada
	if farm.weapon ~= "" then
		local eq = Bridge.GetEquippedTool(player)
		if not eq or eq.Name ~= farm.weapon then
			Bridge.EquipTool(player, farm.weapon)
		end
	end

	-- Alvo
	local questTarget, questBoss = nil, false
	if ctx.Modules.QuestModule then
		questTarget, questBoss = ctx.Modules.QuestModule.GetFarmTarget(player)
	end

	local mode = farm.mode
	local selected = farm.selected
	if mastery.training then
		mode = "Mastery"
		selected = mastery.target ~= "" and mastery.target or selected
	elseif combat.training or combat.arena then
		if combat.target ~= "" then
			mode = "Selected"
			selected = combat.target
		end
	elseif not farm.enabled and combat.target ~= "" then
		mode = "Selected"
		selected = combat.target
	end
	if combat.bossTarget ~= "" and (mode == "Boss") then
		selected = combat.bossTarget
		mode = "Selected"
	end

	-- Mantém o alvo atual se ainda estiver vivo e a troca automática estiver desligada
	local target: Instance? = farm.targetInstance
	local targetValid = target ~= nil and target.Parent ~= nil and Bridge.IsAlive(target)
	if targetValid and processedDeaths[target :: Instance] then
		-- reviveu
		processedDeaths[target :: Instance] = nil
	end
	if targetValid and not farm.autoSwitch and farm.lastTargetName and (target :: Instance).Name ~= farm.lastTargetName then
		targetValid = false
	end

	if not targetValid then
		if not farm.autoSwitch and farm.enabled and farm.waitingSwitch then
			farm.status = "Alvo derrotado. Troca automática desligada."
			return
		end
		local entry, reason
		if mode == "Selected" and selected ~= "" then
			entry, reason = AutoFarmModule.ChooseTarget(player, "Selected", selected, questTarget, questBoss)
		elseif mode == "Boss" and combat.bossTarget ~= "" then
			entry, reason = AutoFarmModule.ChooseTarget(player, "Selected", combat.bossTarget, questTarget, questBoss)
		else
			entry, reason = AutoFarmModule.ChooseTarget(player, mode, selected, questTarget, questBoss)
		end
		if not entry then
			farm.status = "Nenhum alvo encontrado (" .. tostring(reason) .. ")"
			farm.currentTarget = "—"
			farm.targetInstance = nil
			return
		end
		target = entry.instance
		farm.targetInstance = target
		farm.lastTargetName = entry.name
		farm.waitingSwitch = false
		farm.reason = reason
	end

	local t = target :: Instance
	farm.currentTarget = t.Name
	local targetPos = Bridge.GetPosition(t)
	local root = Bridge.GetRoot(player)
	if not targetPos or not root then
		return
	end
	local dist = (root.Position - targetPos).Magnitude

	-- Movimento
	if wantsFarm and Config.Combat.MovePlayer then
		ctx.Modules.TeleportModule.MoveNear(player, targetPos, farm.distance)
		dist = farm.distance
	end

	local inRange = dist <= math.max(farm.distance + 4, Config.Combat.AttackRange)
	if not inRange then
		farm.status = "Fora de alcance: " .. t.Name
		return
	end

	local now = os.clock()
	local shouldAttack = farm.enabled or mastery.training or combat.training or combat.arena or combat.autoAttack
	if shouldAttack and now - combat.lastAttack >= Config.Combat.AttackInterval then
		combat.lastAttack = now
		local steps = parseCombo(farm.combo)
		combat.comboIndex = (combat.comboIndex % #steps) + 1
		local step = steps[combat.comboIndex]
		local dmg = weaponDamage(player, farm.weapon)
		if step ~= "M1" then
			dmg *= skillMultiplier(player, farm.skill)
			dealDamage(player, t, dmg, "skill")
		else
			dealDamage(player, t, dmg, "hit")
		end
		farm.status = "Atacando " .. t.Name
	end

	if combat.autoSkill and now - combat.lastSkill >= Config.Combat.SkillInterval then
		combat.lastSkill = now
		local skillName = combat.skillPriority ~= "" and combat.skillPriority or farm.skill
		dealDamage(player, t, weaponDamage(player, farm.weapon) * skillMultiplier(player, skillName), "skill")
		farm.status = "Habilidade em " .. t.Name
	end

	if not Bridge.IsAlive(t) then
		onKill(player, t, isBossInstance(t))
		farm.targetInstance = nil
		if not farm.autoSwitch then
			farm.waitingSwitch = true
		end
	end
end

-- ------------------------------------------------------------
-- Ações
-- ------------------------------------------------------------
AutoFarmModule.Actions = {}

AutoFarmModule.Actions["Farm.SetEnabled"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	if typeof(v) ~= "boolean" then
		return { ok = false, message = "Valor inválido." }
	end
	s.farm.enabled = v
	s.farm.resumeWanted = v
	s.farm.waitingSwitch = false
	s.farm.targetInstance = nil
	s.farm.status = v and "Procurando alvo" or "Parado"
	ctx.Log(player, "Farm.SetEnabled", tostring(v))
	return { ok = true, message = v and "Auto Farm LIGADO" or "Auto Farm DESLIGADO" }
end

AutoFarmModule.Actions["Farm.Stop"] = function(player, _payload)
	local s = ctx.GetSession(player)
	s.farm.enabled = false
	s.farm.resumeWanted = false
	s.farm.targetInstance = nil
	s.farm.status = "Parado"
	s.mastery.training = false
	s.combat.training = false
	s.combat.arena = false
	ctx.Log(player, "Farm.Stop", "")
	return { ok = true, message = "Todas as automações de farm foram paradas." }
end

AutoFarmModule.Actions["Farm.SetMode"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	if typeof(v) ~= "string" or not MODE_SET[v] then
		return { ok = false, message = "Modo inválido." }
	end
	s.farm.mode = v
	s.farm.targetInstance = nil
	s.farm.waitingSwitch = false
	ctx.MarkSettingsDirty(player)
	return { ok = true, message = "Modo de farm: " .. v }
end

local function setFarmString(key: string, label: string, checkTool: boolean)
	return function(player, payload)
		local s = ctx.GetSession(player)
		local v = payload and payload.value
		if typeof(v) ~= "string" or #v > 64 then
			return { ok = false, message = "Seleção inválida." }
		end
		if checkTool and v ~= "" and not ctx.Bridge.FindTool(player, v) then
			return { ok = false, message = "Você não possui: " .. v }
		end
		s.farm[key] = v
		s.farm.targetInstance = nil
		ctx.MarkSettingsDirty(player)
		return { ok = true, message = label .. ": " .. (v == "" and "Nenhum" or v) }
	end
end

AutoFarmModule.Actions["Farm.SetSelected"] = setFarmString("selected", "Alvo selecionado", false)
AutoFarmModule.Actions["Farm.SetWeapon"] = setFarmString("weapon", "Arma", true)
AutoFarmModule.Actions["Farm.SetSkill"] = setFarmString("skill", "Habilidade", false)

AutoFarmModule.Actions["Farm.SetCombo"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	if typeof(v) ~= "string" or #v > 120 then
		return { ok = false, message = "Combo inválido." }
	end
	local steps = parseCombo(v)
	for _, st in ipairs(steps) do
		if not string.match(st, "^[%w_]+$") then
			return { ok = false, message = "Use apenas letras e números separados por vírgula (ex.: M1,M1,Z)." }
		end
	end
	s.farm.combo = table.concat(steps, ",")
	ctx.MarkSettingsDirty(player)
	return { ok = true, message = "Combo definido: " .. s.farm.combo }
end

AutoFarmModule.Actions["Farm.SetDistance"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = tonumber(payload and payload.value)
	if not v then
		return { ok = false, message = "Distância inválida." }
	end
	local c = ctx.Config.Combat
	s.farm.distance = math.clamp(math.floor(v), c.MinDistance, c.MaxDistance)
	ctx.MarkSettingsDirty(player)
	return { ok = true, message = "Distância: " .. s.farm.distance }
end

AutoFarmModule.Actions["Farm.SetAutoSwitch"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	if typeof(v) ~= "boolean" then
		return { ok = false, message = "Valor inválido." }
	end
	s.farm.autoSwitch = v
	s.farm.waitingSwitch = false
	ctx.MarkSettingsDirty(player)
	return { ok = true, message = "Troca automática de alvo: " .. (v and "LIGADA" or "DESLIGADA") }
end

AutoFarmModule.Actions["Farm.SetAutoResume"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	if typeof(v) ~= "boolean" then
		return { ok = false, message = "Valor inválido." }
	end
	s.farm.autoResume = v
	ctx.MarkSettingsDirty(player)
	return { ok = true, message = "Retomada automática: " .. (v and "LIGADA" or "DESLIGADA") }
end

AutoFarmModule.Actions["Farm.NextTarget"] = function(player, _payload)
	local s = ctx.GetSession(player)
	s.farm.targetInstance = nil
	s.farm.waitingSwitch = false
	return { ok = true, message = "Procurando próximo alvo." }
end

-- Renascer: retomada automática
function AutoFarmModule.OnCharacter(player: Player)
	local s = ctx.GetSession(player)
	if not s then
		return
	end
	s.farm.targetInstance = nil
	s.farm.waitingSwitch = false
	if s.farm.autoResume and s.farm.resumeWanted then
		s.farm.enabled = true
		s.farm.status = "Retomado após renascer"
	else
		s.farm.enabled = false
	end
end

function AutoFarmModule.GetState(player: Player)
	local Bridge = ctx.Bridge
	local s = ctx.GetSession(player)
	local enemies = Bridge.ListEnemies(false)
	local bosses = Bridge.ListBosses(false)
	local targets = Bridge.UniqueNames(enemies)
	for _, n in ipairs(Bridge.UniqueNames(bosses)) do
		table.insert(targets, n)
	end
	local weapons, skills = {}, {}
	for _, t in ipairs(Bridge.GetTools(player)) do
		table.insert(weapons, t.name)
		if Bridge.ReadAttribute(t.tool, "Skill") ~= nil or t.category == "Fruta" or t.category == "Estilo de Luta" then
			table.insert(skills, t.name)
		end
	end
	if #skills == 0 then
		skills = table.clone(weapons)
	end
	return {
		enabled = s.farm.enabled,
		mode = s.farm.mode,
		modes = MODES,
		selected = s.farm.selected,
		weapon = s.farm.weapon,
		skill = s.farm.skill,
		combo = s.farm.combo,
		distance = s.farm.distance,
		autoSwitch = s.farm.autoSwitch,
		autoResume = s.farm.autoResume,
		status = s.farm.status,
		currentTarget = s.farm.currentTarget,
		kills = s.farm.kills,
		targets = targets,
		weapons = weapons,
		skills = skills,
		drops = #Bridge.ListDrops(),
		enemiesAlive = #Bridge.ListEnemies(true),
		enemiesFolder = Bridge.GetFolder("Enemies") ~= nil,
	}
end

function AutoFarmModule.Init(context)
	ctx = context
end

return AutoFarmModule
