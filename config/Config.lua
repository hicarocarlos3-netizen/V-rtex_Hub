--!strict
-- ============================================================
-- Vórtex-Hub | Config (ModuleScript)
-- Local: ReplicatedStorage/VortexHub/Config
--
-- Este é o ÚNICO lugar onde você precisa ajustar nomes de pastas,
-- stats e valores para conectar o hub ao seu mapa.
-- ============================================================

local Config = {}

-- Identidade
Config.BrandName = "Vórtex-Hub"
Config.Version = "1.0.0"

-- ------------------------------------------------------------
-- AUTORIZAÇÃO
-- ------------------------------------------------------------
-- Coloque aqui os UserIds que podem usar o hub (o seu, por exemplo).
-- Para descobrir seu UserId: no Studio, aba Home > Game Settings não mostra;
-- use o site do Roblox: abra seu perfil, o número na URL é o seu UserId.
Config.AdminUserIds = {
	-- 123456789,
} :: { number }

-- O dono do jogo (CreatorId) sempre tem acesso.
Config.AllowGameCreator = true

-- Em testes dentro do Studio (Play / Play Here), libera o hub para facilitar.
Config.AllowAllInStudio = true

-- Opcional: liberar o hub para quem possui um Gamepass.
Config.RequireGamepass = false
Config.GamepassId = 0 -- ID do Gamepass (0 = nenhum)

-- ------------------------------------------------------------
-- PASTAS DO WORKSPACE
-- O hub procura primeiro um filho direto do Workspace com esse nome.
-- Se não achar, procura em qualquer nível dentro do Workspace.
-- Se o seu mapa usa outros nomes, troque aqui.
-- ------------------------------------------------------------
Config.Folders = {
	Enemies = "Enemies",
	Bosses = "Bosses",
	Islands = "Islands",
	NPCs = "NPCs",
	Quests = "Quests",
	Shops = "Shops",
	Fruits = "Fruits",
	Raids = "Raids",
	SeaEvents = "SeaEvents",
	Events = "Events",
	Drops = "Drops",
	Training = "TrainingAreas", -- arenas de treino (opcional)
}

-- Nomes alternativos aceitos automaticamente (caso a pasta tenha outro nome comum)
Config.FolderAliases = {
	Enemies = { "Enemies", "Mobs", "NPCs_Inimigos", "Inimigos" },
	Bosses = { "Bosses", "Boss", "Chefes" },
	Islands = { "Islands", "Ilhas", "Map", "Mapa" },
	NPCs = { "NPCs", "NPC", "QuestNPCs" },
	Quests = { "Quests", "Missoes", "Missões" },
	Shops = { "Shops", "Lojas", "Shop" },
	Fruits = { "Fruits", "Frutas", "FruitSpawns" },
	Raids = { "Raids" },
	SeaEvents = { "SeaEvents", "Sea", "Mar" },
	Events = { "Events", "Eventos" },
	Drops = { "Drops", "DroppedItems", "Itens" },
	Training = { "TrainingAreas", "Arenas", "Arena" },
} :: { [string]: { string } }

-- ------------------------------------------------------------
-- STATS DO JOGADOR (leaderstats ou Attributes do Player)
-- O hub testa cada nome da lista, na ordem.
-- ------------------------------------------------------------
Config.StatNames = {
	Level = { "Level", "Nivel", "Nível", "Lvl" },
	XP = { "XP", "Exp", "Experience", "Experiencia" },
	Money = { "Beli", "Money", "Cash", "Dinheiro", "Coins", "Gold" },
	Fragments = { "Fragments", "Fragmentos", "Fragment", "Gems" },
	Mastery = { "Mastery", "Maestria" },
	Race = { "Race", "Raca", "Raça" },
	Build = { "Build" },
} :: { [string]: { string } }

-- Moeda usada nas compras da loja (chave de Config.StatNames)
Config.ShopCurrency = "Money"

