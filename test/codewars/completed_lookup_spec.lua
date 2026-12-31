-- cache.completed_lookup: building the lookup from the completed list, and asking whether a kata is
-- in it, solved in a language, and which of them are.
describe("cache.completed_lookup", function()
    local lookup_mod = require("codewars.cache.completed_lookup")

    local HEX = "5277c8a221e209d3f6000b56"
    local items = {
        { slug = "valid-braces", id = HEX, completedLanguages = { "python", "rust" } },
        { slug = "no-languages", id = "aaaaaaaaaaaaaaaaaaaaaaaa" },
        { slug = "empty-languages", id = "bbbbbbbbbbbbbbbbbbbbbbbb", completedLanguages = {} },
    }

    describe("solved_in", function()
        it("is true for a language the kata was completed in, by slug or by id", function()
            local lookup = lookup_mod.build(items)
            assert.is_true(lookup_mod.solved_in(lookup, "valid-braces", "python"))
            assert.is_true(lookup_mod.solved_in(lookup, HEX, "rust"))
        end)

        it("is false for a language it was not completed in", function()
            local lookup = lookup_mod.build(items)
            assert.is_false(lookup_mod.solved_in(lookup, "valid-braces", "go"))
            assert.is_false(lookup_mod.solved_in(lookup, HEX, "go"))
        end)

        it("is false for a kata that is not solved at all", function()
            assert.is_false(lookup_mod.solved_in(lookup_mod.build(items), "never-seen", "python"))
        end)

        it("is false for every language when the entry names none", function()
            local lookup = lookup_mod.build(items)
            assert.is_false(lookup_mod.solved_in(lookup, "no-languages", "python"))
            assert.is_false(lookup_mod.solved_in(lookup, "empty-languages", "python"))
        end)

        it("is false when no language is asked for", function()
            assert.is_false(lookup_mod.solved_in(lookup_mod.build(items), "valid-braces", nil))
        end)

        it("is false when completedLanguages is not a list", function()
            local lookup = lookup_mod.build({
                { slug = "odd", id = "cccccccccccccccccccccccc", completedLanguages = "python" },
            })
            assert.is_false(lookup_mod.solved_in(lookup, "odd", "python"))
        end)

        it("joins the languages of a kata listed twice", function()
            local lookup = lookup_mod.build({
                { slug = "twice", id = HEX, completedLanguages = { "python" } },
                { slug = "twice", id = HEX, completedLanguages = { "rust" } },
            })
            assert.is_true(lookup_mod.solved_in(lookup, "twice", "python"))
            assert.is_true(lookup_mod.solved_in(lookup, "twice", "rust"))
        end)
    end)

    describe("solved_keys", function()
        it("holds the slug and id of each kata solved in that language", function()
            local keys = lookup_mod.solved_keys(lookup_mod.build(items), "python")
            assert.are.same({ ["valid-braces"] = true, [HEX] = true }, keys)
        end)

        it("leaves out kata solved only in other languages or in none known", function()
            assert.are.same({}, lookup_mod.solved_keys(lookup_mod.build(items), "go"))
        end)
    end)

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
        assert.is_true(lookup_mod.solved_in(lookup, "keyed", "rust"))
        assert.is_false(lookup_mod.solved_in(lookup, "keyed", "python"))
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
