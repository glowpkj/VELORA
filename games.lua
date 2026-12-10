-- mapa de handlers do VELORA.
-- resolucao: places[PlaceId] -> entrada com universe_id == GameId -> universes[GameId].
-- sem entrada: o loader executa o universal (src/games/universal.lua).
return {
    places = {
        [114234929420007] = {
            name = "BloxStrike",
            scripts = { "src/games/bloxstrike.lua" },
        },
        [123974602339071] = {
            name = "[UP] Apenas uma base.",
            scripts = { "src/tests/frontend_test.lua" },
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
