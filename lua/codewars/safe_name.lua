--- Names from outside the plugin that become a path component: kata slug, language, solution file.
--- No requires on purpose: the cache and the UI both load it, and it must work without config.
---@class cw.SafeName
local M = {}

local SLUG = "^[A-Za-z0-9_%-]+$"
local FILE_NAME = "^[A-Za-z0-9_%-]+%.[A-Za-z0-9]+$"
local PATH_PART = "^[A-Za-z0-9_.%-]+$"

--- True for a non-empty run of ASCII letters, digits, `_` and `-`: one path component, never `..`.
---@param name any
---@return boolean
function M.is_slug(name)
    return type(name) == "string" and name:match(SLUG) ~= nil
end

--- The key a kata from Codewars goes by here: its slug when that can name a file, else its id.
--- Some real slugs cannot ("usd-equals->-cny"); nil when neither can.
---@param item { slug: any, id: any }
---@return string?
function M.kata_key(item)
    if M.is_slug(item.slug) then return item.slug end
    if M.is_slug(item.id) then return item.id end
    return nil
end

--- True for `<slug>.<extension>`, the shape of a solution file name.
---@param name any
---@return boolean
function M.is_file_name(name)
    return type(name) == "string" and name:match(FILE_NAME) ~= nil
end

--- True for a path that stays under the directory it is joined to: relative, and every
--- `/`-separated part a non-empty run of letters, digits, `_`, `-` and `.`, never `.` or `..`.
---@param path any
---@return boolean
function M.is_rel_path(path)
    if type(path) ~= "string" then return false end
    for part in (path .. "/"):gmatch("([^/]*)/") do
        if part == "." or part == ".." or not part:match(PATH_PART) then return false end
    end
    return true
end

--- True for a safe relative path (`is_rel_path`) whose last part is `<name>.<ext>` and not a hidden
--- file (`.py`, `.x.py`), which :CW unfinished would not list; with `ext` given, it must be that one.
---@param path any
---@param ext string?
---@return boolean
function M.is_solution_path(path, ext)
    if not M.is_rel_path(path) then return false end
    local e = path:match("[^/]+$"):match("^[^.].*%.([A-Za-z0-9]+)$")
    return e ~= nil and (ext == nil or e == ext)
end

return M
