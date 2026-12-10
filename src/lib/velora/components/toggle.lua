-- VELORA UI — componente: toggle (linha com switch)
-- uso: local toggle = V.components.toggle(parent, { text = "ESP", default = true, on_change = fn })

local genv = (getgenv and getgenv()) or _G
local req = genv.VELORA.require
local theme = req("src/lib/velora/theme.lua")
local util = req("src/lib/velora/util.lua")

local TweenService = game:GetService("TweenService")

local Toggle = {}
Toggle.__index = Toggle

local function apply_visuals(pill, knob, value)
    pill.BackgroundColor3 = value and theme.colors.accent or theme.colors.off
    local goal = value
        and UDim2.new(1, -14, 0.5, -6)
        or UDim2.new(0, 2, 0.5, -6)
    TweenService:Create(knob, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
        Position = goal,
    }):Play()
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
    pill.Size = UDim2.fromOffset(32, 16)
    pill.Position = UDim2.new(1, -42, 0.5, -8)
    pill.BackgroundColor3 = theme.colors.off
    pill.BorderSizePixel = 0
    pill.Parent = row
    util.corner(pill, 8)

    local knob = Instance.new("Frame")
    knob.Size = UDim2.fromOffset(12, 12)
    knob.Position = value
        and UDim2.new(1, -14, 0.5, -6)
        or UDim2.new(0, 2, 0.5, -6)
    knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    knob.BorderSizePixel = 0
    knob.Parent = pill
    util.corner(knob, 6)

    apply_visuals(pill, knob, value)

    local function set(new_value)
        value = not not new_value
        apply_visuals(pill, knob, value)
        if config.on_change then
            config.on_change(value)
        end
    end

    local self = setmetatable({
        row = row,
        label = label,
        pill = pill,
        knob = knob,
        get = function() return value end,
        set = set,
        destroy = function()
            row:Destroy()
        end,
    }, Toggle)

    row.MouseButton1Click:Connect(function()
        set(not value)
    end)

    return self
end

return Toggle
