-- Ids, slugs, languages and usernames from Codewars replies (or typed by the
-- user) are put into request paths. Each must be one plain path segment, or
-- the request, cookie included, could be aimed at a different endpoint.
describe("api.safe_url", function()
    local urls = require("codewars.api.urls")
    local safe_url = require("codewars.api.safe_url")

    describe("path", function()
        it("fills a template with plain values", function()
            assert.equals("/api/v1/users/some.user-1_x", safe_url.path(urls.user, "some.user-1_x"))
            assert.equals("/api/v1/users/bob/code-challenges/completed?page=3", safe_url.path(urls.completed, "bob", 3))
        end)

        it("refuses anything that is not one plain segment", function()
            for _, bad in ipairs({
                "../../users/sign_out", "a/b", "a?b=1", "a#b", "a b", "a\nb", "..", ".", "", "a%2fb", "[1-9]", "{a,b}",
            }) do
                local path = safe_url.path("/kata/%s", bad)
                assert.equals(safe_url.UNSAFE, path:sub(1, #safe_url.UNSAFE), bad)
                assert.is_string(safe_url.problem(urls.base .. path), bad)
            end
        end)

        it("refuses a value that is not text or a number", function()
            for _, bad in ipairs({ {}, true, vim.NIL }) do
                assert.is_string(safe_url.problem(urls.base .. safe_url.path("/kata/%s", bad)))
            end
            assert.is_string(safe_url.problem(urls.base .. safe_url.path("/kata/%s", nil)))
        end)

        it("still refuses when a query string is added after it", function()
            assert.is_string(safe_url.problem(urls.base .. safe_url.path("/kata/search/%s", "a/b") .. "?q=x"))
        end)
    end)

    describe("problem", function()
        it("passes ordinary addresses", function()
            for _, ok in ipairs({
                "https://www.codewars.com/dashboard",
                "https://www.codewars.com/kata/search/python?q=two%20sum&r[]=-8&order_by=popularity+desc",
                "https://www.codewars.com/users/leaderboard/kata",
                "https://www.codewars.com/x?next=../y",
            }) do
                assert.is_nil(safe_url.problem(ok), ok)
            end
        end)

        it("refuses dot steps, spaces, control characters and backslashes", function()
            for _, bad in ipairs({
                "https://www.codewars.com/kata/../users",
                "https://www.codewars.com/kata/%2e%2E/users",
                "https://www.codewars.com/kata/./x",
                "https://www.codewars.com/a b",
                "https://www.codewars.com/a\r\nb",
                "https://www.codewars.com/a\\b",
            }) do
                assert.is_string(safe_url.problem(bad), bad)
            end
            assert.is_string(safe_url.problem(nil))
        end)
    end)
end)

describe("transports refuse an unsafe address before curl runs", function()
    local real_jobstart = vim.fn.jobstart
    local saved = {}
    local spawned

    before_each(function()
        for _, m in ipairs({ "plenary.curl", "codewars.api.headers", "codewars.api.utils", "codewars.api.page" }) do
            saved[m] = package.loaded[m]
        end
        spawned = 0
        package.loaded["codewars.api.headers"] = { get = function() return {} end }
        package.loaded["plenary.curl"] = setmetatable({}, {
            __index = function()
                return function() spawned = spawned + 1; return { exit = 0, status = 200, body = "{}", headers = {} } end
            end,
        })
        vim.fn.jobstart = function() spawned = spawned + 1; return 0 end
        package.loaded["codewars.api.utils"] = nil
        package.loaded["codewars.api.page"] = nil
    end)

    after_each(function()
        vim.fn.jobstart = real_jobstart
        for _, m in ipairs({ "plenary.curl", "codewars.api.headers", "codewars.api.utils", "codewars.api.page" }) do
            package.loaded[m] = saved[m]
        end
    end)

    it("api.utils, sync and async", function()
        local safe_url = require("codewars.api.safe_url")
        local api_utils = require("codewars.api.utils")
        local endpoint = safe_url.path("/kata/%s", "../../users/sign_out")

        local res, err = api_utils.post(endpoint, { body = {} })
        assert.is_nil(res)
        assert.is_true(err.unsafe_url)

        local got
        api_utils.post(endpoint, { body = {}, callback = function(_, e) got = e end })
        vim.wait(1000, function() return got ~= nil end)
        assert.is_true(got.unsafe_url)
        assert.equals(0, spawned)
    end)

    it("api.utils turns curl's URL patterns off", function()
        local seen
        package.loaded["plenary.curl"] = setmetatable({}, {
            __index = function()
                return function(_, opts) seen = opts; return { exit = 0, status = 200, body = "{}", headers = {} } end
            end,
        })
        require("codewars.api.utils").get("/x")
        assert.is_true(vim.tbl_contains(seen.raw, "-g"))
    end)

    it("page.fetch", function()
        local got
        require("codewars.api.page").fetch("https://www.codewars.com/kata/../x", function(_, e) got = e end)
        assert.is_true(got.unsafe_url)
        assert.equals(0, spawned)
    end)

    it("a kata id from a reply cannot redirect the train request", function()
        local got
        require("codewars.api.train").get_project_id("abc/../../users/sign_out", "python", function(_, e) got = e end)
        assert.is_table(got)
        assert.equals(0, spawned)
    end)
end)
