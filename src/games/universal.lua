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
    offscreen_margin = 320,
    enemy_color = Color3.fromRGB(124, 92, 255),

    esp_box = true,
    esp_snap = true,
    esp_name = true,
    health_esp = true,
    wallhack = true,
    team_check = true,
    esp_bots = true,

    aimbot = true,
    aim_key = Enum.KeyCode.LeftAlt,
    aim_fov = 140,
    aim_smooth = 0.5,
    aim_wall_check = true,
    aim_max_distance = 600,
    aim_show_fov = true,
    aim_toggle = false,
    aim_always = false,
    aim_bots = true,
    aim_color = Color3.fromRGB(124, 92, 255),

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

    return c
end

-- caixa do boneco pela bounding box do model (8 projecoes em vez de 8 por parte)
local function project_model(camera, character)
    local ok, box_cf, box_size = pcall(character.GetBoundingBox, character)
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
    if not square_ok or not entry.hp_bg or not entry.hp_fill then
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

-- ---------------------------------------------------------------------------
-- scanner profundo: acha corpo, cabeca e vida de jogadores e bots em qualquer
-- canto do workspace (pasta de personagens, character do player, NPC solto).
-- varredura completa a cada 3s + registro instantaneo via DescendantAdded.
-- ---------------------------------------------------------------------------

local CHARACTER_FOLDERS = {
    Characters = true,
    PlayersCharacters = true,
    PlayerCharacters = true,
    Bots = true,
    NPCs = true,
    Npcs = true,
    Enemies = true,
    Monsters = true,
    Mobs = true,
    Entities = true,
    Dummies = true,
    Units = true,
}

local HEALTH_ATTRS = {
    "Health", "health", "HP", "Hp", "hp", "Vida", "vida", "Life", "life",
    "CurrentHealth", "currentHealth", "HealthValue",
}
local MAXHEALTH_ATTRS = {
    "MaxHealth", "maxHealth", "MaxHP", "MaxHp", "maxHp", "MaxVida", "maxVida",
    "MaxLife", "maxLife", "MaxHealthValue",
}
local HEALTH_OBJECTS = { "Health", "health", "HP", "Hp", "hp", "Vida", "vida", "Life" }
local MAXHEALTH_OBJECTS = {
    "MaxHealth", "maxHealth", "MaxHP", "MaxHp", "maxHp", "MaxVida", "maxVida", "MaxLife",
}

local function find_head_part(model)
    local head = model:FindFirstChild("Head")
    if head and head:IsA("BasePart") then
        return head
    end

    for _, descendant in ipairs(model:GetDescendants()) do
        if descendant:IsA("BasePart") then
            local name = descendant.Name:lower()
            if name == "head" or name:find("head", 1, true) then
                return descendant
            end
        end
    end

    return nil
end

local function attr_number(container, names)
    for _, name in ipairs(names) do
        local value = container:GetAttribute(name)
        if type(value) == "number" then
            return value
        end
    end
    return nil
end

local function child_number(container, names)
    for _, name in ipairs(names) do
        local object = container:FindFirstChild(name, true)
        if object and (object:IsA("NumberValue") or object:IsA("IntValue")) then
            return object.Value
        end
    end
    return nil
end

local function find_player_for_model(model)
    local by_character = Players:GetPlayerFromCharacter(model)
    if by_character then
        return by_character
    end

    local owner_id = model:GetAttribute("UserId")
        or model:GetAttribute("userid")
        or model:GetAttribute("PlayerId")
        or model:GetAttribute("playerId")
        or model:GetAttribute("OwnerId")
        or model:GetAttribute("ownerId")
    if type(owner_id) == "number" then
        for _, player in ipairs(Players:GetPlayers()) do
            if player.UserId == owner_id then
                return player
            end
        end
    end

    local candidates = {
        model.Name,
        model:GetAttribute("PlayerName") or model:GetAttribute("playerName"),
        model:GetAttribute("Username") or model:GetAttribute("username"),
        model:GetAttribute("Owner") or model:GetAttribute("owner"),
        model:GetAttribute("DisplayName") or model:GetAttribute("displayName"),
        model.Parent and model.Parent.Name or nil,
    }

    for _, candidate in ipairs(candidates) do
        if type(candidate) == "string" and candidate ~= "" then
            for _, player in ipairs(Players:GetPlayers()) do
                if player.Name == candidate or player.DisplayName == candidate then
                    return player
                end
            end
        end
    end

    return nil
end

