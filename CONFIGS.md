# Configuration

All settings are optional. Pass them to `require("codewars").setup({})`.

Username and language are auto-detected from Codewars when signed in.

## Quick Start

```lua
require("codewars").setup({})
```

That's it. Everything below is optional.

## Plugin manager options (lazy.nvim)

These go in the **plugin spec**, next to `"prosk-sudo/codewars.nvim"` — not
inside `setup({})`, which silently ignores them.

```lua
{
  "prosk-sudo/codewars.nvim",
  version = "*",                    -- pin to tagged releases
  -- dir = "~/repos/codewars.nvim", -- or: run a local checkout
  ...
}
```

| Option | Description |
|---|---|
| `version = "*"` | Follow tagged releases: `:Lazy update` moves to the newest tag (e.g. `v0.3.3`) instead of the tip of `main`. Recommended — you get exactly what the [CHANGELOG](CHANGELOG.md) describes. |
| *(neither)* | Track `main`: `:Lazy update` fetches the latest commit. Newest fixes first, occasionally ahead of the docs. |
| `dir = "<path>"` | Load a local checkout instead of a clone. Whatever is on disk runs — nothing to update, ideal when developing the plugin. Overrides `version`. |

Either way the plugin only changes when you run `:Lazy update` (or edit the
local checkout); an install never goes stale *and* silently changes on its own.

## General

| Option | Type | Default | Description |
|---|---|---|---|
| `arg` | `string` | `"codewars.nvim"` | Standalone mode argument. Launch with `nvim codewars.nvim` to open the dashboard. |
| `lang` | `string` | `"python"` | Default language for training. Auto-detected from Codewars if empty. Use `:CW lang default <lang>` to persist across restarts. |
| `logging` | `boolean` | `true` | Show notification messages. |
| `debug` | `boolean` | `false` | Enable debug logging (verbose). |
| `modeline` | `boolean` | `false` | Let Neovim read modelines (`# vim: set ...`) in solution files. Off by default because a solution file starts as code written by the kata's author, and a modeline in it would change your editor options. Set to `true` if you put modelines in your own solutions. |

## Storage

Where solution files and cache data are stored.

```lua
storage = {
    home = vim.fn.stdpath("data") .. "/codewars",   -- solution files
    cache = vim.fn.stdpath("cache") .. "/codewars",  -- session cache, cookies, problem list
},
```

| Option | Default | Description |
|---|---|---|
| `storage.home` | `~/.local/share/nvim/codewars` | Directory for kata solution files. |
| `storage.cache` | `~/.cache/nvim/codewars` | Directory for cookies, session cache, problem list cache, persisted language. |
| `storage.path` | `nil` | Function deciding each solution's file. Unset: `<slug>.<ext>` flat in `storage.home`. |

### Choosing the file path

`storage.path` receives `ctx` with `lang` (language slug), `slug` (kata slug,
or the kata's id when its slug can't be a file name) and `ext` (file
extension) and returns a path relative to `storage.home`.
Missing directories are created. For example, one folder per
language in a solutions repo:

```lua
storage = {
    home = "~/code/kata-solutions",
    path = function(ctx)
        return ("%s/%s.%s"):format(ctx.lang, ctx.slug, ctx.ext)
    end,
},
```

A kata whose file is not at that path but still sits flat as
`<slug>.<ext>`, from before you set `storage.path`, keeps opening its flat
file. Otherwise a kata is found only at the path the function returns now,
so changing the function later opens fresh files rather than moving old ones.
`:CW unfinished` lists a file in a folder once the plugin has opened it, from
the slug it records in `.seeded.json`; it does not search `storage.home`'s
folders, so a file you put there by hand is not listed. Picking a listed file
opens it while the function still returns its path.
The path must stay inside `storage.home`: no leading `/` or `~`, and every
component a plain name (letters, digits, `_`, `-`, `.`; not `.` or `..`).
It must end in `<name>.<ext>`, so two languages never share a file, and
the file can't be hidden (`.py`, `.x.py`), so `:CW unfinished` lists it.
A function that errors, returns no path or one outside home is reported and
the flat default is used, so it can never stop a kata from opening.

## Templates

Starter code for solution buffers, per language. Optional — with no `templates`
table you get exactly what Codewars seeds, unchanged.

```lua
templates = {
    solution = {
        -- {{starter}} is replaced with the code Codewars seeds for the kata:
        -- the function signature it grades against.
        python = [[
from collections import Counter, defaultdict, deque
from functools import cache
import math

{{starter}}
]],
    },
},
```

| Option | Type | Default | Description |
|---|---|---|---|
| `templates.solution` | `table<string, string\|function>` | `{}` | Keyed by language slug. Each value is the template text, or a function returning it. |

### Wrapping vs replacing

A template containing `{{starter}}` **wraps** Codewars' starter code. A template
without it **replaces** the buffer entirely — you are then responsible for
writing the graded signature yourself, and the plugin warns once per language
per session so it cannot happen silently.

### Function form

Use a function when the template depends on the kata:

