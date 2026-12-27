# libraries/

Esta pasta está reservada para bibliotecas compartilhadas.

O Vórtex-Hub **não usa nenhuma biblioteca externa**. Tudo é feito com os serviços nativos do Roblox:

- `Players`, `ReplicatedStorage`, `ServerStorage`, `ServerScriptService`
- `DataStoreService` (salvar configurações, protegido com `pcall`)
- `MarketplaceService` (Gamepass opcional)
- `RunService`, `UserInputService`, `TweenService`

Os utilitários compartilhados ficam em `core/GameBridge.lua` (adaptador do mapa) e `config/` (Config e Themes).

Nenhuma dependência foi inventada ou adicionada.
