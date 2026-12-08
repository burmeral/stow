local colors = {
    bg = "#E2ECF3",
    fg = "#170F04",
    red = "#888C23",
    green = "#625A19",
    yellow = "#153049",
    blue = "#443915",
    magenta = "#533515",
    cyan = "#3A2B12",
}

vim.api.nvim_set_hl(0, "Normal", {
    fg = colors.fg,
    bg = "none",
})

vim.api.nvim_set_hl(0, "Comment", {
    fg = colors.cyan,
    italic = true,
})

vim.api.nvim_set_hl(0, "String", {
    fg = colors.green,
})

vim.api.nvim_set_hl(0, "Function", {
    fg = colors.blue,
})

vim.api.nvim_set_hl(0, "Keyword", {
    fg = colors.magenta,
})
