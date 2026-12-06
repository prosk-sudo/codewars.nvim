--- Request headers for curl, handed over in a file instead of on its command line.
--- A command line can be read by every user on the machine (`ps`, /proc/<pid>/cmdline),
--- and the headers carry the session cookie and the runner token. curl reads
--- `-H @file` since 7.55.0.
---@class cw.Api.HeaderFile
local M = {}

local uv = vim.uv or vim.loop

-- 384 is 0600 (Lua has no octal literals).
local OWNER_ONLY = 384

--- The file's text: one `Name: value` line per header. A line break inside a
--- name or a value would add a header of its own, so it is refused.
---@param headers table<string, string>
---@return string? text, string? err
local function render(headers)
    local names = vim.tbl_keys(headers)
    table.sort(names)
    local lines = {}
    for _, name in ipairs(names) do
        local value = tostring(headers[name])
        if name:find("[\r\n:]") or value:find("[\r\n]") then
            return nil, ("header %s has a line break in it"):format((name:gsub("%c", "?")))
        end
        lines[#lines + 1] = ("%s: %s\n"):format(name, value)
    end
    return table.concat(lines)
end

---@param path string
---@param text string
---@return boolean ok, string? err
local function write_private(path, text)
    local fd, err = uv.fs_open(path, "wx", OWNER_ONLY)
    if not fd then return false, err end
    local ok = true
    local written = 0
    while ok and written < #text do
        local count, write_err = uv.fs_write(fd, text:sub(written + 1), written)
        if not count or count <= 0 then
            ok, err = false, write_err or "short write"
        else
            written = written + count
        end
    end
    local closed, close_err = uv.fs_close(fd)
    if ok and not closed then ok, err = false, close_err end
    if not ok then uv.fs_unlink(path) end
    return ok, err
end

--- The curl arguments that send `headers`, and a function that removes the
--- file behind them. Call `cleanup` once curl has exited, however it ended.
--- No headers means no arguments and no file.
--- On failure `args` is nil: the request must not be sent, and never with the
--- headers put back on the command line.
---@param headers table<string, string>?
---@return string[]? args, fun() cleanup, string? err
function M.args(headers)
    local function nothing() end
    if type(headers) ~= "table" or next(headers) == nil then
        return {}, nothing
    end

    local text, err = render(headers)
    if not text then return nil, nothing, err end

    -- Neovim's own temp directory, which only its owner can enter.
    local path = vim.fn.tempname()
    local ok, write_err = write_private(path, text)
    if not ok then
        return nil, nothing, ("could not write the request headers: %s"):format(tostring(write_err))
    end

    local removed = false
    return { "-H", "@" .. path }, function()
        if removed then return end
        removed = true
        uv.fs_unlink(path)
    end
end

return M
