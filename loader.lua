--[[
    VELORA loader v0.0.31
    uso: bootstrap do repositorio (o caminho vem por commit sha, sem cache de executor)

    fluxo:
      1. auto-update pelo version.lua
      2. identifica jogo: executor, nome e PlaceId
      3. procura handler no games.lua (place -> universe)
      4. sem handler: executa o universal (src/games/universal.lua).
]]

local CONFIG = {
    name = "VELORA",
    version = "0.0.31",
    raw = "https://raw.githubusercontent.com/glowpkj/VELORA/main/",
    manifest_path = "games.lua",
    version_path = "version.lua",
    retries = 3,
    retry_delay = 0.6,
    auto_update = true,
}

local genv = (getgenv and getgenv()) or _G
local compile = loadstring or load

-- caminho imutavel por commit: fura cache por caminho de alguns executores
local commit = genv.__VELORA_COMMIT
if type(commit) == "string" and commit:match("^%x+$") then
    CONFIG.raw = "https://raw.githubusercontent.com/glowpkj/VELORA/" .. commit .. "/"
end

local function log(...)
    print(...)
end

local function debug(...)
    if genv.__VELORA_DEBUG then
        print("debug:", ...)
    end
end

local function notify(title, text)
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = title,
            Text = text,
            Duration = 4,
        })
    end)
end

-- transportes HTTP: request primeiro (nao passa pelo cache de HttpGet de alguns executores)
local function http_get(url)
    local req = (syn and syn.request) or http_request or request
    local attempts = {
        function()
            if not req then
                return nil
            end
            local res = req({
                Url = url,
                Method = "GET",
                Headers = { ["Cache-Control"] = "no-cache", ["Pragma"] = "no-cache" },
            })
            return res and res.Body
        end,
        function() return game:HttpGet(url, true) end,
        function() return game:HttpGet(url) end,
        function() return HttpGet(url) end,
    }
    for _, attempt in ipairs(attempts) do
        local ok, body = pcall(attempt)
        if ok and type(body) == "string" and #body > 0 then
            return body
        end
    end
    return nil
end
local function with_cache_bust(url)
    local sep = url:find("?", 1, true) and "&" or "?"
    return url .. sep .. "v=" .. tostring(os.time()) .. tostring(math.random(1000, 9999))
end

