-- Redirects are followed by the plugin, not by curl, so the cookie and CSRF
-- token are never re-sent to another site.
describe("api.redirect", function()
    local redirect = require("codewars.api.redirect")
    local from = "https://www.codewars.com/kata/abc/edit"

    it("follows a path on the same site", function()
        assert.equals("https://www.codewars.com/kata/abc/edit/python", redirect.target(from, "/kata/abc/edit/python"))
    end)

    it("follows an absolute address on the same site, whatever its letter case", function()
        assert.equals("HTTPS://WWW.codewars.com/x", redirect.target(from, "HTTPS://WWW.codewars.com/x"))
    end)

    it("refuses another site, a plain-http downgrade, another port and a look-alike", function()
        for _, location in ipairs({
            "https://evil.example/x",
            "http://www.codewars.com/x",
            "https://www.codewars.com:8443/x",
            "https://www.codewars.com.evil.example/x",
            "https://www.codewars.com@evil.example/x",
            "//evil.example/x",
            "/\\evil.example/x",
        }) do
            local target, why = redirect.target(from, location)
            assert.is_nil(target, location)
            assert.is_string(why)
        end
    end)

    it("refuses an empty, relative or malformed address", function()
        for _, location in ipairs({ "", "  ", "x/y", "/a b", "/a\r\nX: 1" }) do
            assert.is_nil(redirect.target(from, location), location)
        end
        assert.is_nil(redirect.target(from, nil))
    end)

    it("knows which statuses redirect and which repeat the body", function()
        for _, s in ipairs({ 301, 302, 303, 307, 308 }) do assert.is_true(redirect.is_redirect(s)) end
        for _, s in ipairs({ 200, 300, 304, 404 }) do assert.is_false(redirect.is_redirect(s)) end
        assert.is_true(redirect.keeps_body(307))
        assert.is_false(redirect.keeps_body(302))
    end)
end)

