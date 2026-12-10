
-- VELORA UI — componente: keybind (linha que mostra e captura tecla/botao)
-- uso: local bind = V.components.keybind(parent, { text = "Mira", default = Enum.KeyCode.LeftAlt, on_change = fn })
-- animacoes: hover/press na linha, valor pulsando enquanto escuta, "pop" ao
-- trocar a tecla e entrada em cascata.

local genv = (getgenv and getgenv()) or _G
local req = genv.VELORA.require
local theme = req("src/lib/velora/theme.lua")
local util = req("src/lib/velora/util.lua")
local anim = req("src/lib/velora/anim.lua")

local TweenService = game:GetService("TweenService")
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
    if not kind then
        return false
    end
    -- aceita MB1..MB5 (botoes laterais quando o executor entrega o input)
    return kind.Name:match("^MouseButton%d$") ~= nil
end

function Keybind.new(parent, config)
    config = config or {}
    local value = config.default or Enum.KeyCode.LeftAlt
    local listening = false
    local listener = nil
    local pulse = nil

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

    -- ancorado no centro-direita para o "pop" crescer sem deslocar
    local value_label = Instance.new("TextLabel")
    value_label.Name = "Value"
    value_label.AnchorPoint = Vector2.new(1, 0.5)
    value_label.Size = UDim2.fromOffset(80, 20)
    value_label.Position = UDim2.new(1, -theme.size.padding, 0.5, 0)
    value_label.BackgroundTransparency = 1
    value_label.Font = theme.font.title
    value_label.Text = enum_label(value)
    value_label.TextSize = 11
    value_label.TextColor3 = theme.colors.accent
    value_label.TextXAlignment = Enum.TextXAlignment.Right
    value_label.Parent = row

    local value_scale = Instance.new("UIScale")
    value_scale.Parent = value_label

    local pop = anim.spring(1, 22, 0.6, function(v)
        value_scale.Scale = v
    end)

    local function kick(from)
        pop:snap(from)
        pop:to(1)
    end

    local function stop_pulse()
        if pulse then
            pulse:Cancel()
            pulse = nil
        end
        TweenService:Create(value_label, anim.info.hover, { TextTransparency = 0 }):Play()
    end

    local function stop_listen()
        listening = false
        stop_pulse()
        TweenService:Create(value_label, anim.info.hover, { TextColor3 = theme.colors.accent }):Play()
        if listener then
            listener:Disconnect()
            listener = nil
        end
    end

    local function apply(new_value)
        value = new_value
        value_label.Text = enum_label(value)
        kick(1.3)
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
        kick(1.15)
        TweenService:Create(value_label, anim.info.hover, { TextColor3 = theme.colors.text }):Play()

        -- pulsa enquanto espera uma tecla
        pulse = TweenService:Create(
            value_label,
            TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
            { TextTransparency = 0.6 }
        )
        pulse:Play()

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

    anim.interactive(row, theme.colors.row, theme.colors.row_hover, theme.colors.row_press)

    local self = setmetatable({
        row = row,
        label = label,
        value_label = value_label,
        get = function() return value end,
        set = apply,
        destroy = function()
            stop_listen()
            pop:destroy()
            row:Destroy()
        end,
    }, Keybind)

    row.MouseButton1Click:Connect(start_listen)

    anim.enter_row(row)

    return self
end

return Keybind
