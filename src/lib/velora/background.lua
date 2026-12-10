
-- VELORA UI — background interativo minimalista
-- grade fixa de bolinhas (levemente visivel em repouso) + luz radial difusa
-- que segue o mouse. cobre apenas o corpo da janela (nao o header).
--
-- performance:
--   * a grade e criada uma vez; em repouso nada e processado
--   * com o mouse, so as bolinhas dentro do raio sao atualizadas
--   * o loop do RenderStepped so existe enquanto algo esta animando
--
-- animacoes: onda de entrada (play_intro) e fade geral (tween_master).

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local EPS_POS = 0.05
local EPS_OPACITY = 0.003
local INTRO_SPREAD = 0.55 -- tempo para a onda chegar nas bolinhas mais distantes
local INTRO_POP = 0.45 -- duracao do "pop" de cada bolinha

local function smoothstep(t)
    if t <= 0 then
        return 0
    end
    if t >= 1 then
        return 1
    end
    return t * t * (3 - 2 * t)
end

local function ease_out_back(x)
    local c1 = 1.70158
    local c3 = c1 + 1
    local u = x - 1
    return 1 + c3 * u * u * u + c1 * u * u
end

local function make_circle(parent, z, color)
    local f = Instance.new("Frame")
    f.AnchorPoint = Vector2.new(0.5, 0.5)
    f.BackgroundColor3 = color
    f.BackgroundTransparency = 1
    f.BorderSizePixel = 0
    f.Active = false
    f.ZIndex = z
    f.Visible = false

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0.5, 0)
    corner.Parent = f

    f.Parent = parent
    return f
end

local Background = {}
Background.__index = Background

-- parent: frame da janela | top: altura do header (background comeca abaixo dele)
-- width/height: tamanho da janela (fixo)
function Background.new(parent, cfg, corner_radius, top, width, height)
    top = top or 0

    local layer = Instance.new("Frame")
    layer.Name = "Background"
    layer.Position = UDim2.fromOffset(0, top)
    layer.Size = UDim2.new(1, 0, 1, -top)
    layer.BackgroundTransparency = 1
    layer.BorderSizePixel = 0
    layer.ClipsDescendants = true
    layer.Active = false
    layer.ZIndex = 1
    layer.Parent = parent

    if corner_radius and corner_radius > 0 then
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, corner_radius)
        corner.Parent = layer
    end

    local self = setmetatable({
        cfg = cfg,
        layer = layer,
        gui = parent:FindFirstAncestorOfClass("ScreenGui"),
        w = width or 640,
        h = (height or 380) - top,
        px = 0,
        py = 0,
        tx = 0,
        ty = 0,
        opacity = 0,
        inside = false,
        master = 1, -- multiplicador global de opacidade (fade)
        frozen = false, -- congela o hover (durante animacoes da janela)
        glow = {},
        dots = {},
        xs = {},
        ys = {},
        nd = {}, -- distancia normalizada ao centro (onda de entrada)
        alpha = {}, -- opacidade "logica" de cada bolinha
        rev = {}, -- revelacao da bolinha na entrada (0..1)
        stamp = {},
        prev = {},
        cur = {},
        prev_n = 0,
        frame_id = 0,
        cols = 0,
        rows = 0,
        conn = nil,
        input_conn = nil,
        master_conn = nil,
        intro_conn = nil,
    }, Background)

    -- luz radial: circulos concentricos com alfa calculado para que o
    -- acumulado siga uma curva smoothstep (sem borda visivel)
    local n = cfg.glow_layers
    local radius = cfg.radius
    local prev = 0
    for k = 1, n do
        local r_out = radius * (n - k + 1) / n
        local r_in = radius * (n - k) / n
        local mid = (r_out + r_in) * 0.5
        local cumulative = cfg.glow_peak * (1 - smoothstep(mid / radius))
        local alpha = 1 - (1 - cumulative) / (1 - prev)
        prev = cumulative
        self.glow[k] = {
            frame = make_circle(layer, 1, cfg.glow_color),
            diameter = r_out * 2,
            alpha = math.max(alpha, 0),
        }
    end

    for _, g in ipairs(self.glow) do
        g.frame.Size = UDim2.fromScale(g.diameter / self.w, g.diameter / self.h)
    end

    self:_build_grid()

    self.input_conn = UserInputService.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement then
            self:_on_move()
        end
    end)

    return self
end

function Background:_paint(idx)
    self.dots[idx].BackgroundTransparency = 1 - self.alpha[idx] * self.master * self.rev[idx]
end

-- bolinhas em repouso: pequenas e discretas
function Background:_reset_dot(idx)
    local dot = self.dots[idx]
    dot.Size = self.amb_size
    dot.BackgroundColor3 = self.cfg.dot_dim
    self.alpha[idx] = self.cfg.ambient_opacity
    self:_paint(idx)
end

