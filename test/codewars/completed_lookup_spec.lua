-- cache.completed_lookup: building the lookup from the completed list, and asking whether a kata is in it.
describe("cache.completed_lookup", function()
    local lookup_mod = require("codewars.cache.completed_lookup")

    local HEX = "5277c8a221e209d3f6000b56"
    local items = {
        { slug = "valid-braces", id = HEX, completedLanguages = { "python", "rust" } },
        { slug = "no-languages", id = "aaaaaaaaaaaaaaaaaaaaaaaa" },
        { slug = "empty-languages", id = "bbbbbbbbbbbbbbbbbbbbbbbb", completedLanguages = {} },
    }

    describe("is_solved", function()
        it("is true for a solved kata whatever its languages, by slug or by id", function()
            local lookup = lookup_mod.build(items)
            assert.is_true(lookup_mod.is_solved(lookup, "valid-braces"))
            assert.is_true(lookup_mod.is_solved(lookup, HEX))
            assert.is_true(lookup_mod.is_solved(lookup, "no-languages"))
            assert.is_true(lookup_mod.is_solved(lookup, "empty-languages"))
        end)

        it("is false for a kata that is not in the list", function()
            assert.is_false(lookup_mod.is_solved(lookup_mod.build(items), "never-seen"))
        end)

        it("is true for a kata whose completedLanguages is not a list", function()
            local lookup = lookup_mod.build({
                { slug = "odd", id = "cccccccccccccccccccccccc", completedLanguages = "python" },
            })
            assert.is_true(lookup_mod.is_solved(lookup, "odd"))
        end)

        it("finds an entry that has only a slug or only an id", function()
            local lookup = lookup_mod.build({ { slug = "only-slug" }, { id = HEX } })
            assert.is_true(lookup_mod.is_solved(lookup, "only-slug"))
            assert.is_true(lookup_mod.is_solved(lookup, HEX))
        end)
    end)

    -- trainer._completed_keys looks for a language among the values of the table, whatever its keys.
    it("reads the languages from a table that is not a list, as the trainer does", function()
        local lookup = lookup_mod.build({
            { slug = "keyed", id = HEX, completedLanguages = { legacy = "rust" } },
        })
        assert.are.same({ rust = true }, lookup["keyed"])
        assert.are.same({ rust = true }, lookup[HEX])
    end)

    it("does not change the items it is built from", function()
        local copy = vim.deepcopy(items)
        lookup_mod.build(items)
        assert.are.same(copy, items)
    end)

    it("is empty for an empty list", function()
        assert.are.same({}, lookup_mod.build({}))
    end)
end)
