--[[
    VELORA handler: BloxStrike ESP

    alvo por Highlight do jogo (OutlineColor ou FillColor):
        0, 75, 200    -> contra-terrorista (azul)
        255, 220, 50  -> terrorista (amarelo)

    box: contorno real do personagem, projetado parte por parte.
    snapline: linha do centro inferior da tela ate a base da box.
    wallhack: Highlight proprio "velorahigh", sempre visivel, separado do do jogo.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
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
    parts_refresh = 0.75,
    offscreen_margin = 320,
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

local CORNERS = {
    Vector3.new(-0.5, -0.5, -0.5), Vector3.new(0.5, -0.5, -0.5),
    Vector3.new(-0.5, 0.5, -0.5), Vector3.new(0.5, 0.5, -0.5),
    Vector3.new(-0.5, -0.5, 0.5), Vector3.new(0.5, -0.5, 0.5),
    Vector3.new(-0.5, 0.5, 0.5), Vector3.new(0.5, 0.5, 0.5),
}

-- cache por personagem: highlight, humanoid e lista de partes (refresh periodico)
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

    if not c.parts or not c.refresh_at or (now - c.refresh_at) > CONFIG.parts_refresh then
        local parts = {}
        for _, descendant in ipairs(model:GetDescendants()) do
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

-- contorno real: uniao da projecao dos 8 cantos de cada parte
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

    return entry
end

local function destroy_entry(entry)
    for _, line in ipairs(entry.box) do
        pcall(function() line:Remove() end)
    end
    if entry.snap then
        pcall(function() entry.snap:Remove() end)
    end
end

local function hide_entry(entry)
    for _, line in ipairs(entry.box) do
        line.Visible = false
    end
    if entry.snap then
        entry.snap.Visible = false
    end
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

-- wallhack proprio, sem tocar no Highlight original do jogo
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

local pool = {}
local first_error_shown = false

local function update(dt)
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
        local c = get_cache(model)
        local highlight = c.highlight

        local team = nil
        if highlight then
            local humanoid = c.humanoid
            if (not humanoid) or humanoid.Health > 0 then
                team = classify(highlight)
            end
        end

        local entry = pool[model]

        if team then
            seen[model] = true
            ensure_wallhack(c, model, team.color)

            if drawing_ok then
                if not entry then
                    entry = create_entry()
                    pool[model] = entry
                end

                if on_screen_hint(camera, model, viewport) then
                    local target = project_model(camera, c.parts)
                    if target then
                        entry.rect = smooth_rect(entry.rect, target, alpha)
                        draw_box(entry, team.color, entry.rect)
                        entry.snap.From = snap_origin
                        entry.snap.To = Vector2.new(
                            (entry.rect.min_x + entry.rect.max_x) / 2,
                            entry.rect.max_y
                        )
                        entry.snap.Color = team.color
                        entry.snap.Visible = true
                    else
                        hide_entry(entry)
                    end
                else
                    hide_entry(entry)
                end
            end
        elseif entry then
            hide_entry(entry)
            remove_wallhack(c)
            destroy_entry(entry)
            pool[model] = nil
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

local connection = RunService.Heartbeat:Connect(function(dt)
    local ok, err = pcall(update, dt)
    if not ok and not first_error_shown then
        first_error_shown = true
        warn("[VELORA:bloxstrike] erro no esp:", err)
    end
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
        "[VELORA:bloxstrike] personagens: %d | alvos: %d | drawing: %s",
        total, matched, drawing_ok and "on" or "off"
    ))
end)

local function cleanup()
    connection:Disconnect()
    for model, entry in pairs(pool) do
        destroy_entry(entry)
        pool[model] = nil
    end
    for model, c in pairs(cache) do
        remove_wallhack(c)
        cache[model] = nil
    end
    getgenv().__VELORA_BLOXSTRIKE_ESP = nil
end

getgenv().__VELORA_BLOXSTRIKE_ESP = cleanup
