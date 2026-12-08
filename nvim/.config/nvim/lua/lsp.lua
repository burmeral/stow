-- ~/.config/nvim/lua/lsp.lua

-- Completion from mini
vim.lsp.config("*", {
    capabilities = MiniCompletion.get_lsp_capabilities(),
})

-- Lua
vim.lsp.config("lua_ls", {
    settings = {
        Lua = {
            runtime = {
                version = "LuaJIT",
            },
            diagnostics = {
                globals = { "vim" },
            },
            workspace = {
                checkThirdParty = false,
                library = vim.api.nvim_get_runtime_file("", true),
            },
            telemetry = {
                enable = false,
            },
        },
    },
})

-- Nix
vim.lsp.config("nixd", {})

-- Python
vim.lsp.config("basedpyright", {
    settings = {
        basedpyright = {
            analysis = {
                typeCheckingMode = "standard",
                autoImportCompletions = true,
            },
        },
    },
})

-- JavaScript / TypeScript
vim.lsp.config("ts_ls", {})

-- Bash
vim.lsp.config("bashls", {})

-- C / C++
vim.lsp.config("clangd", {})

-- Rust
vim.lsp.config("rust_analyzer", {})

-- HTML
vim.lsp.config("html", {})

-- CSS
vim.lsp.config("cssls", {})

-- JSON
vim.lsp.config("jsonls", {})

-- YAML
vim.lsp.config("yamlls", {
    settings = {
        yaml = {
            validate = true,
            schemaStore = {
                enable = true,
            },
        },
    },
})

-- Enable language servers
vim.lsp.enable({
    "lua_ls",
    "nixd",
    "basedpyright",
    "ts_ls",
    "bashls",
    "clangd",
    "rust_analyzer",
    "html",
    "cssls",
    "jsonls",
    "yamlls",
})

-- Diagnostics
vim.diagnostic.config({
    virtual_text = false,
    signs = true,
    underline = true,
    update_in_insert = false,
    severity_sort = true,
    float = {
        border = "rounded",
        source = true,
    },
})

-- LSP keymaps
vim.api.nvim_create_autocmd("LspAttach", {
    group = vim.api.nvim_create_augroup("UserLspConfig", {}),
    callback = function(args)
        local opts = { buffer = args.buf, silent = true }

        -- Navigation
        vim.keymap.set("n", "gd", vim.lsp.buf.definition, opts)
        vim.keymap.set("n", "gD", vim.lsp.buf.declaration, opts)
        vim.keymap.set("n", "gr", vim.lsp.buf.references, opts)
        vim.keymap.set("n", "gi", vim.lsp.buf.implementation, opts)
        vim.keymap.set("n", "gt", vim.lsp.buf.type_definition, opts)

        -- Information
        vim.keymap.set("n", "K", vim.lsp.buf.hover, opts)
        vim.keymap.set("n", "<C-k>", vim.lsp.buf.signature_help, opts)

        -- Actions
        vim.keymap.set("n", "<leader>ca", vim.lsp.buf.code_action, opts)
        vim.keymap.set("n", "<leader>rn", vim.lsp.buf.rename, opts)
        vim.keymap.set("n", "<leader>cf", function()
            vim.lsp.buf.format({ async = true })
        end, opts)
    end,
})

-- Diagnostic navigation
vim.keymap.set("n", "[d", vim.diagnostic.goto_prev, {
    desc = "Previous diagnostic",
})

vim.keymap.set("n", "]d", vim.diagnostic.goto_next, {
    desc = "Next diagnostic",
})

vim.keymap.set("n", "<leader>e", vim.diagnostic.open_float, {
    desc = "Show diagnostic",
})

vim.keymap.set("n", "<leader>q", vim.diagnostic.setloclist, {
    desc = "Diagnostic location list",
})
