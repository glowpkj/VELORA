
-- VELORA UI — componente: toggle (linha com switch estilo iOS)
-- uso: local toggle = V.components.toggle(parent, { text = "ESP", default = true, on_change = fn })
-- animacoes: knob com mola (quica leve), estica ao pressionar, cor do pill suave,
-- hover/press na linha e entrada em cascata.

local genv = (getgenv and getgenv()) or _G
local req = genv.VELORA.require
local theme = req("src/lib/velora/theme.lua")
local util = req("src/lib/velora/util.lua")
local anim = req("src/lib/velora/anim.lua")

local Toggle = {}
Toggle.__index = Toggle

local PILL_W, PILL_H = 32, 16
local KNOB_H = 12
local KNOB_REST, KNOB_PRESS = 12, 17
local EDGE = 2

local function round(instance)
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0.5, 0)
    corner.Parent = instance
end

function Toggle.new(parent, config)
    config = config or {}
    local value = config.default ~= false

    local row = Instance.new("TextButton")
    row.Name = config.name or "Toggle"
    row.Size = UDim2.new(1, 0, 0, 30)
    row.BackgroundColor3 = theme.colors.row
    row.BorderSizePixel = 0
    row.AutoButtonColor = false
    row.Text = ""
    row.Parent = parent
    util.corner(row, 6)

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -56, 1, 0)
    label.Position = UDim2.fromOffset(theme.size.padding, 0)
    label.BackgroundTransparency = 1
    label.Font = theme.font.title
    label.Text = config.text or "Toggle"
    label.TextSize = 12
    label.TextColor3 = theme.colors.text
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = row

    local pill = Instance.new("Frame")
    pill.Size = UDim2.fromOffset(PILL_W, PILL_H)
    pill.Position = UDim2.new(1, -42, 0.5, -PILL_H / 2)
    pill.BackgroundColor3 = theme.colors.off
    pill.BorderSizePixel = 0
    pill.Parent = row
    round(pill)

    local knob = Instance.new("Frame")
    knob.AnchorPoint = Vector2.new(0, 0.5)
    knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    knob.BorderSizePixel = 0
    knob.Parent = pill
    round(knob)

    local progress = value and 1 or 0
    local knob_w = KNOB_REST

    local function render()
        local left = EDGE + progress * (PILL_W - EDGE * 2 - knob_w)
        knob.Size = UDim2.new(knob_w / PILL_W, 0, KNOB_H / PILL_H, 0)
        knob.Position = UDim2.new(left / PILL_W, 0, 0.5, 0)
        pill.BackgroundColor3 = theme.colors.off:Lerp(theme.colors.accent, math.clamp(progress, 0, 1))
    end

    -- mola do deslize (quica de leve) e mola do "esticar" ao pressionar
    local move = anim.spring(progress, 18, 0.58, function(v)
        progress = v
        render()
    end)
    local stretch = anim.spring(knob_w, 24, 0.8, function(v)
        knob_w = v
        render()
    end)
    render()

    local function set(new_value)
        value = not not new_value
        move:to(value and 1 or 0)
        if config.on_change then
            config.on_change(value)
        end
    end

    anim.interactive(row, theme.colors.row, theme.colors.row_hover, theme.colors.row_press)

    local function is_pointer(input)
        return input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch
    end

    row.InputBegan:Connect(function(input)
        if is_pointer(input) then
            stretch:to(KNOB_PRESS)
        end
    end)
    row.InputEnded:Connect(function(input)
        if is_pointer(input) then
            stretch:to(KNOB_REST)
        end
    end)
    row.MouseLeave:Connect(function()
        stretch:to(KNOB_REST)
    end)

    row.MouseButton1Click:Connect(function()
        set(not value)
    end)

    local self = setmetatable({
        row = row,
        label = label,
        pill = pill,
        knob = knob,
        get = function() return value end,
        set = set,
        destroy = function()
            move:destroy()
            stretch:destroy()
            row:Destroy()
        end,
    }, Toggle)

    anim.enter_row(row)

    return self
end

return Toggle
