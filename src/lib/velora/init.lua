
-- VELORA UI — entrada da biblioteca
-- uso: local V = getgenv().VELORA.require("src/lib/velora/init.lua")
--       local win = V.open({ title = "Meu jogo" })
--
-- ao carregar, se nada estiver aberto, a janela padrao ja sobe ativa
-- (com animacao de abertura).

local genv = (getgenv and getgenv()) or _G
local req = genv.VELORA.require

local UserInputService = game:GetService("UserInputService")

local theme = req("src/lib/velora/theme.lua")
local util = req("src/lib/velora/util.lua")
local anim = req("src/lib/velora/anim.lua")
local window = req("src/lib/velora/window.lua")
local toggle = req("src/lib/velora/components/toggle.lua")
local keybind = req("src/lib/velora/components/keybind.lua")
local slider = req("src/lib/velora/components/slider.lua")

local registry = genv.__VELORA_UI
if type(registry) ~= "table" then
    registry = {}
    genv.__VELORA_UI = registry
end

local V = {
    version = "0.4.0",
    theme = theme,
    util = util,
    anim = anim,
    window = window,
    components = {
        toggle = function(parent, config)
            return toggle.new(parent, config)
        end,
        keybind = function(parent, config)
            return keybind.new(parent, config)
        end,
        slider = function(parent, config)
            return slider.new(parent, config)
        end,
    },
}

-- fecha a janela atual com animacao (e destroi ao terminar)
local function close_current()
    local current = registry.current
    if current then
        registry.current = nil
        pcall(function() current:close() end)
    end
end

function V.open(config)
    close_current()
    config = config or {}
    local win = window.new({
        title = config.title,
        width = config.width,
        height = config.height,
        corner_radius = config.corner_radius,
        position = config.position,
    })
    registry.current = win
    win:show()
    return win
end

function V.get()
    return registry.current
end

function V.close()
    close_current()
end

V.destroy = V.close

-- tecla de abrir/fechar a interface (padrao: RightShift)
registry.toggle_key = registry.toggle_key or Enum.KeyCode.RightShift

function V.toggle()
    local current = registry.current
    if not current then
        return
    end
    if current.state == "closed" or current.state == "closing" then
        current:show()
    else
        current:hide()
    end
end

function V.set_toggle_key(key)
    registry.toggle_key = key
end

if registry.input_conn then
    pcall(function() registry.input_conn:Disconnect() end)
end
registry.input_conn = UserInputService.InputBegan:Connect(function(input)
    if input.KeyCode ~= registry.toggle_key then
        return
    end
    local ok, focused = pcall(function()
        return UserInputService:GetFocusedTextBox()
    end)
    if ok and focused then
        return
    end
    V.toggle()
end)

if not registry.current then
    V.open({})
end

return V
