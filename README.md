# Vórtex-Hub — Projeto Roblox (Luau)

Painel nativo do Roblox Studio para o jogo do Hicaro. Arquitetura cliente/servidor do próprio Roblox, com validação no servidor. Não usa `loadstring`, `HttpGet`, executores nem carregadores externos.

Este repositório tem duas visões do mesmo código:

- **Organização para GitHub** (pastas `config/`, `core/`, `modules/`, `interface/`, `libraries/`): separa os arquivos por responsabilidade.
- **Estrutura original do Roblox Studio** em `backup-original/Vortex-Hub/`: cópia idêntica de como os arquivos ficam dentro do jogo. Também guardada fora do repositório em `/workspace/Vortex-Hub-backup/`.

Os arquivos `.lua` nas pastas organizadas são **cópias byte a byte** dos originais. Nenhum código foi reescrito.

## Estrutura do projeto

```
Vortex-Hub/
├── main.lua                          Ponto de entrada de referência: verificação de dependências
├── README.md                         Este documento
├── LEIA-ME.md                        Guia de instalação no Roblox Studio (original)
├── DOCUMENTACAO.md                   Documentação de módulos, ações e configurações (original)
├── default.project.json              Mapeamento para o Rojo
├── .gitignore
│
├── config/
│   ├── Config.lua                    Configurações centrais
│   └── Themes.lua                    Temas da interface
│
├── core/
│   ├── GameBridge.lua                Adaptador entre o hub e o mapa
│   └── Main.server.lua               Servidor principal (inicialização real do servidor)
│
├── modules/
│   ├── PlayerInfoModule.lua          Principal + Jogador
│   ├── AutoFarmModule.lua            Auto Farm e loop de combate
│   ├── QuestModule.lua               Missões
│   ├── CombatBossModule.lua          Combate, Chefes e Maestria
│   ├── TeleportModule.lua            Teleportes
│   └── WorldSystemsModule.lua        Frutas, Raids, Mar, Inventário, Loja e Eventos
│
├── interface/
│   └── VortexHubClient.client.lua    Interface (ScreenGui) para PC e celular
│
├── libraries/
│   └── LEIA-ME.md                    Nenhuma biblioteca externa é usada
│
└── backup-original/
    └── Vortex-Hub/                   Estrutura original do Roblox Studio (cópia de segurança)
        ├── LEIA-ME.md
        ├── DOCUMENTACAO.md
        ├── ReplicatedStorage/VortexHub/
        │   ├── Config.lua
        │   ├── Themes.lua
        │   └── GameBridge.lua
        ├── ServerScriptService/VortexHubServer/
        │   ├── Main.server.lua
        │   └── Modules/
        │       ├── PlayerInfoModule.lua
        │       ├── AutoFarmModule.lua
        │       ├── QuestModule.lua
        │       ├── CombatBossModule.lua
        │       ├── TeleportModule.lua
        │       └── WorldSystemsModule.lua
        └── StarterPlayer/StarterPlayerScripts/
            └── VortexHubClient.client.lua
```

## Função de cada pasta

| Pasta | Função |
|---|---|
| `config/` | Valores configuráveis: autorização, nomes de pastas do mapa, stats, combate, recompensas e temas. |
| `core/` | Núcleo: adaptador do jogo (`GameBridge`) e o Script do servidor que inicializa tudo. |
| `modules/` | Funcionalidades do servidor, uma por área do hub. |
| `interface/` | Interface do jogador (cliente). Só desenha a tela e envia pedidos ao servidor. |
| `libraries/` | Reservada para bibliotecas. Hoje não há nenhuma; só a explicação. |
| `backup-original/` | Cópia de segurança da estrutura original, sem alterações. |

## Função de cada arquivo e onde ele ficava originalmente