```lua
templates = {
    solution = {
        rust = function(ctx)
            return ("// %s\n\n%s"):format(ctx.name or ctx.slug, ctx.starter)
        end,
    },
},
```

`ctx` carries `lang`, `ext`, `slug`, `name`, `rank`, `tags`, and `starter`.
Fields other than `lang` and `starter` may be `nil` — a brand-new kumite has no
kata title or rank. Return `nil` or `""` to decline and fall back to Codewars'
starter, which makes per-kata opt-outs easy:

```lua
python = function(ctx)
    if ctx.rank and ctx.rank > -5 then
        return nil -- leave hard kata alone
    end
    return "import math\n\n{{starter}}"
end,
```

To keep templates as real source files with working highlighting and LSP, read
them from disk:

```lua
python = function(ctx)
    local lines = vim.fn.readfile(vim.fn.expand("~/.config/nvim/codewars/solution.py"))
    return (table.concat(lines, "\n"):gsub("{{starter}}", function()
        return ctx.starter
    end))
end,
```

A template that errors is reported and skipped, never fatal — a broken template
cannot stop a kata from opening.

### Turning templates off

```
:CW template          -- current state, and whether this language has one
:CW template off      -- stop applying templates, and unwrap the open kata
:CW template on       -- resume, and wrap the open kata's code
```

The switch is global and persisted, so it survives a restart. Alongside it, the
kata you have open is rewritten to match — flipping the switch and then looking
at a buffer that still has the old shape is the confusing half.

That rewrite is byte-exact or it refuses. Once you have edited the template's
own lines, nothing in the buffer reliably says which came from the template, so
rather than guess and delete your code it tells you it could not, and leaves the
buffer alone. Either rewrite is a single undo entry, so `u` puts it back.

### Where templates apply

`:CW train`, `:CW reset`, switching a kata's language, and new kumites
(`:CW kumite new`, and adding a language in the kata editor). Existing solution
files on disk are never rewritten, so adding a template does not disturb work in
progress; use `:CW reset` to pull it into a kata you already started. When you
open a kata whose file already exists and a template is configured for that
language, the plugin says so, so a skipped template never looks like a broken
one.

## Indentation

One indentation style per language, for the code you write. Optional — a
language with no entry keeps its starter exactly as Codewars sent it, and your
editor's own settings.

```lua
indent = {
    python = 4,      -- four spaces
    c = 4,
    go = "tabs",     -- real tabs
},
```

| Option | Type | Default | Description |
|---|---|---|---|
| `indent` | `table<string, integer\|"tabs">` | `{}` | Keyed by language slug. A number of spaces per level from 1 to 8, or `"tabs"`. |

Codewars' starter code is not consistently indented: the same language comes
with two spaces on one kata and four on the next. For a language listed here:

- **The starter is converted** to your style as it is seeded — on a new kata,
  on `:CW reset`, and when you switch a kata's language, with or without a
  template. Only leading whitespace changes.
- **The solution buffer's indent options are set to match** (`expandtab`,
  `shiftwidth`, `softtabstop`, `tabstop`), after any ftplugin, so this option
  wins in Codewars buffers. That covers a kata's solution, a kumite's code
  buffer and the code panes of the kata editor. Test panes keep your editor's
  settings: a kata's tests are not always written in the kata's language.

A starter is left as it came when its indentation cannot be read with
certainty: tabs and spaces mixed, a line aligned to something rather than
indented by whole levels, or a line more than one level deeper than the one
before it (a comment box set one space in, over code four deep). The buffer's
options are still set. Solution files already on disk are never rewritten;
`:CW reset` re-seeds one.

A mistake in this table is reported when `setup()` runs and names the key, for
example `indent.pyton: unknown language`.

## Picker

Which picker backend shows the kata list, kumite browser and language menus.

```lua
picker = {
    provider = nil,  -- "telescope" | "select"
},
```

| Option | Default | Description |
|---|---|---|
| `picker.provider` | `nil` | `"telescope"` for the full telescope UI, `"select"` for `vim.ui.select`, which uses the picker you registered globally (fzf-lua, snacks.picker, dressing, telescope-ui-select). Unset: telescope when it is installed, `vim.ui.select` otherwise. |

With `"select"` there are no picker-specific keys: in `:CW list` /
`:CW completed` the Sort, Language, Difficulty and Reset filters entries at the
top of the list open their menus, and in `:CW kumite` the Next page, Prev page,
Go to page and Language entries do the paging. Fork a kumite with
`:CW kumite fork` after opening it. Rows are plain text: rank colors and other
highlights are telescope-only.

## Cache

```lua
cache = {
    update_interval = 60 * 60 * 24 * 30,  -- 30 days
    check_interval = 60 * 60 * 24,        -- 1 day
    completed_interval = 60 * 60 * 24,    -- 1 day
},
```

