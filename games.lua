-- mapa de handlers do VELORA.
-- resolucao: places[PlaceId] -> entry com universe_id == GameId -> universes[GameId] -> default.
return {
    -- handler universal: cai aqui quando o place nao tem entrada dedicada
    default = {
        name = "Universal",
        scripts = { "src/main.lua" },
    },

    places = {
        [114234929420007] = {
            name = "BloxStrike",
            scripts = { "src/games/bloxstrike.lua" },
        },
    },

    universes = {
        -- fallback por universo inteiro (todas as places do jogo):
        -- [1234567890] = {
        --     name = "MeuJogo",
        --     scripts = { "src/games/meujogo.lua" },
        -- },
    },
}
