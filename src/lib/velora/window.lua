
-- VELORA UI — janela retangular horizontal
-- casca do frontend: header arrastavel + corpo, sobre um background interativo.
-- sem componentes.

local genv = (getgenv and getgenv()) or _G
local req = genv.VELORA.require
local theme = req("src/lib/velora/theme.lua")
local util = req("src/lib/velora/util.lua")
local Background = req("src/lib/velora/background.lua")

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Window = {}
Window.__index = Window

local DRAG_MARGIN = 80

function Window.new(config)
    config = config or {}

    local width = config.width or theme.size.window_width
    local height = config.height or theme.size.window_height
    local header_height = theme.size.header_height
    local radius = config.corner_radius
    if radius == nil then
        radius = theme.size.corner_radius
    end

    local connections = {}

    local gui = Instance.new("ScreenGui")
    gui.Name = "VELORA_UI"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 900
    gui.Parent = util.gui_parent()

    local frame = Instance.new("Frame")
    frame.Name = "Window"
    frame.Size = UDim2.fromOffset(width, height)
    frame.Position = config.position or util.centered(width, height)
    frame.BackgroundColor3 = theme.background.color
    frame.BackgroundTransparency = 0
    frame.BorderSizePixel = 0
    frame.Parent = gui

    util.corner(frame, radius)
    util.stroke(frame, theme.colors.line, theme.transparency.stroke, 1)

    -- background interativo (fica atras de tudo, nao captura input)
    local background = Background.new(frame, theme.background, radius)

    local header = Instance.new("Frame")
    header.Name = "Header"
    header.Size = UDim2.new(1, 0, 0, header_height)
    header.BackgroundTransparency = 1
    header.BorderSizePixel = 0
    header.Active = true
    header.ZIndex = 3
    header.Parent = frame

    local title = Instance.new("TextLabel")
    title.Name = "Title"
    title.AutomaticSize = Enum.AutomaticSize.X
    title.Size = UDim2.new(0, 0, 1, 0)
    title.Position = UDim2.fromOffset(theme.size.padding, 0)
    title.BackgroundTransparency = 1
    title.Font = theme.font.title
    title.Text = config.title or "VELORA"
    title.TextSize = 15
    title.TextColor3 = theme.colors.text
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.ZIndex = 4
    title.Parent = header

    local title_stroke = Instance.new("UIStroke")
    title_stroke.Color = theme.colors.accent
    title_stroke.Thickness = 1.2
    title_stroke.Transparency = 1
    title_stroke.Parent = title

    -- hover do titulo: cor suave, brilho no contorno e leve deslize
    local hover_info = TweenInfo.new(theme.animation.hover, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
    local title_rest = UDim2.fromOffset(theme.size.padding, 0)
    local title_hover = UDim2.fromOffset(theme.size.padding + 2, 0)

    local function title_tween(color, stroke_transparency, position)
        TweenService:Create(title, hover_info, { TextColor3 = color, Position = position }):Play()
        TweenService:Create(title_stroke, hover_info, { Transparency = stroke_transparency }):Play()
    end

    connections[#connections + 1] = title.MouseEnter:Connect(function()
        title_tween(theme.colors.accent_soft, 0.62, title_hover)
    end)
    connections[#connections + 1] = title.MouseLeave:Connect(function()
        title_tween(theme.colors.text, 1, title_rest)
    end)

    local divider = Instance.new("Frame")
    divider.Name = "Divider"
    divider.Size = UDim2.new(1, 0, 0, 1)
    divider.Position = UDim2.new(0, 0, 1, -1)
    divider.BackgroundColor3 = theme.colors.line
    divider.BackgroundTransparency = 0.35
    divider.BorderSizePixel = 0
    divider.ZIndex = 3
    divider.Parent = header

    local body = Instance.new("Frame")
    body.Name = "Body"
    body.Size = UDim2.new(1, 0, 1, -header_height)
    body.Position = UDim2.fromOffset(0, header_height)
    body.BackgroundTransparency = 1
    body.BorderSizePixel = 0
    body.ZIndex = 3
    body.Parent = frame

    local content = Instance.new("Frame")
    content.Name = "Content"
    content.Size = UDim2.new(1, -theme.size.padding * 2, 1, -theme.size.padding * 2)
    content.Position = UDim2.fromOffset(theme.size.padding, theme.size.padding)
    content.BackgroundTransparency = 1
    content.Parent = body

    -- arrastar pelo header
    local dragging = false
    local drag_origin = Vector2.zero
    local frame_origin = Vector2.zero

    local function is_pointer(input)
        return input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch
    end

    connections[#connections + 1] = header.InputBegan:Connect(function(input)
        if not is_pointer(input) then
            return
        end
        dragging = true
        drag_origin = Vector2.new(input.Position.X, input.Position.Y)
        frame_origin = frame.AbsolutePosition
    end)

    connections[#connections + 1] = UserInputService.InputChanged:Connect(function(input)
        if not dragging then
            return
        end
        if input.UserInputType ~= Enum.UserInputType.MouseMovement
            and input.UserInputType ~= Enum.UserInputType.Touch then
            return
        end

        local delta = Vector2.new(input.Position.X, input.Position.Y) - drag_origin
        local x = frame_origin.X + delta.X
        local y = frame_origin.Y + delta.Y

        local camera = workspace.CurrentCamera
        if camera then
            local view = camera.ViewportSize
            x = math.clamp(x, -(frame.AbsoluteSize.X - DRAG_MARGIN), view.X - DRAG_MARGIN)
            y = math.clamp(y, 0, view.Y - header_height)
        end

        frame.Position = UDim2.fromOffset(x, y)
    end)

    connections[#connections + 1] = UserInputService.InputEnded:Connect(function(input)
        if dragging and is_pointer(input) then
            dragging = false
        end
    end)

    local self = setmetatable({
        gui = gui,
        frame = frame,
        header = header,
        title = title,
        body = body,
        content = content,
        background = background,
        config = config,
        _connections = connections,
    }, Window)

    return self
end

function Window:set_title(text)
    self.title.Text = tostring(text)
end

function Window:show()
    self.gui.Enabled = true
end

function Window:hide()
    self.gui.Enabled = false
end

function Window:destroy()
    for _, conn in ipairs(self._connections) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(self._connections)
    pcall(function() self.background:destroy() end)
    pcall(function() self.gui:Destroy() end)
end

return Window