| Option | Default | Description |
|---|---|---|
| `cache.update_interval` | `2592000` (30 days) | How long the problem list is used as-is (seconds). After that it is still shown immediately by `:CW list` / `:CW random` and rebuilt in the background — you never wait for a refresh unless nothing is cached yet. `:CW cache update` forces a rebuild any time. |
| `cache.check_interval` | `86400` (1 day) | How often the cached problem list picks up new and changed kata (seconds). In the background, the list reads Codewars' "Newest" listing until a page brings nothing new — usually one or two requests — instead of rebuilding the whole catalogue. |
| `cache.completed_interval` | `86400` (1 day) | How long the completed-kata list is trusted before it is re-fetched (in the background) so kata solved on the website show as completed. |

## Console (Result Popup)

The floating popup that shows test/attempt results.

```lua
console = {
    open_on_runcode = true,
    size = { width = "60%", height = "60%" },
},
```

| Option | Default | Description |
|---|---|---|
| `console.open_on_runcode` | `true` | Automatically open the console when running `:CW test` or `:CW attempt`. |
| `console.size.width` | `"60%"` | Console popup width. Accepts percentage string or pixel number. |
| `console.size.height` | `"60%"` | Console popup height. |

## Test Cases Split

The editable split below the code editor showing test fixtures.

```lua
testcase = {
    open_on_enter = true,
    position = "bottom",
    size = "30%",
},
```

| Option | Default | Description |
|---|---|---|
| `testcase.open_on_enter` | `true` | Show the test cases split when opening a kata. |
| `testcase.position` | `"bottom"` | Where to place the split: `"top"` or `"bottom"`. |
| `testcase.size` | `"30%"` | Height of the split. Accepts percentage string or pixel number. |

## Description Split

The markdown-rendered kata description panel.

```lua
description = {
    position = "left",
    width = "40%",
},
```

| Option | Default | Description |
|---|---|---|
| `description.position` | `"left"` | Where to place the description: `"left"`, `"right"`, `"top"`, or `"bottom"`. |
| `description.width` | `"40%"` | Width (or height if top/bottom) of the description split. |

## Keybindings

```lua
keys = {
    toggle = { "q" },
},
```

| Option | Default | Description |
|---|---|---|
| `keys.toggle` | `{ "q" }` | Key(s) to close/toggle popups and splits. Accepts a string or list of strings. |

## Lifecycle Hooks

Callbacks that run at specific plugin events.

```lua
hooks = {
    enter = {},
    kata_enter = {},
    leave = {},
},
```

| Option | Type | Description |
|---|---|---|
| `hooks.enter` | `fun()[]` | Called when the plugin starts (dashboard opens). |
| `hooks.kata_enter` | `fun(kata)[]` | Called when a kata is opened. Receives the kata object. |
| `hooks.leave` | `fun()[]` | Called when the plugin exits. |

Example:

```lua
hooks = {
    kata_enter = {
        function(kata)
            print("Opened kata: " .. kata.slug)
        end,
    },
},
```

## Theme

Override highlight group colors. See `lua/codewars/theme/init.lua` for the full list of groups.

```lua
theme = {
    codewars_header = { fg = "#ff0000" },
    codewars_rank_purple = { fg = "#9b59b6", bold = true },
},
```

To follow a group from your colorscheme instead of a fixed color, set `link`.
A link on its own replaces the default for that group. Add `bold`, `italic` or
other style keys and the group takes that group's foreground color with those
styles on top. Either way it follows the colorscheme when you switch.

```lua
theme = {
    codewars_breadcrumb = { link = "Comment" },
    codewars_header = { link = "Title", bold = true },
},
```

Highlights are re-applied after every `:colorscheme`, overrides included. The
`default` and `force` keys are ignored in theme overrides (with a warning): an
override always applies.

## Icons

Override Nerd Font icons. See `lua/codewars/icons.lua` for all defaults.

```lua
icons = {
    test_passed = "✓",
    test_failed = "✗",
    lang_python = "",
},
```

**Available keys:**

- **Result:** `all_passed`, `tests_failed`, `test_passed`, `test_failed`
- **Picker:** `completed`, `completed_other`, `rank`
- **Solutions popup:** `voted` (the label you voted for)
- **Menu:** `katas`, `stats`, `cookie`, `cache`, `exit`, `search`, `list`, `random`, `back`, `update`, `signin`, `signout`, `expand`, `recent`
- **Leaderboard:** `leaderboard`, `leaderboard_authored`
- **Kumite:** `kumite`
- **Today's Focus:** `focus`, `focus_fundamentals`, `focus_rank_up`, `focus_practice_and_repeat`, `focus_beta`
- **Languages:** `lang_<slug>` (e.g. `lang_python`, `lang_go`, `lang_rust`)

## Full Example

```lua
require("codewars").setup({
    lang = "python",
    console = {
        size = { width = "80%", height = "70%" },
    },
    description = {
        position = "left",
        width = "35%",
    },
    theme = {
        codewars_header = { fg = "#e74c3c" },
    },
    indent = { python = 4, c = 4 },
    hooks = {
        kata_enter = {
            function(kata)
                vim.notify("Training: " .. (kata.name or kata.slug))
            end,
        },
    },
})
```
