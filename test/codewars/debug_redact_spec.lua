-- The debug log shows whole responses. Session cookies and tokens in them
-- must be hidden first: the log ends up in :messages and bug reports.
describe("api.utils.redacted", function()
    local api_utils = require("codewars.api.utils")

    it("hides secret headers and keeps the rest", function()
        local out = api_utils.redacted({
            status = 200,
            headers = {
                "content-type: text/html",
                "Set-Cookie: _session_id=SECRET; path=/; HttpOnly",
                "set-cookie: CSRF-TOKEN=SECRET2; path=/",
                "X-Csrf-Token: SECRET3",
                "Authorization: Bearer SECRET4",
                "retry-after: 5",
            },
            body = "",
        })
        local text = vim.inspect(out)
        assert.is_nil(text:find("SECRET", 1, true))
        assert.truthy(text:find("content-type: text/html", 1, true))
        assert.truthy(text:find("retry-after: 5", 1, true))
        assert.truthy(text:find("Set-Cookie: [hidden]", 1, true))
    end)

    it("hides the CSRF meta tag and token fields in a body", function()
        local out = api_utils.redacted({
            headers = {},
            body = '<meta name="csrf-token" content="SECRET1" /><meta content="SECRET2" name="csrf-token">'
                .. '{"token":"SECRET3","csrfToken": "SECRET4","name":"kept"}',
        })
        assert.is_nil(out.body:find("SECRET", 1, true))
        assert.truthy(out.body:find('"name":"kept"', 1, true))
    end)

    it("leaves the response it was given untouched", function()
        local original = { headers = { "Set-Cookie: a=SECRET" }, body = '{"token":"SECRET"}' }
        api_utils.redacted(original)
        assert.equals("Set-Cookie: a=SECRET", original.headers[1])
        assert.equals('{"token":"SECRET"}', original.body)
    end)

    it("passes through what is not a response", function()
        assert.is_nil(api_utils.redacted(nil))
        assert.equals("x", api_utils.redacted("x"))
    end)

    it("handle_res still returns the real token when debug logging is on", function()
        local config = require("codewars.config")
        local was = config.debug
        config.debug = true
        local res = api_utils.handle_res({ exit = 0, status = 200, headers = {}, body = '{"token":"REAL"}' })
        config.debug = was
        assert.equals("REAL", res.token)
    end)
end)