function Background:_build_grid()
    local cfg = self.cfg
    local w, h = self.w, self.h

    for _, d in ipairs(self.dots) do
        d:Destroy()
    end
    table.clear(self.dots)
    table.clear(self.xs)
    table.clear(self.ys)
    table.clear(self.nd)
    table.clear(self.alpha)
    table.clear(self.rev)
    table.clear(self.stamp)
    self.prev_n = 0

    local spacing = cfg.spacing
    local max_dots = cfg.max_dots or 190
    local cols, rows, origin
    repeat
        origin = spacing * 0.5
        cols = math.max(0, math.floor((w - origin) / spacing) + 1)
        rows = math.max(0, math.floor((h - origin) / spacing) + 1)
        if cols * rows > max_dots then
            spacing += 2
        end
    until cols * rows <= max_dots
    self.cols, self.rows = cols, rows
    self.amb_size = UDim2.fromScale(cfg.min_size / w, cfg.min_size / h)

    local cx, cy = w * 0.5, h * 0.5
    local max_dist = math.sqrt(cx * cx + cy * cy)

    for row = 0, rows - 1 do
        local y = origin + row * spacing
        for col = 0, cols - 1 do
            local x = origin + col * spacing
            local idx = row * cols + col + 1
            local dot = make_circle(self.layer, 2, cfg.dot_dim)
            dot.Size = self.amb_size
            dot.Position = UDim2.fromScale(x / w, y / h)
            dot.Visible = true
            self.dots[idx] = dot
            self.xs[idx] = x
            self.ys[idx] = y
            self.nd[idx] = math.sqrt((x - cx) ^ 2 + (y - cy) ^ 2) / max_dist
            self.alpha[idx] = cfg.ambient_opacity
            self.rev[idx] = 1
            self:_paint(idx)
        end
    end
end

-- ---------------------------------------------------------------------------
-- fade global e onda de entrada
-- ---------------------------------------------------------------------------
function Background:set_master(value)
    self.master = value
    for idx = 1, #self.dots do
        self:_paint(idx)
    end
    if self.opacity > 0 then
        for _, g in ipairs(self.glow) do
            g.frame.BackgroundTransparency = 1 - g.alpha * self.opacity * value
        end
    end
end

function Background:tween_master(to, duration, style, direction)
    if self.master_conn then
        self.master_conn:Disconnect()
        self.master_conn = nil
    end

    local from = self.master
    local t0 = os.clock()
    style = style or Enum.EasingStyle.Quad
    direction = direction or Enum.EasingDirection.Out

    self.master_conn = RunService.RenderStepped:Connect(function()
        local a = math.clamp((os.clock() - t0) / duration, 0, 1)
        local e = TweenService:GetValue(a, style, direction)
        self:set_master(from + (to - from) * e)
        if a >= 1 and self.master_conn then
            self.master_conn:Disconnect()
            self.master_conn = nil
        end
    end)
end

-- onda que parte do centro: cada bolinha "pipoca" (com leve overshoot) e assenta
function Background:play_intro(delay)
    if self.intro_conn then
        self.intro_conn:Disconnect()
        self.intro_conn = nil
    end

    self.frozen = true
    self:_stop_hover()

    if self.master_conn then
        self.master_conn:Disconnect()
        self.master_conn = nil
    end
    self.master = 1

    local dots, rev, nd, alpha = self.dots, self.rev, self.nd, self.alpha
    local count = #dots
    for idx = 1, count do
        rev[idx] = 0
        dots[idx].BackgroundTransparency = 1
    end

    local min_s = self.cfg.min_size
    local w, h = self.w, self.h
    local start = os.clock() + (delay or 0)

    self.intro_conn = RunService.RenderStepped:Connect(function()
        local t = os.clock() - start
        if t < 0 then
            return
        end

        local finished = true
        for idx = 1, count do
            if rev[idx] < 1 then
                local r = math.clamp((t - nd[idx] * INTRO_SPREAD) / INTRO_POP, 0, 1)
                if r > 0 then
                    local dot = dots[idx]
                    local dia = min_s * (0.35 + 0.65 * ease_out_back(r))
                    dot.Size = UDim2.fromScale(dia / w, dia / h)
                    rev[idx] = smoothstep(r)
                    dot.BackgroundTransparency = 1 - alpha[idx] * rev[idx]
                    if r >= 1 then
                        rev[idx] = 1
                        dot.Size = self.amb_size
                    end
                end
                if r < 1 then
                    finished = false
                end
            end
        end

        if finished then
            self.intro_conn:Disconnect()
            self.intro_conn = nil
            self.frozen = false
            self:_on_move()
        end
    end)
end

-- congela/libera o hover (a janela usa durante abrir/fechar)
function Background:freeze(flag)
    self.frozen = flag
    if flag then
        if self.intro_conn then
            self.intro_conn:Disconnect()
            self.intro_conn = nil
        end
        self:_stop_hover()
    else
        self:_on_move()
    end
end

function Background:_stop_hover()
    self.inside = false
    self.opacity = 0
    self:_hide_all()
    self:_sleep()
end

-- ---------------------------------------------------------------------------
-- hover
-- ---------------------------------------------------------------------------

