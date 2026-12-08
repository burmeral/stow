-- ~/.config/nvim/lua/plugins/mini.lua


return {
    {
        "nvim-mini/mini.nvim",
        version = false,
        config = function()
            require("mini.pick").setup()
            require("mini.extra").setup()

            require("mini.starter").setup({
                query_updaters = "abcdefghijklmnopqrstuvwxyz0123456789_-.",
                silent = true,
            })

            local starter_group = vim.api.nvim_create_augroup(
                "MiniStarterNavigation",
                { clear = true }
            )

            vim.api.nvim_create_autocmd("User", {
                group = starter_group,
                pattern = "MiniStarterOpened",
                callback = function()
                    local opts = {
                        buffer = true,
                        silent = true,
                    }

                    vim.keymap.set("n", "<C-j>", function()
                        MiniStarter.update_current_item("next")
                    end, opts)

                    vim.keymap.set("n", "<C-k>", function()
                        MiniStarter.update_current_item("previous")
                    end, opts)

                    vim.keymap.set("n", "<C-h>", function()
                        MiniStarter.set_query(nil)
                    end, opts)

                    vim.keymap.set("n", "<C-l>", function()
                        MiniStarter.eval_current_item()
                    end, opts)
                end,
            })

            require("mini.completion").setup()
            require("mini.snippets").setup()
            require("mini.icons").setup()
        end,
    },
}

