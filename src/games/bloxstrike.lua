--[[
    VELORA handler: BloxStrike
    place 114234929420007

    ESP: Highlight + BillboardGui (box, nome, vida, distancia) em todos os personagens.
    Aimbot: mira no jogador mais proximo do centro da tela, com FOV, smoothing, checagem de parede e time.
    Tudo padrao de cliente Roblox (camera, raycast, Humanoid) - nenhum offset ou nome interno do jogo.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local genv = (getgenv and getgenv()) or _G
local local_player = Players.LocalPlayer
if not local_player then
    warn("[VELORA:bloxstrike] sem LocalPlayer")
    return
end

if genv.__VELORA_BLOXSTRIKE and genv.__VELORA_BLOXSTRIKE.unload then
    pcall(genv.__VELORA_BLOXSTRIKE.unload)
end

local COLORS = {
    bg = Color3.fromRGB(18, 18, 24),
    panel = Color3.fromRGB(26, 26, 34),
    row = Color3.fromRGB(34, 34, 44),
    accent = Color3.fromRGB(124, 92, 255),
    text = Color3.fromRGB(235, 235, 240),
    dim = Color3.fromRGB(140, 140, 155),
    on = Color3.fromRGB(90, 220, 140),
    off = Color3.fromRGB(80, 80, 94),
    enemy = Color3.fromRGB(255, 92, 92),
}

local CONFIG = {
    esp = true,
    esp_box = true,
    esp_names = true,
    esp_health = true,
    esp_distance = true,
    esp_teammates = false,

    aimbot = true,
    aim_fov = 160,
    aim_smooth = 0.35,
    aim_team_check = true,
    aim_wall_check = true,
    aim_fire_only = true,
    aim_max_distance = 700,

    menu_key = Enum.KeyCode.RightShift,
}

local state = {
    gui = nil,
    menu = nil,
    connections = {},
    highlights = {},
    billboards = {},
    fov_circle = nil,
    running = true,
}

local function track(connection)
    state.connections[#state.connections + 1] = connection
    return connection
end

local function is_alive(player)
    if player == local_player then return false end
    local character = player.Character
    if not character or not character.Parent then return false end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not humanoid or humanoid.Health <= 0 then return false end
    return true
end

local function same_team(player)
    if not local_player.Team then return false end
    return player.Team == local_player.Team
end

local function target_part(player)
    local character = player.Character
    if not character then return nil end
    return character:FindFirstChild("Head") or character:FindFirstChild("HumanoidRootPart")
end

-- ============================================================
-- ESP
-- ============================================================

local function esp_color(player)
    if same_team(player) then
        return Color3.fromRGB(90, 220, 140)
    end
    if player.TeamColor then
        return player.TeamColor.Color
    end
    return COLORS.enemy
end

local function destroy_esp(player)
    local highlight = state.highlights[player]
    if highlight then
        pcall(function() highlight:Destroy() end)
        state.highlights[player] = nil
    end
    local billboard = state.billboards[player]
    if billboard then
        pcall(function() billboard:Destroy() end)
        state.billboards[player] = nil
    end
end

local function ensure_esp(player)
    local character = player.Character
    if not character then return nil end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local part = target_part(player)
    if not humanoid or not part then return nil end

    local highlight = state.highlights[player]
    if not highlight or highlight.Parent ~= character then
        if highlight then highlight:Destroy() end
        highlight = Instance.new("Highlight")
        highlight.Name = "VELORA_ESP"
        highlight.Adornee = character
        highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        highlight.FillTransparency = 0.75
        highlight.OutlineTransparency = 0
        highlight.Parent = character
        state.highlights[player] = highlight
    end

    local color = esp_color(player)
    highlight.FillColor = color
    highlight.OutlineColor = color
    highlight.OutlineTransparency = CONFIG.esp_box and 0 or 1

    local billboard = state.billboards[player]
    if not billboard or billboard.Parent ~= part then
        if billboard then billboard:Destroy() end
        billboard = Instance.new("BillboardGui")
        billboard.Name = "VELORA_TAG"
        billboard.Size = UDim2.fromOffset(150, 44)
        billboard.StudsOffset = Vector3.new(0, 1.8, 0)
        billboard.AlwaysOnTop = true
        billboard.MaxDistance = 900
        billboard.Adornee = part

        local name_label = Instance.new("TextLabel")
        name_label.Name = "Name"
        name_label.Size = UDim2.new(1, 0, 0, 16)
        name_label.BackgroundTransparency = 1
        name_label.Font = Enum.Font.GothamBold
        name_label.TextSize = 12
        name_label.TextColor3 = Color3.fromRGB(255, 255, 255)
        name_label.TextStrokeTransparency = 0.4
        name_label.Parent = billboard

        local info_label = Instance.new("TextLabel")
        info_label.Name = "Info"
        info_label.Size = UDim2.new(1, 0, 0, 13)
        info_label.Position = UDim2.fromOffset(0, 15)
        info_label.BackgroundTransparency = 1
        info_label.Font = Enum.Font.Gotham
        info_label.TextSize = 10
        info_label.TextColor3 = Color3.fromRGB(220, 220, 230)
        info_label.TextStrokeTransparency = 0.5
        info_label.Parent = billboard

        local bar_bg = Instance.new("Frame")
        bar_bg.Name = "HealthBg"
        bar_bg.Size = UDim2.fromOffset(90, 3)
        bar_bg.Position = UDim2.new(0.5, -45, 0, 30)
        bar_bg.BackgroundColor3 = Color3.fromRGB(60, 60, 72)
        bar_bg.BorderSizePixel = 0
        bar_bg.Parent = billboard

        local bar = Instance.new("Frame")
        bar.Name = "Health"
        bar.Size = UDim2.fromScale(1, 1)
        bar.BackgroundColor3 = COLORS.on
        bar.BorderSizePixel = 0
        bar.Parent = bar_bg

        billboard.Parent = part
        state.billboards[player] = billboard
    end

    return { highlight = highlight, billboard = billboard, humanoid = humanoid, part = part, color = color }
end

local function update_esp()
    local camera = Workspace.CurrentCamera
    if not camera then return end
    local eye = camera.CFrame.Position

    for _, player in ipairs(Players:GetPlayers()) do
        if player == local_player then
            continue
        end

        if not CONFIG.esp or not is_alive(player) or (same_team(player) and not CONFIG.esp_teammates) then
            destroy_esp(player)
            continue
        end

        local esp = ensure_esp(player)
        if not esp then
            destroy_esp(player)
            continue
        end

        local billboard = esp.billboard
        local name_label = billboard:FindFirstChild("Name")
        local info_label = billboard:FindFirstChild("Info")
        local health_bg = billboard:FindFirstChild("HealthBg")
        local health_bar = health_bg and health_bg:FindFirstChild("Health")

        if name_label then
            name_label.Text = player.DisplayName
            name_label.Visible = CONFIG.esp_names
        end

        if info_label then
            local distance = math.floor((esp.part.Position - eye).Magnitude)
            local pieces = {}
            if CONFIG.esp_health then
                pieces[#pieces + 1] = string.format("%d hp", math.floor(esp.humanoid.Health))
            end
            if CONFIG.esp_distance then
                pieces[#pieces + 1] = tostring(distance) .. "m"
            end
            info_label.Text = table.concat(pieces, "  |  ")
            info_label.Visible = #pieces > 0
        end

        if health_bg then
            health_bg.Visible = CONFIG.esp_health
            if health_bar then
                local ratio = math.clamp(esp.humanoid.Health / math.max(esp.humanoid.MaxHealth, 1), 0, 1)
                health_bar.Size = UDim2.fromScale(ratio, 1)
                health_bar.BackgroundColor3 = esp.color
            end
        end

        billboard.Enabled = CONFIG.esp and (CONFIG.esp_names or CONFIG.esp_health or CONFIG.esp_distance)
        esp.highlight.Enabled = CONFIG.esp
        esp.highlight.FillColor = esp.color
        esp.highlight.OutlineColor = esp.color
    end
end

-- ============================================================
-- AIMBOT
-- ============================================================

local ray_params = RaycastParams.new()
ray_params.FilterType = Enum.RaycastFilterType.Exclude
ray_params.IgnoreWater = true

local function has_line_of_sight(camera, target_character, aim_position)
    local origin = camera.CFrame.Position
    local direction = aim_position - origin
    if direction.Magnitude < 1 then return true end

    local ignore = { target_character, local_player.Character }
    ray_params.FilterDescendantsInstances = ignore
    local result = Workspace:Raycast(origin, direction, ray_params)
    return result == nil or result.Instance:IsDescendantOf(target_character)
end

local function find_target(camera)
    local viewport = camera.ViewportSize
    local center = Vector2.new(viewport.X / 2, viewport.Y / 2)
    local best_player, best_position, best_score = nil, nil, math.huge

    for _, player in ipairs(Players:GetPlayers()) do
        if player == local_player or not is_alive(player) then
            continue
        end
        if CONFIG.aim_team_check and same_team(player) then
            continue
        end

        local part = target_part(player)
        if not part then
            continue
        end

        local aim_position = part.Position
        if (aim_position - camera.CFrame.Position).Magnitude > CONFIG.aim_max_distance then
            continue
        end

        local screen, on_screen = camera:WorldToViewportPoint(aim_position)
        if not on_screen or screen.Z <= 0 then
            continue
        end

        local delta = Vector2.new(screen.X, screen.Y) - center
        local score = delta.Magnitude
        if score > CONFIG.aim_fov then
            continue
        end

        if CONFIG.aim_wall_check and not has_line_of_sight(camera, player.Character, aim_position) then
            continue
        end

        if score < best_score then
            best_score = score
            best_player = player
            best_position = aim_position
        end
    end

    return best_player, best_position
end

local function update_aimbot(dt)
    if not CONFIG.aimbot then
        return
    end
    if CONFIG.aim_fire_only and not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
        return
    end

    local camera = Workspace.CurrentCamera
    if not camera then return end

    local target, aim_position = find_target(camera)
    if not target or not aim_position then
        return
    end

    local goal = CFrame.lookAt(camera.CFrame.Position, aim_position)
    local alpha = math.clamp(CONFIG.aim_smooth * (dt * 60), 0.05, 1)
    camera.CFrame = camera.CFrame:Lerp(goal, alpha)
end

-- ============================================================
-- FOV CIRCLE (Drawing API, opcional)
-- ============================================================

local drawing_circle = nil
do
    local ok = pcall(function()
        drawing_circle = Drawing.new("Circle")
        drawing_circle.Thickness = 1
        drawing_circle.Transparency = 0.55
        drawing_circle.Color = COLORS.accent
        drawing_circle.Filled = false
        drawing_circle.Visible = false
    end)
    if not ok then
        drawing_circle = nil
    end
end

local function update_fov_circle()
    if not drawing_circle then return end
    local camera = Workspace.CurrentCamera
    if not camera then return end
    local viewport = camera.ViewportSize
    drawing_circle.Position = Vector2.new(viewport.X / 2, viewport.Y / 2)
    drawing_circle.Radius = CONFIG.aim_fov
    drawing_circle.Visible = CONFIG.aimbot and state.running
end

-- ============================================================
-- UI
-- ============================================================

local function make_row(parent, label_text, height)
    local row = Instance.new("TextButton")
    row.Size = UDim2.new(1, -12, 0, height or 26)
    row.BackgroundColor3 = COLORS.row
    row.BorderSizePixel = 0
    row.AutoButtonColor = false
    row.Font = Enum.Font.Gotham
    row.Text = label_text
    row.TextSize = 12
    row.TextColor3 = COLORS.text
    row.TextXAlignment = Enum.TextXAlignment.Left
    row.Parent = parent

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = row

    local padding = Instance.new("UIPadding")
    padding.PaddingLeft = UDim.new(0, 10)
    padding.Parent = row

    return row
end

local function make_toggle(parent, label_text, config_key)
    local row = make_row(parent, label_text)
    local pill = Instance.new("Frame")
    pill.Size = UDim2.fromOffset(30, 14)
    pill.Position = UDim2.new(1, -40, 0.5, -7)
    pill.BackgroundColor3 = CONFIG[config_key] and COLORS.accent or COLORS.off
    pill.BorderSizePixel = 0
    pill.Parent = row

    local pill_corner = Instance.new("UICorner")
    pill_corner.CornerRadius = UDim.new(1, 0)
    pill_corner.Parent = pill

    local knob = Instance.new("Frame")
    knob.Size = UDim2.fromOffset(10, 10)
    knob.Position = UDim2.new(1, -12, 0.5, -5)
    knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    knob.BorderSizePixel = 0
    knob.Parent = pill

    local knob_corner = Instance.new("UICorner")
    knob_corner.CornerRadius = UDim.new(1, 0)
    knob_corner.Parent = knob

    local function refresh()
        local on = CONFIG[config_key]
        pill.BackgroundColor3 = on and COLORS.accent or COLORS.off
        TweenService:Create(knob, TweenInfo.new(0.15), {
            Position = on and UDim2.new(1, -12, 0.5, -5) or UDim2.new(0, 2, 0.5, -5),
        }):Play()
    end

    refresh()

    row.MouseButton1Click:Connect(function()
        CONFIG[config_key] = not CONFIG[config_key]
        refresh()
        if config_key == "esp" then
            update_esp()
        end
    end)

    return row
end

local function make_stepper(parent, label_text, config_key, step, min, max)
    local row = make_row(parent, label_text)
    local value_label = Instance.new("TextLabel")
    value_label.Size = UDim2.fromOffset(70, 20)
    value_label.Position = UDim2.new(1, -160, 0.5, -10)
    value_label.BackgroundTransparency = 1
    value_label.Font = Enum.Font.GothamBold
    value_label.TextSize = 12
    value_label.TextColor3 = COLORS.accent
    value_label.Text = tostring(CONFIG[config_key])
    value_label.Parent = row

    local function make_button(text, offset)
        local button = Instance.new("TextButton")
        button.Size = UDim2.fromOffset(24, 20)
        button.Position = UDim2.new(1, offset, 0.5, -10)
        button.BackgroundColor3 = COLORS.panel
        button.BorderSizePixel = 0
        button.Font = Enum.Font.GothamBold
        button.Text = text
        button.TextSize = 13
        button.TextColor3 = COLORS.text
        button.Parent = row

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 5)
        corner.Parent = button

        return button
    end

    local minus = make_button("-", -82)
    local plus = make_button("+", -28)

    local function apply(delta)
        local value = CONFIG[config_key] + delta
        CONFIG[config_key] = math.clamp(math.floor(value * 100 + 0.5) / 100, min, max)
        value_label.Text = tostring(CONFIG[config_key])
        if config_key == "aim_smooth" then
            value_label.Text = string.format("%.2f", CONFIG[config_key])
        end
    end

    minus.MouseButton1Click:Connect(function() apply(-step) end)
    plus.MouseButton1Click:Connect(function() apply(step) end)

    if config_key == "aim_smooth" then
        value_label.Text = string.format("%.2f", CONFIG[config_key])
    end

    return row
end

local function make_section(parent, title_text)
    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -12, 0, 18)
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.GothamBold
    label.Text = title_text
    label.TextSize = 11
    label.TextColor3 = COLORS.dim
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = parent
    return label
end

local function build_menu()
    local parent
    local ok, hui = pcall(function() return gethui() end)
    if ok and typeof(hui) == "Instance" then
        parent = hui
    else
        parent = local_player:WaitForChild("PlayerGui")
    end

    local gui = Instance.new("ScreenGui")
    gui.Name = "VELORA_BLOXSTRIKE"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 1000
    gui.Parent = parent
    state.gui = gui

    local menu = Instance.new("Frame")
    menu.Name = "Menu"
    menu.Size = UDim2.fromOffset(250, 470)
    menu.Position = UDim2.fromOffset(40, 120)
    menu.BackgroundColor3 = COLORS.bg
    menu.BackgroundTransparency = 0.05
    menu.BorderSizePixel = 0
    menu.Active = true
    menu.Parent = gui
    state.menu = menu

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 10)
    corner.Parent = menu

    local stroke = Instance.new("UIStroke")
    stroke.Color = COLORS.accent
    stroke.Transparency = 0.6
    stroke.Parent = menu

    local header = Instance.new("Frame")
    header.Size = UDim2.new(1, 0, 0, 36)
    header.BackgroundTransparency = 1
    header.Parent = menu

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -16, 1, 0)
    title.Position = UDim2.fromOffset(14, 0)
    title.BackgroundTransparency = 1
    title.Font = Enum.Font.GothamBold
    title.Text = "VELORA — BloxStrike"
    title.TextSize = 14
    title.TextColor3 = COLORS.text
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = header

    local hide = Instance.new("TextButton")
    hide.Size = UDim2.fromOffset(24, 24)
    hide.Position = UDim2.new(1, -32, 0.5, -12)
    hide.BackgroundTransparency = 1
    hide.Font = Enum.Font.GothamBold
    hide.Text = "–"
    hide.TextSize = 16
    hide.TextColor3 = COLORS.dim
    hide.Parent = header

    hide.MouseButton1Click:Connect(function()
        menu.Visible = false
    end)

    local drag = false
    local drag_start = Vector2.zero
    local menu_start = UDim2.new(0, 0, 0, 0)

    header.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            drag = true
            drag_start = UserInputService:GetMouseLocation()
            menu_start = menu.Position
        end
    end)

    track(UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 then
            drag = false
        end
    end))

    track(RunService.RenderStepped:Connect(function()
        if not drag then return end
        local delta = UserInputService:GetMouseLocation() - drag_start
        menu.Position = UDim2.fromOffset(menu_start.X.Offset + delta.X, menu_start.Y.Offset + delta.Y)
    end))

    local body = Instance.new("Frame")
    body.Size = UDim2.new(1, -20, 1, -46)
    body.Position = UDim2.fromOffset(10, 40)
    body.BackgroundTransparency = 1
    body.Parent = menu

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 5)
    layout.Parent = body

    make_section(body, "ESP")
    make_toggle(body, "Ativar ESP", "esp")
    make_toggle(body, "Caixa (outline)", "esp_box")
    make_toggle(body, "Nomes", "esp_names")
    make_toggle(body, "Vida", "esp_health")
    make_toggle(body, "Distancia", "esp_distance")
    make_toggle(body, "Mostrar time", "esp_teammates")

    make_section(body, "AIMBOT")
    make_toggle(body, "Ativar aimbot", "aimbot")
    make_toggle(body, "Checar time", "aim_team_check")
    make_toggle(body, "Checar parede", "aim_wall_check")
    make_toggle(body, "So ao atirar", "aim_fire_only")
    make_stepper(body, "FOV (px)", "aim_fov", 20, 20, 800)
    make_stepper(body, "Smoothing", "aim_smooth", 0.05, 0.05, 0.95)

    local unload_button = make_row(body, "Descarregar")
    unload_button.TextColor3 = COLORS.enemy
    unload_button.MouseButton1Click:Connect(function()
        if state.unload then
            state.unload()
        end
    end)

    local footer = Instance.new("TextLabel")
    footer.Size = UDim2.new(1, -20, 0, 14)
    footer.Position = UDim2.new(0, 10, 1, -18)
    footer.BackgroundTransparency = 1
    footer.Font = Enum.Font.Gotham
    footer.Text = "RightShift: menu  |  v0.3.0"
    footer.TextSize = 10
    footer.TextColor3 = COLORS.dim
    footer.TextXAlignment = Enum.TextXAlignment.Left
    footer.Parent = menu
