-- mapa de handlers do VELORA.
-- resolucao: places[PlaceId] -> entrada com universe_id == GameId -> universes[GameId].
-- sem entrada: o loader executa o universal (src/games/universal.lua).
return {
    places = {
        [114234929420007] = {
            name = "BloxStrike",
            scripts = { "src/games/bloxstrike.lua" },
        },
        [114689356953798] = {
            name = "Normal duelo",
            scripts = { "src/games/duelo.lua" },
        },
        [13772394625] = {
            name = "Blade Ball",
            scripts = { "src/games/bladeball.lua" },
        },
        [16456370330] = {
            name = "Blade Ball",
            scripts = { "src/games/bladeball.lua" },
        },
    },

    universes = {
        -- fallback por universo inteiro (todas as places do jogo):
        -- [1234567890] = {
        --     name = "MeuJogo",
        --     scripts = { "src/games/meujogo.lua" },
        -- },
        [4777817887] = {
            name = "Blade Ball",
            scripts = { "src/games/bladeball.lua" },
        },
    },
}
