local config = require("codewars.config")
local log = require("codewars.logger")
local safe_name = require("codewars.safe_name")

---@class cw.Storage
local storage = {}

--- Where the solution for `slug` in `lang_slug` lives, relative to
--- storage.home. `storage.path`, when set, returns that path; one that
--- errors, returns no path or one that would leave home is reported and the
--- flat default is used, so a broken function can never stop a kata opening.
---@param slug string
---@param lang_slug string
---@return string
function storage.relative(slug, lang_slug)
    local lang = require("codewars.utils").get_lang(lang_slug)
    assert(lang, "Unsupported language: " .. tostring(lang_slug))
    local rel = ("%s.%s"):format(slug, lang.ft)

    local fn = ((config.user or {}).storage or {}).path
    if type(fn) == "function" then
        local ok, res = pcall(fn, { lang = lang_slug, slug = slug, ext = lang.ft })
        if not ok then
            log.warn(("storage.path failed (%s); using %s"):format(tostring(res), rel))
        elseif type(res) ~= "string" or res == "" then
            log.warn(("storage.path returned no path; using %s"):format(rel))
        -- Without the language's extension two languages could share a file, or a folder open.
        elseif safe_name.is_solution_path(res, lang.ft) then
            rel = res
        else
            log.warn(("storage.path result %q is not <folders>/<name>.%s inside storage.home "
                .. "(plain names of letters, digits, '_', '-', '.'; no '..', no hidden file); using %s")
                :format(res, lang.ft, rel))
        end
    end

    return rel
end

return storage
