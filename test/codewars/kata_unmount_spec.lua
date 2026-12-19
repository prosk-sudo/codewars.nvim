-- The close path of the REAL codewars-ui/kata.lua. The review found four
-- ways it lost work or leaked: a slug-keyed WinClosed augroup that a
-- second-language mount wiped, a force-delete of the solution buffer with
-- unsaved edits, previous-language buffers left behind by change_lang,
-- and a stale change_lang reply overwriting a later choice.
describe("Kata close lifecycle", function()
    local P = require("plenary.path")
    local tmp = vim.fn.tempname()
    vim.fn.mkdir(tmp, "p")

    package.loaded["codewars.config"] = {
        user = { keys = { toggle = { "q" } }, testcase = { open_on_enter = false }, templates = { solution = {} } },
        lang = "python",
        langs = require("codewars.config.langs"),
        storage = { home = P:new(tmp), cache = P:new(tmp) },
    }
    package.loaded["codewars.logger"] = {
        info = function() end, warn = function() end, error = function() end,
        err = function() end, debug = function() end,
    }
    package.loaded["codewars.cache.session"] = { get = function() end, save = function() end, delete = function() end }

    -- Scripted train.start: callbacks are captured so a test can fire them
    -- in any order.
    local pending = {}
    package.loaded["codewars.api.train"] = {
        start = function(_, lang, cb) pending[#pending + 1] = { lang = lang, cb = cb } end,
    }

    package.loaded["codewars-ui.kata"] = nil
    local Kata = require("codewars-ui.kata")
    _Cw_state = _Cw_state or {}
    _Cw_state.katas = _Cw_state.katas or {}

    local n = 0
    --- A kata with a real file-backed solution buffer in its own tab.
    local function open(lang)
        n = n + 1
        local kata = Kata:new("close-kata-" .. n, lang or "python")
        kata.kata_id = "kid" .. n
        kata.setup_code = "def f(x):\n    return x"
        kata:create_buffer()
        kata:autocmds()
        table.insert(_Cw_state.katas, kata)
        return kata
    end

    local function wait_gone(bufnr)
        vim.wait(500, function() return not vim.api.nvim_buf_is_valid(bufnr) end)
    end

    before_each(function() pending = {} end)
    -- Here, not at the end of a test: a failed assert would leak storage.path into the next one.
    after_each(function() package.loaded["codewars.config"].user.storage = nil end)

    -- change_lang is schedule-wrapped: wait for its train.start to land.
    local function switch(kata, lang)
        local want = #pending + 1
        kata:change_lang(lang)
        vim.wait(500, function() return #pending >= want end)
        assert.are.equal(want, #pending, "change_lang never reached train.start")
    end

    it("keys the cleanup augroup by window, so a second language keeps the first's handler", function()
        local a = open("python")
        local b = open("ruby")
        local function handlers(k)
            return #vim.api.nvim_get_autocmds({ event = "WinClosed", pattern = tostring(k.winid) })
        end
        assert.are.equal(1, handlers(a), "first kata lost its WinClosed handler")
        assert.are.equal(1, handlers(b))
        a:unmount(); b:unmount()
        wait_gone(a.bufnr); wait_gone(b.bufnr)
    end)

    it("writes unsaved solution edits to the file before removing the buffer", function()
        local kata = open()
        local path = kata.file:absolute()
        vim.api.nvim_buf_set_lines(kata.bufnr, 0, -1, false, { "def f(x):", "    return x * 2  # typed, never :w'd" })
        assert.is_true(vim.bo[kata.bufnr].modified)
        local buf = kata.bufnr
        kata:unmount()
        wait_gone(buf)
        assert.is_false(vim.api.nvim_buf_is_valid(buf))
        assert.truthy(table.concat(vim.fn.readfile(path), "\n"):find("return x %* 2"))
    end)

    it("keeps the buffer, listed, when the edits cannot be written", function()
        local kata = open()
        local path = kata.file:absolute()
        vim.api.nvim_buf_set_lines(kata.bufnr, 0, -1, false, { "def f(x):", "    return 'unsaveable'" })
        vim.fn.setfperm(path, "r--r--r--")
        local buf = kata.bufnr
        kata:unmount()
        vim.wait(300)
        assert.is_true(vim.api.nvim_buf_is_valid(buf), "buffer with unsaved edits was deleted")
        assert.is_true(vim.bo[buf].buflisted)
        assert.is_true(vim.bo[buf].modified)
        assert.is_nil(table.concat(vim.fn.readfile(path), "\n"):find("unsaveable", 1, true))
        vim.fn.setfperm(path, "rw-r--r--")
        vim.api.nvim_buf_delete(buf, { force = true })
    end)

    it("removes the buffers earlier language switches left behind", function()
        local kata = open("python")
        local first = kata.bufnr
        switch(kata,"ruby")
        pending[1].cb({ solutionId = "s2", projectId = "p" })
        vim.wait(200, function() return kata.bufnr ~= first end)
        assert.are_not.equal(first, kata.bufnr)
        assert.is_true(vim.api.nvim_buf_is_valid(first), "old buffer should linger until close")
        local second = kata.bufnr
        kata:unmount()
        wait_gone(second)
        vim.wait(200, function() return not vim.api.nvim_buf_is_valid(first) end)
        assert.is_false(vim.api.nvim_buf_is_valid(first), "old language buffer leaked")
    end)

    it("ignores a stale language reply that lands after a newer choice", function()
        local kata = open("python")
        switch(kata,"go")
        switch(kata,"ruby")
        assert.are.equal(2, #pending)
        -- ruby answers first, then the OLDER go request.
        pending[2].cb({ solutionId = "ruby-sol", projectId = "p" })
        vim.wait(200, function() return kata.lang == "ruby" end)
        pending[1].cb({ solutionId = "go-sol", projectId = "p" })
        vim.wait(100)
        assert.are.equal("ruby", kata.lang)
        assert.are.equal("ruby-sol", kata.solution_id)
        local buf = kata.bufnr
        kata:unmount()
        wait_gone(buf)
    end)

    -- A failed switch puts the previous session back whole. That includes a
    -- submit held for that session's registration: the user was told it
    -- would go through on its own.
    it("keeps a waiting submit when a language switch fails part-way", function()
        local kata = open("python")
        kata._notify_pending, kata._submit_queued = 1, true
        switch(kata, "no-such-language") -- fails after the session fields are rewritten
        pending[1].cb({ solutionId = "s2", projectId = "p" })
        vim.wait(100)
        assert.are.equal("python", kata.lang)
        assert.are.equal(1, kata._notify_pending)
        assert.is_true(kata._submit_queued)
        local buf = kata.bufnr
        kata:unmount()
        wait_gone(buf)
    end)

    -- A rolled-back switch leaves the user in their old language; :CW recent must say so too.
    describe("and :CW recent", function()
        local recent = require("codewars.cache.recent")

        local function history_of(kata)
            return vim.tbl_map(function(e) return e.lang end, vim.tbl_filter(function(e)
                return e.slug == kata.slug
            end, recent.get()))
        end

        it("records the new language once the switch has succeeded", function()
            local kata = open("python")
            recent.record(kata)
            switch(kata, "ruby")
            pending[1].cb({ solutionId = "s2", projectId = "p" })
            vim.wait(300, function() return kata.lang == "ruby" end)
            assert.are.equal("ruby", kata.lang)
            assert.are.same({ "ruby", "python" }, history_of(kata))
            local buf = kata.bufnr
            kata:unmount()
            wait_gone(buf)
        end)

        it("leaves the history as it was when loading the target buffer fails", function()
            local kata = open("python")
            recent.record(kata)
            switch(kata, "ruby")
            vim.fn.bufadd = function() return 0 end -- the target buffer cannot be made
            pending[1].cb({ solutionId = "s2", projectId = "p" })
            vim.wait(200)
            vim.fn.bufadd = nil
            assert.are.equal("python", kata.lang, "the switch was not rolled back")
            assert.are.same({ "python" }, history_of(kata), "a rolled-back switch was recorded")
            local buf = kata.bufnr
            kata:unmount()
            wait_gone(buf)
        end)
    end)

    it("drops a language reply that arrives after the kata closed", function()
        local kata = open("python")
        switch(kata,"go")
        local buf = kata.bufnr
        kata:unmount()
        wait_gone(buf)
        local ok = pcall(pending[1].cb, { solutionId = "go-sol", projectId = "p" })
        vim.wait(100)
        assert.is_true(ok)
        assert.are.equal("python", kata.lang)
    end)

    it("switches language into a storage.path folder that does not exist yet", function()
        local cfg = package.loaded["codewars.config"]
        cfg.user.storage = { path = function(ctx) return ("%s/%s.%s"):format(ctx.lang, ctx.slug, ctx.ext) end }
        local kata = open("python")
        assert.are.equal(tmp .. "/python/" .. kata.slug .. ".py", kata.file:absolute())
        local first = kata.bufnr
        switch(kata, "ruby")
        pending[#pending].cb({ solutionId = "s", projectId = "p" })
        vim.wait(200, function() return kata.bufnr ~= first end)
        assert.are.equal(tmp .. "/ruby/" .. kata.slug .. ".rb", kata.file:absolute())
        assert.is_true(kata.file:exists())
        local buf = kata.bufnr
        kata:unmount()
        wait_gone(buf)
    end)

    local LAYOUTS = {
        { "%s/%s.%s", "python/%s.py", "ruby/%s.rb" },
        { "kyu-6/%s/%s.v2.%s", "kyu-6/python/%s.v2.py", "kyu-6/ruby/%s.v2.rb" },
    }
    for _, layout in ipairs(LAYOUTS) do
        it(("switches language after picking a storage.path folder file (%s)"):format(layout[1]), function()
            local cfg = package.loaded["codewars.config"]
            cfg.user.storage = { path = function(ctx) return layout[1]:format(ctx.lang, ctx.slug, ctx.ext) end }
            n = n + 1
            local slug = "close-kata-" .. n
            local picked = layout[2]:format(slug)
            vim.fn.mkdir(vim.fs.dirname(tmp .. "/" .. picked), "p")
            vim.fn.writefile({ "def f(x):", "    return 2" }, tmp .. "/" .. picked)
            local kata = Kata:new(slug, "python", { file = picked })
            kata.kata_id = "kid" .. n
            kata.setup_code = "def f(x):\n    return x"
            kata:create_buffer()
            kata:autocmds()
            table.insert(_Cw_state.katas, kata)
            assert.are.equal(picked, kata._file_name)

            local first = kata.bufnr
            switch(kata, "ruby")
            pending[#pending].cb({ solutionId = "s", projectId = "p" })
            vim.wait(200, function() return kata.bufnr ~= first end)
            assert.are.equal("ruby", kata.lang)
            assert.are.equal(tmp .. "/" .. layout[3]:format(slug), kata.file:absolute())
            assert.is_nil(kata:_unsafe_name())
            local buf = kata.bufnr
            kata:unmount()
            wait_gone(buf)
        end)
    end
end)
