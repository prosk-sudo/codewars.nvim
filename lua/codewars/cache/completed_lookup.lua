---@alias cw.CompletedLookup table<string, table<string, boolean>> solved kata by slug and by id -> the languages it is solved in

--- What the completed list says is solved, by a kata's slug or id. It is solved in a language
--- only if its `completedLanguages` names it, as in `trainer._completed_keys`.
---@class cw.Cache.CompletedLookup
local M = {}

--- Each kata goes under its slug and its id (a catalogue row has the id for both). A slug or id
--- listed twice gets the languages of both entries; an entry naming none gets an empty set.
---@param items table[] completed items, as `cache.completed` stores them
---@return cw.CompletedLookup
function M.build(items)
    local lookup = {}
    for _, item in ipairs(items) do
        local langs = {}
        if type(item.completedLanguages) == "table" then
            for _, lang in pairs(item.completedLanguages) do langs[lang] = true end
        end
        for _, key in pairs({ slug = item.slug, id = item.id }) do
            lookup[key] = vim.tbl_extend("force", lookup[key] or {}, langs)
        end
    end
    return lookup
end

--- Is the kata solved in any language, or none the list names?
---@param lookup cw.CompletedLookup
---@param key string slug or id
---@return boolean
function M.is_solved(lookup, key)
    return lookup[key] ~= nil
end

---@param lookup cw.CompletedLookup
---@param key string slug or id
---@param lang string? language slug
---@return boolean
function M.solved_in(lookup, key, lang)
    local langs = lookup[key]
    return langs ~= nil and langs[lang] == true
end

--- The slugs and ids solved in `lang`, as a set.
---@param lookup cw.CompletedLookup
---@param lang string language slug
---@return table<string, boolean>
function M.solved_keys(lookup, lang)
    local keys = {}
    for key in pairs(lookup) do
        if M.solved_in(lookup, key, lang) then keys[key] = true end
    end
    return keys
end

return M
