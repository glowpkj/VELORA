--[[
    VELORA handler: Normal duelo

    frontend: janela + toggles da biblioteca VELORA (src/lib/velora).
    ESP: caixa, snapline, nome, barra de vida e wallhack "velorahigh".
    Aimbot: cabeca, hold-to-activate, FOV circle.
    Personagens: workspace.PlayersCharacters (model com o nome do jogador).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local local_player = Players.LocalPlayer
if not local_player then
    return
end

if type(getgenv().__VELORA_DUELO_ESP) == "function" then
    pcall(getgenv().__VELORA_DUELO_ESP)
end

local CONFIG = {
    wallhack_name = "velorahigh",
    box_thickness = 1.5,
    snap_thickness = 1.5,
    smooth_speed = 22,
    offscreen_margin = 320,
    enemy_color = Color3.fromRGB(124, 92, 255),

    esp_box = true,
    esp_snap = true,
    esp_name = true,
    health_esp = true,
    wallhack = true,

    aimbot = true,
    aim_key = Enum.KeyCode.LeftAlt,
    aim_fov = 150,
    aim_smooth = 0.6,
    aim_wall_check = false,
    aim_max_distance = 500,
    aim_show_fov = true,
    aim_toggle = false,
    aim_always = false,
    aim_color = Color3.fromRGB(124, 92, 255),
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

local function get_cache(model)
    local c = cache[model]
    if not c then
        c = {}
        cache[model] = c
    end

    if not c.humanoid or not c.humanoid.Parent then
        c.humanoid = model:FindFirstChildWhichIsA("Humanoid", true)
    end

    return c
end

-- caixa do boneco pela bounding box do model (8 projecoes por boneco)
local function project_model(camera, model)
    local ok, box_cf, box_size = pcall(model.GetBoundingBox, model)
    if not ok or not box_cf then
        return nil
    end

    local min_x, min_y = math.huge, math.huge
    local max_x, max_y = -math.huge, -math.huge
    local any = false

    for _, corner in ipairs(CORNERS) do
        local world = box_cf * Vector3.new(corner.X * box_size.X, corner.Y * box_size.Y, corner.Z * box_size.Z)
        local point, on_screen = camera:WorldToViewportPoint(world)
        if on_screen and point.Z > 0 then
            any = true
            min_x = math.min(min_x, point.X)
            min_y = math.min(min_y, point.Y)
            max_x = math.max(max_x, point.X)
            max_y = math.max(max_y, point.Y)
        end
    end

    if not any then
        return nil
    end
    return { min_x = min_x, min_y = min_y, max_x = max_x, max_y = max_y }
end

local function on_screen_hint(camera, model, viewport)
    local ok, pivot = pcall(function() return model:GetPivot().Position end)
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

local function read_health(model, c)
    local hp = model:GetAttribute("Health")
    local max_hp = model:GetAttribute("MaxHealth")

    if type(hp) ~= "number" then
        hp = c.humanoid and c.humanoid.Health or 0
    end
    if type(max_hp) ~= "number" or max_hp <= 0 then
        max_hp = c.humanoid and c.humanoid.MaxHealth or 100
    end
    if max_hp <= 0 then
        max_hp = 100
    end

    return math.clamp(hp, 0, max_hp), max_hp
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

local function ensure_wallhack(c, model, color)
    local highlight = c.wallhack
    if highlight and not highlight.Parent then
        highlight = nil
        c.wallhack = nil
    end

    if not highlight then
        highlight = model:FindFirstChild(CONFIG.wallhack_name)
        if highlight and not highlight:IsA("Highlight") then
            highlight:Destroy()
            highlight = nil
        end
        if not highlight then
            highlight = Instance.new("Highlight")
            highlight.Name = CONFIG.wallhack_name
            highlight.Adornee = model
            highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            highlight.Parent = model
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

-- personagens: workspace.PlayersCharacters (jogadores e bots), mais models
-- soltos no workspace que tenham Humanoid (bots fora da pasta).
local scan_cache = { models = {}, at = 0 }

local function is_own_model(model)
    if model == local_player.Character then
        return true
    end
    if model.Name == local_player.Name then
        return true
    end
    local folder = Workspace:FindFirstChild("PlayersCharacters")
    local own = folder and folder:FindFirstChild(local_player.Name)
    return own == model
end

local function add_model(models, model)
    if not model:IsA("Model") or models[model] or is_own_model(model) then
        return
    end
    models[model] = Players:FindFirstChild(model.Name)
end

local function collect_characters()
    local now = os.clock()
    if (now - scan_cache.at) < 1 then
        local models = scan_cache.models
        for model in pairs(models) do
            if not model.Parent then
                models[model] = nil
            end
        end
        return models
    end
    scan_cache.at = now

    local models = {}

    local folder = Workspace:FindFirstChild("PlayersCharacters")
    if folder then
        for _, descendant in ipairs(folder:GetDescendants()) do
            add_model(models, descendant)
        end
    end

    -- bots que nao ficam na pasta: model com Humanoid direto no workspace
    -- ou dentro de uma pasta de primeiro nivel
    for _, child in ipairs(Workspace:GetChildren()) do
        if child:IsA("Model") and child:FindFirstChildWhichIsA("Humanoid", true) then
            add_model(models, child)
        elseif child:IsA("Folder") and child.Name ~= "PlayersCharacters" then
            for _, inner in ipairs(child:GetChildren()) do
                if inner:IsA("Model") and inner:FindFirstChildWhichIsA("Humanoid", true) then
                    add_model(models, inner)
                end
            end
        end
    end

    scan_cache.models = models
    return models
end

local function is_dead(model, c)
    if model:GetAttribute("Dead") == true then
        return true
    end
    if c.humanoid and c.humanoid.Health <= 0 then
        return true
    end
    local hp = model:GetAttribute("Health")
    if type(hp) == "number" and hp <= 0 then
        return true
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
    local alpha = math.clamp(dt * CONFIG.smooth_speed, 0.2, 0.9)
    local seen = {}

    for model, player in pairs(collect_characters()) do
        local c = get_cache(model)
        local entry = pool[model]

        if not is_dead(model, c) then
            seen[model] = true

            if CONFIG.wallhack then
                ensure_wallhack(c, model, CONFIG.enemy_color)
            else
                remove_wallhack(c)
            end

            if drawing_ok and (CONFIG.esp_box or CONFIG.esp_snap or CONFIG.health_esp or CONFIG.esp_name) then
                if not entry then
                    entry = create_entry()
                    pool[model] = entry
                end

                if on_screen_hint(camera, model, viewport) then
                    local target = project_model(camera, model)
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
                            entry.name_text.Text = player and player.DisplayName or model.Name
                            entry.name_text.Visible = true
                        elseif entry.name_text then
                            entry.name_text.Visible = false
                        end

                        if CONFIG.health_esp then
                            local hp, max_hp = read_health(model, c)
                            draw_health(entry, entry.rect, hp, max_hp)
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
            pool[model] = nil
            remove_wallhack(c)
        else
            remove_wallhack(c)
        end
    end

    for model, entry in pairs(pool) do
        if not seen[model] then
            destroy_entry(entry)
            pool[model] = nil
            if cache[model] then
                remove_wallhack(cache[model])
            end
        end
    end

    for model in pairs(cache) do
        if not model.Parent then
            remove_wallhack(cache[model])
            cache[model] = nil
        end
    end
end

-- aimbot: cabeca, segurando aim_key, alvos de workspace.PlayersCharacters
local aim_params = RaycastParams.new()
aim_params.FilterType = Enum.RaycastFilterType.Exclude
aim_params.IgnoreWater = true

local fov_circle = nil
if drawing_ok then
    local ok, circle = pcall(function()
        return Drawing.new("Circle")
    end)
    if ok and circle then
        circle.Filled = false
        circle.Thickness = 1.5
        circle.Transparency = 0.45
        circle.Color = CONFIG.aim_color
        circle.Visible = false
        fov_circle = circle
    end
end

local function own_model()
    local character = local_player.Character
    if character then
        return character
    end
    local folder = Workspace:FindFirstChild("PlayersCharacters")
    local model = folder and folder:FindFirstChild(local_player.Name)
    if model then
        return model
    end
    return nil
end

local function head_position(model)
    local head = model:FindFirstChild("Head")
    if head and head:IsA("BasePart") then
        return head.Position
    end

    head = model:FindFirstChild("Head", true)
    if head and head:IsA("BasePart") then
        return head.Position
    end

    local ok, box_cf, box_size = pcall(model.GetBoundingBox, model)
    if not ok or not box_cf then
        return nil
    end
    return (box_cf * CFrame.new(0, box_size.Y * 0.5, 0)).Position
end

local function can_see(camera, model, target_pos)
    local filter = { model }
    local mine = own_model()
    if mine then
        filter[#filter + 1] = mine
    end
    local character = local_player.Character
    if character and character ~= mine then
        filter[#filter + 1] = character
    end
    aim_params.FilterDescendantsInstances = filter

    local origin = camera.CFrame.Position
    local result = Workspace:Raycast(origin, target_pos - origin, aim_params)
    return result == nil or result.Instance:IsDescendantOf(model)
end

local function find_head_target(camera)
    local viewport = camera.ViewportSize
    local center = Vector2.new(viewport.X / 2, viewport.Y / 2)
    local eye = camera.CFrame.Position

    local best_pos, best_score = nil, CONFIG.aim_fov

    for model in pairs(collect_characters()) do
        local c = get_cache(model)
        if not is_dead(model, c) then
            local pos = head_position(model)
            if pos and (pos - eye).Magnitude <= CONFIG.aim_max_distance then
                local screen, on_screen = camera:WorldToViewportPoint(pos)
                if on_screen and screen.Z > 0 then
                    local score = (Vector2.new(screen.X, screen.Y) - center).Magnitude
                    if score <= best_score then
                        if not CONFIG.aim_wall_check or can_see(camera, model, pos) then
                            best_pos = pos
                            best_score = score
                        end
                    end
                end
            end
        end
    end

    return best_pos
end

local aim_toggled = false
local mouse_held = {}

local function bind_from_input(input)
    if input.KeyCode and input.KeyCode ~= Enum.KeyCode.Unknown then
        return input.KeyCode
    end
    local kind = input.UserInputType
    if kind and kind.Name:match("^MouseButton%d$") then
        return kind
    end
    return nil
end

local function is_bind_held(bind)
    if typeof(bind) ~= "EnumItem" then
        return false
    end

    if bind.EnumType == Enum.KeyCode then
        return UserInputService:IsKeyDown(bind)
    end

    if bind.EnumType == Enum.UserInputType then
        local ok, pressed = pcall(function()
            return UserInputService:IsMouseButtonPressed(bind)
        end)
        if ok and pressed then
            return true
        end
        -- botoes laterais (MB4/MB5) quando o executor entrega
        return mouse_held[bind] == true
    end

    return false
end

local function is_aim_active()
    if CONFIG.aim_always then
        return true
    end
    if CONFIG.aim_toggle then
        return aim_toggled
    end
    return is_bind_held(CONFIG.aim_key)
end

local aim_input_conn = UserInputService.InputBegan:Connect(function(input)
    if input.UserInputType then
        mouse_held[input.UserInputType] = true
    end

    if CONFIG.aim_toggle and not CONFIG.aim_always then
        local picked = bind_from_input(input)
        if picked and picked == CONFIG.aim_key then
            aim_toggled = not aim_toggled
        end
    end
end)

local aim_end_conn = UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType then
        mouse_held[input.UserInputType] = false
    end
end)

local function update_fov_circle(camera)
    if not fov_circle then
        return
    end
    if not CONFIG.aimbot or not CONFIG.aim_show_fov then
        fov_circle.Visible = false
        return
    end

    local viewport = camera.ViewportSize
    fov_circle.Position = Vector2.new(viewport.X / 2, viewport.Y / 2)
    fov_circle.Radius = CONFIG.aim_fov
    if CONFIG.aim_toggle and aim_toggled then
        fov_circle.Color = Color3.fromRGB(120, 255, 140)
    else
        fov_circle.Color = CONFIG.aim_color
    end
    fov_circle.Visible = true
end

local function update_aim(dt)
    local camera = Workspace.CurrentCamera
    if not camera then
        return
    end

    update_fov_circle(camera)

    if not CONFIG.aimbot then
        return
    end
    if not is_aim_active() then
        return
    end

    local head_pos = find_head_target(camera)
    if not head_pos then
        return
    end

    local goal = CFrame.lookAt(camera.CFrame.Position, head_pos)
    local alpha = math.clamp(CONFIG.aim_smooth * (dt * 60), 0.12, 1)
    camera.CFrame = camera.CFrame:Lerp(goal, alpha)
end

-- frontend da biblioteca VELORA
local function build_ui()
    local ctx = getgenv().VELORA
    if not ctx or not ctx.require then
        return
    end

    local V = ctx.require("src/lib/velora/init.lua")
    local win = V.open({ title = "VELORA - Normal duelo", height = 420 })
    local visual = win:tab("Visual")
    local aim = win:tab("Mira")

    V.components.toggle(visual, {
        name = "ESPBox",
        text = "ESP caixa",
        default = CONFIG.esp_box,
        on_change = function(value) CONFIG.esp_box = value end,
    })

    V.components.toggle(visual, {
        name = "ESPSnap",
        text = "Snapline",
        default = CONFIG.esp_snap,
        on_change = function(value) CONFIG.esp_snap = value end,
    })

    V.components.toggle(visual, {
        name = "ESPName",
        text = "ESP nome",
        default = CONFIG.esp_name,
        on_change = function(value) CONFIG.esp_name = value end,
    })

    V.components.toggle(visual, {
        name = "ESPHealth",
        text = "ESP vida",
        default = CONFIG.health_esp,
        on_change = function(value) CONFIG.health_esp = value end,
    })

    V.components.toggle(visual, {
        name = "Wallhack",
        text = "Wallhack (velorahigh)",
        default = CONFIG.wallhack,
        on_change = function(value) CONFIG.wallhack = value end,
    })

    V.components.toggle(aim, {
        name = "Aimbot",
        text = "Aimbot cabeca",
        default = CONFIG.aimbot,
        on_change = function(value) CONFIG.aimbot = value end,
    })

    V.components.toggle(aim, {
        name = "AimToggle",
        text = "Modo toggle",
        default = CONFIG.aim_toggle,
        on_change = function(value) CONFIG.aim_toggle = value end,
    })

    V.components.toggle(aim, {
        name = "AimAlways",
        text = "Sempre ativo",
        default = CONFIG.aim_always,
        on_change = function(value) CONFIG.aim_always = value end,
    })

    V.components.keybind(aim, {
        name = "AimKey",
        text = "Tecla da mira",
        default = CONFIG.aim_key,
        on_change = function(value) CONFIG.aim_key = value end,
    })

    V.components.slider(aim, {
        name = "AimFov",
        text = "FOV da mira",
        min = 30,
        max = 400,
        step = 5,
        default = CONFIG.aim_fov,
        on_change = function(value) CONFIG.aim_fov = value end,
    })

    V.components.slider(aim, {
        name = "AimSmooth",
        text = "Suavizacao",
        min = 0.05,
        max = 1,
        step = 0.05,
        default = CONFIG.aim_smooth,
        on_change = function(value) CONFIG.aim_smooth = value end,
    })

    V.components.toggle(aim, {
        name = "AimWall",
        text = "Checar parede",
        default = CONFIG.aim_wall_check,
        on_change = function(value) CONFIG.aim_wall_check = value end,
    })

    V.components.toggle(aim, {
        name = "AimShowFov",
        text = "Mostrar FOV",
        default = CONFIG.aim_show_fov,
        on_change = function(value) CONFIG.aim_show_fov = value end,
    })
end

local ok_ui, err_ui = pcall(build_ui)
if not ok_ui then
    warn("ui falhou:", err_ui)
end

local esp_conn = RunService.Heartbeat:Connect(function(dt)
    local ok, err = pcall(update_esp, dt)
    if not ok and not first_error_shown then
        first_error_shown = true
        warn("erro no esp:", err)
    end
end)

local aim_conn = RunService.RenderStepped:Connect(function(dt)
    pcall(update_aim, dt)
end)

local function cleanup()
    esp_conn:Disconnect()
    aim_conn:Disconnect()
    if aim_input_conn then
        aim_input_conn:Disconnect()
        aim_input_conn = nil
    end
    if aim_end_conn then
        aim_end_conn:Disconnect()
        aim_end_conn = nil
    end
    if fov_circle then
        pcall(function() fov_circle:Remove() end)
        fov_circle = nil
    end
    for model, entry in pairs(pool) do
        destroy_entry(entry)
        pool[model] = nil
    end
    for model, c in pairs(cache) do
        remove_wallhack(c)
        cache[model] = nil
    end
    local ctx = getgenv().VELORA
    if ctx and ctx.require then
        pcall(function()
            local V = ctx.require("src/lib/velora/init.lua")
            V.close()
        end)
    end
    getgenv().__VELORA_DUELO_ESP = nil
    if type(getgenv().__VELORA_CLEANUPS) == "table" then
        getgenv().__VELORA_CLEANUPS.duelo = nil
    end
end

getgenv().__VELORA_DUELO_ESP = cleanup
getgenv().__VELORA_CLEANUPS = getgenv().__VELORA_CLEANUPS or {}
getgenv().__VELORA_CLEANUPS.duelo = cleanup
