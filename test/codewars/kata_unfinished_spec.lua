--- What a kata records so :CW unfinished can tell work from a look: the starter, a
--- re-seed on :CW reset, and a template toggle of an untouched starter.
local P = require("plenary.path")

local tmp = vim.fn.tempname()
vim.fn.mkdir(tmp, "p")

package.loaded["codewars.logger"] = {
    info = function() end,
    warn = function() end,
    error = function() end,
    err = function() end,
    debug = function() end,
}

local cfg = {
    user = { templates = { solution = {} }, indent = {} },
    lang = "python",
    langs = require("codewars.config.langs"),
    storage = { home = P:new(tmp), cache = P:new(tmp) },
}
package.loaded["codewars.config"] = cfg

local Kata = require("codewars-ui.kata")
local templates = require("codewars.templates")
local unfinished = require("codewars.unfinished")

describe("Kata and :CW unfinished", function()
    local STUB = "def f(x):\n    pass"
    local n = 0

    --- Open a kata seeded with `starter`; `on_disk` pre-creates its file, the
    --- way a kata visited before starters were recorded looks.
    local function open(starter, on_disk)
        n = n + 1
        local slug = "unfinished-kata-" .. n
        if on_disk then
            cfg.storage.home:joinpath(slug .. ".py"):write(on_disk, "w")
        end
        local kata = Kata:new(slug, "python")
        kata.setup_code = starter
        kata:create_buffer()
        return kata, slug .. ".py"
    end

    local function listed(file)
        for _, e in ipairs(unfinished.list({})) do
            if e.file == file then return e end
        end
    end

    local function save(kata)
        vim.api.nvim_buf_call(kata.bufnr, function() vim.cmd("silent write") end)
    end

    before_each(function()
        templates.set_enabled(true)
        cfg.user = { templates = { solution = {} }, indent = {} }
    end)

    after_each(function()
        pcall(vim.cmd, "silent! tabclose!")
    end)

    it("keeps a new kata off the list until its code changes", function()
        local kata, file = open(STUB)
        assert.is_nil(listed(file), "an untouched starter was listed")

        vim.api.nvim_buf_set_lines(kata.bufnr, 0, -1, false, { "def f(x):", "    return x" })
        save(kata)
        local entry = listed(file)
        assert.is_not_nil(entry, "changed code was not listed")
        assert.is_true(entry.checked)
    end)

    it("records the kata's name and rank when it opens the file", function()
        n = n + 1
        local slug = "unfinished-kata-" .. n
        local kata = Kata:new(slug, "python")
        kata.setup_code, kata.name, kata.rank = STUB, "Multiply", -8
        kata:create_buffer()
        vim.api.nvim_buf_set_lines(kata.bufnr, 0, -1, false, { "def f(x):", "    return x" })
        save(kata)

        local entry = listed(slug .. ".py")
        assert.are.equal("Multiply", entry.name)
        assert.are.equal(-8, entry.rank_id)
    end)

    -- A file from before starters were recorded: opening it is the first chance to check it.
    it("checks a file with nothing on record against the starter when opened", function()
        local _, untouched = open(STUB, STUB .. "\n")
        assert.is_nil(listed(untouched))

        local _, changed = open(STUB, "def f(x):\n    return 2\n")
        local entry = listed(changed)
        assert.is_not_nil(entry)
        assert.is_true(entry.checked)
    end)

    -- Codewars or the indent option can change a starter; after a reset the new one counts.
    it("counts a reset as a fresh start", function()
        local kata, file = open(STUB)
        kata.setup_code = "def f(x, y):\n    pass"
        kata:reset_code()
        save(kata)
        assert.is_nil(listed(file), "a just-reset kata was listed")
    end)

    -- The buffer is rewritten at once but the file only on save, and the list reads the file.
    describe("a reset the user does not save", function()
        local NEW_STUB = "def f(x, y):\n    pass"

        it("leaves an untouched kata off the list, when its starter has changed since", function()
            local kata, file = open(STUB)
            kata.setup_code = NEW_STUB
            kata:reset_code()
            assert.is_nil(listed(file), "the untouched file on disk was listed after a discarded reset")
        end)

        it("leaves it off the list once it is saved too", function()
            local kata, file = open(STUB)
            kata.setup_code = NEW_STUB
            kata:reset_code()
            save(kata)
            assert.is_nil(listed(file))
        end)

        it("still lists a kata you had changed", function()
            local kata, file = open(STUB)
            vim.api.nvim_buf_set_lines(kata.bufnr, 0, -1, false, { "def f(x):", "    return x" })
            save(kata)
            kata.setup_code = NEW_STUB
            kata:reset_code()
            assert.is_not_nil(listed(file), "a discarded reset hid the work on disk")
        end)
    end)

    -- Legacy id-named file: without this its work never shows and a fresh starter is seeded.
    it("opens a file named after the kata's id when there is none by its slug", function()
        n = n + 1
        local slug, id = "unfinished-kata-" .. n, ("%024x"):format(n)
        local mine = "def f(x):\n    return 'mine'"
        cfg.storage.home:joinpath(id .. ".py"):write(mine, "w")

        local kata = Kata:new(slug, "python")
        kata.kata_id = id
        kata.setup_code = STUB
        kata:create_buffer()

        assert.are.equal(mine, table.concat(vim.api.nvim_buf_get_lines(kata.bufnr, 0, -1, false), "\n"))
        assert.is_false(cfg.storage.home:joinpath(slug .. ".py"):exists(), "seeded a second file beside it")
    end)

    -- A row for `id.py` is that file, not the slug's one that also exists.
    describe("when the user picked a file", function()
        local function both_files()
            n = n + 1
            local slug, id = "unfinished-kata-" .. n, ("%024x"):format(n)
            cfg.storage.home:joinpath(slug .. ".py"):write("def f(x):\n    return 'slug'", "w")
            cfg.storage.home:joinpath(id .. ".py"):write("def f(x):\n    return 'id'", "w")
            return slug, id
        end

        local function open_with(slug, id, lang, opts)
            local kata = Kata:new(slug, lang, opts)
            kata.kata_id = id
            kata.setup_code = STUB
            kata:create_buffer()
            return kata
        end

        local function body(kata)
            return table.concat(vim.api.nvim_buf_get_lines(kata.bufnr, 0, -1, false), "\n")
        end

        it("opens that file, not the slug's, when both exist", function()
            local slug, id = both_files()
            local kata = open_with(slug, id, "python", { file = id .. ".py" })
            assert.are.equal(id .. ".py", kata._file_name)
            assert.truthy(body(kata):find("'id'", 1, true), body(kata))
        end)

        it("still prefers the slug's file when nothing was picked", function()
            local slug, id = both_files()
            local kata = open_with(slug, id, "python")
            assert.are.equal(slug .. ".py", kata._file_name)
            assert.truthy(body(kata):find("'slug'", 1, true), body(kata))
        end)

        it("falls back to the usual file when the picked one is gone", function()
            local slug, id = both_files()
            local kata = open_with(slug, id, "python", { file = "gone-" .. id .. ".py" })
            assert.are.equal(slug .. ".py", kata._file_name)
        end)

        it("does not carry the picked file over to another language", function()
            local slug, id = both_files()
            local kata = open_with(slug, id, "javascript", { file = id .. ".py" })
            assert.are.equal(slug .. ".js", kata._file_name)
        end)
    end)

    it("keeps an untouched kata off the list through a template toggle", function()
        cfg.user.templates = { solution = { python = "import logging\n\n{{starter}}" } }
        templates.set_enabled(false)
        local kata, file = open(STUB)
        templates.set_enabled(true)
        assert.is_true(kata:retemplate("wrap"))
        save(kata)
        assert.is_nil(listed(file), "a template toggle made an untouched kata look started")
    end)

    it("opens a kata's flat file from before storage.path was set", function()
        n = n + 1
        local slug = "unfinished-kata-" .. n
        cfg.storage.home:joinpath(slug .. ".py"):write("def f(x):\n    return 1", "w")
        cfg.user.storage = { path = function(ctx) return ("%s/%s.%s"):format(ctx.lang, ctx.slug, ctx.ext) end }
        local kata = Kata:new(slug, "python")
        kata.setup_code = STUB
        kata:create_buffer()
        assert.are.equal(slug .. ".py", kata._file_name)
        assert.is_false(cfg.storage.home:joinpath("python/" .. slug .. ".py"):exists(), "seeded a folder file too")
        cfg.user.storage = nil
    end)

    it("lists a kata storage.path filed in a folder, and opens that file when picked", function()
        n = n + 1
        local slug = "unfinished-kata-" .. n
        cfg.user.storage = { path = function(ctx) return ("%s/%s.%s"):format(ctx.lang, ctx.slug, ctx.ext) end }
        local kata = Kata:new(slug, "python")
        kata.setup_code = STUB
        kata:create_buffer()
        local file = "python/" .. slug .. ".py"
        assert.are.equal(file, kata._file_name)

        vim.api.nvim_buf_set_lines(kata.bufnr, 0, -1, false, { "def f(x):", "    return x" })
        save(kata)
        local entry = listed(file)
        assert.is_not_nil(entry, "a file in a folder was not listed")
        assert.are.equal(slug, entry.key)
        pcall(vim.cmd, "silent! tabclose!")

        local picked = Kata:new(entry.key, entry.lang, { file = entry.file })
        assert.is_nil(picked:_unsafe_name())
        picked.setup_code = STUB
        picked:create_buffer()
        assert.are.equal(file, picked._file_name)

        assert.is_not_nil(Kata:new(slug, "python", { file = "other/" .. slug .. ".py" }):_unsafe_name(),
            "a folder path storage.path does not give was let through")
        cfg.user.storage = nil
        assert.is_not_nil(Kata:new(slug, "python", { file = file }):_unsafe_name(),
            "a folder path was let through with no storage.path")
    end)
end)
