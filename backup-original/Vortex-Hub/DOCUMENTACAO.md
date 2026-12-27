# Vórtex-Hub — Documentação

Versão 1.0.0. Sistema nativo cliente/servidor para Roblox Studio.

## Visão geral

| Arquivo | Tipo | Função |
|---|---|---|
| ReplicatedStorage/VortexHub/Config | ModuleScript | Configurações centrais: autorização, nomes de pastas, stats, combate, recompensas, hooks, atalho e tema padrão. |
| ReplicatedStorage/VortexHub/Themes | ModuleScript | Temas `VortexDark`, `OceanBlue` e `CrimsonNight` com todos os tokens de cor. |
| ReplicatedStorage/VortexHub/GameBridge | ModuleScript | Adaptador que encontra pastas, objetos, stats, ferramentas e atributos reais do seu jogo. |
| ServerScriptService/VortexHubServer | Script | Servidor principal: remotes, autorização, limite de frequência, logs, DataStore, distribuição de ações e loop de automação. |
| Modules/PlayerInfoModule | ModuleScript | Principal + Jogador. |
| Modules/AutoFarmModule | ModuleScript | Loop de Auto Farm e combate automático. |
| Modules/QuestModule | ModuleScript | Missões. |
| Modules/CombatBossModule | ModuleScript | Combate, Chefes e Maestria. |
| Modules/TeleportModule | ModuleScript | Teleportes. |
| Modules/WorldSystemsModule | ModuleScript | Frutas, Raids, Mar, Inventário, Loja e Eventos. |
| StarterPlayerScripts/VortexHubClient | LocalScript | Interface (ScreenGui) para PC e celular. |

## Comunicação

- `ReplicatedStorage/VortexHubRemotes/ActionRemote` (RemoteEvent)
  - Cliente → Servidor: `FireServer(acao, payload, requestId)`
  - Servidor → Cliente: `"ActionResult", requestId, { ok, message }` e `"Notify", { title, text, kind }`
- `ReplicatedStorage/VortexHubRemotes/StateRemote` (RemoteFunction)
  - `"CheckAccess"` → `{ authorized, brand, version }`
  - `"GetSnapshot"` → estado completo (jogador, farm, missões, combate, teleporte, mundo, pastas, configurações)
  - `"GetLogs"` → últimos logs (somente administradores)

O servidor verifica autorização e limite de frequência em **cada** ação.

## Módulos

### PlayerInfoModule
Mostra nível, XP, dinheiro, fragmentos, fruta equipada, maestria, região atual (ilha mais próxima), status dos módulos, tempo e estatísticas da sessão, vida, raça, atributos, builds e histórico de progressão.
- `Player.Refresh`: atualiza as informações.
- `Player.SetBuild`: define o Attribute `Build` se existir a pasta `Builds` no jogador.
- `Player.GetLogs`: logs (administradores).

### AutoFarmModule
Loop no servidor. Modos: Level, NPC, Selected, Nearest, HighestLevel, Boss, Mastery, Weapon, Fruit, Materials, Money, Fragments, Drops.
- `Farm.SetEnabled`, `Farm.Stop`, `Farm.SetMode`, `Farm.SetSelected`, `Farm.SetWeapon`, `Farm.SetSkill`, `Farm.SetCombo`, `Farm.SetDistance` (3 a 30), `Farm.SetAutoSwitch`, `Farm.SetAutoResume`, `Farm.NextTarget`.
- Posiciona o jogador perto do alvo (se `Config.Combat.MovePlayer`), aplica dano pelo servidor (dano da arma via atributo `Damage` ou `DefaultDamage`), segue o combo e usa habilidades.
- Cada morte é processada uma única vez (trava anti-duplicação) e é informada aos módulos de missão, chefes e raids.
- Ao renascer, retoma o farm se "Retomada automática" estiver ligada.

### QuestModule
- `Quest.SetAutoAccept`, `Quest.SetAutoComplete`, `Quest.SetAutoTurnIn`, `Quest.SetAutoLevel`, `Quest.SetAutoBoss`, `Quest.SetRepeater`
- `Quest.Select`, `Quest.SelectRegion`, `Quest.SelectNPC`
- `Quest.Accept`, `Quest.Complete`, `Quest.TurnIn`, `Quest.Abandon`, `Quest.GoToGiver`
- Detecta missões em `Quests` e em filhos `Quest` dos NPCs. O progresso conta abates do alvo da missão. A entrega usa trava por ciclo para não dar recompensa duas vezes.

