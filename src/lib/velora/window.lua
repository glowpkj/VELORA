-- VELORA UI — janela retangular horizontal
-- casca do frontend: header + corpo. sem componentes.

local genv = (getgenv and getgenv()) or _G
local req = genv.VELORA.require
local theme = req("src/lib/velora/theme.lua")
local util = req("src/lib/velora/util.lua")

local Window = {}
Window.__index = Window

function Window.new(config)
    config = config or {}

    local width = config.width or theme.size.window_width
    local height = config.height or theme.size.window_height
    local header_height = theme.size.header_height
    local radius = config.corner_radius
    if radius == nil then
        radius = theme.size.corner_radius
    end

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
    frame.BackgroundColor3 = theme.colors.panel
    frame.BackgroundTransparency = theme.transparency.background
    frame.BorderSizePixel = 0
    frame.Parent = gui

    util.corner(frame, radius)
    util.stroke(frame, theme.colors.line, theme.transparency.stroke, 1)

    local header = Instance.new("Frame")
    header.Name = "Header"
    header.Size = UDim2.new(1, 0, 0, header_height)
    header.BackgroundColor3 = theme.colors.header
    header.BorderSizePixel = 0
    header.Parent = frame

    local header_corner = util.corner(header, radius)
    header_corner.TopLeftRadius = UDim.new(0, radius)
    header_corner.TopRightRadius = UDim.new(0, radius)
    header_corner.BottomLeftRadius = UDim.new(0, 0)
    header_corner.BottomRightRadius = UDim.new(0, 0)

    local accent = Instance.new("Frame")
    accent.Name = "Accent"
    accent.Size = UDim2.new(1, 0, 0, 2)
    accent.BackgroundColor3 = theme.colors.accent
    accent.BorderSizePixel = 0
    accent.ZIndex = 2
    accent.Parent = header

    local title = Instance.new("TextLabel")
    title.Name = "Title"
    title.Size = UDim2.new(1, -theme.size.padding * 2, 1, 0)
    title.Position = UDim2.fromOffset(theme.size.padding, 0)
    title.BackgroundTransparency = 1
    title.Font = theme.font.title
    title.Text = config.title or "VELORA"
    title.TextSize = 15
    title.TextColor3 = theme.colors.text
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.Parent = header

    local divider = Instance.new("Frame")
    divider.Name = "Divider"
    divider.Size = UDim2.new(1, 0, 0, 1)
    divider.Position = UDim2.new(0, 0, 1, -1)
    divider.BackgroundColor3 = theme.colors.line
    divider.BorderSizePixel = 0
    divider.Parent = header

    local body = Instance.new("Frame")
    body.Name = "Body"
    body.Size = UDim2.new(1, 0, 1, -header_height)
    body.Position = UDim2.fromOffset(0, header_height)
    body.BackgroundColor3 = theme.colors.body
    body.BackgroundTransparency = theme.transparency.background
    body.BorderSizePixel = 0
    body.Parent = frame

    local body_corner = util.corner(body, radius)
    body_corner.TopLeftRadius = UDim.new(0, 0)
    body_corner.TopRightRadius = UDim.new(0, 0)
    body_corner.BottomLeftRadius = UDim.new(0, radius)
    body_corner.BottomRightRadius = UDim.new(0, radius)

    local content = Instance.new("Frame")
    content.Name = "Content"
    content.Size = UDim2.new(1, -theme.size.padding * 2, 1, -theme.size.padding * 2)
    content.Position = UDim2.fromOffset(theme.size.padding, theme.size.padding)
    content.BackgroundTransparency = 1
    content.Parent = body

    local self = setmetatable({
        gui = gui,
        frame = frame,
        header = header,
        title = title,
        body = body,
        content = content,
        config = config,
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
    pcall(function() self.gui:Destroy() end)
end

return Window
