-- VELORA UI — componente: keybind (linha que mostra e captura tecla/botao)
-- uso: local bind = V.components.keybind(parent, { text = "Mira", default = Enum.UserInputType.MouseButton5, on_change = fn })

local genv = (getgenv and getgenv()) or _G
local req = genv.VELORA.require
local theme = req("src/lib/velora/theme.lua")
local util = req("src/lib/velora/util.lua")

local UserInputService = game:GetService("UserInputService")

local Keybind = {}
Keybind.__index = Keybind

local function enum_label(item)
    if not item then
        return "?"
    end
    if item.EnumType == Enum.KeyCode then
        return item.Name
    end
    if item.EnumType == Enum.UserInputType then
        local number = item.Name:match("^MouseButton(%d)$")
        if number then
            return "MB" .. number
        end
        return item.Name
    end
    return tostring(item)
end

local function is_bindable(input)
    if input.KeyCode and input.KeyCode ~= Enum.KeyCode.Unknown then
        return true
    end
    local kind = input.UserInputType
    return kind == Enum.UserInputType.MouseButton1
        or kind == Enum.UserInputType.MouseButton2
        or kind == Enum.UserInputType.MouseButton3
        or kind == Enum.UserInputType.MouseButton4
        or kind == Enum.UserInputType.MouseButton5
end

function Keybind.new(parent, config)
    config = config or {}
    local value = config.default or Enum.UserInputType.MouseButton5
    local listening = false
    local listener = nil

    local row = Instance.new("TextButton")
    row.Name = config.name or "Keybind"
    row.Size = UDim2.new(1, 0, 0, 30)
    row.BackgroundColor3 = theme.colors.row
    row.BorderSizePixel = 0
    row.AutoButtonColor = false
    row.Text = ""
    row.Parent = parent
    util.corner(row, 6)

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -100, 1, 0)
    label.Position = UDim2.fromOffset(theme.size.padding, 0)
    label.BackgroundTransparency = 1
    label.Font = theme.font.title
    label.Text = config.text or "Keybind"
    label.TextSize = 12
    label.TextColor3 = theme.colors.text
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Parent = row

    local value_label = Instance.new("TextLabel")
    value_label.Name = "Value"
    value_label.AnchorPoint = Vector2.new(1, 0)
    value_label.Size = UDim2.fromOffset(80, 20)
    value_label.Position = UDim2.new(1, -theme.size.padding, 0.5, -10)
    value_label.BackgroundTransparency = 1
    value_label.Font = theme.font.title
    value_label.Text = enum_label(value)
    value_label.TextSize = 11
    value_label.TextColor3 = theme.colors.accent
    value_label.TextXAlignment = Enum.TextXAlignment.Right
    value_label.Parent = row

    local function stop_listen()
        listening = false
        value_label.TextColor3 = theme.colors.accent
        if listener then
            listener:Disconnect()
            listener = nil
        end
    end

    local function apply(new_value)
        value = new_value
        value_label.Text = enum_label(value)
        if config.on_change then
            config.on_change(value)
        end
    end

    local function start_listen()
        if listening then
            stop_listen()
            return
        end

        listening = true
        value_label.Text = "..."
        value_label.TextColor3 = theme.colors.text

        listener = UserInputService.InputBegan:Connect(function(input, game_processed)
            if not listening then
                return
            end
            if input.KeyCode == Enum.KeyCode.Escape then
                value_label.Text = enum_label(value)
                stop_listen()
                return
            end
            if not is_bindable(input) then
                return
            end
            -- teclado processado (chat) e ignorado; botao de mouse sempre vale
            if game_processed and input.UserInputType == Enum.UserInputType.Keyboard then
                return
            end

            local picked
            if input.KeyCode and input.KeyCode ~= Enum.KeyCode.Unknown then
                picked = input.KeyCode
            else
                picked = input.UserInputType
            end

            stop_listen()
            apply(picked)
        end)
    end

    local self = setmetatable({
        row = row,
        label = label,
        value_label = value_label,
        get = function() return value end,
        set = apply,
        destroy = function()
            stop_listen()
            row:Destroy()
        end,
    }, Keybind)

    row.MouseButton1Click:Connect(start_listen)

    return self
end

return Keybind
