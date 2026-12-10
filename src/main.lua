--[[
    VELORA hub universal (src/main.lua)
    executado pelo loader quando o place nao tem handler dedicado em games.lua.
    mostra o contexto carregado: jogo, place, versoes e scripts.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local genv = (getgenv and getgenv()) or _G
local ctx = genv.VELORA or { loader_version = "?", game = {}, scripts = {}, entry_name = "Universal" }

local function destroy_previous()
    local prev = genv.__VELORA_GUI
    if typeof(prev) == "Instance" then
        pcall(function() prev:Destroy() end)
    end
    genv.__VELORA_GUI = nil
end

local function create_gui()
    destroy_previous()

    local parent
    local ok, hui = pcall(function() return gethui() end)
    if ok and typeof(hui) == "Instance" then
        parent = hui
    else
        parent = Players.LocalPlayer:WaitForChild("PlayerGui")
    end

    local gui = Instance.new("ScreenGui")
    gui.Name = "VELORA_HUD"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.DisplayOrder = 999
    gui.Parent = parent

    local panel = Instance.new("Frame")
    panel.Name = "Panel"
    panel.Size = UDim2.fromOffset(340, 236)
    panel.Position = UDim2.new(0, 24, 0.5, -118)
    panel.BackgroundColor3 = Color3.fromRGB(18, 18, 24)
    panel.BackgroundTransparency = 0.05
    panel.BorderSizePixel = 0
    panel.Active = true
    panel.Draggable = true
    panel.ClipsDescendants = true
    panel.Parent = gui

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 10)
    corner.Parent = panel

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(124, 92, 255)
    stroke.Transparency = 0.35
    stroke.Thickness = 1
    stroke.Parent = panel

    local accent = Instance.new("Frame")
    accent.Size = UDim2.new(1, 0, 0, 3)
    accent.BackgroundColor3 = Color3.fromRGB(124, 92, 255)
    accent.BorderSizePixel = 0
    accent.Parent = panel

    local title = Instance.new("TextLabel")
    title.Size = UDim2.new(1, -70, 0, 40)
    title.Position = UDim2.fromOffset(16, 10)
    title.BackgroundTransparency = 1
    title.Font = Enum.Font.GothamBold
    title.Text = "VELORA"
    title.TextSize = 20
    title.TextColor3 = Color3.fromRGB(240, 240, 245)
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = panel

    local subtitle = Instance.new("TextLabel")
    subtitle.Size = UDim2.new(1, -70, 0, 14)
    subtitle.Position = UDim2.fromOffset(16, 40)
    subtitle.BackgroundTransparency = 1
    subtitle.Font = Enum.Font.Gotham
    subtitle.Text = "loader v" .. tostring(ctx.loader_version) .. "  |  " .. tostring(ctx.entry_name or "Universal")
    subtitle.TextSize = 11
    subtitle.TextColor3 = Color3.fromRGB(140, 140, 155)
    subtitle.TextXAlignment = Enum.TextXAlignment.Left
    subtitle.Parent = panel

    local close = Instance.new("TextButton")
    close.Size = UDim2.fromOffset(26, 26)
    close.Position = UDim2.new(1, -38, 0, 12)
    close.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
    close.BorderSizePixel = 0
    close.AutoButtonColor = true
    close.Font = Enum.Font.GothamBold
    close.Text = "x"
    close.TextSize = 14
    close.TextColor3 = Color3.fromRGB(200, 200, 210)
    close.Parent = panel

    local close_corner = Instance.new("UICorner")
    close_corner.CornerRadius = UDim.new(0, 6)
    close_corner.Parent = close

    local game_frame = Instance.new("Frame")
    game_frame.Size = UDim2.new(1, -32, 0, 54)
    game_frame.Position = UDim2.fromOffset(16, 66)
    game_frame.BackgroundColor3 = Color3.fromRGB(24, 24, 32)
    game_frame.BorderSizePixel = 0
    game_frame.Parent = panel

    local game_corner = Instance.new("UICorner")
    game_corner.CornerRadius = UDim.new(0, 8)
    game_corner.Parent = game_frame

    local game_name = Instance.new("TextLabel")
    game_name.Size = UDim2.new(1, -20, 0, 22)
    game_name.Position = UDim2.fromOffset(10, 7)
    game_name.BackgroundTransparency = 1
    game_name.Font = Enum.Font.GothamMedium
    game_name.Text = tostring(ctx.game.place_name or "Unknown")
    game_name.TextSize = 13
    game_name.TextColor3 = Color3.fromRGB(235, 235, 240)
    game_name.TextXAlignment = Enum.TextXAlignment.Left
    game_name.TextTruncate = Enum.TextTruncate.AtEnd
    game_name.Parent = game_frame

    local game_meta = Instance.new("TextLabel")
    game_meta.Size = UDim2.new(1, -20, 0, 14)
    game_meta.Position = UDim2.fromOffset(10, 30)
    game_meta.BackgroundTransparency = 1
    game_meta.Font = Enum.Font.Gotham
    game_meta.Text = string.format("PlaceId %d  |  GameId %d", ctx.game.place_id or 0, ctx.game.game_id or 0)
    game_meta.TextSize = 10
    game_meta.TextColor3 = Color3.fromRGB(140, 140, 155)
    game_meta.TextXAlignment = Enum.TextXAlignment.Left
    game_meta.Parent = game_frame

    local list = Instance.new("ScrollingFrame")
    list.Size = UDim2.new(1, -32, 0, 84)
    list.Position = UDim2.fromOffset(16, 132)
    list.BackgroundColor3 = Color3.fromRGB(24, 24, 32)
    list.BorderSizePixel = 0
    list.ScrollBarThickness = 3
    list.ScrollBarImageColor3 = Color3.fromRGB(124, 92, 255)
    list.CanvasSize = UDim2.new(0, 0, 0, 0)
    list.Parent = panel

    local list_corner = Instance.new("UICorner")
    list_corner.CornerRadius = UDim.new(0, 8)
    list_corner.Parent = list

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 2)
    layout.Parent = list

    local padding = Instance.new("UIPadding")
    padding.PaddingTop = UDim.new(0, 8)
    padding.PaddingLeft = UDim.new(0, 10)
    padding.PaddingRight = UDim.new(0, 10)
    padding.Parent = list

    local row_index = 0
    local rows = (#(ctx.scripts or {}) > 0) and ctx.scripts or ctx.plan or {}
    for _, result in ipairs(rows) do
        local path = type(result) == "table" and result.path or tostring(result)
        local state = type(result) == "table" and result.ok
        local dot_color = Color3.fromRGB(150, 150, 165)
        if state == true then
            dot_color = Color3.fromRGB(90, 220, 140)
        elseif state == false then
            dot_color = Color3.fromRGB(255, 90, 90)
        end

        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, -6, 0, 18)
        row.BackgroundTransparency = 1
        row.Parent = list

        local dot = Instance.new("Frame")
        dot.Size = UDim2.fromOffset(6, 6)
        dot.Position = UDim2.fromOffset(0, 6)
        dot.BackgroundColor3 = dot_color
        dot.BorderSizePixel = 0
        dot.Parent = row

        local dot_corner = Instance.new("UICorner")
        dot_corner.CornerRadius = UDim.new(1, 0)
        dot_corner.Parent = dot

        local label = Instance.new("TextLabel")
        label.Size = UDim2.new(1, -16, 1, 0)
        label.Position = UDim2.fromOffset(14, 0)
        label.BackgroundTransparency = 1
        label.Font = Enum.Font.Gotham
        label.Text = path
        label.TextSize = 11
        label.TextColor3 = Color3.fromRGB(210, 210, 220)
        label.TextXAlignment = Enum.TextXAlignment.Left
        label.TextTruncate = Enum.TextTruncate.AtEnd
        label.Parent = row

        row_index = row_index + 1
    end

    list.CanvasSize = UDim2.new(0, 0, 0, row_index * 20 + 12)

    local footer = Instance.new("TextLabel")
    footer.Size = UDim2.new(1, -32, 0, 14)
    footer.Position = UDim2.new(0, 16, 1, -22)
    footer.BackgroundTransparency = 1
    footer.Font = Enum.Font.Gotham
    footer.Text = "github.com/glowpkj/VELORA"
    footer.TextSize = 10
    footer.TextColor3 = Color3.fromRGB(110, 110, 125)
    footer.TextXAlignment = Enum.TextXAlignment.Left
    footer.Parent = panel

    close.MouseButton1Click:Connect(function()
        panel.Visible = false
        task.wait(0.2)
        gui:Destroy()
        genv.__VELORA_GUI = nil
        print("[VELORA] HUD fechado. Scripts seguem ativos.")
    end)

    panel.BackgroundTransparency = 1
    TweenService:Create(panel, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
        BackgroundTransparency = 0.05,
    }):Play()

    genv.__VELORA_GUI = gui
    return gui
end

pcall(create_gui)

local ok_game = ctx.game and ctx.game.place_name or "?"
local plan_count = #((ctx.scripts and #ctx.scripts > 0) and ctx.scripts or ctx.plan or {})
print(string.format("[VELORA] hub v%s | jogo: %s | %d script(s)", tostring(ctx.loader_version), tostring(ok_game), plan_count))