local function is_own_character(model)
    local character = local_player.Character
    if character and (model == character or model:IsDescendantOf(character)) then
        return true
    end

    for _, folder_name in ipairs({ "PlayersCharacters", "Characters" }) do
        local folder = Workspace:FindFirstChild(folder_name)
        local own = folder and folder:FindFirstChild(local_player.Name)
        if own and (own == model or model:IsDescendantOf(own)) then
            return true
        end
    end

    return find_player_for_model(model) == local_player
end

local function looks_like_character(model)
    if model:FindFirstChildOfClass("Humanoid") then
        return true
    end

    local parent = model.Parent
    if not parent or not CHARACTER_FOLDERS[parent.Name] then
        return false
    end

    if not find_head_part(model) then
        return false
    end

    for _, child in ipairs(model:GetChildren()) do
        if child:IsA("BasePart") then
            local name = child.Name:lower()
            if name == "torso" or name == "body" or name == "chest"
                or name:find("torso", 1, true) or name:find("upper", 1, true)
                or name:find("lower", 1, true) then
                return true
            end
        end
    end

    return false
end

local registry = {}
local sweep_at = -math.huge
local SWEEP_INTERVAL = 3

local function has_registered_ancestor(model, found)
    local parent = model.Parent
    while parent do
        if parent:IsA("Model") and found[parent] ~= nil then
            return true
        end
        parent = parent.Parent
    end
    return false
end

local function register_model(model, player, found)
    if not model or not model.Parent or not model:IsA("Model") then
        return
    end
    if found[model] ~= nil or has_registered_ancestor(model, found) then
        return
    end
    if is_own_character(model) or not looks_like_character(model) then
        return
    end
    found[model] = player or false
end

local function sweep_workspace()
    local found = {}
    for _, descendant in ipairs(Workspace:GetDescendants()) do
        if descendant:IsA("Model") then
            local humanoid = descendant:FindFirstChildOfClass("Humanoid")
            local parent = descendant.Parent
            local in_folder = parent and CHARACTER_FOLDERS[parent.Name]
            if humanoid or (in_folder and find_head_part(descendant)) then
                register_model(descendant, find_player_for_model(descendant), found)
            end
        end
    end
    registry = found
    sweep_at = os.clock()
end

local function get_targets()
    local now = os.clock()
    if (now - sweep_at) > SWEEP_INTERVAL then
        sweep_workspace()
    end

    for model in pairs(registry) do
        if not model.Parent then
            registry[model] = nil
        end
    end

    return registry
end

local scan_conn = Workspace.DescendantAdded:Connect(function(instance)
    local model
    if instance:IsA("Humanoid") then
        model = instance.Parent
    elseif instance:IsA("Model") then
        model = instance
    end
    if not model or not model:IsA("Model") or registry[model] ~= nil then
        return
    end
    if not model.Parent then
        return
    end
    if not model:FindFirstChildOfClass("Humanoid") and not looks_like_character(model) then
        return
    end
    if is_own_character(model) then
        return
    end
    registry[model] = find_player_for_model(model) or false
end)

local function read_health(model, c, player)
    local hp = attr_number(model, HEALTH_ATTRS)
    local max_hp = attr_number(model, MAXHEALTH_ATTRS)

    local humanoid = c and c.humanoid
    if hp == nil and humanoid then
        hp = humanoid.Health
    end
    if max_hp == nil and humanoid then
        max_hp = humanoid.MaxHealth
    end

    if hp == nil then
        hp = child_number(model, HEALTH_OBJECTS)
    end
    if max_hp == nil then
        max_hp = child_number(model, MAXHEALTH_OBJECTS)
    end

    if (hp == nil or max_hp == nil) and player then
        local stats = player:FindFirstChild("leaderstats")
        if stats then
            if hp == nil then
                hp = child_number(stats, HEALTH_OBJECTS)
            end
            if max_hp == nil then
                max_hp = child_number(stats, MAXHEALTH_OBJECTS)
            end
        end
    end

    if hp == nil then
        return nil, nil
    end
    if max_hp == nil or max_hp <= 0 then
        max_hp = math.max(hp, 100)
    end

    return math.clamp(hp, 0, max_hp), max_hp
end

local function is_dead(model, c, player)
    if model:GetAttribute("Dead") == true
        or model:GetAttribute("dead") == true
        or model:GetAttribute("IsDead") == true then
        return true
    end

    local hp = read_health(model, c, player)
    return hp ~= nil and hp <= 0
end

local function display_name(model, player)
    if player then
        return player.DisplayName
    end
    local attr = model:GetAttribute("DisplayName") or model:GetAttribute("displayName")
    if type(attr) == "string" and attr ~= "" then
        return attr
    end
    return model.Name
end

