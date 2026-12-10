
-- VELORA UI — background interativo minimalista
-- grade de bolinhas invisivel + luz radial difusa que segue o mouse.
-- performance: so processa bolinhas dentro do raio do cursor, usa um pool
-- de Frames reaproveitados e desliga o loop quando o efeito esta parado.

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local EPS_POS = 0.05
local EPS_OPACITY = 0.003
local MIN_ALPHA = 0.004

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
    f.Visible = false

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0.5, 0)
    corner.Parent = f

    f.Parent = parent
    return f
end

local Background = {}
Background.__index = Background

function Background.new(parent, cfg, corner_radius)
    local layer = Instance.new("Frame")
    layer.Name = "Background"
    layer.Size = UDim2.fromScale(1, 1)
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
        px = 0,
        py = 0,
        tx = 0,
        ty = 0,
        opacity = 0,
        inside = false,
        dots = {},
        active = 0,
        glow = {},
        conn = nil,
        input_conn = nil,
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

    self.input_conn = UserInputService.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement then
            self:_on_move()
        end
    end)

    return self
end

function Background:_refresh_metrics()
    local size = self.layer.AbsoluteSize
    if size.X == self.w and size.Y == self.h then
        return
    end
    self.w, self.h = size.X, size.Y
    if self.w > 0 and self.h > 0 then
        for _, g in ipairs(self.glow) do
            g.frame.Size = UDim2.fromScale(g.diameter / self.w, g.diameter / self.h)
        end
    end
end

function Background:_on_move()
    if self.gui and not self.gui.Enabled then
        return
    end

    self:_refresh_metrics()
    if self.w <= 0 or self.h <= 0 then
        return
    end

    local mouse = UserInputService:GetMouseLocation()
    local origin = self.layer.AbsolutePosition
    local rx, ry = mouse.X - origin.X, mouse.Y - origin.Y
    local inside = rx >= 0 and ry >= 0 and rx <= self.w and ry <= self.h

    if inside then
        if not self.inside and self.opacity <= EPS_OPACITY then
            self.px, self.py = rx, ry -- evita o efeito "voar" de onde saiu
        end
        self.tx, self.ty = rx, ry
        self.inside = true
    elseif self.inside then
        self.inside = false
    else
        return -- fora e ja apagado: nada a fazer
    end

    self:_wake()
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
    for i = 1, self.active do
        self.dots[i].Visible = false
    end
    self.active = 0
end

function Background:_step(dt)
    local cfg = self.cfg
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
    if w <= 0 or h <= 0 then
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
    local origin = spacing * 0.5
    local min_s, max_s = cfg.min_size, cfg.max_size
    local max_op = cfg.max_opacity
    local dim, bright = cfg.dot_dim, cfg.dot_bright

    local c0 = math.max(0, math.ceil((px - radius - origin) / spacing))
    local c1 = math.min(math.floor((w - origin) / spacing), math.floor((px + radius - origin) / spacing))
    local r0 = math.max(0, math.ceil((py - radius - origin) / spacing))
    local r1 = math.min(math.floor((h - origin) / spacing), math.floor((py + radius - origin) / spacing))

    local used = 0
    local dots = self.dots

    for row = r0, r1 do
        local y = origin + row * spacing
        local dy = y - py
        local dy2 = dy * dy
        if dy2 < r2 then
            for col = c0, c1 do
                local x = origin + col * spacing
                local dx = x - px
                local d2 = dx * dx + dy2
                if d2 < r2 then
                    local s = smoothstep(1 - math.sqrt(d2) / radius)
                    local alpha = max_op * s * op
                    if alpha > MIN_ALPHA then
                        used += 1
                        local dot = dots[used]
                        if not dot then
                            dot = make_circle(self.layer, 2, dim)
                            dots[used] = dot
                        end
                        local dia = min_s + (max_s - min_s) * s
                        dot.Size = UDim2.fromScale(dia / w, dia / h)
                        dot.Position = UDim2.fromScale(x / w, y / h)
                        dot.BackgroundColor3 = dim:Lerp(bright, s)
                        dot.BackgroundTransparency = 1 - alpha
                        dot.Visible = true
                    end
                end
            end
        end
    end

    for i = used + 1, self.active do
        dots[i].Visible = false
    end
    self.active = used
end

function Background:destroy()
    self:_sleep()
    if self.input_conn then
        self.input_conn:Disconnect()
        self.input_conn = nil
    end
    pcall(function() self.layer:Destroy() end)
end

return Background
