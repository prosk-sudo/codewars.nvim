---@alias cw.lang
---| "python"
---| "javascript"
---| "typescript"
---| "ruby"
---| "java"
---| "cpp"
---| "c"
---| "csharp"
---| "go"
---| "rust"
---| "haskell"
---| "clojure"
---| "elixir"
---| "swift"
---| "kotlin"
---| "scala"
---| "php"
---| "shell"
---| "lua"
---| "coffeescript"
---| "sql"
---| "dart"
---| "r"
---| "nim"
---| "crystal"
---| "julia"
---| "racket"
---| "ocaml"
---| "fsharp"
---| "erlang"
---| "fortran"
---| "nasm"

---@alias cw.hook
---| "enter"
---| "kata_enter"
---| "leave"

---@alias cw.size
---| string
---| number
---| { width: string | number, height: string | number }

---@alias cw.position "top" | "right" | "bottom" | "left"

---@alias cw.direction "col" | "row"

---@class cw.StorageCtx
---@field lang string language slug
---@field slug string kata slug
---@field ext string file extension

---@alias cw.storage { home: string, cache: string, path?: fun(ctx: cw.StorageCtx): string }

---@alias cw.picker { provider?: "telescope"|"select" }

---@class cw.TemplateCtx
---@field lang string language slug
---@field ext string? file extension, nil for languages outside config.langs
---@field slug string? kata slug
---@field name string? kata title
---@field rank integer? kyu as a negative integer
---@field tags string[]?
---@field starter string code Codewars seeds for this kata ("" when none)

---@alias cw.TemplateSpec string|fun(ctx: cw.TemplateCtx): string?

---@alias cw.templates { solution: table<string, cw.TemplateSpec> }

---@class cw.UserConfig
local M = {
    ---@type string
    arg = "codewars.nvim",

    ---@type cw.lang
    lang = "python",

    ---@type string
    --- Auto-detected from Codewars cookies. Do not set manually.
    username = "",

    ---@type cw.storage
    storage = {
        home = vim.fn.stdpath("data") .. "/codewars",
        cache = vim.fn.stdpath("cache") .. "/codewars",
        --- fun(ctx): string mapping a kata to its file, relative to home.
        --- Unset: "<slug>.<ext>" flat in home.
        path = nil,
    },

    ---@type boolean
    logging = true,

    ---@type boolean
    debug = false,

    ---@type boolean
    --- Whether Neovim reads modelines (`# vim: set ...`) in a solution file.
    --- Off by default: the file starts as code written by the kata's author,
    --- and a modeline there would change your editor's options.
    modeline = false,

    cache = {
        update_interval = 60 * 60 * 24 * 30, ---@type integer 30 days: problem list is refreshed in the background after this
        check_interval = 60 * 60 * 24, ---@type integer 1 day: new and changed kata are merged into the problem list in the background after this
        completed_interval = 60 * 60 * 24, ---@type integer 1 day: completed-kata list re-fetched after this
    },

    console = {
        open_on_runcode = true, ---@type boolean
        size = { ---@type cw.size
            width = "60%",
            height = "60%",
        },
    },

    testcase = {
        open_on_enter = true, ---@type boolean
        position = "bottom", ---@type "top" | "bottom"
        size = "30%", ---@type cw.size
    },

    description = {
        position = "left", ---@type cw.position

        width = "40%", ---@type cw.size
    },

    ---@type cw.picker
    --- "telescope" for the full picker UI, "select" for vim.ui.select (the
    --- picker the user registered globally). Unset: telescope if installed.
    picker = {},

    ---@type cw.templates
    --- Starter code for solution buffers, keyed by language slug. Each value is
    --- a string or a function returning one. `{{starter}}` is replaced with the
    --- code Codewars seeds for the kata; a template without it replaces that
    --- code entirely. Example:
    ---   templates = { solution = { python = "import math\n\n{{starter}}" } }
    templates = {
        ---@type table<string, cw.TemplateSpec>
        solution = {},
    },

    ---@type table<string, cw.IndentSpec>
    --- Indentation for the code you write, keyed by language slug: a number
    --- of spaces per level, or "tabs". The starter Codewars seeds is converted
    --- to it and the solution buffer's indent options are set to match. A
    --- language left out keeps the starter as it came and your editor's own
    --- settings. Example:
    ---   indent = { python = 4, c = 4, go = "tabs" }
    indent = {},

    hooks = {
        ---@type fun()[]
        ["enter"] = {},

        ---@type fun(kata: cw.ui.Kata)[]
        ["kata_enter"] = {},

        ---@type fun()[]
        ["leave"] = {},
    },

    keys = {
        toggle = { "q" }, ---@type string|string[]
    },

    ---@type table
    --- Override default highlight colors. Example:
    --- theme = { codewars_header = { fg = "#ff0000" } }
    --- Or follow your colorscheme with `link` (see CONFIGS.md):
    --- theme = { codewars_breadcrumb = { link = "Comment" } }
    theme = {},

    ---@type table
    --- Override default icons. Example:
    --- icons = { test_passed = "✓", test_failed = "✗" }
    icons = {},
}

return M
