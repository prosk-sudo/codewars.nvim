-- A solution file starts as the kata author's starter code. A modeline in it
-- must not set options in the user's editor unless they opted in.
describe("ui utils.without_modeline", function()
    local ui_utils = require("codewars-ui.utils")
    local config = require("codewars.config")
    local path, was_user, was_global

    before_each(function()
        was_user, was_global = config.user.modeline, vim.go.modeline
        vim.go.modeline = true
        path = vim.fn.tempname() .. ".py"
        vim.fn.writefile({ "def f(): pass", "# vim: set textwidth=33 shiftwidth=7:" }, path)
    end)

    after_each(function()
        config.user.modeline = was_user
        vim.go.modeline = was_global
        pcall(vim.cmd, "silent! bwipeout! " .. vim.fn.fnameescape(path))
        vim.fn.delete(path)
    end)

    local function edit()
        ui_utils.without_modeline(function() vim.cmd("edit " .. vim.fn.fnameescape(path)) end)
        return vim.api.nvim_get_current_buf()
    end

    it("opens the file without applying its modeline, by default", function()
        config.user.modeline = false
        local buf = edit()
        assert.are_not.equal(33, vim.bo[buf].textwidth)
        assert.are_not.equal(7, vim.bo[buf].shiftwidth)
        assert.is_false(vim.bo[buf].modeline)
        -- A reload of the buffer does not read it either.
        vim.cmd("edit!")
        assert.are_not.equal(33, vim.bo[buf].textwidth)
    end)

    it("covers the bufadd and bufload way of opening too", function()
        config.user.modeline = false
        local buf
        ui_utils.without_modeline(function()
            buf = vim.fn.bufadd(path)
            vim.fn.bufload(buf)
        end)
        assert.are_not.equal(33, vim.bo[buf].textwidth)
    end)

    it("puts the global option back, also when loading fails", function()
        config.user.modeline = false
        edit()
        assert.is_true(vim.go.modeline)
        assert.has_error(function() ui_utils.without_modeline(function() error("boom", 0) end) end, "boom")
        assert.is_true(vim.go.modeline)
    end)

    it("applies the modeline when the user turned the option on", function()
        config.user.modeline = true
        local buf = edit()
        assert.equals(33, vim.bo[buf].textwidth)
    end)
end)
