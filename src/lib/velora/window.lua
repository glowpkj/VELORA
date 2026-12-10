
-- VELORA UI — janela retangular horizontal
-- casca do frontend: header arrastavel + corpo com background interativo.
-- animacoes estilo iOS: abertura com mola, fechamento suave, "lift" ao arrastar.

local genv = (getgenv and getgenv()) or _G
local req = genv.VELORA.require
local theme = req("src/lib/velora/theme.lua")
local util = req("src/lib/velora/util.lua")
local anim = req("src/lib/velora/anim.lua")
local Background = req("src/lib/velora/background.lua")

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Window = {}
Window.__index = Window

local DRAG_MARGIN = 80
local TITLE_ZOOM = 1.14
local OPEN_FROM = 0.86 -- escala inicial da abertura
local CLOSE_TO = 0.93 -- escala final do fechamento
local LIFT = 1.015 -- "levantar" a janela ao arrastar

function Window.new(config)
    config = config or {}

    local width = config.width or theme.size.window_width
    local height = config.height or theme.size.window_height
    local header_height = theme.size.header_height
    local padding = theme.size.padding
    local radius = config.corner_radius
    if radius == nil then
        radius = theme.size.corner_radius
    end

    local connections = {}

    local gui = Instance.new("ScreenGui")
    gui.Name = "VELORA_UI"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 900
    gui.Parent = util.gui_parent()

    -- ancorada no centro: a escala cresce a partir do meio da janela
    -- CanvasGroup raiz: abrir/fechar anima so o GroupTransparency da janela.
    -- assim nenhum componente tem a transparencia individual mexida (sem bug de
    -- elemento que "nao volta" depois de fechar e abrir).
    local frame = Instance.new("CanvasGroup")
    frame.Name = "Window"
    frame.AnchorPoint = Vector2.new(0.5, 0.5)
    frame.Size = UDim2.fromOffset(width, height)
    if config.position then
        frame.Position = config.position + UDim2.fromOffset(width / 2, height / 2)
    else
        frame.Position = UDim2.fromScale(0.5, 0.5)
    end
    frame.BackgroundColor3 = theme.background.color
    frame.BackgroundTransparency = 0
    frame.BorderSizePixel = 0
    frame.GroupTransparency = 1
    frame.Parent = gui

    local win_scale = Instance.new("UIScale")
    win_scale.Scale = 1
    win_scale.Parent = frame

    util.corner(frame, radius)
    util.stroke(frame, theme.colors.line, theme.transparency.stroke, 1)

    local header = Instance.new("Frame")
    header.Name = "Header"
    header.Size = UDim2.new(1, 0, 0, header_height)
    header.BackgroundTransparency = 1
    header.BorderSizePixel = 0
    header.Active = true
    header.ZIndex = 3
    header.Parent = frame

    -- titulo: ancorado a esquerda/centro vertical para o zoom crescer sem deslocar
    local title_rest = UDim2.new(0, padding, 0.5, 0)
    local title = Instance.new("TextLabel")
    title.Name = "Title"
    title.AnchorPoint = Vector2.new(0, 0.5)
    title.AutomaticSize = Enum.AutomaticSize.X
    title.Size = UDim2.new(0, 0, 1, 0)
    title.Position = title_rest
    title.BackgroundTransparency = 1
    title.Font = theme.font.title
    title.Text = config.title or "VELORA"
    title.TextSize = 15
    title.TextColor3 = theme.colors.text
    title.TextXAlignment = Enum.TextXAlignment.Left
    title.ZIndex = 4
    title.Parent = header

    local title_scale = Instance.new("UIScale")
    title_scale.Scale = 1
    title_scale.Parent = title

    -- hover do titulo: apenas zoom (mola suave)
    local title_spring = anim.spring(1, 20, 0.7, function(v)
        title_scale.Scale = v
    end)
    connections[#connections + 1] = title.MouseEnter:Connect(function()
        title_spring:to(TITLE_ZOOM)
    end)
    connections[#connections + 1] = title.MouseLeave:Connect(function()
        title_spring:to(1)
    end)

    local divider = Instance.new("Frame")
    divider.Name = "Divider"
    divider.Size = UDim2.new(1, 0, 0, 1)
    divider.Position = UDim2.new(0, 0, 1, -1)
    divider.BackgroundColor3 = theme.colors.line
    divider.BackgroundTransparency = 0.35
    divider.BorderSizePixel = 0
    divider.ZIndex = 3
    divider.Parent = header

    local body = Instance.new("Frame")
    body.Name = "Body"
    body.Size = UDim2.new(1, 0, 1, -header_height)
    body.Position = UDim2.fromOffset(0, header_height)
    body.BackgroundTransparency = 1
    body.BorderSizePixel = 0
    body.ZIndex = 3
    body.Parent = frame

    -- abas: frame proprio a esquerda do corpo
    local tab_width = theme.size.tab_width or 132
    local gap = 10

    local tab_panel = Instance.new("Frame")
    tab_panel.Name = "TabPanel"
    tab_panel.Size = UDim2.new(0, tab_width, 1, -padding * 2)
    tab_panel.Position = UDim2.fromOffset(padding, padding)
    tab_panel.BackgroundColor3 = theme.colors.header
    tab_panel.BackgroundTransparency = 0.5
    tab_panel.BorderSizePixel = 0
    tab_panel.ZIndex = 3
    tab_panel.Parent = body
    util.corner(tab_panel, radius)
    util.stroke(tab_panel, theme.colors.line, 0.7, 1)

    local tab_bar = Instance.new("Frame")
    tab_bar.Name = "Tabs"
    tab_bar.Size = UDim2.fromScale(1, 1)
    tab_bar.BackgroundTransparency = 1
    tab_bar.BorderSizePixel = 0
    tab_bar.ZIndex = 3
    tab_bar.Parent = tab_panel
    util.list(tab_bar, 4)

    local tab_pad = Instance.new("UIPadding")
    tab_pad.PaddingTop = UDim.new(0, 8)
    tab_pad.PaddingBottom = UDim.new(0, 8)
    tab_pad.PaddingLeft = UDim.new(0, 8)
    tab_pad.PaddingRight = UDim.new(0, 8)
    tab_pad.Parent = tab_bar

    -- frame de conteudo: bolinhas/hover vivem aqui, paginas por cima
    local content_panel = Instance.new("Frame")
    content_panel.Name = "ContentPanel"
    content_panel.Size = UDim2.new(1, -(padding * 2 + tab_width + gap), 1, -padding * 2)
    content_panel.Position = UDim2.fromOffset(padding + tab_width + gap, padding)
    content_panel.BackgroundColor3 = theme.background.color
    content_panel.BackgroundTransparency = 0
    content_panel.BorderSizePixel = 0
    content_panel.ClipsDescendants = true
    content_panel.ZIndex = 1
    content_panel.Parent = body
    util.corner(content_panel, radius)
    util.stroke(content_panel, theme.colors.line, 0.7, 1)

    local background = Background.new(
        content_panel,
        theme.background,
        radius,
        0,
        width - (padding * 2 + tab_width + gap),
        height - header_height - padding * 2
    )

    local content = Instance.new("Frame")
    content.Name = "Content"
    content.Position = UDim2.fromOffset(12, 12)
    content.Size = UDim2.new(1, -24, 1, -24)
    content.BackgroundTransparency = 1
    content.BorderSizePixel = 0
    content.ZIndex = 3
    content.Parent = content_panel

    local self = setmetatable({
        gui = gui,
        frame = frame,
        header = header,
        title = title,
        body = body,
        tab_panel = tab_panel,
        tab_bar = tab_bar,
        content_panel = content_panel,
        content = content,
        background = background,
        config = config,
        state = "closed", -- closed | opening | open | closing
        _token = 0,
        _destroy_after = false,
        _title_rest = title_rest,
        _connections = connections,
        _tabs = {},
        _selected_index = nil,
    }, Window)

    -- mola da escala da janela (abrir, fechar e lift do arraste)
    self._scale_spring = anim.spring(1, 14, 0.74, function(v)
        win_scale.Scale = v
    end)
    self._title_spring = title_spring

    -- arrastar pelo header: posicao lida do mouse a cada frame (sem tremer)
    local drag_conn = nil
    local drag_origin = Vector2.zero
    local base_tl = Vector2.zero
    local start_pos = frame.Position

    local function stop_drag()
        if drag_conn then
            drag_conn:Disconnect()
            drag_conn = nil
            if self.state == "open" then
                self._scale_spring:to(1) -- solta a janela
            end
        end
    end

    local function start_drag(input)
        local kind = input.UserInputType
        if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
            return
        end
        if self.state ~= "open" then
            return
        end

        stop_drag()
        drag_origin = UserInputService:GetMouseLocation()
        base_tl = frame.AbsolutePosition
        start_pos = frame.Position
        self._scale_spring:to(LIFT)

        drag_conn = RunService.RenderStepped:Connect(function()
            -- seguranca: soltou o botao fora e o evento se perdeu
            if kind == Enum.UserInputType.MouseButton1
                and not UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
                stop_drag()
                return
            end

            local delta = UserInputService:GetMouseLocation() - drag_origin
            local x = base_tl.X + delta.X
            local y = base_tl.Y + delta.Y

            local camera = workspace.CurrentCamera
            if camera then
                local view = camera.ViewportSize
                x = math.clamp(x, DRAG_MARGIN - width, view.X - DRAG_MARGIN)
                y = math.clamp(y, 0, view.Y - header_height)
            end

            local dx = math.floor(x - base_tl.X + 0.5)
            local dy = math.floor(y - base_tl.Y + 0.5)
            frame.Position = UDim2.new(
                start_pos.X.Scale, start_pos.X.Offset + dx,
                start_pos.Y.Scale, start_pos.Y.Offset + dy
            )
        end)
    end

    connections[#connections + 1] = header.InputBegan:Connect(start_drag)
    connections[#connections + 1] = title.InputBegan:Connect(start_drag)
    connections[#connections + 1] = UserInputService.InputEnded:Connect(function(input)
        local kind = input.UserInputType
        if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
            stop_drag()
        end
    end)
    connections[#connections + 1] = { Disconnect = stop_drag }

    self:show() -- animacao de abertura

    return self
end

function Window:set_title(text)
    self.title.Text = tostring(text)
end

-- cria uma aba e retorna a pagina dela (use como parent dos componentes)
-- a primeira aba criada ja sobe selecionada
function Window:tab(name)
    name = tostring(name or ("Aba " .. (#self._tabs + 1)))
    local index = #self._tabs + 1

    local button = Instance.new("TextButton")
    button.Name = name
    button.Size = UDim2.new(1, 0, 0, theme.size.tab_height or 30)
    button.BackgroundColor3 = theme.colors.row
    button.BackgroundTransparency = 1
    button.BorderSizePixel = 0
    button.AutoButtonColor = false
    button.Font = theme.font.title
    button.Text = name
    button.TextSize = 12
    button.TextColor3 = theme.colors.text_dim or theme.colors.off
    button.TextXAlignment = Enum.TextXAlignment.Left
    button.ZIndex = 3
    button.Parent = self.tab_bar
    util.corner(button, 6)

    local button_pad = Instance.new("UIPadding")
    button_pad.PaddingLeft = UDim.new(0, 10)
    button_pad.Parent = button

    local page = Instance.new("CanvasGroup")
    page.Name = "Page_" .. name
    page.Size = UDim2.fromScale(1, 1)
    page.BackgroundTransparency = 1
    page.BorderSizePixel = 0
    page.GroupTransparency = 0
    page.ZIndex = 3
    page.Visible = false
    page.Parent = self.content
    util.list(page, 6)

    local tab = { name = name, button = button, page = page }

    tab.paint = function(active)
        TweenService:Create(button, anim.info.hover, {
            BackgroundTransparency = active and 0 or 1,
            TextColor3 = active and theme.colors.text or (theme.colors.text_dim or theme.colors.off),
        }):Play()
    end

    button.MouseEnter:Connect(function()
        if self._selected_index == index then
            return
        end
        TweenService:Create(button, anim.info.hover, {
            BackgroundTransparency = 0.55,
            BackgroundColor3 = theme.colors.row_hover,
        }):Play()
    end)

    button.MouseLeave:Connect(function()
        if self._selected_index == index then
            return
        end
        TweenService:Create(button, anim.info.hover, { BackgroundTransparency = 1 }):Play()
    end)

    button.MouseButton1Click:Connect(function()
        self:select_tab(index)
    end)

    self._tabs[index] = tab
    if not self._selected_index then
        self:select_tab(index, true)
    end

    return page
end

function Window:_tab_index(target)
    if type(target) == "number" then
        if self._tabs[target] then
            return target
        end
        return nil
    end

    for i, tab in ipairs(self._tabs) do
        if tab == target or tab.page == target or tab.button == target or tab.name == target then
            return i
        end
    end

    return nil
end

-- troca de aba: pagina antiga some, nova aparece com fade curto
function Window:select_tab(target, instant)
    local index = self:_tab_index(target)
    if not index or self._selected_index == index then
        return
    end

    self._selected_index = index

    for i, tab in ipairs(self._tabs) do
        local active = i == index
        tab.page.Visible = active
        tab.paint(active)

        if active then
            if instant then
                tab.page.GroupTransparency = 0
            else
                tab.page.GroupTransparency = 1
                TweenService:Create(
                    tab.page,
                    TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
                    { GroupTransparency = 0 }
                ):Play()
            end
        end
    end

    return self._tabs[index].page
end

-- abertura: fade da janela inteira via CanvasGroup + mola de escala + titulo + onda
function Window:show()
    if self.state == "open" or self.state == "opening" then
        return
    end

    self._token += 1
    local token = self._token
    self.state = "opening"
    self.gui.Enabled = true

    -- fade unico no grupo: componentes nunca ficam com transparencia presa
    self.frame.GroupTransparency = 1
    TweenService:Create(
        self.frame,
        TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
        { GroupTransparency = 0 }
    ):Play()

    self.title.Position = UDim2.new(0, self._title_rest.X.Offset - 14, 0.5, 0)
    task.delay(0.1, function()
        if token == self._token then
            TweenService:Create(self.title, TweenInfo.new(0.55, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
                Position = self._title_rest,
            }):Play()
        end
    end)

    self._scale_spring:snap(OPEN_FROM)
    self._scale_spring:to(1)
    self.background:play_intro(0.12)

    task.delay(0.6, function()
        if token == self._token and self.state == "opening" then
            self.state = "open"
        end
    end)
end

-- fechamento: fade da janela inteira + mola para dentro
function Window:hide(callback)
    if self.state == "closed" or self.state == "closing" then
        return
    end

    self._token += 1
    local token = self._token
    self.state = "closing"

    self.background:freeze(true)
    self.background:tween_master(0, 0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

    TweenService:Create(
        self.frame,
        TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
        { GroupTransparency = 1 }
    ):Play()

    self._scale_spring:to(CLOSE_TO)

    task.delay(0.24, function()
        if token ~= self._token then
            return
        end
        self.state = "closed"
        self.frame.GroupTransparency = 1
        self.gui.Enabled = false
        if self._destroy_after then
            self:destroy()
            return
        end
        if callback then
            callback()
        end
    end)
end

-- fecha com animacao e destroi
function Window:close()
    self._destroy_after = true
    if self.state == "closed" then
        self:destroy()
    else
        self:hide()
    end
end

function Window:destroy()
    self._token += 1
    for _, conn in ipairs(self._connections) do
        pcall(function() conn:Disconnect() end)
    end
    table.clear(self._connections)
    pcall(function() self._scale_spring:destroy() end)
    pcall(function() self._title_spring:destroy() end)
    pcall(function() self.background:destroy() end)
    pcall(function() self.gui:Destroy() end)
end

return Window
