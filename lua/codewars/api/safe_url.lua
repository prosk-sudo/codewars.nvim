--- Checks on the address of a request before it is sent. Kept apart from
--- api.urls, which is plain data.
---@class cw.Api.SafeUrl
local M = {}

--- What `path` returns in place of a path it refused. The NUL makes it
--- an address `problem` never lets through, so no request is sent.
M.UNSAFE = "\0unsafe path: "

--- True for one plain path segment: letters, digits, `_`, `-`, `.` and `~`, and not only dots.
---@param value any
---@return boolean
function M.is_segment(value)
    return type(value) == "string" and value:match("^[%w_.~-]+$") ~= nil and value:match("^%.+$") == nil
end

--- Fill a path template, checking every string that goes into it. Ids, slugs,
--- languages and usernames come from Codewars replies or from the user; each
--- must be one plain path segment of letters, digits, `_`, `-`, `.` and `~`.
--- Anything else (`../`, `/`, `?`, a space) could aim the request, cookie
--- included, at a different endpoint, so the whole path is refused instead.
---@param template string a string.format template
---@param ... string|number
---@return string path the path, or one starting with `M.UNSAFE`
function M.path(template, ...)
    local args = { ... }
    for i = 1, select("#", ...) do
        local value = args[i]
        if type(value) == "string" then
            if not M.is_segment(value) then
                return M.UNSAFE .. ("%q cannot be part of %s"):format(value:sub(1, 60), template)
            end
        elseif type(value) ~= "number" then
            return M.UNSAFE .. ("a %s cannot be part of %s"):format(type(value), template)
        end
    end
    return template:format(...)
end

--- Why `url` must not be requested, or nil when it may be. The last check
--- before curl, for every transport.
---@param url any
---@return string? problem
function M.problem(url)
    if type(url) ~= "string" then return "it is not text" end
    local refused = url:match("%z(unsafe path: .*)$")
    if refused then return refused end
    if url:find("[%c%s\\]") then return "it has a space, a control character or a backslash in it" end
    local path = url:gsub("[?#].*$", ""):gsub("%%2[eE]", ".")
    for segment in path:gmatch("[^/]+") do
        if segment == "." or segment == ".." then return "it has a `..` or `.` step in it" end
    end
    return nil
end

return M