-- ------------------------------------------------------------
-- ATRIBUTOS LIDOS DOS OBJETOS DO MAPA (opcionais)
-- ------------------------------------------------------------
Config.Attributes = {
	Level = { "Level", "Nivel", "Nível" },
	Health = { "Health", "HP", "Vida" }, -- usado se o NPC não tiver Humanoid
	Damage = { "Damage", "Dano" },
	Mastery = { "Mastery", "Maestria" },
	Rarity = { "Rarity", "Raridade" },
	Price = { "Price", "Preco", "Preço", "Cost", "Custo" },
	Currency = { "Currency", "Moeda" },
	Stock = { "Stock", "Estoque" },
	Category = { "Category", "Categoria", "Type", "Tipo" },
	RespawnTime = { "RespawnTime", "Respawn" },
	Reward = { "Reward", "Rewards", "Recompensa" },
	RewardMoney = { "RewardBeli", "RewardMoney", "Beli" },
	RewardXP = { "RewardXP", "XP" },
	RewardFragments = { "RewardFragments", "Fragments" },
	Target = { "Target", "Enemy", "Alvo" },
	TargetCount = { "TargetCount", "Amount", "Quantidade", "Kills" },
	Giver = { "Giver", "QuestGiver", "NPC" },
	Region = { "Region", "Island", "Ilha", "Regiao", "Região" },
	MinLevel = { "MinLevel", "RequiredLevel", "LevelRequired" },
	IsBoss = { "IsBoss", "Boss" },
	Active = { "Active", "Ativo" },
	MaterialDrop = { "MaterialDrop", "DropsMaterial" },
	Skill = { "Skill", "IsSkill", "Habilidade" },
	Fruit = { "Fruit", "IsFruit", "Fruta" },
} :: { [string]: { string } }

-- ------------------------------------------------------------
-- COMBATE / FARM
-- ------------------------------------------------------------
Config.Combat = {
	DefaultDamage = 25, -- dano por golpe se a arma não tiver atributo Damage
	AttackInterval = 0.6, -- segundos entre golpes
	SkillInterval = 2.5, -- segundos entre habilidades
	SkillMultiplier = 2.0, -- multiplicador padrão de habilidade
	DefaultDistance = 8, -- distância do alvo (studs)
	MinDistance = 3,
	MaxDistance = 30,
	SearchRadius = 1500, -- raio máximo de busca de alvos
	AttackRange = 14, -- alcance do Auto Attack sem mover o jogador
	MovePlayer = true, -- o servidor posiciona o jogador perto do alvo durante o farm
	LoopInterval = 0.2, -- frequência do loop de automação
	CollectDistance = 25, -- distância máxima para coletar frutas/drops
}

-- ------------------------------------------------------------
-- RECOMPENSAS
-- Por padrão o hub NÃO dá recompensas próprias ao matar NPCs,
-- para não duplicar as recompensas que o seu jogo já entrega.
-- Ative apenas se o seu jogo não recompensar mortes.
-- ------------------------------------------------------------
Config.Rewards = {
	GrantFarmRewards = false,
	BeliPerKill = 50,
	XPPerKill = 25,
	FragmentsPerBoss = 5,
	-- Recompensas de missão: usadas quando a missão não define as próprias.
	GrantQuestRewards = true,
	QuestBeli = 100,
	QuestXP = 80,
	DefaultQuestTargetCount = 5,
}

-- ------------------------------------------------------------
-- INTEGRAÇÃO OPCIONAL COM SISTEMAS EXISTENTES DO SEU JOGO
-- Se o seu jogo já tem funções próprias, coloque o nome de um
-- BindableFunction existente em ServerStorage ou ServerScriptService.
-- O hub chama :Invoke(...) e usa o sistema do seu jogo.
-- Deixe "" para usar a lógica própria do hub.
-- ------------------------------------------------------------
Config.Hooks = {
	AcceptQuest = "", -- Invoke(player, questName)
	TurnInQuest = "", -- Invoke(player, questName)
	Purchase = "", -- Invoke(player, shopName, itemName)
	GiveReward = "", -- Invoke(player, { Money = n, XP = n, Fragments = n })
}

-- Permite trocar o Build pelo hub (define o Attribute "Build" do jogador)
Config.AllowBuildSwitch = true

-- ------------------------------------------------------------
-- INTERFACE
-- ------------------------------------------------------------
Config.DefaultKeybind = "RightShift"
Config.AllowedKeybinds = { "RightShift", "LeftShift", "RightControl", "LeftControl", "K", "H", "J", "P", "M", "F4" }
Config.DefaultTheme = "VortexDark"

-- ------------------------------------------------------------
-- SERVIDOR
-- ------------------------------------------------------------
Config.DataStoreName = "VortexHubSettings_v1"
Config.ActionCooldown = 0.1 -- intervalo mínimo entre ações de um jogador (segundos)
Config.PurchaseCooldown = 1.0
Config.TeleportCooldown = 0.5
Config.LogLimit = 100
Config.HistoryLimit = 25
Config.MaxSavedLocations = 20

return Config
