-- VELORA UI — componente: slider (barra de valor arrastavel)
-- uso: local slider = V.components.slider(parent, { text = "FOV", min = 30, max = 400, step = 5, default = 150, on_change = fn })

local genv = (getgenv and getgenv()) or _G
local req = genv.VELORA.require
local theme = req("src/lib/velora/theme.lua")
local util = req("src/lib/velora/util.lua")

local UserInputService = game:GetService("UserInputService")

local Slider = {}
Slider.__index = Slider

function Slider.new(parent, config)
    config = config or {}
    local min_value = config.min or 0
    local max_value = config.max or 100
    local step = config.step or 1
    local value = config.default or min_value
    local dragging = false

    local row = Instance.new("Frame")
    row.Name = config.name or "Slider"
    row.Size = UDim2.new(1, 0, 0, 44)
    row.BackgroundColor3 = theme.colors.row
    row.BorderSizePixel = 0
    row.Parent = parent
    util.corner(row, 6)

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -100, 0, 24)
    label.Position = UDim2.fromOffset(theme.size.padding, 2)
    label.BackgroundTransparency = 1
    label.Font = theme.font.title
    label.Text = config.text or "Slider"
    label.TextSize = 12
    label.TextColor3 = theme.colors.text
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = row

    local value_label = Instance.new("TextLabel")
    value_label.Name = "Value"
    value_label.AnchorPoint = Vector2.new(1, 0)
    value_label.Size = UDim2.fromOffset(80, 24)
    value_label.Position = UDim2.new(1, -theme.size.padding, 0, 2)
    value_label.BackgroundTransparency = 1
    value_label.Font = theme.font.title
    value_label.Text = ""
    value_label.TextSize = 11
    value_label.TextColor3 = theme.colors.accent
    value_label.TextXAlignment = Enum.TextXAlignment.Right
    value_label.Parent = row

    local track = Instance.new("TextButton")
    track.Name = "Track"
    track.Size = UDim2.new(1, -theme.size.padding * 2, 0, 6)
    track.Position = UDim2.new(0, theme.size.padding, 0, 30)
    track.BackgroundColor3 = theme.colors.off
    track.BorderSizePixel = 0
    track.AutoButtonColor = false
    track.Text = ""
    track.Parent = row
    util.corner(track, 3)

    local fill = Instance.new("Frame")
    fill.Name = "Fill"
    fill.Size = UDim2.new(0, 0, 1, 0)
    fill.BackgroundColor3 = theme.colors.accent
    fill.BorderSizePixel = 0
    fill.Parent = track
    util.corner(fill, 3)

    local knob = Instance.new("Frame")
    knob.Name = "Knob"
    knob.AnchorPoint = Vector2.new(0.5, 0.5)
    knob.Size = UDim2.fromOffset(12, 12)
    knob.Position = UDim2.new(0, 0, 0.5, 0)
    knob.BackgroundColor3 = theme.colors.text
    knob.BorderSizePixel = 0
    knob.Parent = track
    util.corner(knob, 6)

    local function format(number)
        if step >= 1 then
            return tostring(math.floor(number + 0.5))
        end
        return string.format("%.2f", number)
    end

    local function snap(raw)
        local clamped = math.clamp(raw, min_value, max_value)
        local snapped = math.floor((clamped - min_value) / step + 0.5) * step + min_value
        return math.clamp(snapped, min_value, max_value)
    end

    local function apply_visuals()
        local fraction = (value - min_value) / math.max(max_value - min_value, 0.0001)
        fill.Size = UDim2.new(fraction, 0, 1, 0)
        knob.Position = UDim2.new(fraction, 0, 0.5, 0)
        value_label.Text = format(value)
    end

    local function set(new_value, silent)
        value = snap(new_value)
        apply_visuals()
        if not silent and config.on_change then
            config.on_change(value)
        end
    end

    local function set_from_input(input)
        local x = input.Position.X
        local fraction = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
        set(min_value + (max_value - min_value) * fraction)
    end

    local input_connections = {}

    input_connections[#input_connections + 1] = track.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            set_from_input(input)
        end
    end)

    input_connections[#input_connections + 1] = UserInputService.InputChanged:Connect(function(input)
        if not dragging then
            return
        end
        if input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch then
            set_from_input(input)
        end
    end)

    input_connections[#input_connections + 1] = UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)

    local self = setmetatable({
        row = row,
        label = label,
        value_label = value_label,
        track = track,
        get = function() return value end,
        set = function(new_value) set(new_value, true) end,
        destroy = function()
            for _, connection in ipairs(input_connections) do
                connection:Disconnect()
            end
            row:Destroy()
        end,
    }, Slider)

    value = snap(value)
    apply_visuals()

    return self
end

return Slider
