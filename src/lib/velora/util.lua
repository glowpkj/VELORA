-- VELORA UI — utilitarios de construcao (Instances)

local Players = game:GetService("Players")

local util = {}

function util.gui_parent()
    local ok, hui = pcall(function() return gethui() end)
    if ok and typeof(hui) == "Instance" then
        return hui
    end
    return Players.LocalPlayer:WaitForChild("PlayerGui")
end

function util.corner(instance, radius)
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, radius or 0)
    corner.Parent = instance
    return corner
end

function util.stroke(instance, color, transparency, thickness)
    local stroke = Instance.new("UIStroke")
    stroke.Color = color
    stroke.Transparency = transparency or 0.5
    stroke.Thickness = thickness or 1
    stroke.Parent = instance
    return stroke
end

function util.centered(width, height)
    return UDim2.new(0.5, -width / 2, 0.5, -height / 2)
end

function util.list(parent, padding)
    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, padding or 6)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Parent = parent
    return layout
end

return util
