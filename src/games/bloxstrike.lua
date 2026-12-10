--[[
    VELORA handler: BloxStrike

    frontend: janela + toggles da biblioteca VELORA (src/lib/velora).
    ESP: box (silhueta por parte), snapline, wallhack "velorahigh", barra de vida.
    Vida: le os atributos Health / MaxHealth / Dead do model em workspace.Characters.
    Team check: cor do Highlight do time local + fallback por spawn (quem nasce perto).
    Aimbot: so na cabeca, LeftAlt, so inimigos, FOV e parede checados.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local local_player = Players.LocalPlayer
if not local_player then
    return
end

if type(getgenv().__VELORA_BLOXSTRIKE_ESP) == "function" then
    pcall(getgenv().__VELORA_BLOXSTRIKE_ESP)
end

local CONFIG = {
    tolerance = 15,
    wallhack_name = "velorahigh",
    box_thickness = 1.5,
    snap_thickness = 1.5,
    smooth_speed = 22,
    offscreen_margin = 320,

    esp_box = true,
    esp_snap = true,
    wallhack = true,
    health_esp = true,
    team_check = true,
    spawn_team_radius = 60,

    aimbot = true,
    aim_key = Enum.KeyCode.LeftAlt,
    aim_fov = 150,
    aim_smooth = 0.3,
    aim_wall_check = true,
    aim_max_distance = 700,
    aim_show_fov = true,
    aim_color = Color3.fromRGB(124, 92, 255),
}

local TEAMS = {
    { name = "ct", r = 0, g = 75, b = 200, color = Color3.fromRGB(0, 75, 200) },
    { name = "t", r = 255, g = 220, b = 50, color = Color3.fromRGB(255, 220, 50) },
}

local function to_255(c)
    return math.floor(c * 255 + 0.5)
end

local function match_color(color)
    local r, g, b = to_255(color.R), to_255(color.G), to_255(color.B)
    for _, team in ipairs(TEAMS) do
        if math.abs(r - team.r) <= CONFIG.tolerance
            and math.abs(g - team.g) <= CONFIG.tolerance
            and math.abs(b - team.b) <= CONFIG.tolerance then
            return team
        end
    end
    return nil
end

local function classify(highlight)
    return match_color(highlight.OutlineColor) or match_color(highlight.FillColor)
end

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

local function get_cache(model, now)
    local c = cache[model]
    if not c then
        c = {}
        cache[model] = c
    end

    if not c.highlight or not c.highlight.Parent or not c.highlight:IsDescendantOf(model) then
        c.highlight = model:FindFirstChildWhichIsA("Highlight", true)
    end

    if not c.humanoid or not c.humanoid.Parent then
        c.humanoid = model:FindFirstChildWhichIsA("Humanoid", true)
    end

    return c
end

-- caixa do boneco pela bounding box do model (8 projecoes em vez de 8 por parte)
local function project_model(camera, model)
    local ok, box_cf, box_size = pcall(model.GetBoundingBox, model)
    if not ok or not box_cf then
        return nil
    end

    local min_x, min_y = math.huge, math.huge    local max_x, max_y = -math.huge, -math.huge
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
        entry.hp_text = Drawing.new("Text")
        entry.hp_text.Size = 12
        entry.hp_text.Center = true
        entry.hp_text.Outline = true
        entry.hp_text.OutlineColor = Color3.fromRGB(0, 0, 0)
        entry.hp_text.Color = Color3.fromRGB(255, 255, 255)
        entry.hp_text.Visible = false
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
    for _, key in ipairs({ "hp_bg", "hp_fill", "hp_text" }) do
        local object = entry[key]
        if object then
            pcall(function() object:Remove() end)
            entry[key] = nil
        end
    end
end

local function hide_health(entry)
    if entry.hp_bg then entry.hp_bg.Visible = false end
    if entry.hp_fill then entry.hp_fill.Visible = false end
    if entry.hp_text then entry.hp_text.Visible = false end
end

local function hide_entry(entry)
    for _, line in ipairs(entry.box) do
        line.Visible = false
    end
    if entry.snap then
        entry.snap.Visible = false
    end
    hide_health(entry)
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
    local y = rect.min_y - 14

    entry.hp_bg.Position = Vector2.new(x, y)
    entry.hp_bg.Size = Vector2.new(bar_width, bar_height)
    entry.hp_bg.Color = Color3.fromRGB(16, 16, 22)
    entry.hp_bg.Visible = true

    entry.hp_fill.Position = Vector2.new(x, y)
    entry.hp_fill.Size = Vector2.new(bar_width * fraction, bar_height)
    entry.hp_fill.Color = health_color(fraction)
    entry.hp_fill.Visible = true

    if entry.hp_text then
        entry.hp_text.Position = Vector2.new(center_x, y - 14)
        entry.hp_text.Text = tostring(math.ceil(hp))
        entry.hp_text.Visible = true
    end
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

local function collect_characters()
    local models = {}

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= local_player then
            local character = player.Character
            if character and character.Parent and character:IsA("Model") then
                models[character] = true
            end
        end
    end

    local folder = Workspace:FindFirstChild("Characters")
    if folder then
        for _, child in ipairs(folder:GetChildren()) do
            if child ~= local_player.Character and child:IsA("Model") then
                models[child] = true
            end
        end
    end

    return models
end

-- time local: cor do proprio Highlight. fallback: quem nasceu perto de mim no spawn.
local local_team = { name = nil, at = 0 }
local spawn_team = {}
local spawn_conn = nil

local function get_local_team_name()
    local now = os.clock()
    if now - local_team.at < 1 then
        return local_team.name
    end

    local_team.at = now
    local_team.name = nil

    local character = local_player.Character
    if character then
        local highlight = character:FindFirstChildWhichIsA("Highlight", true)
        if highlight then
            local team = classify(highlight)
            if team then
                local_team.name = team.name
            end
        end
    end

    return local_team.name
end

local function mark_spawn_teammates()
    local character = local_player.Character
    if not character then
        return
    end

    task.delay(1.5, function()
        if not character.Parent then
            return
        end

        local root = character:FindFirstChild("HumanoidRootPart")
        if not root then
            return
        end

        local found = {}
        local folder = Workspace:FindFirstChild("Characters")
        if folder then
            for _, model in ipairs(folder:GetChildren()) do
                if model:IsA("Model") and model ~= character then
                    local other = model:FindFirstChild("HumanoidRootPart")
                    if other and (other.Position - root.Position).Magnitude <= CONFIG.spawn_team_radius then
                        found[model.Name] = true
                    end
                end
            end
        end

        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= local_player and player.Character and player.Character.Parent then
                local other = player.Character:FindFirstChild("HumanoidRootPart")
                if other and (other.Position - root.Position).Magnitude <= CONFIG.spawn_team_radius then
                    found[player.Name] = true
                end
            end
        end

        spawn_team = found
    end)
end

local function find_player(model)
    for _, player in ipairs(Players:GetPlayers()) do
        if player.Character == model then
            return player
        end
    end

    local by_name = Players:FindFirstChild(model.Name)
    if by_name and by_name:IsA("Player") then
        return by_name
    end

    return nil
end

local function team_of(player)
    if not player then
        return nil
    end

    local team = player.Team
    if team then
        local name = string.lower(team.Name)
        if string.find(name, "counter", 1, true) then
            return "ct"
        end
        if string.find(name, "terror", 1, true) then
            return "t"
        end

        local color = team.TeamColor and team.TeamColor.Color
        if color then
            local matched = match_color(color)
            if matched then
                return matched.name
            end
        end
    end

    return nil
end

local function is_teammate(model, c)
    if not CONFIG.team_check then
        return false
    end

    c = c or get_cache(model, os.clock())

    -- resultado fica 1s em cache: evita O(n^2) de time por frame
    local now = os.clock()
    if c.team_at and (now - c.team_at) < 1 then
        return c.teammate
    end
    c.team_at = now
    c.teammate = false

    -- 1. Teams do Roblox (mais confiavel quando existe)
    local my_team = team_of(local_player)
    local other_team = team_of(find_player(model))
    if my_team and other_team then
        c.teammate = my_team == other_team
        return c.teammate
    end

    -- 2. cor do Highlight
    local my_highlight_team = get_local_team_name()
    if my_highlight_team and c.highlight then
        local team = classify(c.highlight)
        if team then
            c.teammate = team.name == my_highlight_team
            return c.teammate
        end
    end

    -- 3. atributo CharacterName do model (mesmo personagem/time)
    local my_character = local_player.Character
    local my_role = my_character and my_character:GetAttribute("CharacterName")
    local role = model:GetAttribute("CharacterName")
    if my_role ~= nil and role ~= nil and my_role ~= "" and role ~= "" then
        c.teammate = my_role == role
        return c.teammate
    end

    -- 4. nasceu perto no respawn (ultimo recurso)
    c.teammate = spawn_team[model.Name] == true
    return c.teammate
end

spawn_conn = local_player.CharacterAdded:Connect(mark_spawn_teammates)
if local_player.Character then
    mark_spawn_teammates()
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

    for model in pairs(collect_characters()) do
        local c = get_cache(model, now)

        local team = nil
        local dead = model:GetAttribute("Dead") == true
        if not dead and c.highlight then
            local humanoid = c.humanoid
            if (not humanoid) or humanoid.Health > 0 then
                team = classify(c.highlight)
            end
        end

        local entry = pool[model]

        if team and not is_teammate(model, c) then
            seen[model] = true

            if CONFIG.wallhack then
                ensure_wallhack(c, model, team.color)
            else
                remove_wallhack(c)
            end

            if drawing_ok and (CONFIG.esp_box or CONFIG.esp_snap or CONFIG.health_esp) then
                if not entry then
                    entry = create_entry()
                    pool[model] = entry
                end

                if on_screen_hint(camera, model, viewport) then
                    local target = project_model(camera, model)
                    if target then
                        entry.rect = smooth_rect(entry.rect, target, alpha)

                        if CONFIG.esp_box then
                            draw_box(entry, team.color, entry.rect)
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
                            entry.snap.Color = team.color
                            entry.snap.Visible = true
                        elseif entry.snap then
                            entry.snap.Visible = false
                        end

                        if CONFIG.health_esp then
                            local hp, max_hp = read_health(model, c)
                            draw_health(entry, entry.rect, hp, max_hp)
                        else
                            hide_health(entry)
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
            if cache[model] then
                remove_wallhack(cache[model])
            end
        elseif cache[model] then
            remove_wallhack(cache[model])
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

-- aimbot: cabeca, segurando aim_key, so inimigos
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

local function own_character()
    local character = local_player.Character
    if character then
        return character
    end
    local folder = Workspace:FindFirstChild("Characters")
    if folder then
        return folder:FindFirstChild(local_player.Name)
    end
    return nil
end

local function can_see(camera, model, target_pos)
    local filter = { model }
    local mine = own_character()
    if mine then
        filter[#filter + 1] = mine
    end
    aim_params.FilterDescendantsInstances = filter

    local origin = camera.CFrame.Position
    local result = Workspace:Raycast(origin, target_pos - origin, aim_params)
    return result == nil or result.Instance:IsDescendantOf(model)
end

-- posicao da cabeca: parte "Head"; fallback no topo da bounding box
local function get_head_position(model)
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

-- alvos do mesmo jeito que o ESP: workspace.Characters + Highlight + time
local function find_head_target(camera)
    local viewport = camera.ViewportSize
    local center = Vector2.new(viewport.X / 2, viewport.Y / 2)
    local eye = camera.CFrame.Position
    local now = os.clock()

    local best_pos, best_score = nil, CONFIG.aim_fov

    for model in pairs(collect_characters()) do
        local c = get_cache(model, now)
        local dead = model:GetAttribute("Dead") == true
        local humanoid = c.humanoid
        local alive = (humanoid == nil) or humanoid.Health > 0

        if not dead and alive then
            local team = c.highlight and classify(c.highlight)
            if team and not is_teammate(model, c) then
                local head_pos = get_head_position(model)
                if head_pos then
                    if (head_pos - eye).Magnitude <= CONFIG.aim_max_distance then
                        local screen, on_screen = camera:WorldToViewportPoint(head_pos)
                        if on_screen and screen.Z > 0 then
                            local score = (Vector2.new(screen.X, screen.Y) - center).Magnitude
                            if score <= best_score then
                                if not CONFIG.aim_wall_check
                                    or can_see(camera, model, head_pos) then
                                    best_pos = head_pos
                                    best_score = score
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    return best_pos
end

local function is_aim_held()
    local bind = CONFIG.aim_key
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
        return ok and pressed or false
    end

    return false
end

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
    fov_circle.Color = CONFIG.aim_color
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
    if not is_aim_held() then
        return
    end

    local head_pos = find_head_target(camera)
    if not head_pos then
        return
    end

    local goal = CFrame.lookAt(camera.CFrame.Position, head_pos)
    local alpha = math.clamp(CONFIG.aim_smooth * (dt * 60), 0.08, 1)
    camera.CFrame = camera.CFrame:Lerp(goal, alpha)
end

-- frontend da biblioteca VELORA
local function build_ui()
    local ctx = getgenv().VELORA
    if not ctx or not ctx.require then
        return
    end

    local V = ctx.require("src/lib/velora/init.lua")
    local win = V.open({ title = "VELORA - BloxStrike", height = 420 })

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

    V.components.toggle(visual, {
        name = "TeamCheck",
        text = "Team check",
        default = CONFIG.team_check,
        on_change = function(value) CONFIG.team_check = value end,
    })

    V.components.toggle(aim, {
        name = "Aimbot",
        text = "Aimbot cabeca",
        default = CONFIG.aimbot,
        on_change = function(value) CONFIG.aimbot = value end,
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

local esp_connection = RunService.Heartbeat:Connect(function(dt)
    local ok, err = pcall(update_esp, dt)
    if not ok and not first_error_shown then
        first_error_shown = true
        warn("erro no esp:", err)
    end
end)

RunService:BindToRenderStep("VELORA_BLOXSTRIKE_AIM", Enum.RenderPriority.Camera.Value + 1, function(dt)
    pcall(update_aim, dt)
end)

task.delay(2, function()
    local total, matched = 0, 0
    for model in pairs(collect_characters()) do
        total = total + 1
        local highlight = model:FindFirstChildWhichIsA("Highlight", true)
        if highlight and classify(highlight) then
            matched = matched + 1
        end
    end
    print(string.format(
        "personagens: %d | alvos: %d | drawing: %s | time: %s",
        total, matched, drawing_ok and "on" or "off", tostring(get_local_team_name() or "?")
    ))
end)

local function cleanup()
    esp_connection:Disconnect()
    if spawn_conn then
        spawn_conn:Disconnect()
    end
    if fov_circle then
        pcall(function() fov_circle:Remove() end)
        fov_circle = nil
    end
    pcall(function()
        RunService:UnbindFromRenderStep("VELORA_BLOXSTRIKE_AIM")
    end)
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
    getgenv().__VELORA_BLOXSTRIKE_ESP = nil
    if type(getgenv().__VELORA_CLEANUPS) == "table" then
        getgenv().__VELORA_CLEANUPS.bloxstrike = nil
    end
end

getgenv().__VELORA_BLOXSTRIKE_ESP = cleanup
getgenv().__VELORA_CLEANUPS = getgenv().__VELORA_CLEANUPS or {}
getgenv().__VELORA_CLEANUPS.bloxstrike = cleanup
