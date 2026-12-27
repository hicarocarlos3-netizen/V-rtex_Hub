-- ============================================================
-- Vórtex-Hub | CombatBossModule (ModuleScript)
-- Local: ServerScriptService/VortexHubServer/Modules/CombatBossModule
-- Combat Hub + Boss Hub + Mastery Hub.
-- ============================================================

local CombatBossModule = {}
local ctx

-- Registro de chefes: [nome] = { deaths, lastDeath, respawnTime, alive }
local bossRegistry: { [string]: any } = {}
local watched: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function bossInfo(name: string)
	bossRegistry[name] = bossRegistry[name] or { deaths = 0, lastDeath = nil, respawnTime = nil, seenAlive = false }
	return bossRegistry[name]
end

local function refreshBosses()
	local Bridge = ctx.Bridge
	for _, b in ipairs(Bridge.ListBosses(false)) do
		local info = bossInfo(b.name)
		local rt = Bridge.ToNumber(Bridge.ReadAttribute(b.instance, "RespawnTime"))
		if rt then
			info.respawnTime = rt
		end
		if b.alive then
			info.seenAlive = true
			if info.dead then
				info.dead = false
			end
		end
		if not watched[b.instance] then
			watched[b.instance] = true
			local hum = b.instance:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.Died:Connect(function()
					CombatBossModule.RecordBossDeath(b.name)
				end)
			end
		end
	end
end

function CombatBossModule.RecordBossDeath(name: string)
	local info = bossInfo(name)
	-- evita contar duas vezes a mesma morte (Died + loop)
	if info.lastDeath and os.clock() - info.lastDeath < 2 then
		return
	end
	info.deaths += 1
	info.lastDeath = os.clock()
	info.dead = true
end

function CombatBossModule.OnKill(player: Player, target: Instance, isBoss: boolean)
	local s = ctx.GetSession(player)
	if isBoss then
		CombatBossModule.RecordBossDeath(target.Name)
		table.insert(s.bossHistory, 1, { name = target.Name, time = os.time() })
		while #s.bossHistory > ctx.Config.HistoryLimit do
			table.remove(s.bossHistory)
		end
		ctx.AddHistory(player, "progression", "Chefe derrotado: " .. target.Name)
		ctx.Notify(player, "Chefe derrotado", target.Name, "success")
	end
	-- estatísticas de maestria: registra ganho observado
	local eq = ctx.Bridge.GetEquippedTool(player)
	if eq then
		local m = ctx.Bridge.GetToolMastery(player, eq.Name)
		if m then
			local prev = s.mastery.lastSeen[eq.Name]
			if prev and m > prev then
				s.mastery.gained += (m - prev)
			end
			s.mastery.lastSeen[eq.Name] = m
		end
		s.mastery.killsByTool[eq.Name] = (s.mastery.killsByTool[eq.Name] or 0) + 1
	end
end

CombatBossModule.Actions = {}

local function setBool(tbl: string, key: string, label: string)
	return function(player, payload)
		local s = ctx.GetSession(player)
		local v = payload and payload.value
		if typeof(v) ~= "boolean" then
			return { ok = false, message = "Valor inválido." }
		end
		s[tbl][key] = v
		ctx.Log(player, tbl .. "." .. key, tostring(v))
		return { ok = true, message = label .. (v and ": LIGADO" or ": DESLIGADO") }
	end
end

CombatBossModule.Actions["Combat.SetAutoAttack"] = setBool("combat", "autoAttack", "Auto Ataque")
CombatBossModule.Actions["Combat.SetAutoSkill"] = setBool("combat", "autoSkill", "Auto Habilidade")
CombatBossModule.Actions["Combat.SetTraining"] = function(player, payload)
	local res = setBool("combat", "training", "Treino de Combate")(player, payload)
	local s = ctx.GetSession(player)
	if s.combat.training then
		s.combat.arena = false
	end
	return res