local function same_team(player)
    if not CONFIG.team_check or not player then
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

    for character, player in pairs(get_targets()) do
        local owner = player or nil
        local c = get_cache(character, now)
        local dead = is_dead(character, c, owner)
        local hp, max_hp = read_health(character, c, owner)

        local entry = pool[character]

        if (CONFIG.esp_bots or owner) and not dead and not same_team(owner) then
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
                    local target = project_model(camera, character)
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
                            entry.name_text.Text = display_name(character, owner)
                            entry.name_text.Visible = true
                        elseif entry.name_text then
                            entry.name_text.Visible = false
                        end

                        if CONFIG.health_esp and hp and max_hp then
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

-- aimbot universal: cabeca, segurando aim_key, alvos de player.Character e
-- pastas comuns de personagem (workspace.Characters / workspace.PlayersCharacters)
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
    for _, folder_name in ipairs({ "Characters", "PlayersCharacters" }) do
        local folder = Workspace:FindFirstChild(folder_name)
        local model = folder and folder:FindFirstChild(local_player.Name)
        if model then
            return model
        end
    end
    return nil
end

-- todos os alvos do scanner profundo (jogadores + bots), com dedupe por model
local function for_each_target(callback)
    for model, player in pairs(get_targets()) do
        callback(model, player or nil)
    end
end

local function target_alive(model, player)
    local c = get_cache(model, os.clock())
    return not is_dead(model, c, player)
end

local function head_position(model)
    local head = find_head_part(model)
    if head then
        return head.Position
    end

    local ok, box_cf, box_size = pcall(model.GetBoundingBox, model)
    if not ok or not box_cf then
        return nil
    end
    return (box_cf * CFrame.new(0, box_size.Y * 0.5, 0)).Position
end

local function is_enemy(player)
    -- model sem Player (bot/NPC) conta como alvo
    if not player then
        return true
    end
    if not CONFIG.team_check then
        return true
    end
    if player == local_player then
        return false
    end

    local my_team = local_player.Team
    local other_team = player.Team
    if my_team and other_team then
        return my_team ~= other_team
    end

    return true
end

local function can_see(camera, model, target_pos)
    local filter = { model }
    local mine = own_model()
    if mine then
        filter[#filter + 1] = mine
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

    for_each_target(function(model, player)
        if (player or CONFIG.aim_bots) and target_alive(model, player) and is_enemy(player) then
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
    end)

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
    local win = V.open({ title = "VELORA - Universal", height = 420 })

    local visual = win:tab("Visual")
    local aim = win:tab("Mira")
    local player = win:tab("Player")
    local extras = win:tab("Extras")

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

    V.components.toggle(visual, {
        name = "TeamCheck",
        text = "Team check",
        default = CONFIG.team_check,
        on_change = function(value) CONFIG.team_check = value end,
    })

    V.components.toggle(visual, {
        name = "EspBots",
        text = "ESP bots/NPCs",
        default = CONFIG.esp_bots,
        on_change = function(value) CONFIG.esp_bots = value end,
    })

    V.components.slider(player, {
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

    V.components.slider(player, {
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

    V.components.toggle(player, {
        name = "InfiniteJump",
        text = "Pulo infinito",
        default = CONFIG.infinite_jump,
        on_change = function(value) CONFIG.infinite_jump = value end,
    })

    V.components.toggle(extras, {
        name = "Fullbright",
        text = "Fullbright",
        default = CONFIG.fullbright,
        on_change = function(value)
            CONFIG.fullbright = value
            set_fullbright(value)
        end,
    })

    V.components.toggle(extras, {
        name = "AntiAfk",
        text = "Anti-AFK",
        default = CONFIG.anti_afk,
        on_change = function(value) CONFIG.anti_afk = value end,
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

    V.components.toggle(aim, {
        name = "AimBots",
        text = "Incluir bots/NPCs",
        default = CONFIG.aim_bots,
        on_change = function(value) CONFIG.aim_bots = value end,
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

local aim_conn = RunService.RenderStepped:Connect(function(dt)
    pcall(update_aim, dt)
end)

local function cleanup()
    esp_conn:Disconnect()
    aim_conn:Disconnect()
    if scan_conn then
        scan_conn:Disconnect()
        scan_conn = nil
    end
    if aim_input_conn then
        aim_input_conn:Disconnect()
        aim_input_conn = nil
    end
    if aim_end_conn then
        aim_end_conn:Disconnect()
        aim_end_conn = nil
    end
    jump_conn:Disconnect()
    idle_conn:Disconnect()
    character_conn:Disconnect()
    if fov_circle then
        pcall(function() fov_circle:Remove() end)
        fov_circle = nil
    end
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
