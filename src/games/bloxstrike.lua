--[[
    VELORA handler: BloxStrike ESP

    le workspace.Characters.<jogador>.Highlight.OutlineColor:
        0, 75, 200    -> contra-terrorista (azul)
        255, 220, 50  -> terrorista (amarelo)

    desenha box + snapline em cada alvo e forca o Highlight do jogo a atravessar parede.
    nao usa a biblioteca VELORA.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local local_player = Players.LocalPlayer
if not local_player then
    return
end

-- limpa uma execucao anterior, evita loop dobrado
if type(getgenv().__VELORA_BLOXSTRIKE_ESP) == "function" then
    pcall(getgenv().__VELORA_BLOXSTRIKE_ESP)
end

local TEAMS = {
    { name = "ct", r = 0, g = 75, b = 200, color = Color3.fromRGB(0, 75, 200) },
    { name = "t", r = 255, g = 220, b = 50, color = Color3.fromRGB(255, 220, 50) },
}

local function to_255(c)
    return math.floor(c * 255 + 0.5)
end

local function classify(highlight)
    local outline = highlight.OutlineColor
    local r, g, b = to_255(outline.R), to_255(outline.G), to_255(outline.B)
    for _, team in ipairs(TEAMS) do
        if math.abs(r - team.r) <= 12
            and math.abs(g - team.g) <= 12
            and math.abs(b - team.b) <= 12 then
            return team
        end
    end
    return nil
end

-- Drawing API (box e snapline). sem ela, so o wallhack roda.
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

local function world_bounds(character)
    local min = Vector3.new(math.huge, math.huge, math.huge)
    local max = Vector3.new(-math.huge, -math.huge, -math.huge)
    local found = false

    for _, descendant in ipairs(character:GetDescendants()) do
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

local function hide_entry(entry)
    for _, line in ipairs(entry.box) do
        line.Visible = false
    end
    if entry.snap then
        entry.snap.Visible = false
    end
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

local pool = {}

local function update()
    local camera = Workspace.CurrentCamera
    if not camera then
        return
    end

    local folder = Workspace:FindFirstChild("Characters")
    if not folder then
        return
    end

    local viewport = camera.ViewportSize
    local snap_origin = Vector2.new(viewport.X / 2, viewport.Y)
    local seen = {}

    for _, character in ipairs(folder:GetChildren()) do
        if character.Name ~= local_player.Name then
            local humanoid = character:FindFirstChildOfClass("Humanoid")
            local highlight = character:FindFirstChild("Highlight")
                or character:FindFirstChild("Highlight", true)

            local team = nil
            if humanoid and humanoid.Health > 0 and highlight and highlight:IsA("Highlight") then
                team = classify(highlight)
            end

            if team then
                seen[character] = true

                -- wallhack: outline sempre visivel, independente da parede
                highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                highlight.OutlineColor = team.color
                highlight.OutlineTransparency = 0
                highlight.FillColor = team.color
                highlight.FillTransparency = 0.85

                local entry = pool[character]
                if not entry then
                    entry = create_entry()
                    pool[character] = entry
                end

                if drawing_ok then
                    local min, max = world_bounds(character)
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
    end

    for character, entry in pairs(pool) do
        if not seen[character] then
            destroy_entry(entry)
            pool[character] = nil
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
    pcall(update)
end)

local function cleanup()
    connection:Disconnect()
    for character, entry in pairs(pool) do
        destroy_entry(entry)
        pool[character] = nil
    end
    getgenv().__VELORA_BLOXSTRIKE_ESP = nil
end

getgenv().__VELORA_BLOXSTRIKE_ESP = cleanup
