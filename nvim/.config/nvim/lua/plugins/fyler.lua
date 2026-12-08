-- ~/.config/nvim/lua/plugins/fyler.lua

return {
    {
        "FylerOrg/fyler.nvim",
        opts = {
            mappings = {
                n = {
                    ["h"] = {
                        action = "visit",
                        args = { parent = true },
                    },
                    ["l"] = {
                        action = "select",
                    },
                },
            },
        },
    },
}
