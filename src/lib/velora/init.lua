-- VELORA UI — entrada da biblioteca
-- uso: local V = getgenv().VELORA.require("src/lib/velora/init.lua")
--       local win = V.open({ title = "Meu jogo" })
--
-- ao carregar, se nada estiver aberto, a janela padrao ja sobe ativa.

local genv = (getgenv and getgenv()) or _G
local req = genv.VELORA.require

local theme = req("src/lib/velora/theme.lua")
local util = req("src/lib/velora/util.lua")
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
    version = "0.2.1",
    theme = theme,
    util = util,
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

local function close_current()
    local current = registry.current
    if current then
        pcall(function() current:destroy() end)
        registry.current = nil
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

if not registry.current then
    V.open({})
end

return V