end

-- ============================================================
-- CICLO / CLEANUP
-- ============================================================

local esp_accumulator = 0

track(RunService.Heartbeat:Connect(function(dt)
    esp_accumulator = esp_accumulator + dt
    if esp_accumulator >= 0.1 then
        esp_accumulator = 0
        pcall(update_esp)
    end
    update_fov_circle()
end))

track(RunService:BindToRenderStep("VELORA_AIM", Enum.RenderPriority.Camera.Value + 1, function(dt)
    pcall(update_aimbot, dt)
end))

track(UserInputService.InputBegan:Connect(function(input, processed)
    if processed then return end
    if input.KeyCode == CONFIG.menu_key and state.menu then
        state.menu.Visible = not state.menu.Visible
    end
end))

track(Players.PlayerRemoving:Connect(function(player)
    destroy_esp(player)
end))

local function unload()
    if not state.running then return end
    state.running = false
    pcall(function()
        RunService:UnbindFromRenderStep("VELORA_AIM")
    end)
    for _, connection in ipairs(state.connections) do
        pcall(function() connection:Disconnect() end)
    end
    state.connections = {}
    for _, player in ipairs(Players:GetPlayers()) do
        destroy_esp(player)
    end
    if state.gui then
        pcall(function() state.gui:Destroy() end)
    end
    if drawing_circle then
        pcall(function() drawing_circle:Remove() end)
        drawing_circle = nil
    end
    genv.__VELORA_BLOXSTRIKE = nil
    print("[VELORA:bloxstrike] descarregado")
end

state.unload = unload
genv.__VELORA_BLOXSTRIKE = state

local ok_ui, ui_err = pcall(build_menu)
if not ok_ui then
    warn("[VELORA:bloxstrike] falha ao montar o menu:", ui_err)
end

pcall(update_esp)
print("[VELORA:bloxstrike] carregado | place", tostring(genv.VELORA and genv.VELORA.game and genv.VELORA.game.place_id or "?"))
