--[[
    template de handler de jogo (nao e carregado automaticamente).
    copie para src/games/<slug>.lua e registre em games.lua.

    ctx = getgenv().VELORA contem:
        ctx.game.place_id / game_id / job_id / place_name / universe_name / executor
        ctx.loader_version / entry_name / matched_by
]]

local genv = (getgenv and getgenv()) or _G
local ctx = genv.VELORA or {}

local Game = {
    name = "template",
    place_id = ctx.game and ctx.game.place_id or 0,
}

local function log(...)
    print("[VELORA:" .. Game.name .. "]", ...)
end

-- utilitarios do jogo ficam aqui
local function on_character_added(character)
    local humanoid = character:WaitForChild("Humanoid", 5)
    if not humanoid then return end
    log("personagem pronto, health:", humanoid.Health)
end

local player = game:GetService("Players").LocalPlayer
if player.Character then
    task.spawn(on_character_added, player.Character)
end
player.CharacterAdded:Connect(on_character_added)

log(string.format("handler carregado | place %d | loader v%s", Game.place_id, tostring(ctx.loader_version)))
