
-- VELORA UI — background interativo minimalista
-- grade de bolinhas levemente visivel + luz radial difusa que segue o mouse.
-- fica so abaixo do header (nunca aparece na barra de arrastar).
--
-- performance:
--  * a grade e criada uma unica vez (estatica) e so e reconstruida se a janela mudar de tamanho
--  * por frame, so as bolinhas dentro do raio do cursor sao atualizadas
--  * bolinhas que saem do raio voltam ao estado "idle" uma unica vez
--  * o loop do RenderStepped desliga quando o efeito esta estavel ou invisivel

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local EPS_POS = 0.05
local EPS_OPACITY = 0.003

local function smoothstep(t)
    if t <= 0 then
        return 0
    end
    if t >= 1 then
        return 1
    end
    return t * t * (3 - 2 * t)
end

local function make_circle(parent, z, color)
    local f = Instance.new("Frame")
    f.AnchorPoint = Vector2.new(0.5, 0.5)
    f.BackgroundColor3 = color
    f.BackgroundTransparency = 1
    f.BorderSizePixel = 0
    f.Active = false
    f.ZIndex = z

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0.5, 0)
    corner.Parent = f

    f.Parent = parent
    return f
end

local Background = {}
Background.__index = Background

function Background.new(parent, cfg, top, corner_radius)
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
        w = 0,
        h = 0,
        cols = 0,
        rows = 0,
        ox = 0,
        oy = 0,
        px = 0,
        py = 0,
        tx = 0,
        ty = 0,
        opacity = 0,
        inside = false,
        dots = {},
        stamps = {},
        touched = {},
        touched_next = {},
        stamp = 0,
        glow = {},
        conn = nil,
        input_conn = nil,
        size_conn = nil,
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
        local frame = make_circle(layer, 1, cfg.glow_color)
        frame.Visible = false
        self.glow[k] = {
            frame = frame,
            diameter = r_out * 2,
            alpha = math.max(alpha, 0),
        }
    end

    self.input_conn = UserInputService.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement then
            self:_on_move()
        end
    end)

    self.size_conn = layer:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        self:_refresh_metrics()
    end)

    self:_refresh_metrics()

    return self
end

-- estado de repouso de uma bolinha (levemente visivel)
function Background:_reset_dot(idx)
    local cfg = self.cfg
    local dot = self.dots[idx]
    local dia = cfg.min_size
    dot.Size = UDim2.fromScale(dia / self.w, dia / self.h)
    dot.BackgroundColor3 = cfg.dot_dim
    dot.BackgroundTransparency = 1 - cfg.idle_opacity
end

function Background:_build_grid()
    for _, dot in ipairs(self.dots) do
        dot:Destroy()
    end
    table.clear(self.dots)
    table.clear(self.stamps)
    table.clear(self.touched)
    table.clear(self.touched_next)

    local cfg = self.cfg
    local spacing = cfg.spacing
    local w, h = self.w, self.h

    local cols = math.floor(w / spacing)
    local rows = math.floor(h / spacing)
    self.cols, self.rows = cols, rows
    if cols < 1 or rows < 1 then
        return
    end

    -- grade centralizada na area
    self.ox = (w - (cols - 1) * spacing) * 0.5
    self.oy = (h - (rows - 1) * spacing) * 0.5

    for row = 0, rows - 1 do
        local y = self.oy + row * spacing
        for col = 0, cols - 1 do
            local x = self.ox + col * spacing
            local dot = make_circle(self.layer, 2, cfg.dot_dim)
            dot.Position = UDim2.fromScale(x / w, y / h)
            local idx = row * cols + col + 1
            self.dots[idx] = dot
            self.stamps[idx] = 0
            self:_reset_dot(idx)
        end
    end
end

function Background:_refresh_metrics()
    local size = self.layer.AbsoluteSize
    if size.X == self.w and size.Y == self.h then
        return
    end
    self.w, self.h = size.X, size.Y
    if self.w <= 0 or self.h <= 0 then
        return
    end

    for _, g in ipairs(self.glow) do
        g.frame.Size = UDim2.fromScale(g.diameter / self.w, g.diameter / self.h)
    end
    self:_build_grid()
end