| Arquivo organizado | Local original (Roblox Studio) | Tipo no Studio | Função |
|---|---|---|---|
| `config/Config.lua` | `ReplicatedStorage/VortexHub/Config` | ModuleScript | Autorização (AdminUserIds, criador, Studio, Gamepass), nomes de pastas e stats, combate, recompensas, hooks opcionais, atalho e tema padrão. |
| `config/Themes.lua` | `ReplicatedStorage/VortexHub/Themes` | ModuleScript | Temas `VortexDark`, `OceanBlue` e `CrimsonNight`. |
| `core/GameBridge.lua` | `ReplicatedStorage/VortexHub/GameBridge` | ModuleScript | Encontra pastas do Workspace, stats (leaderstats/Attributes), ferramentas, missões, lojas e atributos reais. |
| `core/Main.server.lua` | `ServerScriptService/VortexHubServer` (Script chamado `VortexHubServer`) | Script | Cria os remotes, autoriza, limita frequência, registra logs, salva/carrega configurações no DataStore, distribui ações e roda o loop de automação. |
| `modules/PlayerInfoModule.lua` | `ServerScriptService/VortexHubServer/Modules/PlayerInfoModule` | ModuleScript | Informações do jogador, sessão, builds, atributos e progressão. |
| `modules/AutoFarmModule.lua` | `ServerScriptService/VortexHubServer/Modules/AutoFarmModule` | ModuleScript | Auto Farm em todos os modos, ataque automático, combos, coleta de drops e retomada após renascer. |
| `modules/QuestModule.lua` | `ServerScriptService/VortexHubServer/Modules/QuestModule` | ModuleScript | Aceitar, acompanhar, completar e entregar missões, com trava anti-duplicação. |
| `modules/CombatBossModule.lua` | `ServerScriptService/VortexHubServer/Modules/CombatBossModule` | ModuleScript | Combate, chefes (rastreador, respawn, histórico) e maestria. |
| `modules/TeleportModule.lua` | `ServerScriptService/VortexHubServer/Modules/TeleportModule` | ModuleScript | Teleportes validados, locais salvos, favoritos e retorno. |
| `modules/WorldSystemsModule.lua` | `ServerScriptService/VortexHubServer/Modules/WorldSystemsModule` | ModuleScript | Frutas, raids, mar, inventário, loja (compra validada) e eventos. |
| `interface/VortexHubClient.client.lua` | `StarterPlayer/StarterPlayerScripts/VortexHubClient` | LocalScript | Interface com 15 categorias, pesquisa, temas, atalho e suporte a celular. |
| `main.lua` | opcional: `ReplicatedStorage/VortexHub/main` | ModuleScript | Novo. Verifica dependências; não inicia o hub. |
| `LEIA-ME.md` | `LEIA-ME.md` | — | Guia de instalação. |
| `DOCUMENTACAO.md` | `DOCUMENTACAO.md` | — | Documentação das funções. |

## Dependências

O Roblox não carrega pastas inteiras. Cada ModuleScript é carregado por um `require` explícito, e Scripts/LocalScripts são iniciados pelo próprio jogo.

| Arquivo | Depende de | Como |
|---|---|---|
| `config/Config.lua` | nada | — |
| `config/Themes.lua` | nada | — |
| `core/GameBridge.lua` | Config | `require(script.Parent:WaitForChild("Config"))` |
| `modules/*.lua` | nada por `require` | Recebem Config, GameBridge e os outros módulos pelo contexto (`ctx`) entregue por `Main.server.lua` |
| `core/Main.server.lua` | Config, Themes, GameBridge e os 6 módulos | `require` de `ReplicatedStorage/VortexHub/*` e `require` dos filhos de `script.Modules` |
| `interface/VortexHubClient.client.lua` | Config, Themes, remotes `VortexHubRemotes` | `require` de `ReplicatedStorage/VortexHub/*`; espera os remotes criados pelo servidor |
| `main.lua` | confere todos os anteriores | `require` nativo dos ModuleScripts compartilhados |

Uso entre módulos em tempo de execução (via `ctx.Modules`, não por `require`):
- `AutoFarmModule` → `QuestModule`, `CombatBossModule`, `WorldSystemsModule`, `TeleportModule`
- `CombatBossModule` → `AutoFarmModule`, `TeleportModule`
- `QuestModule` → `TeleportModule`
- `WorldSystemsModule` → `TeleportModule`

Não há dependência circular: nenhum módulo faz `require` de outro módulo.

### Ordem de carregamento

1. `Config`
2. `Themes`
3. `GameBridge` (precisa de `Config`)
4. Módulos do servidor (`PlayerInfoModule`, `TeleportModule`, `QuestModule`, `CombatBossModule`, `WorldSystemsModule`, `AutoFarmModule`)
5. `Main.server.lua` inicia o servidor, cria os remotes e chama `Init` em cada módulo
6. `VortexHubClient` inicia no cliente depois que os remotes existem

## main.lua

`main.lua` é o ponto de entrada de referência do repositório. Ele **não** liga o hub uma segunda vez, porque o servidor (`VortexHubServer`) e o cliente (`VortexHubClient`) já são iniciados pelo Roblox. Ele:

- impede verificação duplicada na mesma sessão (use `Verificar(true)` para repetir);
- confere se cada dependência existe e se é do tipo certo (ModuleScript, Script, LocalScript, Folder);
- detecta dependência circular no grafo declarado;
- carrega `Config`, `Themes` e `GameBridge` com `require` nativo (o cache do Roblox evita executar de novo);
- avisa se houver dois Scripts `VortexHubServer` (inicialização duplicada);
- mostra mensagens claras no Output quando algo falta, dizendo o caminho no Studio e o arquivo do repositório.

Para usar: crie um ModuleScript chamado `main` dentro de `ReplicatedStorage/VortexHub`, cole o conteúdo e, no Command Bar do Studio, rode:

```lua
require(game.ReplicatedStorage.VortexHub.main).Verificar()
```

## Arquivos duplicados ou desnecessários

