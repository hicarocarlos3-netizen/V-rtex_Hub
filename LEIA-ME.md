# Vórtex-Hub — Guia de instalação (Roblox Studio)

O **Vórtex-Hub** é um painel nativo do Roblox Studio para o seu próprio jogo. Ele funciona com a arquitetura normal cliente/servidor do Roblox: a interface fica no cliente e **todas** as ações são validadas no servidor. Não usa executor, `loadstring` nem `HttpGet`.

## 1. Estrutura final no Explorer

```
ReplicatedStorage
└── VortexHub                 (Folder)
    ├── Config                (ModuleScript)
    ├── Themes                (ModuleScript)
    └── GameBridge            (ModuleScript)

ServerScriptService
└── VortexHubServer           (Script)  ← é o arquivo Main.server.lua
    └── Modules               (Folder)
        ├── PlayerInfoModule  (ModuleScript)
        ├── AutoFarmModule    (ModuleScript)
        ├── QuestModule       (ModuleScript)
        ├── CombatBossModule  (ModuleScript)
        ├── TeleportModule    (ModuleScript)
        └── WorldSystemsModule(ModuleScript)

StarterPlayer
└── StarterPlayerScripts
    └── VortexHubClient       (LocalScript)
```

Os remotes `ReplicatedStorage/VortexHubRemotes` (`ActionRemote` e `StateRemote`) são criados sozinhos pelo servidor quando o jogo inicia.

## 2. Passo a passo

1. Abra seu jogo no Roblox Studio.
2. Em **ReplicatedStorage**, crie uma **Folder** chamada `VortexHub`.
3. Dentro dela, crie 3 **ModuleScripts**: `Config`, `Themes` e `GameBridge`.
   - Abra `ReplicatedStorage/VortexHub/Config.lua` deste pacote, copie todo o conteúdo e cole no ModuleScript `Config` (apague o `return` padrão antes).
   - Repita com `Themes.lua` → `Themes` e `GameBridge.lua` → `GameBridge`.
4. Em **ServerScriptService**, crie um **Script** chamado `VortexHubServer`.
   - Cole nele o conteúdo de `ServerScriptService/VortexHubServer/Main.server.lua`.
5. Dentro do Script `VortexHubServer`, crie uma **Folder** chamada `Modules`.
6. Dentro de `Modules`, crie 6 **ModuleScripts** com exatamente estes nomes e cole o conteúdo do arquivo correspondente:
   - `PlayerInfoModule` ← `PlayerInfoModule.lua`
   - `AutoFarmModule` ← `AutoFarmModule.lua`
   - `QuestModule` ← `QuestModule.lua`
   - `CombatBossModule` ← `CombatBossModule.lua`
   - `TeleportModule` ← `TeleportModule.lua`
   - `WorldSystemsModule` ← `WorldSystemsModule.lua`
7. Em **StarterPlayer > StarterPlayerScripts**, crie um **LocalScript** chamado `VortexHubClient` e cole o conteúdo de `StarterPlayer/StarterPlayerScripts/VortexHubClient.client.lua`.
8. Clique em **Play** e teste. No Studio todos têm acesso (`AllowAllInStudio = true`).

> Dica: os nomes precisam ser exatamente iguais, porque os scripts procuram os módulos pelo nome.

## 3. Quem pode usar o hub

Abra `ReplicatedStorage/VortexHub/Config`:

- **AdminUserIds**: coloque seu UserId (o número que aparece na URL do seu perfil no Roblox). Exemplo: `Config.AdminUserIds = { 123456789 }`.
- **AllowGameCreator = true**: o dono do jogo sempre tem acesso.
- **AllowAllInStudio = true**: libera para todos apenas durante testes no Studio. No jogo publicado isso não vale.
- **RequireGamepass / GamepassId**: se quiser liberar o hub para quem comprar um Gamepass, crie o Gamepass, coloque o ID em `GamepassId` e mude `RequireGamepass = true`.

Quem não tem permissão simplesmente não vê a interface, e o servidor recusa qualquer pedido.

## 4. Conectar ao seu mapa

O hub procura pastas dentro do **Workspace**. Se o seu mapa usa outros nomes, troque em `Config.Folders` (e, se quiser, em `Config.FolderAliases`):