describe("page.fetch redirects", function()
    local real_jobstart = vim.fn.jobstart
    local saved_headers = package.loaded["codewars.api.headers"]
    local urls, replies, page

    before_each(function()
        package.loaded["codewars.api.headers"] = { get = function() return {} end }
        package.loaded["codewars.api.page"] = nil
        page = require("codewars.api.page")
        urls = {}
        vim.fn.jobstart = function(cmd, opts)
            local out, hdr
            for i, a in ipairs(cmd) do
                assert.are_not.equal("-L", a)
                if a == "-o" then out = cmd[i + 1] end
                if a == "-D" then hdr = cmd[i + 1] end
                if a:match("^https?://") then urls[#urls + 1] = a end
            end
            local r = table.remove(replies, 1)
            local f = assert(io.open(hdr, "w")); f:write(r.headers); f:close()
            f = assert(io.open(out, "w")); f:write(r.body or ""); f:close()
            opts.on_exit(0, 0)
            return 1
        end
    end)

    after_each(function()
        vim.fn.jobstart = real_jobstart
        package.loaded["codewars.api.headers"] = saved_headers
        package.loaded["codewars.api.page"] = nil
    end)

    local function fetch(url)
        local body, err, done
        page.fetch(url, function(b, e) body, err, done = b, e, true end)
        vim.wait(1000, function() return done end)
        assert.is_true(done)
        return body, err
    end

    it("follows a redirect that stays on the site", function()
        replies = {
            { headers = "HTTP/2 302\r\nlocation: /kata/abc/edit/python\r\n\r\n" },
            { headers = "HTTP/2 200\r\n\r\n", body = "<html>editor</html>" },
        }
        local body, err = fetch("https://www.codewars.com/kata/abc/edit")
        assert.is_nil(err)
        assert.equals("<html>editor</html>", body)
        assert.same({ "https://www.codewars.com/kata/abc/edit", "https://www.codewars.com/kata/abc/edit/python" }, urls)
    end)

    it("does not follow a redirect to another site, and says so", function()
        replies = { { headers = "HTTP/2 302\r\nLocation: https://evil.example/steal\r\n\r\n" } }
        local body, err = fetch("https://www.codewars.com/kata/abc/edit")
        assert.is_nil(body)
        assert.is_true(err.redirect_refused)
        assert.truthy(err.msg:find("evil.example", 1, true))
        assert.equals(1, #urls)
    end)

    it("gives up on a redirect loop", function()
        replies = {}
        for _ = 1, 10 do replies[#replies + 1] = { headers = "HTTP/2 302\r\nLocation: /loop\r\n\r\n" } end
        local _, err = fetch("https://www.codewars.com/loop")
        assert.is_true(err.redirect_refused)
        assert.equals(require("codewars.api.redirect").MAX_HOPS + 1, #urls)
    end)
end)

describe("api.utils redirects", function()
    local saved = {}
    local calls, replies, api_utils

    before_each(function()
        for _, m in ipairs({ "plenary.curl", "codewars.api.headers", "codewars.api.utils" }) do
            saved[m] = package.loaded[m]
        end
        package.loaded["codewars.api.headers"] = { get = function() return {} end }
        calls = {}
        package.loaded["plenary.curl"] = setmetatable({}, {
            __index = function(_, method)
                return function(url, opts)
                    calls[#calls + 1] = { method = method, url = url, body = opts.body, raw = opts.raw }
                    local r = table.remove(replies, 1)
                    if opts.callback then return opts.callback(r) end
                    return r
                end
            end,
        })
        package.loaded["codewars.api.utils"] = nil
        api_utils = require("codewars.api.utils")
    end)

    after_each(function()
        for m, v in pairs(saved) do package.loaded[m] = v end
    end)

    it("tells curl not to follow redirects itself", function()
        replies = { { exit = 0, status = 200, body = "{}", headers = {} } }
        api_utils.get("/x")
        assert.is_true(vim.tbl_contains(calls[1].raw, "--no-location"))
    end)

    it("follows a same-site redirect, keeping the method and dropping the body", function()
        replies = {
            { exit = 0, status = 302, body = "", headers = { "location: /kata/new" } },
            { exit = 0, status = 200, body = '{"ok":true}', headers = {} },
        }
        local res, err = api_utils.post("/kata/abc", { body = { a = 1 } })
        assert.is_nil(err)
        assert.same({ ok = true }, res)
        assert.equals("https://www.codewars.com/kata/abc", calls[1].url)
        assert.equals("https://www.codewars.com/kata/new", calls[2].url)
        assert.equals("post", calls[2].method)
        assert.is_string(calls[1].body)
        assert.is_nil(calls[2].body)
    end)

    it("repeats the body on a 307", function()
        replies = {
            { exit = 0, status = 307, body = "", headers = { "Location: /b" } },
            { exit = 0, status = 200, body = "{}", headers = {} },
        }
        api_utils.post("/a", { body = { a = 1 } })
        assert.equals(calls[1].body, calls[2].body)
    end)

    it("does not follow a redirect to another site (sync and async)", function()
        replies = { { exit = 0, status = 302, body = "", headers = { "Location: https://evil.example/x" } } }
        local _, err = api_utils.get("/dashboard")
        assert.is_true(err.redirect_refused)
        assert.equals(1, #calls)

        replies = { { exit = 0, status = 302, body = "", headers = { "Location: https://evil.example/x" } } }
        local got
        api_utils.get("/dashboard", { callback = function(_, e) got = e end })
        vim.wait(1000, function() return got ~= nil end)
        assert.is_true(got.redirect_refused)
        assert.equals(2, #calls)
    end)

    -- plenary calls back from curl's exit handler, a fast event where vim.fn (tempname for the
    -- header file) raises E5560; the next hop must be sent from the main loop.
    it("follows a redirect when curl calls back from a fast event", function()
        package.loaded["codewars.api.headers"] = { get = function() return { Cookie = "s=1" } end }
        local sync = package.loaded["plenary.curl"]
        package.loaded["plenary.curl"] = setmetatable({}, {
            __index = function(_, method)
                return function(url, opts)
                    local timer = (vim.uv or vim.loop).new_timer()
                    timer:start(0, 0, function()
                        timer:close()
                        sync[method](url, opts)
                    end)
                end
            end,
        })
        package.loaded["codewars.api.utils"] = nil
        api_utils = require("codewars.api.utils")
        replies = {
            { exit = 0, status = 302, body = "", headers = { "Location: /kata/new" } },
            { exit = 0, status = 200, body = '{"ok":true}', headers = {} },
        }
        local got, got_err, done
        api_utils.get("/kata/abc", { callback = function(r, e) got, got_err, done = r, e, true end })
        vim.wait(1000, function() return done end)
        assert.is_true(done, "no reply: the redirect was not followed")
        assert.is_nil(got_err)
        assert.same({ ok = true }, got)
        assert.equals("https://www.codewars.com/kata/new", calls[2].url)
    end)

    it("gives up on a redirect loop", function()
        replies = {}
        for _ = 1, 10 do replies[#replies + 1] = { exit = 0, status = 302, body = "", headers = { "Location: /loop" } } end
        local _, err = api_utils.get("/loop")
        assert.is_true(err.redirect_refused)
        assert.equals(require("codewars.api.redirect").MAX_HOPS + 1, #calls)
    end)
end)
