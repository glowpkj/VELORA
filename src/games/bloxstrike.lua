--[[
    VELORA handler: BloxStrike ESP

    alvo: personagem com Highlight cujo OutlineColor (ou FillColor) casa com:
        0, 75, 200    -> contra-terrorista (azul)
        255, 220, 50  -> terrorista (amarelo)

    desenha box + snapline e forca o Highlight do jogo a atravessar parede.
    nao usa a biblioteca VELORA.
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

local TEAMS = {
    { name = "ct", r = 0, g = 75, b = 200, color = Color3.fromRGB(0, 75, 200) },
    { name = "t", r = 255, g = 220, b = 50, color = Color3.fromRGB(255, 220, 50) },
}

local TOLERANCE = 15

local function to_255(c)
    return math.floor(c * 255 + 0.5)
end

local function match_color(color)
    local r, g, b = to_255(color.R), to_255(color.G), to_255(color.B)
    for _, team in ipairs(TEAMS) do
        if math.abs(r - team.r) <= TOLERANCE
            and math.abs(g - team.g) <= TOLERANCE
            and math.abs(b - team.b) <= TOLERANCE then
            return team
        end
    end
    return nil
end

local function classify(highlight)
    local team = match_color(highlight.OutlineColor)
    if team then
        return team
    end
    return match_color(highlight.FillColor)
end

local drawing_ok = pcall(function()
    local probe = Drawing.new("Line")
    probe:Remove()
end)

local function create_entry()
    local entry = { box = {}, snap = nil }

    if drawing_ok then
        for i = 1, 4 do
            local line = Drawing.new("Line")
            line.Thickness = 1.5
            line.Transparency = 1
            line.Visible = false
            entry.box[i] = line
        end

        entry.snap = Drawing.new("Line")
        entry.snap.Thickness = 1.5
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
end

local function world_bounds(model)
    local min = Vector3.new(math.huge, math.huge, math.huge)
    local max = Vector3.new(-math.huge, -math.huge, -math.huge)
    local found = false

    for _, descendant in ipairs(model:GetDescendants()) do
        if descendant:IsA("BasePart") then
            local position = descendant.Position
            local half = descendant.Size / 2
            min = Vector3.new(
                math.min(min.X, position.X - half.X),
                math.min(min.Y, position.Y - half.Y),
                math.min(min.Z, position.Z - half.Z)
            )
            max = Vector3.new(
                math.max(max.X, position.X + half.X),
                math.max(max.Y, position.Y + half.Y),
                math.max(max.Z, position.Z + half.Z)
            )
            found = true
        end
    end

    if not found then
        return nil
    end
    return min, max
end

local CORNERS = {
    Vector3.new(0, 0, 0), Vector3.new(1, 0, 0), Vector3.new(0, 1, 0), Vector3.new(1, 1, 0),
    Vector3.new(0, 0, 1), Vector3.new(1, 0, 1), Vector3.new(0, 1, 1), Vector3.new(1, 1, 1),
}

local function screen_rect(camera, min, max)
    local min_x, min_y = math.huge, math.huge
    local max_x, max_y = -math.huge, -math.huge
    local any = false

    for _, corner in ipairs(CORNERS) do
        local world = Vector3.new(
            min.X + (max.X - min.X) * corner.X,
            min.Y + (max.Y - min.Y) * corner.Y,
            min.Z + (max.Z - min.Z) * corner.Z
        )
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
    return min_x, min_y, max_x, max_y
end

local function draw_box(entry, color, min_x, min_y, max_x, max_y)
    local points = {
        { min_x, min_y, max_x, min_y },
        { max_x, min_y, max_x, max_y },
        { max_x, max_y, min_x, max_y },
        { min_x, max_y, min_x, min_y },
    }

    for index, line in ipairs(entry.box) do
        local segment = points[index]
        line.From = Vector2.new(segment[1], segment[2])
        line.To = Vector2.new(segment[3], segment[4])
        line.Color = color
        line.Visible = true
    end
end

-- personagens: player.Character + pasta Characters do jogo (dedup por modelo)
local function collect_characters()
    local models = {}

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= local_player then
            local character = player.Character
            if character and character.Parent then
                models[character] = true
            end
        end
    end

    local folder = Workspace:FindFirstChild("Characters")
    if folder then
        for _, child in ipairs(folder:GetChildren()) do
            if child.Name ~= local_player.Name then
                models[child] = true
            end
        end
    end

    return models
end

local pool = {}
local first_error_shown = false

local function update()
    local camera = Workspace.CurrentCamera
    if not camera then
        return
    end

    local viewport = camera.ViewportSize
    local snap_origin = Vector2.new(viewport.X / 2, viewport.Y)
    local seen = {}

    for model in pairs(collect_characters()) do
        local highlight = model:FindFirstChildWhichIsA("Highlight", true)
        local team = nil

        if highlight then
            local humanoid = model:FindFirstChildWhichIsA("Humanoid", true)
            local alive = (not humanoid) or humanoid.Health > 0
            if alive then
                team = classify(highlight)
            end
        end

        if team then
            seen[model] = true

            highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            highlight.OutlineColor = team.color
            highlight.OutlineTransparency = 0
            highlight.FillColor = team.color
            highlight.FillTransparency = 0.85

            local entry = pool[model]
            if not entry then
                entry = create_entry()
                pool[model] = entry
            end

            if drawing_ok then
                local min, max = world_bounds(model)
                local min_x, min_y, max_x, max_y = nil, nil, nil, nil
                if min and max then
                    min_x, min_y, max_x, max_y = screen_rect(camera, min, max)
                end

                if min_x then
                    draw_box(entry, team.color, min_x, min_y, max_x, max_y)
                    entry.snap.From = snap_origin
                    entry.snap.To = Vector2.new((min_x + max_x) / 2, max_y)
                    entry.snap.Color = team.color
                    entry.snap.Visible = true
                else
                    hide_entry(entry)
                end
            end
        end
    end

    for model, entry in pairs(pool) do
        if not seen[model] then
            destroy_entry(entry)
            pool[model] = nil
        end
    end
end

local accumulator = 0
local connection = RunService.Heartbeat:Connect(function(dt)
    accumulator = accumulator + dt
    if accumulator < 1 / 30 then
        return
    end
    accumulator = 0

    local ok, err = pcall(update)
    if not ok and not first_error_shown then
        first_error_shown = true
        warn("[VELORA:bloxstrike] erro no esp:", err)
    end
end)

-- diagnostico unico: quantos highlights existem e se o Drawing esta disponivel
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
    getgenv().__VELORA_BLOXSTRIKE_ESP = nil
end

getgenv().__VELORA_BLOXSTRIKE_ESP = cleanup
