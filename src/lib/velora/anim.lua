
-- VELORA UI — animacoes (estilo iOS)
-- molas reais (analiticas), fade em lote, hover/press e entrada escalonada.
-- tudo aqui e reaproveitado pela janela e pelos componentes.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local anim = {}

local QUINT_OUT = Enum.EasingStyle.Quint
local OUT = Enum.EasingDirection.Out

anim.info = {
    hover = TweenInfo.new(0.2, QUINT_OUT, OUT),
    press = TweenInfo.new(0.08, Enum.EasingStyle.Quad, OUT),
    enter = TweenInfo.new(0.45, QUINT_OUT, OUT),
    fade_in = TweenInfo.new(0.4, QUINT_OUT, OUT),
    fade_out = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
}

function anim.tween(instance, info, props)
    local tween = TweenService:Create(instance, info, props)
    tween:Play()
    return tween
end

-- ---------------------------------------------------------------------------
-- mola (spring) amortecida com solucao analitica: estavel e sem acumular erro.
-- frequency: rad/s (maior = mais rapida) | damping: <1 quica, ~1 sem quicar
-- uso: local s = anim.spring(0, 18, 0.6, function(v) ... end); s:to(1)
-- ---------------------------------------------------------------------------
function anim.spring(initial, frequency, damping, on_step)
    local zeta = math.min(damping, 0.98)
    local omega = frequency
    local wd = omega * math.sqrt(1 - zeta * zeta)

    local spring = { x = initial, v = 0, target = initial }
    local conn = nil
    local t0, a, b = 0, 0, 0

    local function stop()
        if conn then
            conn:Disconnect()
            conn = nil
        end
    end

    local function step()
        local t = os.clock() - t0
        local e = math.exp(-zeta * omega * t)
        local c, s = math.cos(wd * t), math.sin(wd * t)
        local inner = a * c + b * s

        spring.x = spring.target + e * inner
        spring.v = e * (-zeta * omega * inner + wd * (-a * s + b * c))

        if math.abs(spring.x - spring.target) < 1e-4 and math.abs(spring.v) < 1e-3 then
            spring.x, spring.v = spring.target, 0
            stop()
        end

        on_step(spring.x)
    end

    function spring:to(target)
        self.target = target
        a = self.x - target
        b = (self.v + zeta * omega * a) / wd
        t0 = os.clock()
        if not conn then
            conn = RunService.RenderStepped:Connect(step)
        end
    end

    function spring:snap(value)
        stop()
        self.x, self.v, self.target = value, 0, value
        on_step(value)
    end

    function spring:destroy()
        stop()
    end

    return spring
end

-- ---------------------------------------------------------------------------
-- fade em lote: guarda a transparencia original de cada elemento
-- ---------------------------------------------------------------------------
local originals = setmetatable({}, { __mode = "k" })

local function props_for(inst)
    if inst:IsA("GuiObject") then
        local list = { "BackgroundTransparency" }
        if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
            list[#list + 1] = "TextTransparency"
        end
        if inst:IsA("ImageLabel") or inst:IsA("ImageButton") then
            list[#list + 1] = "ImageTransparency"
        end
        return list
    elseif inst:IsA("UIStroke") then
        return { "Transparency" }
    end
    return nil
end

-- coleta root + descendentes (menos `skip` e tudo dentro dele)
function anim.collect(root, skip)
    local items = {}

    local function add(inst)
        if skip and (inst == skip or inst:IsDescendantOf(skip)) then
            return
        end
        local props = props_for(inst)
        if not props then
            return
        end
        local saved = originals[inst]
        if not saved then
            saved = {}
            originals[inst] = saved
        end
        for _, prop in ipairs(props) do
            if saved[prop] == nil then
                saved[prop] = inst[prop]
            end
            items[#items + 1] = { inst, prop, saved[prop] }
        end
    end

    add(root)
    for _, d in ipairs(root:GetDescendants()) do
        add(d)
    end
    return items
end

function anim.set_items(items, value)
    for _, it in ipairs(items) do
        pcall(function() it[1][it[2]] = value end)
    end
end

-- target == nil volta para a transparencia original
function anim.fade(items, info, target, delay)
    local function run()
        for _, it in ipairs(items) do
            local goal = target
            if goal == nil then
                goal = it[3]
            end
            pcall(function()
                TweenService:Create(it[1], info, { [it[2]] = goal }):Play()
            end)
        end
    end
    if delay and delay > 0 then
        task.delay(delay, run)
    else
        run()
    end
end

function anim.enter(root, delay)
    local items = anim.collect(root)
    anim.set_items(items, 1)
    anim.fade(items, anim.info.enter, nil, delay or 0)

    -- rede de seguranca: se algum tween for interrompido (fechar/abrir rapido),
    -- devolve todo mundo para a transparencia de repouso no final
    task.delay((delay or 0) + 0.55, function()
        for _, it in ipairs(items) do
            pcall(function()
                it[1][it[2]] = it[3]
            end)
        end
    end)

    return items
end

-- entrada escalonada: linhas criadas em sequencia aparecem em cascata
function anim.enter_row(row)
    local parent = row.Parent
    local index = 0
    if parent then
        local now = os.clock()
        local last = parent:GetAttribute("__velora_enter_t") or 0
        index = parent:GetAttribute("__velora_enter_i") or 0
        if now - last > 0.35 then
            index = 0
        end
        parent:SetAttribute("__velora_enter_t", now)
        parent:SetAttribute("__velora_enter_i", index + 1)
    end
    anim.enter(row, 0.16 + math.min(index, 10) * 0.045)
end

-- ---------------------------------------------------------------------------
-- hover / press suaves na cor de fundo
-- ---------------------------------------------------------------------------
function anim.interactive(obj, base, hover, press)
    local hovering, pressed = false, false

    local function refresh()
        local goal = base
        local info = anim.info.hover
        if pressed and press then
            goal = press
            info = anim.info.press
        elseif hovering then
            goal = hover
        end
        TweenService:Create(obj, info, { BackgroundColor3 = goal }):Play()
    end

    local function is_pointer(input)
        return input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch
    end

    obj.MouseEnter:Connect(function()
        hovering = true
        refresh()
    end)
    obj.MouseLeave:Connect(function()
        hovering = false
        pressed = false
        refresh()
    end)
    obj.InputBegan:Connect(function(input)
        if is_pointer(input) then
            pressed = true
            refresh()
        end
    end)
    obj.InputEnded:Connect(function(input)
        if is_pointer(input) then
            pressed = false
            refresh()
        end
    end)
end

return anim
