-- ============================================================
-- Vórtex-Hub | main.lua (ModuleScript de verificação e diagnóstico)
--
-- PONTO DE ENTRADA DE REFERÊNCIA DO REPOSITÓRIO.
--
-- IMPORTANTE:
-- No Roblox, os scripts são iniciados pelo próprio jogo:
--   * Servidor: o Script "VortexHubServer" (core/Main.server.lua),
--     que carrega Config, Themes, GameBridge e os módulos de Modules/.
--   * Cliente: o LocalScript "VortexHubClient" (interface/),
--     que carrega Config e Themes.
-- Por isso este arquivo NÃO inicia o hub de novo (isso duplicaria
-- remotes, loops e conexões). Ele apenas:
--   1. Impede verificação duplicada.
--   2. Confere se todas as dependências existem no lugar certo.
--   3. Confere a ordem de carregamento e a ausência de dependências circulares.
--   4. Carrega os ModuleScripts compartilhados com require nativo
--      (o require do Roblox guarda o resultado em cache, então não
--      executa nada duas vezes).
--   5. Mostra mensagens claras quando algo está faltando.
--
-- Não usa loadstring, HttpGet nem qualquer carregador externo.
--
-- Onde colocar (opcional): ModuleScript chamado "main" dentro de
-- ReplicatedStorage/VortexHub. Para rodar a verificação, cole no
-- Command Bar do Studio:
--     require(game.ReplicatedStorage.VortexHub.main).Verificar()
-- ============================================================

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local StarterPlayer = game:GetService("StarterPlayer")
local RunService = game:GetService("RunService")

local Main = {}

Main.Nome = "Vórtex-Hub"
Main.Versao = "1.0.0"

-- Evita verificação duplicada dentro da mesma sessão
local jaVerificado = false
local ultimoRelatorio = nil

