--[[
    VELORA handler: Blade Ball (place 13772394625)

    bola: workspace.Balls -> BasePart com atributo realBall = true
          (as bolas nascem com nome numerico aleatorio; o atributo e o que vale)

    hitbox: part "velorahitbox" em forma de bola (esfera), soldada no
            HumanoidRootPart. criada ao iniciar e recriada a cada respawn.

    auto attack ball: quando a bola real entra na hitbox, dispara o clique
                      (parry/swing) com cooldown para nao spammar.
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
    attack_cooldown = 0.3,

    hitbox_name = "velorahitbox",
    hitbox_diameter = 24,

    debug = true,
}

local next_debug = 0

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
        if hrp and character == model then
            ensure_hitbox(model)
        end
    end)
end

-- ---------------------------------------------------------------------------
-- deteccao da bola
-- ---------------------------------------------------------------------------

local function find_real_ball()
    local folder = Workspace:FindFirstChild("Balls")
    if not folder then
        return nil
    end

    for _, object in ipairs(folder:GetChildren()) do
        local part = object
        if not object:IsA("BasePart") then
            part = object:FindFirstChildWhichIsA("BasePart", true)
        end
        if part
            and part:GetAttribute("realBall") == true
            and part.Parent ~= nil then
            return part
        end
    end

    return nil
end

local function ball_radius(ball)
    local size = ball.Size
    return math.max(size.X, size.Y, size.Z) / 2
end

-- ---------------------------------------------------------------------------
-- ataque
-- ---------------------------------------------------------------------------

local next_attack = 0

local function attack()
    local simulated = pcall(function()
        local input = game:GetService("VirtualInputManager")
        input:SendMouseButtonEvent(0, 0, 0, true, game, 0)
        input:SendMouseButtonEvent(0, 0, 0, false, game, 0)
    end)

    if not simulated then
        pcall(function()
            local virtual_user = game:GetService("VirtualUser")
            virtual_user:ClickButton1(Vector2.new(0, 0))
        end)
    end
end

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

    if hitbox and hitbox.Parent ~= model then
        hitbox = nil
    end
    if not hitbox then
        ensure_hitbox(model)
    end

    local now = os.clock()
    local ball = find_real_ball()
    local reach = CONFIG.hitbox_diameter / 2
    local distance = ball and (ball.Position - hrp.Position).Magnitude or nil

    if CONFIG.debug and now >= next_debug then
        next_debug = now + 1
        if ball then
            log(string.format(
                "bola %s | dist %.1f | raio %d | dentro %s",
                tostring(ball.Name),
                distance,
                reach,
                tostring(distance - ball_radius(ball) <= reach)
            ))
        else
            log("nenhuma bola real em workspace.Balls")
        end
    end

    if not ball then
        return
    end

    if distance - ball_radius(ball) > reach then
        return
    end

    if now < next_attack then
        return
    end
    next_attack = now + CONFIG.attack_cooldown

    log("clique na bola", tostring(ball.Name), string.format("dist %.1f", distance))
    attack()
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
    local win = V.open({ title = "VELORA - Blade Ball", height = 200 })
    local main = win:tab("Principal")

    V.components.toggle(main, {
        name = "AutoAttackBall",
        text = "Auto attack ball",
        default = CONFIG.auto_attack,
        on_change = function(value) CONFIG.auto_attack = value end,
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
    Workspace:FindFirstChild("Balls") and "| workspace.Balls ok" or "| workspace.Balls nao encontrado")

-- ---------------------------------------------------------------------------
-- start
-- ---------------------------------------------------------------------------

if character then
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
