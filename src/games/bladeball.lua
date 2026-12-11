--[[
    VELORA handler: Blade Ball (place 13772394625 / 16456370330)

    bola: workspace.Balls -> BasePart com atributo realBall = true
          (as bolas nascem com nome numerico aleatorio; o atributo e o que vale)
          o atributo target diz quem a bola esta mirando
          arena de treino: workspace.TrainingBalls (sem atributo, toda bola vale)

    hitbox: part "velorahitbox" em forma de bola (esfera), soldada no
            HumanoidRootPart. criada ao iniciar e recriada a cada respawn.
            pode ser escondida pelo toggle (o alcance continua valendo).

    auto attack ball: clica sem parar (a cada 0.03s) enquanto a bola que esta
                      mirando VOCE estiver dentro da hitbox, em rota de colisao
                      prevista ou perto (60 studs). a janela de previsao cresce
                      com a velocidade da bola (lenta ~0.7s, muito rapida ate
                      2.5s), entao bola veloz e atacada muito mais longe.
                      bola mirando outro jogador e ignorada.
                      bola de treino (sem atributo target) tambem e atacada.
                      a mira do clique vai pro ponto da bola na tela.

    debug: so aparece quando o atributo target da bola e o seu nome.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local local_player = Players.LocalPlayer
if not local_player then
    return
end

if type(getgenv().__VELORA_BLADEBALL_CLEANUP) == "function" then
    pcall(getgenv().__VELORA_BLADEBALL_CLEANUP)
end

local CONFIG = {
    auto_attack = true,
    attack_cooldown = 0.03,
    hit_window = 0.7, -- janela base: bola a window_speed studs/s
    window_speed = 80, -- velocidade que equivale a janela base
    max_hit_window = 2.5, -- teto da janela para bola muito rapida
    click_margin = 8,
    target_range = 60,
    warn_range = 120,

    show_hitbox = true,
    hitbox_name = "velorahitbox",
    hitbox_diameter = 24,

    debug = true,
}

local function log(...)
    if not CONFIG.debug then
        return
    end
    print("bladeball:", ...)
end

local character = local_player.Character
local hitbox = nil
local character_conn = nil

-- ---------------------------------------------------------------------------
-- hitbox
-- ---------------------------------------------------------------------------

local function destroy_hitbox()
    if hitbox then
        pcall(function() hitbox:Destroy() end)
        hitbox = nil
    end
    if character then
        local old = character:FindFirstChild(CONFIG.hitbox_name)
        if old then
            pcall(function() old:Destroy() end)
        end
    end
end

local function ensure_hitbox(model)
    if not model then
        return nil
    end

    local hrp = model:FindFirstChild("HumanoidRootPart")
    if not hrp then
        return nil
    end

    local existing = model:FindFirstChild(CONFIG.hitbox_name)
    if existing and existing:IsA("BasePart") then
        hitbox = existing
        return existing
    end

    local diameter = CONFIG.hitbox_diameter
    local part = Instance.new("Part")
    part.Name = CONFIG.hitbox_name
    part.Shape = Enum.PartType.Ball
    part.Size = Vector3.new(diameter, diameter, diameter)
    part.Color = Color3.fromRGB(124, 92, 255)
    part.Material = Enum.Material.Neon
    part.Transparency = 0.55
    part.CanCollide = false
    part.CanTouch = false
    part.CanQuery = false
    part.CastShadow = false
    part.Massless = true
    part.Locked = true
    part.CFrame = hrp.CFrame

    local weld = Instance.new("WeldConstraint")
    weld.Part0 = hrp
    weld.Part1 = part
    weld.Parent = part

    part.Parent = model
    hitbox = part
    log("hitbox criada:", CONFIG.hitbox_name, "| diametro", diameter)
    return part
end

local function watch_character(model)
    character = model
    hitbox = nil

    task.spawn(function()
        local hrp = model:WaitForChild("HumanoidRootPart", 10)
        if hrp and character == model and CONFIG.show_hitbox then
            ensure_hitbox(model)
        end
    end)
end

-- ---------------------------------------------------------------------------
-- deteccao das bolas
-- ---------------------------------------------------------------------------

-- Balls: partida normal, so a part com realBall = true vale
-- TrainingBalls: arena de treino, toda part vale (sem atributo nos dummies)
local SOURCES = {
    { folder = "Balls", strict = true },
    { folder = "TrainingBalls", strict = false },
}

local function find_real_balls()
    local list = {}

    for _, source in ipairs(SOURCES) do
        local folder = Workspace:FindFirstChild(source.folder)
        if folder then
            for _, object in ipairs(folder:GetChildren()) do
                local part = object
                if not object:IsA("BasePart") then
                    part = object:FindFirstChildWhichIsA("BasePart", true)
                end
                if part and part.Parent ~= nil then
                    local flag = part:GetAttribute("realBall")
                    local accepted
                    if source.strict then
                        accepted = flag == true
                    else
                        accepted = flag ~= false
                    end
                    if accepted then
                        list[#list + 1] = part
                    end
                end
            end
        end
    end

    return list
end

local function ball_radius(ball)
    local size = ball.Size
    return math.max(size.X, size.Y, size.Z) / 2
end

-- ---------------------------------------------------------------------------
-- ataque
-- ---------------------------------------------------------------------------

local function click_position(ball)
    local screen_x, screen_y = 0, 0

    pcall(function()
        local camera = Workspace.CurrentCamera
        if not camera then
            return
        end
        local point, on_screen = camera:WorldToViewportPoint(ball.Position)
        if on_screen then
            screen_x, screen_y = math.floor(point.X), math.floor(point.Y)
        else
            local viewport = camera.ViewportSize
            screen_x, screen_y = math.floor(viewport.X / 2), math.floor(viewport.Y / 2)
        end
    end)

    return screen_x, screen_y
end

local function attack(ball)
    local screen_x, screen_y = click_position(ball)
    local fired = {}

    -- dispara em todos os canais de clique: se um for ignorado pelo executor
    -- ou pelo jogo, os outros ainda entram
    if pcall(function()
        local input = game:GetService("VirtualInputManager")
        pcall(function() input:SendMouseMoveEvent(screen_x, screen_y, 0) end)
        input:SendMouseButtonEvent(screen_x, screen_y, 0, true, game, 0)
        input:SendMouseButtonEvent(screen_x, screen_y, 0, false, game, 0)
    end) then
        fired[#fired + 1] = "vim"
    end

    local model = character or local_player.Character
    local tool = model and model:FindFirstChildOfClass("Tool")
    if tool and pcall(function() tool:Activate() end) then
        fired[#fired + 1] = "tool"
    end

    if pcall(mouse1click) then
        fired[#fired + 1] = "mouse1click"
    end

    if pcall(function()
        local virtual_user = game:GetService("VirtualUser")
        virtual_user:ClickButton1(Vector2.new(screen_x, screen_y))
    end) then
        fired[#fired + 1] = "virtualuser"
    end

    return #fired > 0 and table.concat(fired, "+") or nil
end

-- ---------------------------------------------------------------------------
-- loop principal
-- ---------------------------------------------------------------------------

local next_attack = 0
local next_debug = 0
local next_click_log = 0
local ball_state = {}
local target_ball = nil

local function update(dt)
    if not CONFIG.auto_attack then
        return
    end

    local model = character or local_player.Character
    if not model then
        return
    end

    local hrp = model:FindFirstChild("HumanoidRootPart")
    if not hrp then
        return
    end

    local humanoid = model:FindFirstChildOfClass("Humanoid")
    if humanoid and humanoid.Health <= 0 then
        return
    end

    if CONFIG.show_hitbox then
        if hitbox and hitbox.Parent ~= model then
            hitbox = nil
        end
        if not hitbox then
            ensure_hitbox(model)
        end
    elseif hitbox then
        destroy_hitbox()
    end

    local now = os.clock()
    local center = hrp.Position
    local reach = CONFIG.hitbox_diameter / 2

    local balls = find_real_balls()
    local alive = {}
    for _, ball in ipairs(balls) do
        alive[ball] = true
    end
    for ball in pairs(ball_state) do
        if not alive[ball] then
            ball_state[ball] = nil
        end
    end

    local clicavel, motivo, clicavel_dist = nil, nil, nil
    local prioridade, metrica = math.huge, math.huge
    local alvo = nil

    local function considerar(ball, p, m, reason, distance)
        if p < prioridade or (p == prioridade and m < metrica) then
            prioridade, metrica = p, m
            clicavel, motivo, clicavel_dist = ball, reason, distance
        end
    end

    for _, ball in ipairs(balls) do
        local pos = ball.Position
        local radius = ball_radius(ball)
        local distance = (pos - center).Magnitude
        local state = ball_state[ball]

        local velocity, acceleration = nil, nil
        if state and now > state.time + 0.001 then
            local step = now - state.time
            local inv = 1 / step
            velocity = {
                x = (pos.X - state.pos.X) * inv,
                y = (pos.Y - state.pos.Y) * inv,
                z = (pos.Z - state.pos.Z) * inv,
            }
            if state.vel then
                acceleration = {
                    x = (velocity.x - state.vel.x) * inv,
                    y = (velocity.y - state.vel.y) * inv,
                    z = (velocity.z - state.vel.z) * inv,
                }
                local amag = math.sqrt(
                    acceleration.x * acceleration.x
                        + acceleration.y * acceleration.y
                        + acceleration.z * acceleration.z
                )
                if amag > 6000 then
                    local scale = 6000 / amag
                    acceleration.x *= scale
                    acceleration.y *= scale
                    acceleration.z *= scale
                end
            end
        end
        if not velocity then
            local ok, assembly = pcall(function() return ball.AssemblyLinearVelocity end)
            if ok and assembly and assembly.Magnitude > 1 then
                velocity = { x = assembly.X, y = assembly.Y, z = assembly.Z }
            end
        end

        -- varredura do caminho percorrido entre dois frames: bola rapida nao
        -- "atravessa" a hitbox sem ser vista
        local swept_hit = false
        if state then
            local dx = pos.X - state.pos.X
            local dy = pos.Y - state.pos.Y
            local dz = pos.Z - state.pos.Z
            local len2 = dx * dx + dy * dy + dz * dz
            if len2 > 0 then
                local t = math.clamp(
                    ((center.X - state.pos.X) * dx
                        + (center.Y - state.pos.Y) * dy
                        + (center.Z - state.pos.Z) * dz) / len2,
                    0,
                    1
                )
                local cx = state.pos.X + dx * t - center.X
                local cy = state.pos.Y + dy * t - center.Y
                local cz = state.pos.Z + dz * t - center.Z
                swept_hit = math.sqrt(cx * cx + cy * cy + cz * cz) - radius <= reach
            end
        end

        ball_state[ball] = { pos = pos, time = now, vel = velocity }

        local inside = distance - radius <= reach or swept_hit
        local previsto, impacto = false, nil
        local pred_speed = nil

        -- quando a bola esta em rota de colisao: clica antes dela ser
        -- removida pelo jogo no impacto (o jogo apaga a bola no mesmo frame).
        -- a aceleracao entra na conta para pegar as bolas que fazem curva.
        if velocity then
            local vx, vy, vz = velocity.x, velocity.y, velocity.z
            local speed2 = vx * vx + vy * vy + vz * vz
            if speed2 > 1 then
                -- janela de previsao proporcional a velocidade: quanto mais
                -- rapida a bola, mais longe o predict dispara (teto no CONFIG)
                local speed = math.sqrt(speed2)
                local window = math.clamp(
                    CONFIG.hit_window * (speed / CONFIG.window_speed),
                    CONFIG.hit_window,
                    CONFIG.max_hit_window
                )
                pred_speed = speed
                local rx, ry, rz = center.X - pos.X, center.Y - pos.Y, center.Z - pos.Z
                impacto = (rx * vx + ry * vy + rz * vz) / speed2
                if impacto >= 0 and impacto <= window then
                    local px = pos.X + vx * impacto
                    local py = pos.Y + vy * impacto
                    local pz = pos.Z + vz * impacto
                    if acceleration then
                        local half = 0.5 * impacto * impacto
                        px += acceleration.x * half
                        py += acceleration.y * half
                        pz += acceleration.z * half
                    end
                    local mx = px - center.X
                    local my = py - center.Y
                    local mz = pz - center.Z
                    previsto = math.sqrt(mx * mx + my * my + mz * mz) - radius
                        <= reach + CONFIG.click_margin
                end
            end
        end

        -- so age na bola que esta mirando voce (bola de treino nao tem alvo)
        local alvo_attr = ball:GetAttribute("target")
        local para_mim = alvo_attr == nil
            or alvo_attr == local_player.Name
            or alvo_attr == local_player.DisplayName
            or tostring(alvo_attr):lower() == local_player.Name:lower()

        if para_mim then
            alvo = alvo or ball
            if inside then
                considerar(ball, 0, distance, "dentro", distance)
            elseif previsto then
                considerar(
                    ball,
                    1,
                    impacto or 0,
                    string.format("previsto %.2fs @ %d/s", impacto or 0, pred_speed or 0),
                    distance
                )
            elseif distance <= CONFIG.target_range then
                considerar(ball, 2, distance, "perto", distance)
            end
        end
    end

    if CONFIG.debug then
        if alvo then
            if target_ball ~= alvo then
                target_ball = alvo
                log("alvo em voce: bola", tostring(alvo.Name),
                    string.format("| dist %.1f", (alvo.Position - center).Magnitude))
            end
            if now >= next_debug then
                next_debug = now + 1
                local distance = (alvo.Position - center).Magnitude
                local inside = distance - ball_radius(alvo) <= reach
                log(string.format(
                    "bola %s | dist %.1f | dentro %s",
                    tostring(alvo.Name),
                    distance,
                    tostring(inside)
                ))
            end
        else
            target_ball = nil
        end
    end

    if not clicavel then
        return
    end

    if now < next_attack then
        return
    end
    next_attack = now + CONFIG.attack_cooldown

    local method = attack(clicavel)
    if now >= next_click_log then
        next_click_log = now + 0.5
        log("clique na bola", tostring(clicavel.Name),
            string.format("dist %.1f", clicavel_dist), "|", motivo,
            "| via", tostring(method))
    end
end

-- ---------------------------------------------------------------------------
-- frontend da biblioteca VELORA
-- ---------------------------------------------------------------------------

local function build_ui()
    local ctx = getgenv().VELORA
    if not ctx or not ctx.require then
        return
    end

    local V = ctx.require("src/lib/velora/init.lua")
    local win = V.open({ title = "VELORA - Blade Ball", height = 240 })
    local main = win:tab("Principal")

    V.components.toggle(main, {
        name = "AutoAttackBall",
        text = "Auto attack ball",
        default = CONFIG.auto_attack,
        on_change = function(value) CONFIG.auto_attack = value end,
    })

    V.components.toggle(main, {
        name = "HitboxVisivel",
        text = "Visible hitbox",
        default = CONFIG.show_hitbox,
        on_change = function(value)
            CONFIG.show_hitbox = value
            if not value then
                destroy_hitbox()
            end
        end,
    })

    V.components.toggle(main, {
        name = "Debug",
        text = "Debug (console)",
        default = CONFIG.debug,
        on_change = function(value) CONFIG.debug = value end,
    })
end

local ok_ui, err_ui = pcall(build_ui)
if not ok_ui then
    warn("ui falhou:", err_ui)
end

log("handler ativo | place", game.PlaceId,
    "| Balls", Workspace:FindFirstChild("Balls") and "ok" or "-",
    "| TrainingBalls", Workspace:FindFirstChild("TrainingBalls") and "ok" or "-")

-- ---------------------------------------------------------------------------
-- start
-- ---------------------------------------------------------------------------

if character and CONFIG.show_hitbox then
    ensure_hitbox(character)
end

character_conn = local_player.CharacterAdded:Connect(watch_character)

local heartbeat_conn = RunService.Heartbeat:Connect(function(dt)
    pcall(update, dt)
end)

local function cleanup()
    if heartbeat_conn then
        heartbeat_conn:Disconnect()
        heartbeat_conn = nil
    end
    if character_conn then
        character_conn:Disconnect()
        character_conn = nil
    end
    destroy_hitbox()

    local ctx = getgenv().VELORA
    if ctx and ctx.require then
        pcall(function()
            local V = ctx.require("src/lib/velora/init.lua")
            V.close()
        end)
    end

    getgenv().__VELORA_BLADEBALL_CLEANUP = nil
    if type(getgenv().__VELORA_CLEANUPS) == "table" then
        getgenv().__VELORA_CLEANUPS.bladeball = nil
    end
end

getgenv().__VELORA_BLADEBALL_CLEANUP = cleanup
getgenv().__VELORA_CLEANUPS = getgenv().__VELORA_CLEANUPS or {}
getgenv().__VELORA_CLEANUPS.bladeball = cleanup