-- le a posicao REAL do mouse (sem depender de eventos) relativa ao background
function Background:_sample()
    if self.w <= 0 or self.h <= 0 or (self.gui and not self.gui.Enabled) then
        self.inside = false
        return
    end

    local mouse = UserInputService:GetMouseLocation()
    local origin = self.layer.AbsolutePosition
    local rx, ry = mouse.X - origin.X, mouse.Y - origin.Y

    if rx >= 0 and ry >= 0 and rx <= self.w and ry <= self.h then
        if not self.inside and self.opacity <= EPS_OPACITY then
            self.px, self.py = rx, ry -- comeca ja embaixo do cursor, sem "voar"
        end
        self.tx, self.ty = rx, ry
        self.inside = true
    else
        self.inside = false
    end
end

function Background:_on_move()
    self:_refresh_metrics()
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

function Background:_hide_effect()
    for _, g in ipairs(self.glow) do
        g.frame.Visible = false
    end
    for _, idx in ipairs(self.touched) do
        self:_reset_dot(idx)
    end
    table.clear(self.touched)
end

function Background:_step(dt)
    local cfg = self.cfg
    local frames = dt * 60
    local k_pos = 1 - (1 - cfg.pos_lerp) ^ frames
    local k_op = 1 - (1 - cfg.opacity_lerp) ^ frames

    self:_sample()

    self.px += (self.tx - self.px) * k_pos
    self.py += (self.ty - self.py) * k_pos

    local target = self.inside and 1 or 0
    self.opacity += (target - self.opacity) * k_op

    if not self.inside and self.opacity <= EPS_OPACITY then
        self.opacity = 0
        self:_hide_effect()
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
    local cols, rows = self.cols, self.rows
    if w <= 0 or h <= 0 or cols < 1 or rows < 1 then
        return
    end

    local cfg = self.cfg
    local px, py, op = self.px, self.py, self.opacity
    local center = UDim2.fromScale(px / w, py / h)

    for _, g in ipairs(self.glow) do
        local f = g.frame
        f.Position = center
        f.BackgroundTransparency = 1 - g.alpha * op
        f.Visible = true
    end

    local spacing, radius = cfg.spacing, cfg.radius
    local r2 = radius * radius
    local ox, oy = self.ox, self.oy
    local min_s, max_s = cfg.min_size, cfg.max_size
    local idle, max_op = cfg.idle_opacity, cfg.max_opacity
    local dim, bright = cfg.dot_dim, cfg.dot_bright
    local inv_w, inv_h = 1 / w, 1 / h

    local c0 = math.max(0, math.ceil((px - radius - ox) / spacing))
    local c1 = math.min(cols - 1, math.floor((px + radius - ox) / spacing))
    local r0 = math.max(0, math.ceil((py - radius - oy) / spacing))
    local r1 = math.min(rows - 1, math.floor((py + radius - oy) / spacing))

    self.stamp += 1
    local stamp = self.stamp
    local stamps, dots = self.stamps, self.dots
    local current = self.touched_next
    table.clear(current)
    local count = 0

    for row = r0, r1 do
        local dy = oy + row * spacing - py
        local dy2 = dy * dy
        if dy2 < r2 then
            for col = c0, c1 do
                local dx = ox + col * spacing - px
                local d2 = dx * dx + dy2
                if d2 < r2 then
                    local s = smoothstep(1 - math.sqrt(d2) / radius) * op
                    local idx = row * cols + col + 1
                    local dot = dots[idx]
                    local dia = min_s + (max_s - min_s) * s
                    dot.Size = UDim2.fromScale(dia * inv_w, dia * inv_h)
                    dot.BackgroundColor3 = dim:Lerp(bright, s)
                    dot.BackgroundTransparency = 1 - (idle + (max_op - idle) * s)
                    stamps[idx] = stamp
                    count += 1
                    current[count] = idx
                end
            end
        end
    end

    -- quem saiu do raio volta ao repouso (uma unica vez)
    for _, idx in ipairs(self.touched) do
        if stamps[idx] ~= stamp then
            self:_reset_dot(idx)
        end
    end

    self.touched, self.touched_next = current, self.touched
end

function Background:destroy()
    self:_sleep()
    if self.input_conn then
        self.input_conn:Disconnect()
        self.input_conn = nil
    end
    if self.size_conn then
        self.size_conn:Disconnect()
        self.size_conn = nil
    end
    pcall(function() self.layer:Destroy() end)
end

return Background
