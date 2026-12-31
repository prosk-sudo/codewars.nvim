-- The solutions cache carries the signed-in user's own votes; keeping it
-- across a cookie change let a stale `voted` flag turn the next vote into
-- a DELETE of a vote the new account never cast.
describe("Cookie identity change", function()
    local Path = require("plenary.path")
    local real_utils = package.loaded["codewars.cache.utils"]
    local Cookie, solutions

    before_each(function()
        -- Point the cookie file at a scratch path so the real session is
        -- never touched.
        package.loaded["codewars.cache.utils"] = vim.tbl_extend("force", real_utils or {}, {
            cache_file = function() return Path:new(vim.fn.tempname()) end,
        })
        package.loaded["codewars.cache.cookie"] = nil
        Cookie = require("codewars.cache.cookie")
        solutions = require("codewars.api.solutions")
        solutions._cache["kid/python"] = { at = os.time(), items = {} }
    end)
    after_each(function()
        package.loaded["codewars.cache.utils"] = real_utils
        package.loaded["codewars.cache.cookie"] = nil
        solutions.invalidate()
    end)

    it("setting a new cookie drops the solutions cache", function()
        assert.is_nil(Cookie.set("CSRF-TOKEN=abc; _session_id=xyz"))
        assert.is_nil(solutions._cache["kid/python"])
    end)

    it("signing out drops the solutions cache", function()
        Cookie.delete()
        assert.is_nil(solutions._cache["kid/python"])
    end)

    -- What an account switch must clear besides the solutions cache: the
    -- completed list (Bob shown as having solved Alice's kata, trainer
    -- dequeuing them), the per-kata session ids (Bob's attempt run against
    -- Alice's solution id), the detected username (menu still "Signed in
    -- as: alice"), and the remembered focus kata.
    describe("drops every identity-scoped cache", function()
        local dir = vim.fn.tempname()
        local completed, session, config, cmd
        local real_command, real_picker, real_picker_preload

        before_each(function()
            vim.fn.mkdir(dir, "p")
            -- Route every cache file into the scratch dir. Load the real
            -- module first: the outer real_utils is nil when nothing had
            -- required cache.utils before this spec ran.
            package.loaded["codewars.cache.utils"] = nil
            local real = require("codewars.cache.utils")
            package.loaded["codewars.cache.utils"] = vim.tbl_extend("force", real, {
                cache_file = function(name) return Path:new(dir .. "/" .. name) end,
            })
            for _, m in ipairs({ "codewars.cache.cookie", "codewars.cache.completed", "codewars.cache.session" }) do
                package.loaded[m] = nil
            end
            Cookie = require("codewars.cache.cookie")
            completed = require("codewars.cache.completed")
            session = require("codewars.cache.session")
            config = require("codewars.config")
            cmd = require("codewars.command")
            real_command = package.loaded["codewars.command"]
            real_picker, real_picker_preload = package.loaded["codewars.picker"], package.preload["codewars.picker"]

            completed.save({ { id = "k1", slug = "k1" } })
            completed.save_details({ k1 = { rank = -8 } })
            session.save("some-kata", "python", { solutionId = "alice-sol", projectId = "alice-proj" })
            config.user.username = "alice"
        end)

        -- Put the real modules back so later specs do not inherit the
        -- scratch-dir cache_file stub through package.loaded.
        after_each(function()
            for _, m in ipairs({ "codewars.cache.utils", "codewars.cache.cookie", "codewars.cache.completed", "codewars.cache.session" }) do
                package.loaded[m] = nil
            end
            package.loaded["codewars.command"] = real_command
            package.loaded["codewars.picker"], package.preload["codewars.picker"] = real_picker, real_picker_preload
        end)

        it("on a new cookie", function()
            -- forget_focus is spied rather than observed: populating the
            -- focus record needs the trainer + kata stubs that
            -- focus_command_spec owns, which also proves the clear itself.
            local forgot = 0
            local real_forget = cmd.forget_focus
            cmd.forget_focus = function() forgot = forgot + 1; real_forget() end
            assert.is_nil(Cookie.set("CSRF-TOKEN=abc; _session_id=xyz"))
            cmd.forget_focus = real_forget
            assert.are.same({}, (completed.get()))
            assert.are.same({}, completed.get_details())
            assert.is_nil(session.get("some-kata", "python"))
            assert.are.equal("", config.user.username)
            assert.are.equal(1, forgot, "identity_changed did not forget the focus kata")
        end)

        it("on sign-out", function()
            Cookie.delete()
            assert.are.same({}, (completed.get()))
            assert.is_nil(session.get("some-kata", "python"))
            assert.are.equal("", config.user.username)
        end)

        -- The mirror of the above, and the one that is easy to lose: a
        -- rejected value must leave the signed-in identity exactly as it
        -- was. Wiping on a typo would sign the user out of a session they
        -- never asked to leave, and the caches cannot be rebuilt without it.
        it("not on a value it refuses", function()
            for _, bad in ipairs({
                { "ab;c", "xyz" },                                          -- separator
                { "abc", "x\ny" },                                          -- control character
                { "", "xyz" },                                              -- empty field
                { "TYPED", "CSRF-TOKEN=OTHER; _session_id=xyz" },           -- contradicting header
                { "abc", "Expected: CSRF-TOKEN=...; _session_id=...;" },    -- prose, not a cookie
            }) do
                assert.truthy(Cookie.set_parts(bad[1], bad[2]),
                    ("expected %q / %q to be refused"):format(bad[1], bad[2]))
            end

            assert.are.same({ { id = "k1", slug = "k1" } }, (completed.get()))
            assert.are.same({ k1 = { rank = -8 } }, completed.get_details())
            assert.are.equal("alice-sol", session.get("some-kata", "python").solutionId)
            assert.are.equal("alice", config.user.username)
        end)

        -- The dashboard header can be in an "expired" state, and names the
        -- account. A sign-in or sign-out must reach it, once, or it keeps
        -- showing the old session -- and it must find the cookie already
        -- final when it reads it back.
        it("tells the menu the session changed, on sign-in and sign-out", function()
            local seen = {}
            package.loaded["codewars-ui.renderer.menu"] = {
                session_changed = function()
                    local c = Cookie.get()
                    seen[#seen + 1] = c and c.session_id or "signed out"
                end,
            }
            assert.is_nil(Cookie.set("CSRF-TOKEN=abc; _session_id=xyz"))
            Cookie.delete()
            package.loaded["codewars-ui.renderer.menu"] = nil
            assert.are.same({ "xyz", "signed out" }, seen)
        end)

        -- verify() calls identity_changed() itself on finding the cookie
        -- belongs to somebody else, and is already fetching that identity;
        -- the menu re-fetching too would scrape /dashboard twice.
        it("leaves the menu alone when only the identity is purged", function()
            local told = 0
            package.loaded["codewars-ui.renderer.menu"] = {
                session_changed = function() told = told + 1 end,
            }
            Cookie.identity_changed()
            package.loaded["codewars-ui.renderer.menu"] = nil
            assert.are.equal(0, told)
        end)

        it("keeps going when one hook fails", function()
            local failed = 0
            package.loaded["codewars.command"] = { forget_focus = function() failed = failed + 1; error("boom") end }
            Cookie.delete()
            assert.are.equal(1, failed, "the failing hook did not run")
            -- The username is reset by a hook that runs after the failing one.
            assert.are.equal("", config.user.username)
            assert.is_nil(session.get("some-kata", "python"))
        end)

        -- Loading the picker copies config.lang into its remembered language filter,
        -- so signing in or out must not load it just to clear something.
        it("does not load the picker", function()
            local loaded = false
            package.loaded["codewars.picker"] = nil
            package.preload["codewars.picker"] = function() loaded = true; return {} end
            Cookie.identity_changed()
            assert.is_false(loaded)
        end)
    end)
end)

describe("Cookie.parse", function()
    local Cookie = require("codewars.cache.cookie")

    it("parses valid cookie string", function()
        local cookie, err = Cookie.parse("CSRF-TOKEN=abc123; _session_id=xyz789;")
        assert.is_nil(err)
        assert.is_not_nil(cookie)
        assert.are.equal("abc123", cookie.csrf_token)
        assert.are.equal("xyz789", cookie.session_id)
    end)

    it("parses without trailing semicolons", function()
        local cookie, err = Cookie.parse("CSRF-TOKEN=abc123; _session_id=xyz789")
        assert.is_nil(err)
        assert.are.equal("abc123", cookie.csrf_token)
        assert.are.equal("xyz789", cookie.session_id)
    end)

    it("returns error for missing CSRF-TOKEN", function()
        local cookie, err = Cookie.parse("_session_id=xyz789;")
        assert.is_nil(cookie)
        assert.is_not_nil(err)
        assert.truthy(err:find("CSRF"))
    end)

    it("returns error for missing _session_id", function()
        local cookie, err = Cookie.parse("CSRF-TOKEN=abc123;")
        assert.is_nil(cookie)
        assert.is_not_nil(err)
        assert.truthy(err:find("session_id"))
    end)

    it("handles case-insensitive CSRF (csrf-token)", function()
        local cookie, err = Cookie.parse("csrf-token=abc123; _session_id=xyz789;")
        assert.is_nil(err)
        assert.are.equal("abc123", cookie.csrf_token)
    end)

    it("returns error for empty string", function()
        local cookie, err = Cookie.parse("")
        assert.is_nil(cookie)
        assert.is_not_nil(err)
    end)

    it("handles URL-encoded CSRF token values", function()
        local cookie, err = Cookie.parse("CSRF-TOKEN=abc%3D123; _session_id=xyz789;")
        assert.is_nil(err)
        assert.are.equal("abc%3D123", cookie.csrf_token)
    end)

    it("preserves original string", function()
        local str = "CSRF-TOKEN=abc123; _session_id=xyz789;"
        local cookie = Cookie.parse(str)
        assert.are.equal(str, cookie.str)
    end)
end)
