-- VELORA UI — tema padrao da biblioteca
-- cores, fontes e medidas. trocar aqui reflete em toda a interface.

return {
    colors = {
        panel = Color3.fromRGB(20, 20, 27),
        header = Color3.fromRGB(26, 26, 35),
        body = Color3.fromRGB(16, 16, 21),
        row = Color3.fromRGB(28, 28, 38),
        accent = Color3.fromRGB(124, 92, 255),
        off = Color3.fromRGB(52, 52, 64),
        text = Color3.fromRGB(235, 235, 242),
        line = Color3.fromRGB(38, 38, 50),
    },

    font = {
        title = Enum.Font.GothamBold,
    },

    size = {
        window_width = 640,
        window_height = 380,
        header_height = 44,
        corner_radius = 0,
        padding = 16,
    },

    transparency = {
        background = 0.04,
        stroke = 0.6,
    },
}
