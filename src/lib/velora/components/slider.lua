
-- VELORA UI — componente: slider (barra de valor arrastavel)
-- uso: local slider = V.components.slider(parent, { text = "FOV", min = 30, max = 400, step = 5, default = 150, on_change = fn })
-- animacoes: preenchimento e knob deslizam com mola, knob cresce ao arrastar,
-- valor "pulsa", hover na linha e entrada em cascata.

local genv = (getgenv and getgenv()) or _G
local req = genv.VELORA.require
local theme = req("src/lib/velora/theme.lua")
local util = req("src/lib/velora/util.lua")
local anim = req("src/lib/velora/anim.lua")

local UserInputService = game:GetService("UserInputService")

local Slider = {}
Slider.__index = Slider

local KNOB_DRAG_SCALE = 1.45
local VALUE_POP = 1.14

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

    -- ancorado no centro-direita para o "pop" crescer sem deslocar
    local value_label = Instance.new("TextLabel")
    value_label.Name = "Value"
    value_label.AnchorPoint = Vector2.new(1, 0.5)
    value_label.Size = UDim2.fromOffset(80, 24)
    value_label.Position = UDim2.new(1, -theme.size.padding, 0, 14)
    value_label.BackgroundTransparency = 1
    value_label.Font = theme.font.title
    value_label.Text = ""
    value_label.TextSize = 11
    value_label.TextColor3 = theme.colors.accent
    value_label.TextXAlignment = Enum.TextXAlignment.Right
    value_label.Parent = row

    local value_scale = Instance.new("UIScale")
    value_scale.Parent = value_label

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

    local knob_scale = Instance.new("UIScale")
    knob_scale.Parent = knob

    -- molas: posicao exibida (segue o valor sem quicar), knob e valor
    local shown = 0
    local function render_position(f)
        shown = f
        fill.Size = UDim2.new(math.clamp(f, 0, 1), 0, 1, 0)
        knob.Position = UDim2.new(f, 0, 0.5, 0)
    end
    local follow = anim.spring(0, 26, 1, render_position)
    local knob_spring = anim.spring(1, 22, 0.7, function(v) knob_scale.Scale = v end)
    local value_spring = anim.spring(1, 22, 0.65, function(v) value_scale.Scale = v end)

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

    local function fraction_of(v)
        return (v - min_value) / math.max(max_value - min_value, 0.0001)
    end

    local function apply_visuals()
        follow:to(fraction_of(value))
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

    local function begin_drag()
        dragging = true
        knob_spring:to(KNOB_DRAG_SCALE)
        value_spring:to(VALUE_POP)
    end

    local function end_drag()
        if dragging then
            dragging = false
            knob_spring:to(1)
            value_spring:to(1)
        end
    end

    anim.interactive(row, theme.colors.row, theme.colors.row_hover, nil)

    local input_connections = {}

    input_connections[#input_connections + 1] = track.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
            begin_drag()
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
            end_drag()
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
            follow:destroy()
            knob_spring:destroy()
            value_spring:destroy()
            row:Destroy()
        end,
    }, Slider)

    value = snap(value)
    follow:snap(fraction_of(value)) -- posiciona sem animar na criacao
    value_label.Text = format(value)

    anim.enter_row(row)

    return self
end

return Slider
