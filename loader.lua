--[[
    VELORA loader v1.1.1
    uso: loadstring(game:HttpGet("https://raw.githubusercontent.com/glowpkj/VELORA/main/loader.lua"))()

    fluxo:
      1. valida versao e se auto-atualiza se o remoto for mais novo
      2. identifica o jogo atual (PlaceId / GameId / nome)
      3. resolve o handler no games.lua (place -> universe -> default)
      4. baixa e executa cada script do handler
      5. publica o contexto em getgenv().VELORA
]]

local CONFIG = {
    name = "VELORA",
    version = "1.1.1",
    raw = "https://raw.githubusercontent.com/glowpkj/VELORA/main/",
    manifest_path = "games.lua",
    version_path = "version.lua",
    fallback_main = "src/main.lua",
    retries = 3,
    retry_delay = 0.6,
    auto_update = true,
    verbose = true,
}

local genv = (getgenv and getgenv()) or _G
local compile = loadstring or load

local function log(...)
    if CONFIG.verbose then
        print("[VELORA]", ...)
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

-- tenta cada transporte de HTTP que os executores expõem
local function http_get(url)
    local attempts = {
        function() return game:HttpGet(url, true) end,
        function() return game:HttpGet(url) end,
        function() return HttpGet(url) end,
        function()
            local req = (syn and syn.request) or http_request or request
            if not req then return nil end
            local res = req({ Url = url, Method = "GET" })
            return res and res.Body
        end,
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
            log("ok:", path, "(" .. #body .. " bytes)")
            return body
        end
        log("retry", i .. "/" .. CONFIG.retries, path)
        task.wait(CONFIG.retry_delay * i)
    end
    return nil
end

local function compile_chunk(source, path)
    if type(compile) ~= "function" then return nil, "executor sem loadstring" end
    return compile(source, "@VELORA/" .. path)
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
    local loader_v = src:match('loader%s*=%s*"([%d%.]+)"')
    local hub_v = src:match('hub%s*=%s*"([%d%.]+)"')
    if loader_v or hub_v then
        return { loader = loader_v, hub = hub_v }
    end
    return nil
end

-- self-update: loader remoto mais novo assume o controle e reinicia o fluxo
if CONFIG.auto_update and not genv.__VELORA_SELF_UPDATED then
    local remote = read_remote_versions()
    if remote and remote.loader and version_lt(CONFIG.version, remote.loader) then
        log("loader novo no remoto:", remote.loader)
        local src = fetch("loader.lua")
        local chunk = src and compile_chunk(src, "loader.lua")
        if chunk then
            genv.__VELORA_SELF_UPDATED = true
            notify(CONFIG.name, "Atualizando loader -> v" .. remote.loader)
            local ok, err = pcall(chunk)
            if not ok then
                warn("[VELORA] self-update falhou:", err)
            end
            return
        end
    end
end

genv.__VELORA_SELF_UPDATED = nil

if type(compile) ~= "function" then
    warn("[VELORA] executor sem loadstring/load")
    notify(CONFIG.name, "Executor sem loadstring")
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

-- carrega o manifesto de handlers; se falhar, cai no default
local function load_manifest()
    local src = fetch(CONFIG.manifest_path)
    if not src then return nil end
    local chunk = compile_chunk(src, "games.lua")
    if not chunk then return nil end
    local ok, manifest = pcall(chunk)
    if ok and type(manifest) == "table" then return manifest end
    warn("[VELORA] games.lua invalido:", manifest)
    return nil
end

local function normalize_scripts(entry)
    if type(entry) ~= "table" then return nil end
    if type(entry.scripts) == "table" then return entry.scripts end
    if type(entry.script) == "string" then return { entry.script } end
    return nil
end

-- place exato -> universe -> default
local function resolve_entry(manifest, info)
    if manifest then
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

        if manifest.default then
            return manifest.default, "default"
        end
    end

    return { name = "Universal", scripts = { CONFIG.fallback_main } }, "fallback"
end

local function run_scripts(paths)
    local results = {}
    for _, path in ipairs(paths) do
        local source = fetch(path)
        if not source then
            results[#results + 1] = { path = path, ok = false, err = "download falhou" }
            warn("[VELORA] download falhou:", path)
            continue
        end

        local chunk, compile_err = compile_chunk(source, path)
        if not chunk then
            results[#results + 1] = { path = path, ok = false, err = compile_err }
            warn("[VELORA] sintaxe:", path, compile_err)
            continue
        end

        local started = os.clock()
        local ok, run_err = xpcall(chunk, function(e)
            return debug.traceback(tostring(e), 2)
        end)

        results[#results + 1] = {
            path = path,
            ok = ok,
            err = ok and nil or tostring(run_err),
            ms = (os.clock() - started) * 1000,
        }

        if ok then
            log(string.format("script ok: %s (%.0f ms)", path, (os.clock() - started) * 1000))
        else
            warn("[VELORA] erro em", path .. ":\n" .. tostring(run_err))
        end
    end
    return results
end

local started = os.clock()
local info = identify_game()
local manifest = load_manifest()
local entry, matched_by = resolve_entry(manifest, info)
local scripts = normalize_scripts(entry)

if not scripts or #scripts == 0 then
    warn("[VELORA] handler sem scripts para este jogo")
    notify(CONFIG.name, "Nenhum script para este jogo")
    return
end

genv.VELORA = {
    name = CONFIG.name,
    loader_version = CONFIG.version,
    game = info,
    entry_name = entry.name or "Unnamed",
    matched_by = matched_by,
    plan = scripts,
    scripts = {},
    loaded_at = os.time(),
}

log(string.format(
    "jogo: %s | place %d | universe %d | handler: %s (%s) | %d script(s)",
    info.place_name, info.place_id, info.game_id, entry.name or "?", matched_by, #scripts
))

log("================ DETECCAO ================")
log("nome do jogo : " .. tostring(info.place_name))
log("place id     : " .. tostring(info.place_id))
log("universe id  : " .. tostring(info.game_id))
log("job id       : " .. tostring(info.job_id))
log("executor     : " .. tostring(info.executor))
log("handler      : " .. tostring(entry.name or "?") .. "  (match: " .. tostring(matched_by) .. ")")
log("scripts      : " .. table.concat(scripts, ", "))

if matched_by == "fallback" then
    log("resultado    : sem handler dedicado para este place, usando universal")
else
    log("resultado    : JOGO ENCONTRADO -> " .. tostring(entry.name or "?"))
end
log("==========================================")

local results = run_scripts(scripts)
genv.VELORA.scripts = results

local failures = 0
for _, r in ipairs(results) do
    if not r.ok then failures = failures + 1 end
end

local elapsed = (os.clock() - started) * 1000

if failures == 0 then
    log(string.format("%s pronto em %.0f ms", entry.name or CONFIG.name, elapsed))
    notify(CONFIG.name, string.format("%s carregado (%d script(s), %.0f ms)", entry.name or "Hub", #scripts, elapsed))
else
    notify(CONFIG.name, string.format("%d de %d script(s) falharam. Veja o console.", failures, #scripts))
end
