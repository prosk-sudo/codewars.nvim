-- :CW next opens the first unsolved kata the list would show, without the
-- picker. `focus` is Codewars' curated queue; this is your own slice of the
-- catalogue, read from the filters you last chose in the list menus.
describe(":CW next", function()
    local lookup_mod = require("codewars.cache.completed_lookup")
    local cmd, config, utils
    local mounted, said, filters, completed, items
    local real_picker, real_problemlist, real_kata, real_logger, real_guard, real_kata_in_tab, real_kata_tabs

    before_each(function()
        mounted, said = {}, {}
        items = {
            { slug = "a8", rank_id = -8, languages = { "python" } },
            { slug = "b8", rank_id = -8, languages = { "python" } },
            { slug = "c6", rank_id = -6, languages = { "python", "rust" } },
            { slug = "d7", rank_id = -7, languages = { "rust" } },
        }
        completed = lookup_mod.build({})
        filters = { lang = "python", rank = nil, sort = "easiest" }

        real_picker = package.loaded["codewars.picker"]
        real_problemlist = package.loaded["codewars.cache.problemlist"]
        real_kata = package.loaded["codewars-ui.kata"]
        real_logger = package.loaded["codewars.logger"]

        package.loaded["codewars.picker"] = {
            current_filters = function() return vim.deepcopy(filters) end,
            with_completed = function(cb) cb(completed) end,
        }
        package.loaded["codewars.cache.problemlist"] = {
            get = function() return items end,
            refresh_if_stale = function() end,
        }
        package.loaded["codewars-ui.kata"] = {
            new = function(_, slug, lang)
                return { mount = function() table.insert(mounted, { slug = slug, lang = lang }) end }
            end,
        }
        package.loaded["codewars.logger"] = setmetatable({}, {
            __index = function(_, level)
                return function(m) table.insert(said, { level = level, msg = tostring(m) }) end
            end,
        })

        package.loaded["codewars.command"] = nil
        cmd = require("codewars.command")
        config = require("codewars.config")
        utils = require("codewars.utils")
        real_guard = utils.auth_guard
        utils.auth_guard = function() end
        -- Outside any kata, with none open, unless a test says otherwise.
        real_kata_in_tab, real_kata_tabs = utils.kata_in_tab, utils.kata_tabs
        utils.kata_in_tab = function() end
        utils.kata_tabs = function() return {} end
        config.lang = "python"
    end)

    after_each(function()
        utils.auth_guard = real_guard
        utils.kata_in_tab, utils.kata_tabs = real_kata_in_tab, real_kata_tabs
        package.loaded["codewars.picker"] = real_picker
        package.loaded["codewars.cache.problemlist"] = real_problemlist
        package.loaded["codewars-ui.kata"] = real_kata
        package.loaded["codewars.logger"] = real_logger
        package.loaded["codewars.command"] = nil
    end)

    --- What the completed list holds, as `with_completed` hands it out.
    local function solved(entries)
        completed = lookup_mod.build(entries)
    end

    local function last_said(level)
        for i = #said, 1, -1 do
            if said[i].level == level then return said[i].msg end
        end
    end

    it("opens the first kata the list would show, in the list's language", function()
        cmd.next({})
        assert.are.same({ { slug = "a8", lang = "python" } }, mounted)
    end)

    it("skips what you have already solved in the language it opens", function()
        solved({ { slug = "a8", completedLanguages = { "python" } } })
        cmd.next({})
        assert.are.equal("b8", mounted[1].slug)
    end)

    -- Codewars counts completion per language: solving a kata in Python
    -- leaves it unsolved in Rust.
    it("does not skip a kata you solved only in another language", function()
        solved({ { slug = "a8", completedLanguages = { "rust" } } })
        cmd.next({})
        assert.are.same({ { slug = "a8", lang = "python" } }, mounted)
    end)

    it("does not skip a kata solved in python when you ask for rust", function()
        solved({ { slug = "c6", completedLanguages = { "python" } } })
        cmd.next({ _positional = { "rust", "6" } })
        assert.are.same({ { slug = "c6", lang = "rust" } }, mounted)
    end)

    it("skips a kata solved in the language you ask for", function()
        solved({ { slug = "c6", completedLanguages = { "rust" } } })
        cmd.next({ _positional = { "rust", "6" } })
        assert.are.same({}, mounted)
        assert.truthy((last_said("info") or ""):find("rust", 1, true))
    end)

    -- An entry that names no language is solved, but not known to be solved here.
    it("does not skip a kata whose completed entry has an empty language list", function()
        solved({ { slug = "a8", completedLanguages = { "python" } }, { slug = "b8", completedLanguages = {} } })
        cmd.next({})
        assert.are.equal("b8", mounted[1].slug)
    end)

    it("does not skip a kata whose completed entry has no language list", function()
        solved({ { slug = "a8", completedLanguages = { "python" } }, { slug = "b8" } })
        cmd.next({})
        assert.are.equal("b8", mounted[1].slug)
    end)

    it("inside a kata, skips what you solved in that kata's language", function()
        utils.kata_in_tab = function() return { lang = "rust" } end
        solved({ { slug = "d7", completedLanguages = { "rust" } }, { slug = "c6", completedLanguages = { "python" } } })
        cmd.next({})
        assert.are.same({ slug = "c6", lang = "rust" }, mounted[1])
    end)

    -- The catalogue names a kata by its id; the completed list has its real slug as well.
    it("matches a solved kata by its id when the catalogue row has no real slug", function()
        local hex = "5277c8a221e209d3f6000b56"
        items[1] = { slug = hex, id = hex, rank_id = -8, languages = { "python" } }
        solved({ { slug = "real-slug", id = hex, completedLanguages = { "python" } } })
        cmd.next({})
        assert.are.equal("b8", mounted[1].slug)
    end)

    -- next is also how you skip a kata: run it again from one you do not
    -- want. Serving the open one again only switched back to its own tab,
    -- so with any fixed sort there was no getting past it.
    it("passes over kata you already have open, so running it again moves on", function()
        utils.kata_tabs = function()
            return { { tabpage = 1, kata = { slug = "a8", lang = "python" } } }
        end
        cmd.next({})
        assert.are.equal("b8", mounted[1].slug)
    end)

    it("still passes over an open kata that you solved only in another language", function()
        solved({ { slug = "a8", completedLanguages = { "rust" } } })
        utils.kata_tabs = function()
            return { { tabpage = 1, kata = { slug = "a8", lang = "python" } } }
        end
        cmd.next({})
        assert.are.equal("b8", mounted[1].slug)
    end)

    it("passes over an open kata by its id too", function()
        items[1].id = "id-a8"
        utils.kata_tabs = function()
            return { { tabpage = 1, kata = { slug = "opened-by-id", kata_id = "id-a8", lang = "python" } } }
        end
        cmd.next({})
        assert.are.equal("b8", mounted[1].slug)
    end)

    it("uses the rank you last chose in the list menu", function()
        filters.rank = -6
        cmd.next({})
        assert.are.equal("c6", mounted[1].slug)
    end)

    it("takes a kyu on the command line, for this call only", function()
        cmd.next({ _positional = { "6" } })
        assert.are.equal("c6", mounted[1].slug)
    end)

    it("takes a language on the command line", function()
        -- Easiest-first, and rank ids are negative: d7 (-7) comes before c6 (-6).
        cmd.next({ _positional = { "rust" } })
        assert.are.same({ slug = "d7", lang = "rust" }, mounted[1])
    end)

    -- Right after a submit, where ":CW next for another." is shown, "another"
    -- means another in the language just solved in -- which a kata opened by
    -- :CW train or :CW focus need not share with the list.
    it("inside a kata, serves that kata's language", function()
        utils.kata_in_tab = function() return { lang = "rust" } end
        cmd.next({})
        assert.are.same({ slug = "d7", lang = "rust" }, mounted[1])
    end)

    it("inside a kata, still takes a language on the command line", function()
        utils.kata_in_tab = function() return { lang = "rust" } end
        cmd.next({ _positional = { "python" } })
        assert.are.same({ slug = "a8", lang = "python" }, mounted[1])
    end)

    it("refuses a kyu with no digits in it in its own terms", function()
        cmd.next({ _positional = { "," } })
        assert.are.same({}, mounted)
        local err = last_said("error") or ""
        assert.truthy(err:find("kyu", 1, true), err)
        assert.is_nil(err:find("difficulty=", 1, true), "names another command's option: " .. err)
    end)

    it("takes both, in either order", function()
        cmd.next({ _positional = { "rust", "7" } })
        assert.are.same({ slug = "d7", lang = "rust" }, mounted[1])
        cmd.next({ _positional = { "7", "rust" } })
        assert.are.same({ slug = "d7", lang = "rust" }, mounted[2])
    end)

    it("accepts a list of kyu like the list command does", function()
        solved({
            { slug = "a8", completedLanguages = { "python" } },
            { slug = "b8", completedLanguages = { "python" } },
        })
        cmd.next({ _positional = { "8,6" } })
        assert.are.equal("c6", mounted[1].slug)
    end)

    it("rejects a kyu outside 1-8 and an unknown language, opening nothing", function()
        cmd.next({ _positional = { "9" } })
        cmd.next({ _positional = { "klingon" } })
        assert.are.same({}, mounted)
        assert.is_not_nil(last_said("error"))
    end)

    it("says so when nothing unsolved is left, naming the slice", function()
        solved({
            { slug = "a8", completedLanguages = { "python" } },
            { slug = "b8", completedLanguages = { "python" } },
            { slug = "c6", completedLanguages = { "python" } },
        })
        cmd.next({})
        assert.are.same({}, mounted)
        local m = last_said("info")
        assert.truthy(m and m:find("python", 1, true), m)
        assert.truthy(m and m:find(":CW list", 1, true), m)
    end)

    it("points at the cache when the problem list is empty", function()
        items = {}
        cmd.next({})
        assert.are.same({}, mounted)
        assert.truthy((last_said("warn") or ""):find("cache update", 1, true))
    end)

    it("is listed in :CW help under training", function()
        local text = table.concat((cmd._help_lines()), "\n")
        assert.truthy(text:find(":CW next", 1, true), "next is not in the help")
    end)
end)