end
CombatBossModule.Actions["Combat.SetArena"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	if typeof(v) ~= "boolean" then
		return { ok = false, message = "Valor inválido." }
	end
	if v then
		local areas = ctx.Bridge.ListTrainingAreas()
		if #areas == 0 then
			return { ok = false, message = "Nenhuma arena encontrada (pasta '" .. tostring(ctx.Config.Folders.Training) .. "')." }
		end
		local pos = areas[1].position
		if pos then
			ctx.Modules.TeleportModule.TeleportTo(player, pos, "arena " .. areas[1].name, true)
		end
		s.combat.training = false
	end
	s.combat.arena = v
	ctx.Log(player, "Combat.SetArena", tostring(v))
	return { ok = true, message = "Treino de Arena" .. (v and ": LIGADO" or ": DESLIGADO") }
end

CombatBossModule.Actions["Mastery.SetTraining"] = setBool("mastery", "training", "Treino de Maestria")

local function setString(tbl: string, key: string, label: string, check: ((Player, string) -> boolean)?)
	return function(player, payload)
		local s = ctx.GetSession(player)
		local v = payload and payload.value
		if typeof(v) ~= "string" or #v > 64 then
			return { ok = false, message = "Seleção inválida." }
		end
		if v ~= "" and check and not check(player, v) then
			return { ok = false, message = label .. " inválido: " .. v }
		end
		s[tbl][key] = v
		ctx.GetSession(player).farm.targetInstance = nil
		ctx.MarkSettingsDirty(player)
		return { ok = true, message = label .. ": " .. (v == "" and "Nenhum" or v) }
	end
end

local function ownsTool(player: Player, name: string): boolean
	return ctx.Bridge.FindTool(player, name) ~= nil
end
local function targetExists(_player: Player, name: string): boolean
	return ctx.Bridge.FindInFolder("Enemies", name) ~= nil or ctx.Bridge.FindInFolder("Bosses", name) ~= nil
end
local function bossExists(_player: Player, name: string): boolean
	return ctx.Bridge.FindInFolder("Bosses", name) ~= nil
end

CombatBossModule.Actions["Combat.SetSkillPriority"] = setString("combat", "skillPriority", "Prioridade de habilidade", ownsTool)
CombatBossModule.Actions["Combat.SetTarget"] = setString("combat", "target", "Alvo", targetExists)
CombatBossModule.Actions["Combat.SetBoss"] = setString("combat", "bossTarget", "Chefe", bossExists)
CombatBossModule.Actions["Mastery.SetTarget"] = setString("mastery", "target", "Alvo de treino", targetExists)

CombatBossModule.Actions["Combat.SetWeapon"] = function(player, payload)
	local v = payload and payload.value
	if typeof(v) ~= "string" or v == "" then
		return { ok = false, message = "Selecione uma arma." }
	end
	local ok, msg = ctx.Bridge.EquipTool(player, v)
	if ok then
		ctx.GetSession(player).farm.weapon = v
		ctx.MarkSettingsDirty(player)
		ctx.Log(player, "Combat.SetWeapon", v)
	end
	return { ok = ok, message = msg }
end

CombatBossModule.Actions["Combat.SetCombo"] = function(player, payload)
	return ctx.Modules.AutoFarmModule.Actions["Farm.SetCombo"](player, payload)
end

CombatBossModule.Actions["Combat.ResetStats"] = function(player, _payload)
	local s = ctx.GetSession(player)
	s.combat.damage = 0
	s.combat.hits = 0
	s.combat.skillHits = 0
	return { ok = true, message = "Estatísticas de dano zeradas." }
end

CombatBossModule.Actions["Boss.StartFarm"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	if typeof(v) == "string" and v ~= "" then
		if not bossExists(player, v) then
			return { ok = false, message = "Chefe não encontrado: " .. v }
		end
		s.combat.bossTarget = v
	end
	s.farm.mode = "Boss"
	s.farm.enabled = true
	s.farm.resumeWanted = true
	s.farm.targetInstance = nil
	ctx.Log(player, "Boss.StartFarm", s.combat.bossTarget)
	return { ok = true, message = "Auto Farm de Chefe iniciado" .. (s.combat.bossTarget ~= "" and (": " .. s.combat.bossTarget) or "") }
end

CombatBossModule.Actions["Boss.AutoQuest"] = function(player, payload)
	local s = ctx.GetSession(player)
	local v = payload and payload.value
	if typeof(v) ~= "boolean" then
		return { ok = false, message = "Valor inválido." }
	end
	s.quest.autoBoss = v
	if v then
		s.quest.autoTurnIn = true
		s.quest.autoComplete = true
	end
	ctx.Log(player, "Boss.AutoQuest", tostring(v))
	return { ok = true, message = "Auto Missão de Chefe" .. (v and ": LIGADO" or ": DESLIGADO") }
end

CombatBossModule.Actions["Boss.Teleport"] = function(player, _payload)
	local s = ctx.GetSession(player)
	if s.combat.bossTarget == "" then
		return { ok = false, message = "Selecione um chefe." }
	end
	local pos, err = ctx.Modules.TeleportModule.Resolve(player, "Boss", s.combat.bossTarget)
	if not pos then
		return { ok = false, message = err }
	end
	local ok, msg = ctx.Modules.TeleportModule.TeleportTo(player, pos, s.combat.bossTarget)
	return { ok = ok, message = msg }
end

function CombatBossModule.GetState(player: Player)
	local Bridge = ctx.Bridge
	local s = ctx.GetSession(player)
	refreshBosses()

	local targets = Bridge.UniqueNames(Bridge.ListEnemies(false))
	local bossNames = Bridge.UniqueNames(Bridge.ListBosses(false))
	for _, n in ipairs(bossNames) do
		table.insert(targets, n)
	end

	local weapons, skills = {}, {}
	for _, t in ipairs(Bridge.GetTools(player)) do
		table.insert(weapons, t.name)
		table.insert(skills, t.name)
	end

	-- Chefes
	local tracker, respawns, infos, rewards = {}, {}, {}, {}
	for _, b in ipairs(Bridge.ListBosses(false)) do
		local info = bossInfo(b.name)
		local hp = b.health and string.format(" | Vida %d%s", math.floor(b.health), b.maxHealth and ("/" .. math.floor(b.maxHealth)) or "") or ""
		table.insert(tracker, string.format("%s: %s%s", b.name, b.alive and "Vivo" or "Derrotado", hp))
		local respawnText = "—"
		if not b.alive then
			if info.lastDeath and info.respawnTime then
				local remaining = info.respawnTime - (os.clock() - info.lastDeath)
				respawnText = remaining > 0 and string.format("%ds", math.ceil(remaining)) or "deve renascer em breve"
			elseif info.respawnTime then
				respawnText = string.format("tempo de respawn %ds", info.respawnTime)
			else
				respawnText = "sem atributo RespawnTime"
			end
		else
			respawnText = "vivo agora"
		end
		table.insert(respawns, b.name .. ": " .. respawnText)
		table.insert(infos, string.format("%s | Nível %s%s", b.name, b.level and tostring(b.level) or "?", hp))
		local rw = Bridge.ReadAttribute(b.instance, "Reward")
		local money = Bridge.ReadAttribute(b.instance, "RewardMoney")
		local fr = Bridge.ReadAttribute(b.instance, "RewardFragments")
		local parts = {}
		if rw ~= nil then table.insert(parts, tostring(rw)) end
		if money ~= nil then table.insert(parts, "Dinheiro " .. tostring(money)) end
		if fr ~= nil then table.insert(parts, "Fragmentos " .. tostring(fr)) end
		table.insert(rewards, b.name .. ": " .. (#parts > 0 and table.concat(parts, ", ") or "recompensa definida pelo jogo"))
	end

	local selectedBoss = s.combat.bossTarget
	local selectedInfo = "Nenhum chefe selecionado"
	if selectedBoss ~= "" then
		for _, line in ipairs(infos) do
			if string.sub(line, 1, #selectedBoss + 2) == selectedBoss .. " |" then
				selectedInfo = line
			end
		end
	end

	local history = {}
	for _, h in ipairs(s.bossHistory) do
		table.insert(history, h.name .. " (" .. os.date("%H:%M:%S", h.time) .. ")")
	end

	-- Maestria
	local fruitMastery, weaponMastery, styleMastery = {}, {}, {}
	for _, t in ipairs(Bridge.GetTools(player)) do
		local m = Bridge.GetToolMastery(player, t.name)
		local line = string.format("%s: %s%s", t.name, m and tostring(m) or "sem dado", s.mastery.killsByTool[t.name] and (" | abates " .. s.mastery.killsByTool[t.name]) or "")
		if t.category == "Fruta" then
			table.insert(fruitMastery, line)
		elseif t.category == "Estilo de Luta" then
			table.insert(styleMastery, line)
		else
			table.insert(weaponMastery, line)
		end
	end
	local generalMastery = Bridge.GetStat(player, "Mastery")

	local hits = s.combat.hits
	return {
		autoAttack = s.combat.autoAttack,
		autoSkill = s.combat.autoSkill,
		skillPriority = s.combat.skillPriority,
		target = s.combat.target,
		bossTarget = s.combat.bossTarget,
		training = s.combat.training,
		arena = s.combat.arena,
		combo = s.farm.combo,
		weapon = s.farm.weapon,
		weapons = weapons,
		skills = skills,
		targets = targets,
		bosses = bossNames,
		damage = math.floor(s.combat.damage),
		hits = hits,
		skillHits = s.combat.skillHits,
		avgDamage = hits > 0 and math.floor(s.combat.damage / hits) or 0,
		bossTracker = tracker,
		bossRespawns = respawns,
		bossInfo = selectedInfo,
		bossRewards = rewards,
		bossHistory = history,
		autoBossQuest = s.quest.autoBoss,
		bossFolder = Bridge.GetFolder("Bosses") ~= nil,
		mastery = {
			training = s.mastery.training,
			target = s.mastery.target,
			general = generalMastery ~= nil and tostring(generalMastery) or "—",
			fruit = fruitMastery,
			weapon = weaponMastery,
			style = styleMastery,
			gained = s.mastery.gained,
			kills = s.stats.kills,
		},
		trainingAreas = #Bridge.ListTrainingAreas(),
	}
end

function CombatBossModule.Init(context)
	ctx = context
end

return CombatBossModule
