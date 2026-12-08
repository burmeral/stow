-- ~/.config/nvim/lua/plugins/oil.lua

return {
    {
        "stevearc/oil.nvim",
        dependencies = {
            "nvim-mini/mini.icons",
        },
        opts = {
            default_file_explorer = true,
            columns = {
                "icon",
            },
            keymaps = {
                ["g?"] = "actions.show_help",
                ["<CR>"] = "actions.select",
                ["h"] = "actions.parent",
                ["l"] = "actions.select",
                ["q"] = "actions.close",
                ["g."] = "actions.toggle_hidden",
            },
        },
    },
}