### CombatBossModule
- Combate: `Combat.SetAutoAttack`, `Combat.SetAutoSkill`, `Combat.SetSkillPriority`, `Combat.SetCombo`, `Combat.SetWeapon`, `Combat.SetTarget`, `Combat.SetTraining`, `Combat.SetArena`, `Combat.ResetStats`.
- Chefes: `Combat.SetBoss`, `Boss.StartFarm`, `Boss.AutoQuest`, `Boss.Teleport`. Rastreador de vida, respawn (atributo `RespawnTime`), recompensas e histórico.
- Maestria: `Mastery.SetTarget`, `Mastery.SetTraining`. Mostra maestria de frutas, armas e estilos de luta lidas das Tools/stats.

### TeleportModule
- `Teleport.Go` com `category` = Island, NPC, Quest, Boss, Shop, Custom ou Favorite. O destino é resolvido no servidor pelo nome; o cliente nunca envia coordenadas.
- `Teleport.Return`: volta à posição anterior.
- `Teleport.SaveCustom`, `Teleport.RemoveCustom`, `Teleport.SaveFavorite`, `Teleport.RemoveFavorite`: salvam a posição atual do jogador (persistidos no DataStore).

### WorldSystemsModule
- Frutas: `Fruit.Select`, `Fruit.Compare`, `Fruit.SelectSkill`, `Fruit.SetSkillMultiplier`, `Fruit.Collect`, `Fruit.Store`, `Fruit.Equip`, `Fruit.Teleport`.
- Raids: `Raid.Select`, `Raid.Start`, `Raid.Finish`, `Raid.Teleport`. Progresso por abates, grupo e histórico.
- Mar: `Sea.Select`, `Sea.Teleport`, `Sea.SetNotifications`.
- Eventos: `Event.Select`, `Event.Teleport`, `Event.SetNotifications`.
- Inventário: `Inventory.SetFilter`, `Inventory.Search`, `Inventory.Select`, `Inventory.Equip`.
- Loja: `Shop.SelectShop`, `Shop.SetCategory`, `Shop.SelectItem`, `Shop.Buy` (valida preço, saldo, estoque, tempo mínimo e compra em andamento).

### Configurações (servidor principal)
- `Settings.SetTheme`, `Settings.SetKeybind`, `Settings.SetNotifications`, `Settings.Save`, `Settings.Reset`.

## Interface

- 15 categorias: Principal, Farm, Missões, Frutas, Combate, Chefes, Teleporte, Maestria, Raids, Mar, Inventário, Loja, Jogador, Eventos, Configurações.
- Componentes: Toggle ON/OFF, Dropdown (opções atualizadas pelo servidor), Slider, Campo de texto, Botão de ação, Cartão de informação e Notificações.
- Janela arrastável, minimizar/maximizar, botão flutuante VH, atalho configurável, pesquisa global, temas e escala automática para telas pequenas.

## Configuração (Config.lua)

| Opção | Padrão | Descrição |
|---|---|---|
| AdminUserIds | {} | UserIds com acesso. |
| AllowGameCreator | true | Dono do jogo tem acesso. |
| AllowAllInStudio | true | Libera em testes no Studio. |
| RequireGamepass / GamepassId | false / 0 | Libera por Gamepass. |
| Folders / FolderAliases | ver arquivo | Nomes das pastas do Workspace. |
| StatNames | ver arquivo | Nomes dos stats do jogador. |
| ShopCurrency | "Money" | Moeda usada na loja. |
| Attributes | ver arquivo | Nomes de atributos lidos dos objetos. |
| Combat.* | ver arquivo | Dano, intervalos, distância, raio de busca. |
| Rewards.GrantFarmRewards | false | Recompensas próprias por abate. |
| Rewards.GrantQuestRewards | true | Recompensas ao entregar missão. |
| Hooks.* | "" | BindableFunctions do seu jogo (opcional). |
| DefaultKeybind | "RightShift" | Atalho padrão. |
| DefaultTheme | "VortexDark" | Tema padrão. |
| DataStoreName | "VortexHubSettings_v1" | Nome do DataStore. |
| ActionCooldown | 0.1 | Intervalo mínimo entre ações. |
