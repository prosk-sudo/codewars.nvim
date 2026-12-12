--- Names from outside the plugin that become a path component: kata slug, language, solution file.
--- No requires on purpose: the cache and the UI both load it, and it must work without config.
---@class cw.SafeName
local M = {}

local SLUG = "^[A-Za-z0-9_%-]+$"
local FILE_NAME = "^[A-Za-z0-9_%-]+%.[A-Za-z0-9]+$"

--- True for a non-empty run of ASCII letters, digits, `_` and `-`: one path component, never `..`.
---@param name any
---@return boolean
function M.is_slug(name)
    return type(name) == "string" and name:match(SLUG) ~= nil
end

--- True for `<slug>.<extension>`, the shape of a solution file name.
---@param name any
---@return boolean
function M.is_file_name(name)
    return type(name) == "string" and name:match(FILE_NAME) ~= nil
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

return M
