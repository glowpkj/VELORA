-- mapa de handlers do VELORA.
-- resolucao: places[PlaceId] -> entry com universe_id == GameId -> universes[GameId] -> default.
return {
    -- handler universal: cai aqui quando o place nao tem entrada dedicada
    default = {
        name = "Universal",
        scripts = { "src/main.lua" },
    },

    places = {
        -- exemplo de handler por place:
        -- [606849621] = {
        --     name = "Jailbreak",
        --     scripts = { "src/games/jailbreak.lua" },
        -- },
    },

    universes = {
        -- fallback por universo inteiro (todas as places do jogo):
        -- [1234567890] = {
        --     name = "MeuJogo",
        --     scripts = { "src/games/meujogo.lua" },
        -- },
    },
}
