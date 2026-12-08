-- ~/.config/nvim/lua/plugins/fzf.lua

return {
    {
        "ibhagwan/fzf-lua",
        dependencies = {
            "nvim-mini/mini.icons",
        },
        cmd = "FzfLua",
        opts = {
            "default",
            winopts = {
                height = 0.85,
                width = 0.85,
                preview = {
                    layout = "flex",
                    horizontal = "right:50%",
                    vertical = "down:50%",
                },
            },
        },
        keys = {
            { "<leader>fa", "<cmd>FzfLua files<cr>", desc = "Find files" },
            { "<leader>fg", "<cmd>FzfLua live_grep<cr>", desc = "Live grep" },
            { "<leader>fr", "<cmd>FzfLua oldfiles<cr>", desc = "Recent files" },
        },
    },
}