local function fetch(path)
    local url = CONFIG.raw .. path
    for i = 1, CONFIG.retries do
        local body = http_get(with_cache_bust(url))
        if body then
            debug("ok:", path, "(" .. #body .. " bytes)")
            return body
        end
        debug("retry", i .. "/" .. CONFIG.retries, path)
        task.wait(CONFIG.retry_delay * i)
    end
    return nil
end

local function compile_chunk(source, path)
    if type(compile) ~= "function" then return nil, "executor sem loadstring" end
    return compile(source, "@VELORA/" .. path)
end

-- handler de erro a prova de falha: nunca deixa "error in error handling"
local function describe_error(e)
    local ok, text = pcall(function()
        return tostring(e)
    end)
    if not ok or type(text) ~= "string" then
        return "erro sem mensagem"
    end

    local ok_trace, traced = pcall(function()
        return debug.traceback(text, 2)
    end)
    if ok_trace and type(traced) == "string" then
        return traced
    end

    return text
end

-- limpa tudo que a execucao anterior deixou: conexoes dos handlers, drawings, highlights e UI
local function cleanup_previous()
    local registry = genv.__VELORA_CLEANUPS
    if type(registry) == "table" then
        for _, fn in pairs(registry) do
            if type(fn) == "function" then
                pcall(fn)
            end
        end
    end
    genv.__VELORA_CLEANUPS = {}

    for _, key in ipairs({ "__VELORA_BLOXSTRIKE_ESP", "__VELORA_UNIVERSAL_CLEANUP" }) do
        local fn = genv[key]
        if type(fn) == "function" then
            pcall(fn)
        end
        genv[key] = nil
    end

    -- fecha qualquer janela da lib que tenha sobrado na tela
    pcall(function()
        local parents = {}
        local ok_hui, hui = pcall(function() return gethui() end)
        if ok_hui and typeof(hui) == "Instance" then
            parents[#parents + 1] = hui
        end
        parents[#parents + 1] = game:GetService("CoreGui")
        local players = game:GetService("Players")
        if players.LocalPlayer then
            parents[#parents + 1] = players.LocalPlayer:FindFirstChild("PlayerGui")
        end
        for _, parent in ipairs(parents) do
            if parent then
                for _, child in ipairs(parent:GetChildren()) do
                    if child.Name == "VELORA_UI" then
                        child:Destroy()
                    end
                end
            end
        end
    end)
end

local function parse_version_parts(v)
    local parts = {}
    for n in tostring(v):gmatch("%d+") do
        parts[#parts + 1] = tonumber(n)
    end
    return parts
end

local function version_lt(a, b)
    local pa, pb = parse_version_parts(a), parse_version_parts(b)
    for i = 1, math.max(#pa, #pb) do
        local x, y = pa[i] or 0, pb[i] or 0
        if x ~= y then return x < y end
    end
    return false
end

local function read_remote_versions()
    local src = fetch(CONFIG.version_path)
    if not src then return nil end
    local chunk = compile_chunk(src, "version.lua")
    if chunk then
        local ok, meta = pcall(chunk)
        if ok and type(meta) == "table" then return meta end
    end
    local v = src:match('version%s*=%s*"([%d%.]+)"')
    if v then
        return { version = v }
    end
    return nil
end

-- self-update: loader remoto mais novo assume o controle e reinicia o fluxo
if CONFIG.auto_update and not genv.__VELORA_SELF_UPDATED then
    local remote = read_remote_versions()
    if remote and remote.version and version_lt(CONFIG.version, remote.version) then
        debug("loader novo no remoto:", remote.version)
        local src = fetch("loader.lua")
        local chunk = src and compile_chunk(src, "loader.lua")
        if chunk then
            genv.__VELORA_SELF_UPDATED = true
            notify(CONFIG.name, "Atualizando loader -> v" .. remote.version)
            local ok, err = pcall(chunk)
            if not ok then
                warn("self-update falhou:", err)
            end
            return
        end
    end
end

genv.__VELORA_SELF_UPDATED = nil

if type(compile) ~= "function" then
    warn("executor sem loadstring/load")
    return
end

-- identifica o jogo atual
local function identify_game()
    local info = {
        place_id = (game and game.PlaceId) or 0,
        game_id = (game and game.GameId) or 0,
        job_id = (game and game.JobId) or "",
        place_name = "Unknown",
        universe_name = "Unknown",
        executor = "unknown",
    }

    local ok_exec, exec = pcall(function() return identifyexecutor() end)
    if ok_exec and type(exec) == "string" then info.executor = exec end

    local ok_info, product = pcall(function()
        return game:GetService("MarketplaceService"):GetProductInfo(info.place_id)
    end)
    if ok_info and type(product) == "table" and product.Name then
        info.place_name = product.Name
    end

    local ok_universe, universe = pcall(function()
        return game:GetService("MarketplaceService"):GetProductInfo(info.game_id, Enum.InfoType.Game)
    end)
    if ok_universe and type(universe) == "table" and universe.Name then
        info.universe_name = universe.Name
    end

    return info
end

local function load_manifest()
    local src = fetch(CONFIG.manifest_path)
    if not src then
        debug("manifesto nao baixou:", CONFIG.manifest_path)
        return nil
    end
    local chunk = compile_chunk(src, "games.lua")
    if not chunk then
        debug("manifesto nao compilou")
        return nil
    end
    local ok, manifest = pcall(chunk)
    if ok and type(manifest) == "table" then
        debug("manifesto carregado:", #src .. " bytes")
        return manifest
    end
    debug("games.lua invalido:", manifest)
    return nil
end

local function normalize_scripts(entry)
    if type(entry) ~= "table" then return {} end
    if type(entry.scripts) == "table" then return entry.scripts end
    if type(entry.script) == "string" then return { entry.script } end
    return {}
end

-- place exato -> entrada com universe_id -> universe
local function resolve_entry(manifest, info)
    if not manifest then return nil, "none" end

    local places = manifest.places or {}
    if places[info.place_id] then
        return places[info.place_id], "place"
    end

    for _, entry in pairs(places) do
        if type(entry) == "table" and entry.universe_id == info.game_id then
            return entry, "place-universe"
        end
    end

    local universes = manifest.universes or {}
    if universes[info.game_id] then
        return universes[info.game_id], "universe"
    end

    return nil, "none"
end

local function run_scripts(paths)
    local results = {}
    for _, path in ipairs(paths) do
        local source = fetch(path)
        if not source then
            results[#results + 1] = { path = path, ok = false, err = "download falhou" }
            warn("download falhou:", path)
            continue
        end

        local chunk, compile_err = compile_chunk(source, path)
        if not chunk then
            results[#results + 1] = { path = path, ok = false, err = compile_err }
            warn("sintaxe:", path, compile_err)
            continue
        end

        local ok, run_err = xpcall(chunk, describe_error)

        results[#results + 1] = {
            path = path,
            ok = ok,
            err = ok and nil or tostring(run_err),
        }

        if not ok then
            warn("erro em", path .. ":\n" .. tostring(run_err))
        end
    end
    return results
end

local info = identify_game()
local manifest = load_manifest()
local entry, matched_by = resolve_entry(manifest, info)
local scripts = normalize_scripts(entry)

debug("info:", "place", info.place_id, "| game", info.game_id, "| place_name", info.place_name, "| universe", info.universe_name)
debug("resolve:", "match", matched_by, "| handler", entry and entry.name or "nenhum")

-- usa o genv.VELORA antigo (modulos ja em cache) antes de recriar o contexto
cleanup_previous()

genv.VELORA = {
    name = CONFIG.name,
    loader_version = CONFIG.version,
    game = info,
    entry_name = entry and entry.name or nil,
    matched_by = matched_by,
    plan = scripts,
    scripts = {},
    loaded_at = os.time(),
}

-- modulos do projeto: baixa, compila e cacheia por caminho
local module_cache = {}
genv.VELORA.require = function(path)
    local cached = module_cache[path]
    if cached ~= nil then
        return cached
    end
    local source = fetch(path)
    if not source then
        error("modulo nao encontrado: " .. tostring(path), 2)
    end
    local chunk, compile_err = compile_chunk(source, path)
    if not chunk then
        error(compile_err, 2)
    end
    local ok, result = xpcall(chunk, describe_error)
    if not ok then
        error(result, 2)
    end
    module_cache[path] = result
    return result
end

log("versao   : " .. CONFIG.version)
log("executor : " .. tostring(info.executor))
log("jogo     : " .. tostring(info.place_name))
log("place id : " .. tostring(info.place_id))
log("game id  : " .. tostring(info.game_id))

if #scripts == 0 then
    scripts = { "src/games/universal.lua" }
end

log("script   : " .. tostring(scripts[1]))
debug("handler:", (entry and entry.name) or "universal", "| match:", matched_by)

local results = run_scripts(scripts)
genv.VELORA.scripts = results

local failures = 0
for _, r in ipairs(results) do
    if not r.ok then failures = failures + 1 end
end

if failures == 0 then
    local nome = (entry and entry.name) or "script universal"
    notify(CONFIG.name, string.format("%s carregado", tostring(nome)))
else
    notify(CONFIG.name, string.format("%d de %d script(s) falharam. Veja o console.", failures, #scripts))
end
