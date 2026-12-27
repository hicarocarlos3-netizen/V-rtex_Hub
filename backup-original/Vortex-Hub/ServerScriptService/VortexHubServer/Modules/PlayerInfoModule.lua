-- ============================================================
-- Vórtex-Hub | PlayerInfoModule (ModuleScript)
-- Local: ServerScriptService/VortexHubServer/Modules/PlayerInfoModule
-- Main + Player Hub: informações do jogador, sessão, builds,
-- atributos e histórico de progressão.
-- ============================================================

local Players = game:GetService("Players")

local PlayerInfoModule = {}

local ctx

local function fmtTime(seconds: number): string
	seconds = math.floor(seconds)
	local h = math.floor(seconds / 3600)
	local m = math.floor((seconds % 3600) / 60)
	local s = seconds % 60
	return string.format("%02d:%02d:%02d", h, m, s)
end

local function show(v: any): string
	if v == nil then
		return "—"
	end
	if typeof(v) == "number" then
		return tostring(math.floor(v * 100) / 100)
	end
	return tostring(v)
end

-- Detecta mudanças de nível/dinheiro para registrar no histórico
function PlayerInfoModule.TrackProgression(player: Player)
	local s = ctx.GetSession(player)
	if not s then
		return
	end
	local level = ctx.Bridge.ToNumber(ctx.Bridge.GetStat(player, "Level"))
	if level and s.lastLevel and level ~= s.lastLevel then
		ctx.AddHistory(player, "progression", string.format("Nível %d → %d", s.lastLevel, level))
	end
	if level then
		s.lastLevel = level
	end
end

function PlayerInfoModule.GetState(player: Player)
	local Bridge = ctx.Bridge
	PlayerInfoModule.TrackProgression(player)
	local s = ctx.GetSession(player)
	local stats = Bridge.GetAllStats(player)
	local tools = Bridge.GetTools(player)
	local equipped = Bridge.GetEquippedTool(player)

	local weapons, fruits, styles = {}, {}, {}
	for _, t in ipairs(tools) do
		if t.category == "Fruta" then
			table.insert(fruits, t.name)
		elseif t.category == "Estilo de Luta" then
			table.insert(styles, t.name)
		else
			table.insert(weapons, t.name)
		end
	end

	local mastery = stats.Mastery
	if equipped then
		mastery = Bridge.GetToolMastery(player, equipped.Name) or mastery
	end

	local hum = Bridge.GetHumanoid(player)
	local modules = {
		{ name = "Auto Farm", active = s.farm.enabled },
		{ name = "Auto Missão", active = s.quest.autoAccept or s.quest.autoComplete or s.quest.autoTurnIn or s.quest.autoLevel or s.quest.autoBoss },
		{ name = "Auto Ataque", active = s.combat.autoAttack },
		{ name = "Auto Habilidade", active = s.combat.autoSkill },
		{ name = "Treino de Combate", active = s.combat.training },
		{ name = "Treino de Arena", active = s.combat.arena },
		{ name = "Treino de Maestria", active = s.mastery.training },
		{ name = "Notificações", active = s.settings.notifications },
	}

	-- Builds disponíveis (pasta Builds do jogador, se existir)
	local builds = {}
	local buildsFolder = player:FindFirstChild("Builds")
	if buildsFolder then
		for _, b in ipairs(buildsFolder:GetChildren()) do
			table.insert(builds, b.Name)
		end
	end
	local buildAttr = Bridge.GetStat(player, "Build")

	-- Atributos de personagem (pasta Attributes/Atributos ou Attributes numéricos do Player)
	local attributes = {}
	for _, folderName in ipairs({ "Attributes", "Atributos", "Stats" }) do
		local f = player:FindFirstChild(folderName)
		if f then
			for _, v in ipairs(f:GetChildren()) do
				if v:IsA("ValueBase") then
					attributes[v.Name] = (v :: any).Value
				end
			end
		end
	end
	for name, value in pairs(player:GetAttributes()) do
		if typeof(value) == "number" then
			attributes[name] = value
		end
	end

	local race = stats.Race
	if race == nil and player.Character then
		race = player.Character:GetAttribute("Race")
	end

	return {
		name = player.Name,
		displayName = player.DisplayName,
		userId = player.UserId,
		level = show(stats.Level),
		xp = show(stats.XP),
		money = show(stats.Money),
		fragments = show(stats.Fragments),
		fruit = Bridge.GetEquippedFruit(player) or "Nenhuma",
		mastery = show(mastery),
		region = Bridge.GetCurrentRegion(player),
		equippedTool = equipped and equipped.Name or "Nenhuma",
		health = hum and string.format("%d / %d", math.floor(hum.Health), math.floor(hum.MaxHealth)) or "—",
		race = show(race),
		build = show(buildAttr),
		builds = builds,
		attributes = attributes,
		rawStats = stats.Raw,
		weapons = weapons,
		fruits = fruits,
		styles = styles,
		modules = modules,
		session = {
			time = fmtTime(os.clock() - s.joinedAt),
			kills = s.stats.kills,
			bossKills = s.stats.bossKills,
			damage = math.floor(s.stats.damage),
			quests = s.stats.questsCompleted,
			purchases = s.stats.purchases,
			teleports = s.stats.teleports,
		},
		progression = s.progression,
		serverPlayers = #Players:GetPlayers(),
	}
end

PlayerInfoModule.Actions = {}

PlayerInfoModule.Actions["Player.Refresh"] = function(player, _payload)
	return { ok = true, message = "Informações atualizadas." }
end

PlayerInfoModule.Actions["Player.SetBuild"] = function(player, payload)
	local Bridge = ctx.Bridge
	if not ctx.Config.AllowBuildSwitch then
		return { ok = false, message = "Troca de build desativada na configuração." }
	end
	local name = payload and payload.value
	if typeof(name) ~= "string" or name == "" then
		return { ok = false, message = "Selecione um build." }
	end
	local buildsFolder = player:FindFirstChild("Builds")
	if not buildsFolder then
		return { ok = false, message = "Nenhuma pasta 'Builds' encontrada no jogador." }
	end
	if not buildsFolder:FindFirstChild(name) then
		return { ok = false, message = "Build inexistente: " .. name }
	end
	player:SetAttribute("Build", name)
	ctx.AddHistory(player, "progression", "Build alterado para " .. name)
	ctx.Log(player, "Player.SetBuild", name)
	return { ok = true, message = "Build selecionado: " .. name }
end

PlayerInfoModule.Actions["Player.GetLogs"] = function(player, _payload)
	if not ctx.IsAdmin(player) then
		return { ok = false, message = "Apenas administradores podem ver os logs." }
	end
	return { ok = true, message = "Logs carregados.", logs = ctx.GetLogs() }
end

function PlayerInfoModule.Init(context)
	ctx = context
end

return PlayerInfoModule