| Chave | Nome padrão | Usado por |
|---|---|---|
| Enemies | `Enemies` | Farm, Combate, Maestria |
| Bosses | `Bosses` | Farm de chefe, Boss Hub |
| Islands | `Islands` | Teleporte, região atual |
| NPCs | `NPCs` | Teleporte, missões |
| Quests | `Quests` | Quest Hub |
| Shops | `Shops` | Shop Hub |
| Fruits | `Fruits` | Fruit Hub |
| Raids | `Raids` | Raid Hub |
| SeaEvents | `SeaEvents` | Sea Hub |
| Events | `Events` | Event Hub |
| Drops | `Drops` | Farm de Drops/Materiais |
| Training | `TrainingAreas` | Treino de arena |

Se uma pasta não existir ainda, o hub não quebra: a aba **Principal** mostra quais pastas foram encontradas e os botões avisam com uma mensagem clara.

### Atributos opcionais (recomendados)

Coloque estes **Attributes** nos objetos para o hub usar seus valores reais:

- Inimigos/Chefes: `Level`, `Damage`, `RewardBeli`, `RewardXP`, `RewardFragments`, `RespawnTime` (chefes), `MaterialDrop`, `Sea = true` (chefes marítimos). A vida é lida do `Humanoid`; se não houver Humanoid, o hub usa o atributo `Health`.
- Missões (filhos de `Quests`, ou um filho `Quest` dentro de um NPC): `Target` (nome do NPC alvo), `TargetCount`, `MinLevel`, `Giver`, `Region`, `IsBoss`, `RewardBeli`, `RewardXP`, `RewardFragments`.
- Itens de loja (filhos de cada loja): `Price`, `Currency` (use "Fragments" para cobrar fragmentos), `Stock`, `Category` ("Fruta", "Arma", "Estilo de Luta"). Se o item for uma `Tool`, ela é clonada para a mochila; senão, fica registrado em `VortexInventory` no jogador.
- Frutas: `Rarity`, `Damage`, `Mastery`, `Price`.
- Raids: `MinLevel`, `TargetCount` (abates para concluir), `RewardFragments`, `Reward`.
- Eventos do mar / eventos: `Active` (true/false) para as notificações de surgimento, `Limited = true`, `Progress`, `Reward`.
- Ferramentas (Tools): `Damage`, `Mastery`, `Category`, `Skill` (marca como habilidade), `SkillMultiplier`.

### Stats do jogador

O hub lê `leaderstats` (ou Attributes do Player, ou pastas `Data`/`Stats`/`PlayerData`). Os nomes aceitos ficam em `Config.StatNames` (Level, XP, Beli/Money, Fragments, Mastery, Race, Build).

### Integração com sistemas que você já tem (opcional)

Se o seu jogo já tem funções próprias de missão, loja ou recompensa, crie/aponte um **BindableFunction** em ServerStorage e coloque o nome em `Config.Hooks`:

- `AcceptQuest` → `Invoke(player, nomeDaMissao)`
- `TurnInQuest` → `Invoke(player, nomeDaMissao)`
- `Purchase` → `Invoke(player, nomeDaLoja, nomeDoItem)` (retorne `false` para recusar)
- `GiveReward` → `Invoke(player, { Money = n, XP = n, Fragments = n })`

Se ficar vazio (`""`), o hub usa a própria lógica.

## 5. Recompensas e duplicação

- `Config.Rewards.GrantFarmRewards = false` (padrão): o hub **não** dá dinheiro/XP ao derrotar NPCs, para não duplicar o que o seu jogo já dá. Mude para `true` só se o seu jogo não recompensar mortes.
- Entregas de missão e recompensas de raid têm trava anti-duplicação por ciclo.
- Compras têm trava de compra em andamento, tempo mínimo entre compras e verificação de saldo e estoque no servidor.

## 6. Salvar configurações

Para salvar tema, atalho e configurações de farm entre sessões, ative **Game Settings > Security > Enable Studio Access to API Services** (e publique o jogo). Sem isso, o hub continua funcionando, mas as configurações valem só durante a sessão.

## 7. Controles

- **PC**: tecla `RightShift` (padrão) abre/minimiza. Troque em Configurações.
- **Celular/Tablet**: toque no botão flutuante **VH** para abrir.
- Arraste pela barra superior para mover a janela.
- A barra de pesquisa filtra funções de todas as categorias.
