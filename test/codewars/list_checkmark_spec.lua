-- The kata list's first column: the mark each kata gets for the language the list judges by,
-- in telescope and in vim.ui.select.
describe("kata list checkmark", function()
    local PY, RUST, NONE, NEW = "aaaaaaaaaaaaaaaaaaaaaaa1", "aaaaaaaaaaaaaaaaaaaaaaa2",
        "aaaaaaaaaaaaaaaaaaaaaaa3", "aaaaaaaaaaaaaaaaaaaaaaa4"
    local BRIGHT, DIM, BLANK = { "C", "codewars_completed" }, { "O", "codewars_completed_other" },
        { " ", "codewars_normal" }

    local STUBBED = {
        "codewars.config", "codewars.logger", "codewars.theme", "codewars.icons", "codewars.picker",
        "codewars.picker.dropdown", "codewars.cache.problemlist_utils", "codewars.cache.completed",
        "codewars.cache.problemlist", "codewars-ui.kata",
    }
    local saved = {}
    local config, picker, lookup_mod
    local provider, opened, selects, completed_items

    -- Telescope as picker.dropdown hands it out; `entry_display` returns the segments it is given.
    local function fake_telescope()
        return {
            pickers = {
                new = function(topts, cfg)
                    local mine = { topts = topts, cfg = cfg, maps = {} }
                    opened = mine
                    cfg.attach_mappings(1, function(mode, lhs, fn) mine.maps[mode .. lhs] = fn end)
                    return { find = function() mine.found = true end }
                end,
            },
            finders = { new_table = function(args) return args end },
            conf = { generic_sorter = function() return "SORTER" end },
            actions = { select_default = { replace = function() end }, close = function() end },
            action_state = { get_selected_entry = function() end },
            entry_display = { create = function() return function(segments) return segments end end },
            themes = { get_dropdown = function(o) return o end },
        }
    end

    before_each(function()
        for _, name in ipairs(STUBBED) do saved[name] = package.loaded[name] end
        provider, opened, selects = "telescope", nil, {}
        completed_items = {
            { slug = "adder", id = PY, completedLanguages = { "python" } },
            { slug = "subber", id = RUST, completedLanguages = { "rust" } },
            { slug = "legacy", id = NONE },
        }

        config = {
            lang = "python",
            user = { username = "" },
            langs = {
                { slug = "python", lang = "Python", ft = "py", comment = "#" },
                { slug = "rust", lang = "Rust", ft = "rs", comment = "//" },
            },
        }
        package.loaded["codewars.config"] = config
        package.loaded["codewars.logger"] = {
            info = function() end, warn = function() end, error = function() end,
            err = function() end, debug = function() end,
        }
        package.loaded["codewars.theme"] = { rank_hl = function() return "hl" end }
        package.loaded["codewars.icons"] = { get = function() return { completed = "C", completed_other = "O", rank = "R" } end }
        package.loaded["codewars.cache.problemlist_utils"] = {
            collect_languages = function() return {} end,
            filter_by_language = function(items) return items end,
        }
        package.loaded["codewars.cache.completed"] = {
            get = function() return completed_items, false, true end,
            update = function() end,
        }
        package.loaded["codewars.cache.problemlist"] = {
            get = function() return {
                { slug = PY, id = PY, name = "Adder", rank_id = -8, rank_name = "8 kyu" },
                { slug = RUST, id = RUST, name = "Subber", rank_id = -8, rank_name = "8 kyu" },
                { slug = NONE, id = NONE, name = "Legacy", rank_id = -8, rank_name = "8 kyu" },
                { slug = NEW, id = NEW, name = "Fresh", rank_id = -8, rank_name = "8 kyu" },
            } end,
            refresh_if_stale = function() end,
        }
        local telescope = fake_telescope()
        package.loaded["codewars.picker.dropdown"] = {
            provider = function() return provider end,
            telescope = function() return telescope end,
            open = function() end,
            _reset = function() end,
        }
        package.loaded["codewars-ui.kata"] = { new = function() return { mount = function() end } end }

        -- A fresh picker remembers the default language as its language filter.
        package.loaded["codewars.picker"] = nil
        picker = require("codewars.picker")
        lookup_mod = require("codewars.cache.completed_lookup")
    end)

    after_each(function()
        for _, name in ipairs(STUBBED) do package.loaded[name] = saved[name] end
    end)

    local function show(items)
        picker._show_kata_list(items or require("codewars.cache.problemlist").get(), "Select a Question",
            lookup_mod.build(completed_items), { sort_key = "name" })
    end

    --- The first segment of a kata's row, as telescope would draw it.
    local function status_of(key)
        local finder = opened.cfg.finder
        for _, row in ipairs(finder.results) do
            if row.slug == key or row.id == key then return finder.entry_maker(row).display()[1] end
        end
        error("no row for " .. key)
    end

    --- Clear the language filter, as <C-r> does, and wait for the list to open again.
    local function show_all_languages()
        local before = opened
        opened.maps["i<C-r>"]()
        assert.is_true(vim.wait(500, function() return opened ~= before end), "the list did not reopen")
    end

    describe("in telescope", function()
        it("is bright for a kata solved in the language the list judges by", function()
            show()
            assert.are.same(BRIGHT, status_of(PY))
        end)

        it("is dim for a kata solved only in other languages", function()
            show()
            assert.are.same(DIM, status_of(RUST))
        end)

        it("is dim for a kata solved in no language the list knows", function()
            show()
            assert.are.same(DIM, status_of(NONE))
        end)

        it("is blank for a kata that is not solved", function()
            show()
            assert.are.same(BLANK, status_of(NEW))
        end)

        it("is bright for a row that carries the real slug, matched through the slug", function()
            show({ { slug = "adder", name = "Adder", rank_id = -8, rank_name = "8 kyu" } })
            assert.are.same(BRIGHT, status_of("adder"))
        end)

        it("judges by the language filter, not the default language", function()
            config.lang = "rust"
            show()
            assert.are.same(BRIGHT, status_of(PY))
            assert.are.same(DIM, status_of(RUST))
        end)

        it("judges by the default language when the list is not filtered", function()
            show()
            config.lang = "rust"
            show_all_languages()
            assert.are.same(DIM, status_of(PY))
            assert.are.same(BRIGHT, status_of(RUST))
        end)
    end)

    describe("with vim.ui.select", function()
        local real_select

        before_each(function()
            provider = "select"
            real_select = vim.ui.select
            vim.ui.select = function(items, opts) table.insert(selects, { items = items, opts = opts }) end
        end)

        after_each(function() vim.ui.select = real_select end)

        --- A kata's row, as text.
        local function text_of(key)
            local sel = selects[#selects]
            for _, item in ipairs(sel.items) do
                if item.slug == key then return sel.opts.format_item(item) end
            end
            error("no row for " .. key)
        end

        it("tells the marks apart by glyph, as it cannot colour them", function()
            show()
            assert.are.equal("C", text_of(PY):sub(1, 1))
            assert.are.equal("O", text_of(RUST):sub(1, 1))
            assert.are.equal("O", text_of(NONE):sub(1, 1))
            assert.are.equal(" ", text_of(NEW):sub(1, 1))
        end)
    end)

    describe("the completed list the picker hands out", function()
        it("answers per language", function()
            local got
            picker.with_completed(function(lookup) got = lookup end)
            assert.is_true(lookup_mod.solved_in(got, PY, "python"))
            assert.is_false(lookup_mod.solved_in(got, PY, "rust"))
            assert.is_true(lookup_mod.is_solved(got, NONE))
            assert.is_false(lookup_mod.is_solved(got, NEW))
        end)

        it("draws the list from it when the list is opened", function()
            picker.problems({})
            assert.is_true(vim.wait(500, function() return opened ~= nil end), "no list opened")
            assert.are.same(BRIGHT, status_of(PY))
            assert.are.same(DIM, status_of(RUST))
            assert.are.same(BLANK, status_of(NEW))
        end)
    end)
end)
