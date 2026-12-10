--[[
    VELORA handler: universal

    roda em qualquer jogo quando nao existe handler especifico.
    frontend: janela + toggles/sliders da biblioteca VELORA (src/lib/velora).
    ESP: box por silhueta, nome, barra de vida, snapline, wallhack "velorahigh".
    Utilidades: fullbright, velocidade, forca do pulo, pulo infinito, anti-AFK.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local VirtualUser = game:GetService("VirtualUser")

local local_player = Players.LocalPlayer
if not local_player then
    return
end

if type(getgenv().__VELORA_UNIVERSAL_CLEANUP) == "function" then
    pcall(getgenv().__VELORA_UNIVERSAL_CLEANUP)
end

local CONFIG = {
    wallhack_name = "velorahigh",
    box_thickness = 1.5,
    snap_thickness = 1.5,
    smooth_speed = 22,
    parts_refresh = 0.75,
    offscreen_margin = 320,
    enemy_color = Color3.fromRGB(124, 92, 255),

    esp_box = true,
    esp_snap = true,
    esp_name = true,
    health_esp = true,
    wallhack = true,
    team_check = true,

    fullbright = true,
    walk_speed = 16,
    jump_power = 50,
    infinite_jump = false,
    anti_afk = true,
}

local drawing_ok = pcall(function()
    local probe = Drawing.new("Line")
    probe:Remove()
end)

local square_ok = drawing_ok and pcall(function()
    local probe = Drawing.new("Square")
    probe:Remove()
end) or false

local text_ok = drawing_ok and pcall(function()
    local probe = Drawing.new("Text")
    probe:Remove()
end) or false

local CORNERS = {
    Vector3.new(-0.5, -0.5, -0.5), Vector3.new(0.5, -0.5, -0.5),
    Vector3.new(-0.5, 0.5, -0.5), Vector3.new(0.5, 0.5, -0.5),
    Vector3.new(-0.5, -0.5, 0.5), Vector3.new(0.5, -0.5, 0.5),
    Vector3.new(-0.5, 0.5, 0.5), Vector3.new(0.5, 0.5, 0.5),
}

local cache = {}

local function get_cache(character, now)
    local c = cache[character]
    if not c then
        c = {}
        cache[character] = c
    end

    if not c.humanoid or not c.humanoid.Parent then
        c.humanoid = character:FindFirstChildWhichIsA("Humanoid", true)
    end

    if not c.parts or not c.refresh_at or (now - c.refresh_at) > CONFIG.parts_refresh then
        local parts = {}
        for _, descendant in ipairs(character:GetDescendants()) do
            if descendant:IsA("BasePart")
                and descendant.Transparency < 1
                and not descendant:FindFirstAncestorWhichIsA("Tool") then
                parts[#parts + 1] = descendant
            end
        end
        c.parts = parts
        c.refresh_at = now
    end

    return c
end

local function project_model(camera, parts)
    local min_x, min_y = math.huge, math.huge
    local max_x, max_y = -math.huge, -math.huge
    local any = false

    for _, part in ipairs(parts) do
        local cframe = part.CFrame
        local size = part.Size

        for _, corner in ipairs(CORNERS) do
            local world = cframe * Vector3.new(corner.X * size.X, corner.Y * size.Y, corner.Z * size.Z)
            local point, on_screen = camera:WorldToViewportPoint(world)
            if on_screen and point.Z > 0 then
                any = true
                min_x = math.min(min_x, point.X)
                min_y = math.min(min_y, point.Y)
                max_x = math.max(max_x, point.X)
                max_y = math.max(max_y, point.Y)
            end
        end
    end

    if not any then
        return nil
    end
    return { min_x = min_x, min_y = min_y, max_x = max_x, max_y = max_y }
end

local function on_screen_hint(camera, character, viewport)
    local ok, pivot = pcall(function() return character:GetPivot().Position end)
    if not ok or not pivot then
        return true
    end

    local point, visible = camera:WorldToViewportPoint(pivot)
    if not visible or point.Z <= 0 then
        return false
    end

    local margin = CONFIG.offscreen_margin
    if point.X < -margin or point.Y < -margin
        or point.X > viewport.X + margin or point.Y > viewport.Y + margin then
        return false
    end

    return true
end

local function smooth_rect(current, target, alpha)
    if not current then
        return { min_x = target.min_x, min_y = target.min_y, max_x = target.max_x, max_y = target.max_y }
    end
    return {
        min_x = current.min_x + (target.min_x - current.min_x) * alpha,
        min_y = current.min_y + (target.min_y - current.min_y) * alpha,
        max_x = current.max_x + (target.max_x - current.max_x) * alpha,
        max_y = current.max_y + (target.max_y - current.max_y) * alpha,
    }
end

local function create_entry()
    local entry = { box = {}, snap = nil, rect = nil }

    if drawing_ok then
        for i = 1, 4 do
            local line = Drawing.new("Line")
            line.Thickness = CONFIG.box_thickness
            line.Transparency = 1
            line.Visible = false
            entry.box[i] = line
        end

        entry.snap = Drawing.new("Line")
        entry.snap.Thickness = CONFIG.snap_thickness
        entry.snap.Transparency = 1
        entry.snap.Visible = false
    end

    if square_ok then
        entry.hp_bg = Drawing.new("Square")
        entry.hp_bg.Filled = true
        entry.hp_bg.Thickness = 0
        entry.hp_bg.Transparency = 1
        entry.hp_bg.Visible = false

        entry.hp_fill = Drawing.new("Square")
        entry.hp_fill.Filled = true
        entry.hp_fill.Thickness = 0
        entry.hp_fill.Transparency = 1
        entry.hp_fill.Visible = false
    end

    if text_ok then
        entry.name_text = Drawing.new("Text")
        entry.name_text.Size = 13
        entry.name_text.Center = true
        entry.name_text.Outline = true
        entry.name_text.OutlineColor = Color3.fromRGB(0, 0, 0)
        entry.name_text.Color = Color3.fromRGB(255, 255, 255)
        entry.name_text.Visible = false
    end

    return entry
end

local function destroy_entry(entry)
    for _, line in ipairs(entry.box) do
        pcall(function() line:Remove() end)
    end
    if entry.snap then
        pcall(function() entry.snap:Remove() end)
    end
    for _, key in ipairs({ "hp_bg", "hp_fill", "name_text" }) do
        local object = entry[key]
        if object then
            pcall(function() object:Remove() end)
            entry[key] = nil
        end
    end
end

local function hide_entry(entry)
    for _, line in ipairs(entry.box) do
        line.Visible = false
    end
    if entry.snap then
        entry.snap.Visible = false
    end
    if entry.hp_bg then entry.hp_bg.Visible = false end
    if entry.hp_fill then entry.hp_fill.Visible = false end
    if entry.name_text then entry.name_text.Visible = false end
    entry.rect = nil
end

local function draw_box(entry, color, rect)
    local points = {
        { rect.min_x, rect.min_y, rect.max_x, rect.min_y },
        { rect.max_x, rect.min_y, rect.max_x, rect.max_y },
        { rect.max_x, rect.max_y, rect.min_x, rect.max_y },
        { rect.min_x, rect.max_y, rect.min_x, rect.min_y },
    }

    for index, line in ipairs(entry.box) do
        local segment = points[index]
        line.From = Vector2.new(segment[1], segment[2])
        line.To = Vector2.new(segment[3], segment[4])
        line.Color = color
        line.Visible = true
    end
end

local function health_color(fraction)
    return Color3.fromHSV(0.33 * math.clamp(fraction, 0, 1), 0.85, 1)
end

local function draw_health(entry, rect, hp, max_hp)
    if not square_ok then
        return
    end

    local fraction = math.clamp(hp / max_hp, 0, 1)
    local bar_width = math.clamp(rect.max_x - rect.min_x, 40, 200)
    local bar_height = 4
    local center_x = (rect.min_x + rect.max_x) / 2
    local x = center_x - bar_width / 2
    local y = rect.max_y + 4

    entry.hp_bg.Position = Vector2.new(x, y)
    entry.hp_bg.Size = Vector2.new(bar_width, bar_height)
    entry.hp_bg.Color = Color3.fromRGB(16, 16, 22)
    entry.hp_bg.Visible = true

    entry.hp_fill.Position = Vector2.new(x, y)
    entry.hp_fill.Size = Vector2.new(bar_width * fraction, bar_height)
    entry.hp_fill.Color = health_color(fraction)
    entry.hp_fill.Visible = true
end

local function ensure_wallhack(c, character, color)
    local highlight = c.wallhack
    if highlight and not highlight.Parent then
        highlight = nil
        c.wallhack = nil
    end

    if not highlight then
        highlight = character:FindFirstChild(CONFIG.wallhack_name)
        if highlight and not highlight:IsA("Highlight") then
            highlight:Destroy()
            highlight = nil
        end
        if not highlight then
            highlight = Instance.new("Highlight")
            highlight.Name = CONFIG.wallhack_name
            highlight.Adornee = character
            highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            highlight.Parent = character
        end
        c.wallhack = highlight
        c.wallhack_color = nil
    end

    if c.wallhack_color ~= color then
        highlight.FillColor = color
        highlight.OutlineColor = color
        highlight.FillTransparency = 0.72
        highlight.OutlineTransparency = 0.15
        c.wallhack_color = color
    end
end

local function remove_wallhack(c)
    if c.wallhack then
        pcall(function() c.wallhack:Destroy() end)
        c.wallhack = nil
        c.wallhack_color = nil
    end
end

local function collect_characters()
    local map = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= local_player then
            local character = player.Character
            if character and character.Parent and character:IsA("Model") then
                map[character] = player
            end
        end
    end
    return map
end

local function same_team(player)
    if not CONFIG.team_check then
        return false
    end
    local team = local_player.Team
    if team and player.Team then
        return team == player.Team
    end
    return false
end

local pool = {}
local first_error_shown = false

local function update_esp(dt)
    local camera = Workspace.CurrentCamera
    if not camera then
        return
    end

    local viewport = camera.ViewportSize
    local snap_origin = Vector2.new(viewport.X / 2, viewport.Y)
    local now = os.clock()
    local alpha = math.clamp(dt * CONFIG.smooth_speed, 0.2, 0.9)
    local seen = {}

    for character, player in pairs(collect_characters()) do
        local c = get_cache(character, now)
        local humanoid = c.humanoid
        local alive = humanoid and humanoid.Health > 0

        local entry = pool[character]

        if alive and not same_team(player) then
            seen[character] = true

            if CONFIG.wallhack then
                ensure_wallhack(c, character, CONFIG.enemy_color)
            else
                remove_wallhack(c)
            end

            if drawing_ok and (CONFIG.esp_box or CONFIG.esp_snap or CONFIG.health_esp or CONFIG.esp_name) then
                if not entry then
                    entry = create_entry()
                    pool[character] = entry
                end

                if on_screen_hint(camera, character, viewport) then
                    local target = project_model(camera, c.parts)
                    if target then
                        entry.rect = smooth_rect(entry.rect, target, alpha)

                        if CONFIG.esp_box then
                            draw_box(entry, CONFIG.enemy_color, entry.rect)
                        else
                            for _, line in ipairs(entry.box) do
                                line.Visible = false
                            end
                        end

                        if CONFIG.esp_snap and entry.snap then
                            entry.snap.From = snap_origin
                            entry.snap.To = Vector2.new(
                                (entry.rect.min_x + entry.rect.max_x) / 2,
                                entry.rect.max_y
                            )
                            entry.snap.Color = CONFIG.enemy_color
                            entry.snap.Visible = true
                        elseif entry.snap then
                            entry.snap.Visible = false
                        end

                        if CONFIG.esp_name and entry.name_text then
                            entry.name_text.Position = Vector2.new(
                                (entry.rect.min_x + entry.rect.max_x) / 2,
                                entry.rect.min_y - 20
                            )
                            entry.name_text.Text = player.DisplayName
                            entry.name_text.Visible = true
                        elseif entry.name_text then
                            entry.name_text.Visible = false
                        end

                        if CONFIG.health_esp then
                            draw_health(entry, entry.rect, humanoid.Health, math.max(humanoid.MaxHealth, 1))
                        else
                            if entry.hp_bg then entry.hp_bg.Visible = false end
                            if entry.hp_fill then entry.hp_fill.Visible = false end
                        end
                    elseif entry then
                        hide_entry(entry)
                    end
                elseif entry then
                    hide_entry(entry)
                end
            elseif entry then
                hide_entry(entry)
            end
        elseif entry then
            destroy_entry(entry)
            pool[character] = nil
            remove_wallhack(c)
        else
            remove_wallhack(c)
        end
    end

    for character, entry in pairs(pool) do
        if not seen[character] then
            destroy_entry(entry)
            pool[character] = nil
            if cache[character] then
                remove_wallhack(cache[character])
            end
        end
    end

    for character in pairs(cache) do
        if not character.Parent then
            remove_wallhack(cache[character])
            cache[character] = nil
        end
    end
end

-- utilidades: luz, movimento, pulo
local fullbright_backup = nil

local function set_fullbright(enabled)
    if enabled then
        if not fullbright_backup then
            fullbright_backup = {
                brightness = Lighting.Brightness,
                clock = Lighting.ClockTime,
                fog_end = Lighting.FogEnd,
                ambient = Lighting.Ambient,
                outdoor = Lighting.OutdoorAmbient,
                shadows = Lighting.GlobalShadows,
            }
        end
        pcall(function()
            Lighting.Brightness = 2
            Lighting.ClockTime = 14
            Lighting.FogEnd = 100000
            Lighting.Ambient = Color3.fromRGB(178, 178, 178)
            Lighting.OutdoorAmbient = Color3.fromRGB(178, 178, 178)
            Lighting.GlobalShadows = false
        end)
    elseif fullbright_backup then
        local backup = fullbright_backup
        pcall(function()
            Lighting.Brightness = backup.brightness
            Lighting.ClockTime = backup.clock
            Lighting.FogEnd = backup.fog_end
            Lighting.Ambient = backup.ambient
            Lighting.OutdoorAmbient = backup.outdoor
            Lighting.GlobalShadows = backup.shadows
        end)
        fullbright_backup = nil
    end
end

local function get_humanoid()
    local character = local_player.Character
    if not character then
        return nil
    end
    return character:FindFirstChildWhichIsA("Humanoid", true)
end

local function apply_walk_speed()
    local humanoid = get_humanoid()
    if humanoid then
        humanoid.WalkSpeed = CONFIG.walk_speed
    end
end

local function apply_jump_power()
    local humanoid = get_humanoid()
    if not humanoid then
        return
    end
    if humanoid.UseJumpPower then
        humanoid.JumpPower = CONFIG.jump_power
    else
        humanoid.JumpHeight = CONFIG.jump_power * 0.144
    end
end

set_fullbright(CONFIG.fullbright)

local jump_conn = UserInputService.JumpRequest:Connect(function()
    if not CONFIG.infinite_jump then
        return
    end
    local humanoid = get_humanoid()
    if humanoid then
        humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
    end
end)

local idle_conn = local_player.Idled:Connect(function()
    if not CONFIG.anti_afk then
        return
    end
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.new())
    end)
end)

local character_conn = local_player.CharacterAdded:Connect(function()
    task.delay(1, function()
        apply_walk_speed()
        apply_jump_power()
    end)
end)

-- frontend da biblioteca VELORA
local function build_ui()
    local ctx = getgenv().VELORA
    if not ctx or not ctx.require then
        return
    end

    local V = ctx.require("src/lib/velora/init.lua")
    local win = V.open({ title = "VELORA - Universal", height = 500 })
    V.util.list(win.content, 6)

    V.components.toggle(win.content, {
        name = "ESPBox",
        text = "ESP caixa",
        default = CONFIG.esp_box,
        on_change = function(value) CONFIG.esp_box = value end,
    })

    V.components.toggle(win.content, {
        name = "ESPSnap",
        text = "Snapline",
        default = CONFIG.esp_snap,
        on_change = function(value) CONFIG.esp_snap = value end,
    })

    V.components.toggle(win.content, {
        name = "ESPName",
        text = "ESP nome",
        default = CONFIG.esp_name,
        on_change = function(value) CONFIG.esp_name = value end,
    })

    V.components.toggle(win.content, {
        name = "ESPHealth",
        text = "ESP vida",
        default = CONFIG.health_esp,
        on_change = function(value) CONFIG.health_esp = value end,
    })

    V.components.toggle(win.content, {
        name = "Wallhack",
        text = "Wallhack (velorahigh)",
        default = CONFIG.wallhack,
        on_change = function(value) CONFIG.wallhack = value end,
    })

    V.components.toggle(win.content, {
        name = "TeamCheck",
        text = "Team check",
        default = CONFIG.team_check,
        on_change = function(value) CONFIG.team_check = value end,
    })

    V.components.toggle(win.content, {
        name = "Fullbright",
        text = "Fullbright",
        default = CONFIG.fullbright,
        on_change = function(value)
            CONFIG.fullbright = value
            set_fullbright(value)
        end,
    })

    V.components.toggle(win.content, {
        name = "InfiniteJump",
        text = "Pulo infinito",
        default = CONFIG.infinite_jump,
        on_change = function(value) CONFIG.infinite_jump = value end,
    })

    V.components.toggle(win.content, {
        name = "AntiAfk",
        text = "Anti-AFK",
        default = CONFIG.anti_afk,
        on_change = function(value) CONFIG.anti_afk = value end,
    })

    V.components.slider(win.content, {
        name = "WalkSpeed",
        text = "Velocidade",
        min = 16,
        max = 200,
        step = 1,
        default = CONFIG.walk_speed,
        on_change = function(value)
            CONFIG.walk_speed = value
            apply_walk_speed()
        end,
    })

    V.components.slider(win.content, {
        name = "JumpPower",
        text = "Forca do pulo",
        min = 50,
        max = 500,
        step = 5,
        default = CONFIG.jump_power,
        on_change = function(value)
            CONFIG.jump_power = value
            apply_jump_power()
        end,
    })
end

local ok_ui, err_ui = pcall(build_ui)
if not ok_ui then
    warn("ui falhou:", err_ui)
end

local movement_accum = 0
local esp_conn = RunService.Heartbeat:Connect(function(dt)
    local ok, err = pcall(update_esp, dt)
    if not ok and not first_error_shown then
        first_error_shown = true
        warn("erro no esp:", err)
    end

    movement_accum = movement_accum + dt
    if movement_accum >= 1 then
        movement_accum = 0
        if CONFIG.walk_speed ~= 16 then
            pcall(apply_walk_speed)
        end
        if CONFIG.jump_power ~= 50 then
            pcall(apply_jump_power)
        end
    end
end)

local function cleanup()
    esp_conn:Disconnect()
    jump_conn:Disconnect()
    idle_conn:Disconnect()
    character_conn:Disconnect()
    set_fullbright(false)
    for character, entry in pairs(pool) do
        destroy_entry(entry)
        pool[character] = nil
    end
    for character, c in pairs(cache) do
        remove_wallhack(c)
        cache[character] = nil
    end
    local ctx = getgenv().VELORA
    if ctx and ctx.require then
        pcall(function()
            local V = ctx.require("src/lib/velora/init.lua")
            V.close()
        end)
    end
    getgenv().__VELORA_UNIVERSAL_CLEANUP = nil
    if type(getgenv().__VELORA_CLEANUPS) == "table" then
        getgenv().__VELORA_CLEANUPS.universal = nil
    end
end

getgenv().__VELORA_UNIVERSAL_CLEANUP = cleanup
getgenv().__VELORA_CLEANUPS = getgenv().__VELORA_CLEANUPS or {}
getgenv().__VELORA_CLEANUPS.universal = cleanup