-- ------------------------------------------------------------
-- Mapa de dependências (caminhos reais dentro do Roblox Studio)
-- ------------------------------------------------------------
-- Ordem de carregamento:
--   1. config/Config.lua      -> ReplicatedStorage/VortexHub/Config
--   2. config/Themes.lua      -> ReplicatedStorage/VortexHub/Themes
--   3. core/GameBridge.lua    -> ReplicatedStorage/VortexHub/GameBridge   (depende de Config)
--   4. modules/*.lua          -> ServerScriptService/VortexHubServer/Modules/*
--   5. core/Main.server.lua   -> ServerScriptService/VortexHubServer      (inicia o servidor)
--   6. interface/...client    -> StarterPlayer/StarterPlayerScripts/VortexHubClient
Main.Dependencias = {
	{ nome = "Config", classe = "ModuleScript", repositorio = "config/Config.lua", compartilhado = true },
	{ nome = "Themes", classe = "ModuleScript", repositorio = "config/Themes.lua", compartilhado = true },
	{ nome = "GameBridge", classe = "ModuleScript", repositorio = "core/GameBridge.lua", compartilhado = true },
}

Main.ModulosServidor = {
	{ nome = "PlayerInfoModule", repositorio = "modules/PlayerInfoModule.lua" },
	{ nome = "TeleportModule", repositorio = "modules/TeleportModule.lua" },
	{ nome = "QuestModule", repositorio = "modules/QuestModule.lua" },
	{ nome = "CombatBossModule", repositorio = "modules/CombatBossModule.lua" },
	{ nome = "WorldSystemsModule", repositorio = "modules/WorldSystemsModule.lua" },
	{ nome = "AutoFarmModule", repositorio = "modules/AutoFarmModule.lua" },
}

-- Grafo de dependências usado para detectar ciclos.
-- Os módulos do servidor não usam require entre si: eles recebem
-- referências pelo contexto (ctx.Modules) depois de todos carregados.
Main.Grafo = {
	Config = {},
	Themes = {},
	GameBridge = { "Config" },
	PlayerInfoModule = {},
	TeleportModule = {},
	QuestModule = {},
	CombatBossModule = {},
	WorldSystemsModule = {},
	AutoFarmModule = {},
	MainServidor = { "Config", "Themes", "GameBridge", "PlayerInfoModule", "TeleportModule", "QuestModule", "CombatBossModule", "WorldSystemsModule", "AutoFarmModule" },
	ClienteUI = { "Config", "Themes" },
}

local function detectarCiclo(grafo: { [string]: { string } }): string?
	local estado: { [string]: number } = {} -- 1 = visitando, 2 = concluído
	local pilha = {}
	local ciclo: string? = nil
	local function visitar(no: string)
		if ciclo then
			return
		end
		if estado[no] == 1 then
			table.insert(pilha, no)
			ciclo = table.concat(pilha, " -> ")
			return
		end
		if estado[no] == 2 then
			return
		end
		estado[no] = 1
		table.insert(pilha, no)
		for _, dep in ipairs(grafo[no] or {}) do
			visitar(dep)
		end
		table.remove(pilha)
		estado[no] = 2
	end
	for no in pairs(grafo) do
		visitar(no)
	end
	return ciclo
end

local function checar(relatorio, caminho: string, inst: Instance?, classe: string, repositorio: string)
	if not inst then
		table.insert(relatorio.erros, string.format("Faltando: %s (%s). Arquivo do repositório: %s", caminho, classe, repositorio))
		return false
	end
	if inst.ClassName ~= classe then
		table.insert(relatorio.erros, string.format("Tipo errado: %s é %s, mas deveria ser %s.", caminho, inst.ClassName, classe))
		return false
	end
	table.insert(relatorio.ok, "OK: " .. caminho)
	return true
end

-- ------------------------------------------------------------
-- Verificação principal
-- ------------------------------------------------------------
function Main.Verificar(forcar: boolean?)
	if jaVerificado and not forcar then
		print("[Vórtex-Hub] A verificação já foi executada nesta sessão. Use Verificar(true) para repetir.")
		return ultimoRelatorio
	end
	jaVerificado = true

	local relatorio = { erros = {}, avisos = {}, ok = {}, carregados = {} }

	-- 1) Dependências circulares
	local ciclo = detectarCiclo(Main.Grafo)
	if ciclo then
		table.insert(relatorio.erros, "Dependência circular detectada: " .. ciclo)
	else
		table.insert(relatorio.ok, "OK: nenhuma dependência circular")
	end

	-- 2) Pasta compartilhada
	local hub = ReplicatedStorage:FindFirstChild("VortexHub")
	if not hub then
		table.insert(relatorio.erros, "Faltando: ReplicatedStorage/VortexHub (Folder). Crie a pasta e coloque Config, Themes e GameBridge dentro.")
	else
		for _, dep in ipairs(Main.Dependencias) do
			local inst = hub:FindFirstChild(dep.nome)
			if checar(relatorio, "ReplicatedStorage/VortexHub/" .. dep.nome, inst, dep.classe, dep.repositorio) then
				-- 3) require nativo (com cache) só para confirmar que o módulo carrega
				local ok, resultado = pcall(require, inst)
				if ok and typeof(resultado) == "table" then
					relatorio.carregados[dep.nome] = true
				else
					table.insert(relatorio.erros, string.format("Erro ao carregar %s: %s", dep.nome, ok and "o módulo não retornou uma tabela" or tostring(resultado)))
				end
			end
		end
	end

	-- 4) Servidor (só é visível no servidor)
	if RunService:IsServer() then
		local servidor = ServerScriptService:FindFirstChild("VortexHubServer")
		if checar(relatorio, "ServerScriptService/VortexHubServer", servidor, "Script", "core/Main.server.lua") then
			local pasta = (servidor :: Instance):FindFirstChild("Modules")
			if checar(relatorio, "ServerScriptService/VortexHubServer/Modules", pasta, "Folder", "modules/") then
				for _, m in ipairs(Main.ModulosServidor) do
					checar(relatorio, "ServerScriptService/VortexHubServer/Modules/" .. m.nome, (pasta :: Instance):FindFirstChild(m.nome), "ModuleScript", m.repositorio)
				end
			end
		end
	else
		table.insert(relatorio.avisos, "Verificação do servidor ignorada: execute no servidor (Play, aba Server) para conferir ServerScriptService.")
	end

	-- 5) Cliente
	local sps = StarterPlayer:FindFirstChild("StarterPlayerScripts")
	local cliente = sps and sps:FindFirstChild("VortexHubClient")
	checar(relatorio, "StarterPlayer/StarterPlayerScripts/VortexHubClient", cliente, "LocalScript", "interface/VortexHubClient.client.lua")

	-- 6) Inicialização duplicada do servidor (dois Scripts com o mesmo nome/função)
	local count = 0
	for _, c in ipairs(ServerScriptService:GetChildren()) do
		if c.Name == "VortexHubServer" and c:IsA("Script") then
			count += 1
		end
	end
	if count > 1 then
		table.insert(relatorio.avisos, string.format("Existem %d Scripts chamados VortexHubServer em ServerScriptService. Mantenha apenas um para não duplicar a inicialização.", count))
	end

	relatorio.sucesso = #relatorio.erros == 0

	-- Saída
	print(string.format("[Vórtex-Hub] Verificação %s v%s", Main.Nome, Main.Versao))
	for _, l in ipairs(relatorio.ok) do
		print("  " .. l)
	end
	for _, l in ipairs(relatorio.avisos) do
		warn("  Aviso: " .. l)
	end
	for _, l in ipairs(relatorio.erros) do
		warn("  ERRO: " .. l)
	end
	if relatorio.sucesso then
		print("[Vórtex-Hub] Tudo certo: todas as dependências foram encontradas.")
	else
		warn(string.format("[Vórtex-Hub] %d problema(s) encontrado(s). Veja o LEIA-ME.md para a instalação.", #relatorio.erros))
	end

	ultimoRelatorio = relatorio
	return relatorio
end

function Main.JaVerificado(): boolean
	return jaVerificado
end

return Main
