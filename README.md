# VELORA

Script hub para Roblox com loader remoto, deteccao de jogo e handlers por place.

## Uso

Cole no executor:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/glowpkj/VELORA/main/loader.lua"))()
```

O loader:

1. Confere a versao remota em `version.lua` e se auto-atualiza se houver loader mais novo.
2. Identifica o jogo atual: `PlaceId`, `GameId`, `JobId`, nome via MarketplaceService.
3. Resolve o handler em `games.lua` na ordem: place exato -> entrada com `universe_id` -> universe.
4. Sem script para o jogo: avisa no print e para. Com script: baixa e executa cada um, com retry, cache-bust e traceback.
5. Publica o contexto em `getgenv().VELORA` e mostra um toast com o resultado.

## Estrutura

```
VELORA/
  loader.lua           # bootstrap: HTTP, versao, deteccao de jogo, execucao
  games.lua            # manifesto place/universe -> scripts
  version.lua          # versoes do loader e do hub (fonte do auto-update)
  src/
    main.lua           # handler universal (HUD de status)
    games/
      _template.lua    # modelo para novos handlers
  sync.ps1             # ponte local <-> repositorio
  watch.ps1            # auto-commit/push por salvamento
```

## Adicionar um jogo

1. Copie `src/games/_template.lua` para `src/games/<slug>.lua` e implemente.
2. Registre em `games.lua` (scripts vazio = registrado, mas sem nada para rodar):

```lua
places = {
    [PLACE_ID] = { name = "Nome do Jogo", scripts = { "src/games/<slug>.lua" } },
},
```

3. Subiu. O loader resolve por `PlaceId` na proxima execucao, sem mudar a URL.

## Contexto disponivel nos scripts

```lua
local ctx = getgenv().VELORA
ctx.game.place_id, ctx.game.game_id, ctx.game.job_id
ctx.game.place_name, ctx.game.universe_name, ctx.game.executor
ctx.loader_version, ctx.entry_name, ctx.matched_by
ctx.scripts  -- resultado por script: { path, ok, err, ms }
```

## Versionamento

- Versão única do projeto em `version.lua`: `return { version = "0.0.0" }`.
- `loader.lua` repete a mesma versão em `CONFIG.version`.
- A cada update, sobe a versão nos dois. Se a remota for maior, o loader atual baixa e executa o novo automaticamente.
- A versão em execução aparece no primeiro print do loader.

## Sync

```powershell
.\sync.ps1 status
.\sync.ps1 pull
.\sync.ps1 push -Message "feat: ..."
.\sync.ps1 sync
.\watch.ps1   # opcional: envia a cada salvamento
```

## Testes

Os testes rodam o loader de verdade (HTTP simulado servindo os arquivos locais), em Luau puro:

```powershell
# baixe o binario em https://github.com/luau-lang/luau/releases (luau-windows.zip)
$env:LUAU_EXE = "C:\caminho\luau.exe"
.\tests\run_tests.ps1
```

Cobrem: resolucao de handler (place > universe), para quando o jogo nao tem script, isolamento de erro por script e comparacao de versao.

## Notas tecnicas

- HTTP: tenta `game:HttpGet` com e sem nocache, `HttpGet` global e `request`/`http_request`/`syn.request`.
- Cada script roda em `xpcall` com traceback; falha de um nao derruba os demais.
- `src/main.lua` e o handler universal e nao depende de nenhum jogo especifico.
