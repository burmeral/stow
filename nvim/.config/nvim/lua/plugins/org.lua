-- ~/.config/nvim/lua/plugins/org.lua

return {
  {
    "xheisenbugx/org.nvim",
    main = "org",
    lazy = false,

    opts = {
      org_directory = "~/Org",

      agenda_files = { "~/Org/**/*.org", },

      default_notes_file = "~/Org/refile.org",

      todo_keywords = { "TODO(t) NEXT(n) | DONE(d!) CANCELLED(c@)" },

      ui = {
         bullets = { "○", "◉", "▪", "⁃" },      
         checkboxes = { " ", "▪", "✓" },       
         hide_emphasis_markers = false,
         indent_mode = true,                  
      },

      extensions = {
          present = true,
          roam = { directory = "~/Org/roam", },
          journal = { directory = "~/Org/journal", },
      },

    },
  },
}   
