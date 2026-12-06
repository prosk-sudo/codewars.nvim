-- Request headers carry the session cookie and the runner token. A curl
-- command line is readable by every user on the machine, so they must reach
-- curl in a private file and never as arguments.
describe("api.header_file", function()
    local header_file = require("codewars.api.header_file")
    local uv = vim.uv or vim.loop

    local function read(path)
        local f = assert(io.open(path, "r"))
        local s = f:read("*a")
        f:close()
        return s
    end

    it("puts the headers in a file and only the file's name in the arguments", function()
        local args, cleanup = header_file.args({
            ["Cookie"] = "CSRF-TOKEN=abc; _session_id=SECRET",
            ["X-Csrf-Token"] = "abc",
        })
        assert.equals(2, #args)
        assert.equals("-H", args[1])
        assert.equals("@", args[2]:sub(1, 1))
        assert.is_nil(table.concat(args, " "):find("SECRET", 1, true))

        local path = args[2]:sub(2)
        assert.equals("Cookie: CSRF-TOKEN=abc; _session_id=SECRET\nX-Csrf-Token: abc\n", read(path))
        cleanup()
    end)

    it("makes the file readable by its owner only", function()
        if vim.fn.has("win32") == 1 then return end
        local args, cleanup = header_file.args({ ["Cookie"] = "x=y" })
        local stat = assert(uv.fs_stat(args[2]:sub(2)))
        assert.equals(384, stat.mode % 512) -- 0600
        cleanup()
    end)

    it("removes the file on cleanup, and a second cleanup is harmless", function()
        local args, cleanup = header_file.args({ ["Cookie"] = "x=y" })
        local path = args[2]:sub(2)
        cleanup()
        assert.is_nil(uv.fs_stat(path))
        cleanup()
    end)

    it("makes no file and no arguments when there are no headers", function()
        for _, headers in ipairs({ {}, false }) do
            local args, cleanup = header_file.args(headers or nil)
            assert.same({}, args)
            cleanup()
        end
    end)

    it("refuses a value with a line break, which would add a header of its own", function()
        local args, _, err = header_file.args({ ["Cookie"] = "x=y\r\nX-Evil: 1" })
        assert.is_nil(args)
        assert.truthy(err:find("line break", 1, true))
    end)
end)

describe("requests keep credentials off the curl command line", function()
    local real_jobstart = vim.fn.jobstart
    local real_headers = package.loaded["codewars.api.headers"]
    local seen, header_text

    before_each(function()
        seen, header_text = nil, nil
        package.loaded["codewars.api.headers"] = {
            get = function() return { ["Cookie"] = "CSRF-TOKEN=abc; _session_id=SECRET" } end,
        }
        package.loaded["codewars.api.page"] = nil
        package.loaded["codewars.api.attempt"] = nil
        vim.fn.jobstart = function(cmd, opts)
            seen = cmd
            for i, a in ipairs(cmd) do
                if a == "-H" and cmd[i + 1]:sub(1, 1) == "@" then
                    local f = assert(io.open(cmd[i + 1]:sub(2), "r"))
                    header_text = f:read("*a")
                    f:close()
                end
                if a == "-D" then
                    local f = assert(io.open(cmd[i + 1], "w"))
                    f:write("HTTP/2 200\r\n\r\n")
                    f:close()
                end
                if a == "-o" then
                    local f = assert(io.open(cmd[i + 1], "w"))
                    f:write("ok")
                    f:close()
                end
            end
            if opts.on_stdout then opts.on_stdout(nil, { "{}" }) end
            opts.on_exit(nil, 0)
            return 1
        end
    end)

    after_each(function()
        vim.fn.jobstart = real_jobstart
        package.loaded["codewars.api.headers"] = real_headers
        package.loaded["codewars.api.page"] = nil
        package.loaded["codewars.api.attempt"] = nil
    end)

    local function header_path()
        for i, a in ipairs(seen) do
            if a == "-H" then return seen[i + 1]:sub(2) end
        end
    end

    it("page.fetch sends the cookie in a file and removes it afterwards", function()
        local done
        require("codewars.api.page").fetch("https://www.codewars.com/x", function() done = true end)
        vim.wait(1000, function() return done end)
        assert.is_true(done)
        assert.is_nil(table.concat(seen, " "):find("SECRET", 1, true))
        assert.truthy(header_text:find("_session_id=SECRET", 1, true))
        assert.is_nil((vim.uv or vim.loop).fs_stat(header_path()))
    end)

    it("attempt.run sends the runner token in a file and removes it afterwards", function()
        local done
        require("codewars.api.attempt").run("TOKEN123", "code", "python", "fixture", "fw", "sid", nil, nil,
            function() done = true end)
        vim.wait(1000, function() return done end)
        assert.is_true(done)
        assert.is_nil(table.concat(seen, " "):find("TOKEN123", 1, true))
        assert.truthy(header_text:find("Authorization: Bearer TOKEN123", 1, true))
        assert.is_nil((vim.uv or vim.loop).fs_stat(header_path()))
    end)
end)

describe("api.utils keeps credentials off the curl command line", function()
    local saved = {}
    local seen, header_text

    before_each(function()
        for _, m in ipairs({ "plenary.curl", "codewars.api.headers", "codewars.api.utils" }) do
            saved[m] = package.loaded[m]
        end
        package.loaded["codewars.api.headers"] = {
            get = function() return { ["Cookie"] = "CSRF-TOKEN=abc; _session_id=SECRET" } end,
        }
        package.loaded["plenary.curl"] = setmetatable({}, {
            __index = function()
                return function(_, opts)
                    seen = opts
                    local f = assert(io.open(opts.raw[2]:sub(2), "r"))
                    header_text = f:read("*a")
                    f:close()
                    return { exit = 0, status = 200, body = "{}", headers = {} }
                end
            end,
        })
        package.loaded["codewars.api.utils"] = nil
    end)

    after_each(function()
        for m, v in pairs(saved) do package.loaded[m] = v end
    end)

    it("hands plenary a header file, not headers, and removes the file afterwards", function()
        require("codewars.api.utils").get("/x", { headers = { ["Accept"] = "text/html" } })
        assert.is_nil(seen.headers)
        assert.equals("-H", seen.raw[1])
        assert.equals("Accept: text/html\nCookie: CSRF-TOKEN=abc; _session_id=SECRET\n", header_text)
        assert.is_nil((vim.uv or vim.loop).fs_stat(seen.raw[2]:sub(2)))
    end)
end)
