local colors = {
    bg = "#000000",
    fg = "#FFFFFF",
    red = "#9E5641",
    green = "#6C7E55",
    yellow = "#CAAF2B",
    blue = "#4C8EA1",
    magenta = "#956D9D",
    cyan = "#7C9AA6",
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
