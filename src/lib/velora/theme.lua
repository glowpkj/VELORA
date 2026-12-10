
-- VELORA UI — tema padrao da biblioteca
-- cores, fontes e medidas. trocar aqui reflete em toda a interface.

return {
    colors = {
        panel = Color3.fromRGB(3, 3, 3),
        header = Color3.fromRGB(26, 26, 35),
        body = Color3.fromRGB(16, 16, 21),
        row = Color3.fromRGB(28, 28, 38),
        row_hover = Color3.fromRGB(35, 35, 48),
        row_press = Color3.fromRGB(44, 44, 60),
        accent = Color3.fromRGB(124, 92, 255),
        accent_soft = Color3.fromRGB(178, 160, 255),
        off = Color3.fromRGB(52, 52, 64),
        text = Color3.fromRGB(235, 235, 242),
        text_dim = Color3.fromRGB(140, 140, 158),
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
        tab_width = 132,
        tab_height = 30,
    },

    transparency = {
        background = 0.04,
        stroke = 0.6,
    },

    animation = {
        hover = 0.22,
    },

    -- background interativo (grade de bolinhas + luz radial que segue o mouse)
    background = {
        color = Color3.fromRGB(3, 3, 3), -- #030303
        spacing = 38,
        radius = 126,
        min_size = 4,
        max_size = 18,
        max_opacity = 0.88,
        ambient_opacity = 0.10, -- bolinhas levemente visiveis em repouso
        pos_lerp = 0.5, -- quanto maior, mais colado no cursor (0.23 = mais suave)
        opacity_lerp = 0.13,
        glow_layers = 7,
        glow_peak = 0.13,
        glow_color = Color3.fromRGB(198, 206, 218),
        dot_dim = Color3.fromRGB(122, 130, 144),
        dot_bright = Color3.fromRGB(236, 242, 252),
        max_dots = 190, -- teto de bolinhas para proteger o fps
    },
}
