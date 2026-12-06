local log = require("codewars.logger")

---@class cw-ui.Utils
local utils = {}

function utils.buf_set_opts(bufnr, options)
    if not vim.api.nvim_buf_is_valid(bufnr) then
        return
    end

    for opt, value in pairs(options) do
        local ok, err = pcall(vim.api.nvim_set_option_value, opt, value, { buf = bufnr })
        if not ok then
            log.error(err)
        end
    end
end

--- Set up a buffer that holds code you write in `lang`: `opts`, then the
--- language's filetype, then the `indent` option's style for it.
---
--- Every such buffer goes through here, so none of them misses the indent
--- style, and in this order because setting a filetype runs its ftplugins:
--- whichever sets the indent options last is the one that holds.
---
--- A real file (a kata's solution) keeps the filetype it detected on
--- opening: setting it again would run its ftplugins, and attach its
--- language server, a second time. Scratch buffers have nothing to detect
--- from, so they get the language's, or none for a language without one.
---@param bufnr integer
---@param lang string codewars language slug
---@param opts table<string, any>? any other buffer options
function utils.set_code_buffer(bufnr, lang, opts)
    if not vim.api.nvim_buf_is_valid(bufnr) then
        return
    end
    utils.buf_set_opts(bufnr, opts or {})

    if vim.bo[bufnr].buftype ~= "" then
        local ft = require("codewars.languages.filetypes").code(lang) or ""
        if ft ~= vim.bo[bufnr].filetype then
            utils.buf_set_opts(bufnr, { filetype = ft })
        end
    end

    local indent = require("codewars.indent")
    local spec = indent.spec_for(lang)
    if spec then
        utils.buf_set_opts(bufnr, indent.buf_options(spec))
    end
end

--- Run `load`, which reads a solution file into a buffer, with modelines off
--- unless the `modeline` option allows them. The file starts as code from the
--- kata's author, and a modeline in it sets options in the user's editor.
--- The buffer made inside takes 'modeline' from the global value, so a later
--- `:edit` of it does not read them either; the global value is put back.
---@generic T
---@param load fun(): T
---@return T
function utils.without_modeline(load)
    if require("codewars.config").user.modeline then
        return load()
    end
    local was = vim.go.modeline
    vim.go.modeline = false
    local ok, result = pcall(load)
    vim.go.modeline = was
    if not ok then
        error(result, 0)
    end
    return result
end

function utils.win_set_opts(winid, options)
    if not vim.api.nvim_win_is_valid(winid) then
        return
    end

    for opt, value in pairs(options) do
        local ok, err =
            pcall(vim.api.nvim_set_option_value, opt, value, { win = winid, scope = "local" })
        if not ok then
            log.error(err)
        end
    end
end

function utils.win_set_winfixbuf(winid)
    if vim.fn.has("nvim-0.10.0") == 1 then
        utils.win_set_opts(winid, { winfixbuf = true })
    end
end

---@param winid number
---@param bufnr number
---@param force? boolean
function utils.win_set_buf(winid, bufnr, force)
    -- A remembered window can outlive its buffer (the menu after :bwipeout):
    -- nvim_win_set_buf would throw, and callers treat this as best-effort.
    if not (winid and vim.api.nvim_win_is_valid(winid) and bufnr and vim.api.nvim_buf_is_valid(bufnr)) then
        return
    end
    if vim.fn.has("nvim-0.10.0") == 1 then
        local ok, wfb = pcall(vim.api.nvim_get_option_value, "winfixbuf", { win = winid })

        if not ok or not wfb then
            vim.api.nvim_win_set_buf(winid, bufnr)
        elseif force then
            utils.win_set_opts(winid, { winfixbuf = false })
            vim.api.nvim_win_set_buf(winid, bufnr)
            utils.win_set_opts(winid, { winfixbuf = true })
        end
    else
        vim.api.nvim_win_set_buf(winid, bufnr)
    end
end

--- Jump to an already-open workspace's tab, if one matches.
---
--- Both workspaces open in their own tab and both must avoid opening a second
--- one for the same thing; only the state list and the identity check differ,
--- so the traversal lives here rather than once per workspace.
---@param list table[] workspaces to scan (e.g. _Cw_state.kumite)
---@param match fun(ws: table): boolean true for the workspace to focus
---@return boolean jumped
function utils.focus_existing_tab(list, match)
    for _, ws in ipairs(list or {}) do
        if ws.winid and vim.api.nvim_win_is_valid(ws.winid) and match(ws) then
            local ok, tabp = pcall(vim.api.nvim_win_get_tabpage, ws.winid)
            if ok then
                pcall(vim.api.nvim_set_current_tabpage, tabp)
                return true
            end
        end
    end
    return false
end

--- Coalesce repeated calls into one, `ms` after the last. Both workspaces
--- redraw their panel on TextChanged, which is far too often to run a full
--- dirty diff; each had its own copy of this flag-and-timer dance.
---@param owner table stores the pending flag (one debounce per owner+key)
---@param key string
---@param ms integer
---@param fn fun()
function utils.debounce(owner, key, ms, fn)
    local flag = "_debounce_" .. key
    if owner[flag] then
        return
    end
    owner[flag] = true
    vim.defer_fn(function()
        if owner[flag] then
            owner[flag] = nil
            fn()
        end
    end, ms)
end

--- Clear a pending debounce, so an immediate call supersedes it.
---@param owner table
---@param key string
function utils.debounce_cancel(owner, key)
    owner["_debounce_" .. key] = nil
end

--- Toggle `modifiable` across a set of buffers. The two workspaces gather
--- their buffer lists differently (five named panes vs a code buffer plus an
--- optional fixture split); only the loop is shared.
---@param bufnrs integer[]
---@param locked boolean
function utils.set_bufs_modifiable(bufnrs, locked)
    for _, bufnr in ipairs(bufnrs or {}) do
        if bufnr and vim.api.nvim_buf_is_valid(bufnr) then
            utils.buf_set_opts(bufnr, { modifiable = not locked })
        end
    end
end

--- Close a workspace buffer, or keep it when its stash never landed.
--- Deleting then would destroy the only remaining copy, so the buffer is
--- handed to the user instead: listed, normal, and renamed.
---@param bufnr integer
---@param rescue_label string? non-nil means keep it under this name
function utils.rescue_or_delete(bufnr, rescue_label)
    if not (bufnr and vim.api.nvim_buf_is_valid(bufnr)) then
        return
    end
    if rescue_label then
        -- Drop the workspace's :w handler (it clears 'modified' without writing). By id: a
        -- group-less nvim_clear_autocmds skips autocmds that are in a group.
        for _, autocmd in ipairs(vim.api.nvim_get_autocmds({ event = "BufWriteCmd", buffer = bufnr })) do
            pcall(vim.api.nvim_del_autocmd, autocmd.id)
        end
        pcall(utils.buf_set_opts, bufnr, { buflisted = true, buftype = "" })
        pcall(vim.api.nvim_buf_set_name, bufnr, rescue_label)
        -- Its :w cleared the flag unwritten; 'modified' makes :bdelete and :q
        -- refuse to drop the only copy.
        pcall(vim.api.nvim_set_option_value, "modified", true, { buf = bufnr })
    else
        vim.api.nvim_buf_delete(bufnr, { force = true, unload = false })
    end
end

function utils.buf_set_lines(bufnr, lines)
    vim.api.nvim_set_option_value("modifiable", true, { buf = bufnr })
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
    vim.api.nvim_set_option_value("modifiable", false, { buf = bufnr })
end

return utils
