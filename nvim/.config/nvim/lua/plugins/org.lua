-- ~/.config/nvim/lua/plugins/org.lua

return {
  {
    "xheisenbugx/org.nvim",
    main = "org",
    lazy = false,

    opts = {
      org_directory = "~/Org",
      agenda_files = {
        "~/Org/**/*.org",
      },
      -- default_notes_file = "~/Org/Templates/refile.org",
    },
  },
}   