-- le a posicao real do mouse; divide pela escala atual (UIScale do pai)
function Background:_sample()
    local inside = false
    if not self.gui or self.gui.Enabled then
        local size = self.layer.AbsoluteSize
        if size.X > 0 and size.Y > 0 then
            local mouse = UserInputService:GetMouseLocation()
            local origin = self.layer.AbsolutePosition
            local rx = (mouse.X - origin.X) / (size.X / self.w)
            local ry = (mouse.Y - origin.Y) / (size.Y / self.h)
            if rx >= 0 and ry >= 0 and rx <= self.w and ry <= self.h then
                inside = true
                if not self.inside and self.opacity <= EPS_OPACITY then
                    self.px, self.py = rx, ry -- comeca exatamente no cursor
                end
                self.tx, self.ty = rx, ry
            end
        end
    end
    self.inside = inside
end

function Background:_on_move()
    if self.frozen then
        return
    end
    self:_sample()
    if self.inside or self.opacity > EPS_OPACITY then
        self:_wake()
    end
end

function Background:_wake()
    if not self.conn then
        self.conn = RunService.RenderStepped:Connect(function(dt)
            self:_step(dt)
        end)
    end
end

function Background:_sleep()
    if self.conn then
        self.conn:Disconnect()
        self.conn = nil
    end
end

function Background:_hide_all()
    for _, g in ipairs(self.glow) do
        g.frame.Visible = false
    end
    for i = 1, self.prev_n do
        self:_reset_dot(self.prev[i])
    end
    self.prev_n = 0
end

function Background:_step(dt)
    if self.frozen then
        self:_stop_hover()
        return
    end

    local cfg = self.cfg
    self:_sample()

    local frames = dt * 60
    local k_pos = 1 - (1 - cfg.pos_lerp) ^ frames
    local k_op = 1 - (1 - cfg.opacity_lerp) ^ frames

    self.px += (self.tx - self.px) * k_pos
    self.py += (self.ty - self.py) * k_pos

    local target = self.inside and 1 or 0
    self.opacity += (target - self.opacity) * k_op

    if not self.inside and self.opacity <= EPS_OPACITY then
        self.opacity = 0
        self:_hide_all()
        self:_sleep()
        return
    end

    local settled = self.inside
        and math.abs(self.tx - self.px) < EPS_POS
        and math.abs(self.ty - self.py) < EPS_POS
        and math.abs(1 - self.opacity) < EPS_OPACITY

    if settled then
        self.px, self.py, self.opacity = self.tx, self.ty, 1
    end

    self:_render()

    if settled then
        self:_sleep() -- mouse parado e efeito estavel: zero processamento
    end
end

function Background:_render()
    local w, h = self.w, self.h
    local cfg = self.cfg
    local px, py, op = self.px, self.py, self.opacity
    local master = self.master
    local center = UDim2.fromScale(px / w, py / h)

    for _, g in ipairs(self.glow) do
        local f = g.frame
        f.Position = center
        f.BackgroundTransparency = 1 - g.alpha * op * master
        f.Visible = true
    end

    local spacing, radius = cfg.spacing, cfg.radius
    local r2 = radius * radius
    local origin = spacing * 0.5
    local amb_op = cfg.ambient_opacity
    local max_op = cfg.max_opacity
    local min_s, max_s = cfg.min_size, cfg.max_size
    local dim, bright = cfg.dot_dim, cfg.dot_bright
    local cols, rows = self.cols, self.rows
    local dots, xs, ys, stamp, alpha = self.dots, self.xs, self.ys, self.stamp, self.alpha

    local c0 = math.max(0, math.ceil((px - radius - origin) / spacing))
    local c1 = math.min(cols - 1, math.floor((px + radius - origin) / spacing))
    local r0 = math.max(0, math.ceil((py - radius - origin) / spacing))
    local r1 = math.min(rows - 1, math.floor((py + radius - origin) / spacing))

    self.frame_id += 1
    local fid = self.frame_id
    local cur = self.cur
    local n = 0

    for row = r0, r1 do
        local base = row * cols + 1
        for col = c0, c1 do
            local idx = base + col
            local dx = xs[idx] - px
            local dy = ys[idx] - py
            local d2 = dx * dx + dy * dy
            if d2 < r2 then
                local s = smoothstep(1 - math.sqrt(d2) / radius) * op
                local dot = dots[idx]
                local dia = min_s + (max_s - min_s) * s
                local a = amb_op + (max_op - amb_op) * s
                alpha[idx] = a
                dot.Size = UDim2.fromScale(dia / w, dia / h)
                dot.BackgroundColor3 = dim:Lerp(bright, s)
                dot.BackgroundTransparency = 1 - a * master
                stamp[idx] = fid
                n += 1
                cur[n] = idx
            end
        end
    end

    -- quem saiu do raio volta ao estado de repouso
    local prev = self.prev
    for i = 1, self.prev_n do
        local idx = prev[i]
        if stamp[idx] ~= fid then
            self:_reset_dot(idx)
        end
    end

    self.prev, self.cur = cur, prev
    self.prev_n = n
end

function Background:destroy()
    self:_sleep()
    for _, name in ipairs({ "input_conn", "master_conn", "intro_conn" }) do
        if self[name] then
            self[name]:Disconnect()
            self[name] = nil
        end
    end
    pcall(function() self.layer:Destroy() end)
end

return Background
