param(
    [string]$Root = (Split-Path -Parent $PSScriptRoot),
    [string]$Luau = $env:LUAU_EXE
)

# testa loader.lua fora do Roblox, em Luau puro.
# precisa do binario luau (https://github.com/luau-lang/luau/releases):
#   setx LUAU_EXE "C:\caminho\luau.exe"
#   .\tests\run_tests.ps1

$ErrorActionPreference = "Stop"

if (-not $Luau -or -not (Test-Path $Luau)) {
    throw "defina LUAU_EXE ou passe -Luau <caminho do luau.exe>"
}

$files = @("loader.lua", "games.lua", "version.lua", "src/main.lua", "src/games/bloxstrike.lua")

$map = New-Object System.Text.StringBuilder
foreach ($f in $files) {
    $path = Join-Path $Root $f
    $content = Get-Content $path -Raw
    if ($content -match '\]====\]') { throw "delimitador colidiu em $f" }
    [void]$map.AppendLine("FILES['$f'] = [====[")
    [void]$map.Append($content)
    [void]$map.AppendLine("]====]")
}

$prelude = @'
-- teste do loader em Luau puro: stubs de Roblox/executor + HTTP servindo o repo local
local FILES = {}
MARKER_RAN = false
'@

$body = @'

local GENV = {}

local function strip(url)
    local clean = url:gsub("%?.*$", "")
    local base = "https://raw.githubusercontent.com/glowpkj/VELORA/main/"
    if clean:sub(1, #base) == base then return clean:sub(#base + 1) end
    return clean
end

HttpGet = function(url)
    local path = strip(url)
    local body = FILES[path]
    if not body then error("404 " .. path, 0) end
    return body
end

game = {
    PlaceId = 0,
    GameId = 0,
    JobId = "job-test",
    HttpGet = function(self, url) return HttpGet(url) end,
    GetService = function(self, name)
        if name == "StarterGui" then return { SetCore = function() end } end
        if name == "MarketplaceService" then
            return { GetProductInfo = function() error("sem rede no harness") end }
        end
        return {}
    end,
}
getgenv = function() return GENV end
task = { wait = function() end }
warn = function() end
identifyexecutor = function() return "harness-executor" end

local failures = 0

local function check(label, cond, extra)
    if cond then
        print("PASS " .. label)
    else
        failures = failures + 1
        print("FAIL " .. label .. (extra and (" -> " .. tostring(extra)) or ""))
    end
end

local function run_loader(label, overrides)
    for path, body in pairs(overrides or {}) do
        FILES[path] = body
    end
    local fn, err = loadstring(FILES["loader.lua"], "@loader.lua")
    if not fn then error("loadstring falhou: " .. tostring(err)) end
    local ok, run_err = pcall(fn)
    check(label .. " executou", ok, run_err)
    local ctx = GENV.VELORA
    print(string.format("   entry=%s matched_by=%s plan=%d scripts=%d",
        tostring(ctx.entry_name), tostring(ctx.matched_by), #(ctx.plan or {}), #ctx.scripts))
    return ctx
end

-- marcador usado para provar se algum script rodou
FILES["src/marker.lua"] = "MARKER_RAN = true"

-- caso 1: jogo sem entrada -> avisa e nao executa nada
game.PlaceId = 999
game.GameId = 888
MARKER_RAN = false
local ctx = run_loader("sem-entrada", nil)
check("sem entrada nao executa", ctx.matched_by == "none" and #ctx.plan == 0)
check("marker nao rodou", MARKER_RAN == false)

-- caso 2: handler por universe
local manifest_universe = [====[
return {
    places = {},
    universes = {
        [888] = { name = "Universe Jogo", scripts = { "src/marker.lua" } },
    },
}
]====]
MARKER_RAN = false
ctx = run_loader("universe", { ["games.lua"] = manifest_universe })
check("universe resolvido", ctx.matched_by == "universe" and ctx.entry_name == "Universe Jogo", ctx.matched_by)
check("universe script rodou", MARKER_RAN == true)

-- caso 3: place exato tem prioridade
local manifest_place = [====[
return {
    places = {
        [999] = { name = "Place Jogo", scripts = { "src/marker.lua" } },
    },
    universes = {
        [888] = { name = "Universe Jogo", scripts = { "src/marker.lua" } },
    },
}
]====]
MARKER_RAN = false
ctx = run_loader("place", { ["games.lua"] = manifest_place })
check("place tem prioridade", ctx.matched_by == "place" and ctx.entry_name == "Place Jogo", ctx.matched_by)
check("place script rodou", MARKER_RAN == true)

-- caso 4: entrada registrada sem scripts -> nao executa nada
local manifest_empty = [====[
return {
    places = {
        [999] = { name = "Base", scripts = {} },
    },
}
]====]
MARKER_RAN = false
ctx = run_loader("entrada-vazia", { ["games.lua"] = manifest_empty })
check("entrada vazia para", ctx.matched_by == "place" and #ctx.plan == 0)
check("nada rodou", MARKER_RAN == false)

-- caso 5: script com erro nao derruba os demais
FILES["src/broken.lua"] = "error('boom')"
local manifest_multi = [====[
return {
    places = {
        [999] = { name = "Multi", scripts = { "src/broken.lua", "src/marker.lua" } },
    },
}
]====]
MARKER_RAN = false
ctx = run_loader("multi", { ["games.lua"] = manifest_multi })
check("erro isolado", ctx.scripts[1] and not ctx.scripts[1].ok)
check("segundo script roda", ctx.scripts[2] and ctx.scripts[2].ok and MARKER_RAN == true)

-- caso 6: comparacao de versao
local helpers = FILES["loader.lua"]:match("(local function parse_version_parts.-\nend%s*\n+local function version_lt.-\n%s*return false%s*\nend)")
check("helpers extraidos", helpers ~= nil)
if helpers then
    local version_lt = assert(loadstring(helpers .. "\nreturn version_lt"))()
    check("1.0.0 < 1.2.0", version_lt("1.0.0", "1.2.0") == true)
    check("1.2.0 < 1.2.0 falso", version_lt("1.2.0", "1.2.0") == false)
    check("1.2.0 < 1.10.0", version_lt("1.2.0", "1.10.0") == true)
end

print("---")
if failures == 0 then
    print("TODOS OS TESTES PASSARAM")
else
    error(failures .. " teste(s) falharam")
end
'@

$lua = $prelude + "`n" + $map.ToString() + $body
$test_path = Join-Path $env:TEMP "velora-test.lua"
[System.IO.File]::WriteAllText($test_path, $lua, (New-Object System.Text.UTF8Encoding $false))

& $Luau $test_path
exit $LASTEXITCODE