- As pastas `config/`, `core/`, `modules/` e `interface/` contêm cópias dos arquivos de `backup-original/`. Isso é intencional: a cópia organizada é para o GitHub e a original é a cópia de segurança. **Nada foi apagado.**
- `LEIA-ME.md` e `DOCUMENTACAO.md` aparecem na raiz e dentro de `backup-original/Vortex-Hub/`, pelo mesmo motivo.
- Não há arquivos desnecessários nem código duplicado dentro dos scripts.

## Instalação no Roblox Studio (manual)

Siga o `LEIA-ME.md`. Resumo da hierarquia:

```
ReplicatedStorage
└── VortexHub (Folder)
    ├── Config (ModuleScript)       ← config/Config.lua
    ├── Themes (ModuleScript)       ← config/Themes.lua
    ├── GameBridge (ModuleScript)   ← core/GameBridge.lua
    └── main (ModuleScript, opcional) ← main.lua
ServerScriptService
└── VortexHubServer (Script)        ← core/Main.server.lua
    └── Modules (Folder)
        ├── PlayerInfoModule (ModuleScript)
        ├── AutoFarmModule (ModuleScript)
        ├── QuestModule (ModuleScript)
        ├── CombatBossModule (ModuleScript)
        ├── TeleportModule (ModuleScript)
        └── WorldSystemsModule (ModuleScript)
StarterPlayer
└── StarterPlayerScripts
    └── VortexHubClient (LocalScript) ← interface/VortexHubClient.client.lua
```

Os nomes precisam ser exatamente esses. Os remotes `ReplicatedStorage/VortexHubRemotes` são criados pelo servidor.

## Hospedagem no GitHub

1. Crie um repositório (público ou privado) chamado, por exemplo, `vortex-hub`.
2. Envie o conteúdo desta pasta (a raiz do repositório deve ter `main.lua`, `README.md`, `config/`, `core/`, etc.).
3. Comandos:
   ```bash
   git init
   git add .
   git commit -m "Vórtex-Hub: estrutura organizada"
   git branch -M main
   git remote add origin https://github.com/SEU-USUARIO/vortex-hub.git
   git push -u origin main
   ```
4. URLs Raw: cada arquivo pode ser visto/baixado individualmente em
   `https://raw.githubusercontent.com/SEU-USUARIO/vortex-hub/main/config/Config.lua`
   (troque o caminho para o arquivo desejado). Essas URLs servem só para consultar ou baixar o código. O jogo **não** baixa nem executa código da internet: a instalação é feita dentro do Studio (manual ou pelo Rojo).
5. Não coloque senhas, tokens ou chaves no repositório. O projeto não precisa de nenhum.

## Rojo

O arquivo `default.project.json` mapeia as pastas organizadas para a hierarquia do Studio:

- `config/Config.lua`, `config/Themes.lua`, `core/GameBridge.lua`, `main.lua` → `ReplicatedStorage/VortexHub`
- `core/Main.server.lua` → Script `ServerScriptService/VortexHubServer`
- `modules/` → `ServerScriptService/VortexHubServer/Modules`
- `interface/VortexHubClient.client.lua` → `StarterPlayer/StarterPlayerScripts/VortexHubClient`

Uso:
```bash
rojo serve
```
Depois conecte pelo plugin do Rojo no Studio. Ou gere um arquivo:
```bash
rojo build -o Vortex-Hub.rbxlx
```
Os sufixos `.server.lua`, `.client.lua` e `.lua` fazem o Rojo criar Script, LocalScript e ModuleScript.

## Atualização

1. Edite o arquivo na pasta organizada (`config/`, `core/`, `modules/` ou `interface/`).
2. Se mudar nomes de pastas do mapa ou permissões, edite `config/Config.lua`.
3. Sincronize com o Studio (Rojo) ou copie e cole o conteúdo no objeto correspondente da tabela acima.
4. Se usar GitHub: `git add .`, `git commit -m "descrição"`, `git push`.
5. Atualize também `backup-original/` só quando quiser guardar um novo ponto de restauração.
6. Rode a verificação do `main.lua` e teste com **Play** no Studio.
7. Registre a mudança no changelog abaixo.

## Changelog

### 1.0.0 — 27/12/2026
- Criado o Vórtex-Hub completo na estrutura do Roblox Studio (`ReplicatedStorage`, `ServerScriptService`, `StarterPlayer`).
- Organização para GitHub: arquivos copiados, sem alteração de conteúdo, para `config/`, `core/`, `modules/` e `interface/`.
- Criada a pasta `libraries/` com explicação de que não há bibliotecas externas.
- Criado `main.lua` (verificação de dependências, sem iniciar o hub de novo).
- Criado `default.project.json` para o Rojo.
- Criada a cópia de segurança `backup-original/Vortex-Hub/` (e `/workspace/Vortex-Hub-backup/`).
- Criado este `README.md`.
- Nenhum arquivo original foi apagado ou reescrito.
