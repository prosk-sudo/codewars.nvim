-- Kata details cached for lists that show kata the catalogue lacks (:CW completed and unfinished).
local P = require("plenary.path")

describe("completed.enrich", function()
    local config = require("codewars.config")
    local saved_storage, saved_api, saved_spinner
    local tmp

    before_each(function()
        tmp = vim.fn.tempname()
        vim.fn.mkdir(tmp, "p")
        saved_storage = config.storage
        config.storage = { home = P:new(tmp), cache = P:new(tmp) }
        saved_api = package.loaded["codewars.api.kata"]
        saved_spinner = package.loaded["codewars.logger.spinner"]
        package.loaded["codewars.api.kata"] = {
            get = function(slug, cb)
                cb({ name = "Name of " .. slug, rank = { id = -8, name = "8 kyu" }, tags = { "Fundamentals" } })
            end,
        }
        local quiet = { update = function() end, success = function() end, error = function() end }
        package.loaded["codewars.logger.spinner"] = { start = function() return quiet end }
    end)

    after_each(function()
        config.storage = saved_storage
        package.loaded["codewars.api.kata"] = saved_api
        package.loaded["codewars.logger.spinner"] = saved_spinner
        vim.fn.delete(tmp, "rf")
    end)

    it("keeps each kata's name with its rank, for a list that has nothing else to call it by", function()
        local completed = require("codewars.cache.completed")
        local done = false
        completed.enrich({ { slug = "multiply" } }, function() done = true end)
        vim.wait(200, function() return done end)
        local d = completed.get_details().multiply
        assert.are.equal("Name of multiply", d.name)
        assert.are.equal(-8, d.rank.id)
    end)

    -- Some real slugs cannot go into a request path ("USD => CNY" is "usd-equals->-cny").
    it("looks a kata up by its id when its slug cannot be used", function()
        local completed = require("codewars.cache.completed")
        local HEX = "5977618080ef220766000022"
        local item = { slug = "usd-equals->-cny", id = HEX }
        local done = false
        completed.enrich({ item }, function() done = true end)
        vim.wait(200, function() return done end)
        assert.are.equal("Name of " .. HEX, (completed.get_details()[HEX] or {}).name)
        assert.is_nil(completed.get_details()["usd-equals->-cny"])
        assert.are.equal(-8, (item.rank or {}).id, "the row got no rank")
    end)

    -- Before such slugs went by id, one like "dots.in.slug" was looked up and cached under itself.
    it("still uses details cached under a slug that now goes by its id", function()
        local completed = require("codewars.cache.completed")
        local HEX = "5977618080ef220766000033"
        completed.save_details({ ["dots.in.slug"] = { rank = { id = -6, name = "6 kyu" }, tags = {}, name = "Dots" } })
        local calls = 0
        local kata_api = package.loaded["codewars.api.kata"]
        local get = kata_api.get
        kata_api.get = function(slug, cb) calls = calls + 1; return get(slug, cb) end
        local item = { slug = "dots.in.slug", id = HEX }
        local done = false
        completed.enrich({ item }, function() done = true end, { names = true })
        vim.wait(200, function() return done end)
        assert.are.equal(0, calls, "looked it up again")
        assert.are.equal(-6, (item.rank or {}).id)
    end)

    it("falls back to an old slug's details when the lookup by id fails", function()
        local completed = require("codewars.cache.completed")
        local HEX = "5977618080ef220766000044"
        completed.save_details({ ["dots.in.slug"] = { rank = { id = -6, name = "6 kyu" }, tags = {} } })
        package.loaded["codewars.api.kata"].get = function(_, cb) cb(nil, { status = 500 }) end
        local item = { slug = "dots.in.slug", id = HEX }
        local done = false
        completed.enrich({ item }, function() done = true end, { names = true })
        vim.wait(200, function() return done end)
        assert.are.equal(-6, (item.rank or {}).id, "the row lost its cached rank")
    end)

    -- An old version requested "multiply?variant" as is, so Multiply's details went under that key.
    it("ignores details cached under a slug that could not be a plain path segment", function()
        local completed = require("codewars.cache.completed")
        local HEX = "5977618080ef220766000055"
        completed.save_details({ ["multiply?variant"] = { rank = { id = -5, name = "5 kyu" }, tags = {}, name = "Multiply" } })
        local asked = {}
        local kata_api = package.loaded["codewars.api.kata"]
        local get = kata_api.get
        kata_api.get = function(slug, cb) asked[#asked + 1] = slug; return get(slug, cb) end
        local item = { slug = "multiply?variant", id = HEX }
        local done = false
        completed.enrich({ item }, function() done = true end)
        vim.wait(200, function() return done end)
        assert.are.same({ HEX }, asked)
        assert.are.equal(-8, (item.rank or {}).id, "took another kata's cached rank")
    end)

    it("ignores such details even when the lookup by id fails", function()
        local completed = require("codewars.cache.completed")
        local HEX = "5977618080ef220766000066"
        completed.save_details({ ["multiply?variant"] = { rank = { id = -5, name = "5 kyu" }, tags = {}, name = "Multiply" } })
        package.loaded["codewars.api.kata"].get = function(_, cb) cb(nil, { status = 500 }) end
        local item = { slug = "multiply?variant", id = HEX }
        local done = false
        completed.enrich({ item }, function() done = true end)
        vim.wait(200, function() return done end)
        assert.is_nil(item.rank, "took another kata's cached rank")
    end)

    -- Details cached before names were kept: a rank and tags, no name.
    describe("details cached without a name", function()
        local completed, looked_up

        before_each(function()
            completed = require("codewars.cache.completed")
            completed.save_details({ multiply = { rank = { id = -7, name = "7 kyu" }, tags = { "Math" } } })
            looked_up = {}
            local kata_api = package.loaded["codewars.api.kata"]
            local get = kata_api.get
            kata_api.get = function(slug, cb)
                looked_up[#looked_up + 1] = slug
                return get(slug, cb)
            end
        end)

        local function enrich(opts)
            local done = false
            completed.enrich({ { slug = "multiply" } }, function() done = true end, opts)
            vim.wait(200, function() return done end)
        end

        it("are looked up again when the caller needs names", function()
            enrich({ names = true })
            assert.are.same({ "multiply" }, looked_up)
            local d = completed.get_details().multiply
            assert.are.equal("Name of multiply", d.name)
            assert.are.equal(-8, d.rank.id)
        end)

        it("are left as they are for a caller that does not", function()
            enrich()
            assert.are.same({}, looked_up)
            assert.is_nil(completed.get_details().multiply.name)
        end)
    end)
end)
