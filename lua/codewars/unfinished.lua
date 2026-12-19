--- Kata you started and never submitted: a solution file whose kata is not completed in
--- that language and which no longer holds its seeded starter. Starters are not kept, so a
--- fingerprint is recorded in .seeded.json; files without one are listed as unchecked.
local config = require("codewars.config")
local cache_utils = require("codewars.cache.utils")
local backup = require("codewars.cache.backup")
local safe_name = require("codewars.safe_name")

local M = {}

local RECORD = ".seeded.json"

--- Fingerprints from the current algorithm start with this; bare digests are older.
local PRINT_V2 = "v2:"

--- Old fingerprint (whitespace stripped); kept only to compare records already on disk.
---@param text string
---@return string
local function legacy_fingerprint(text)
    return vim.fn.sha256((text:gsub("%s+", "")))
end

--- Ignores indentation, trailing spaces, blank lines and the final newline, so
--- re-indenting a starter does not look like work. Spaces inside a line still count
--- (indentation inside a multi-line string is ignored too, deliberately).
---@param text string
---@return string
function M.fingerprint(text)
    local lines = {}
    for _, line in ipairs(vim.split(text, "\n", { plain = true })) do
        line = vim.trim(line)
        if line ~= "" then lines[#lines + 1] = line end
    end
    return PRINT_V2 .. vim.fn.sha256(table.concat(lines, "\n"))
end

--- Whether `text` is one of the starters `prints` stand for, each print
--- compared by the algorithm that made it.
---@param prints string[]
---@param text string
---@return boolean
local function holds_starter(prints, text)
    local current, legacy = M.fingerprint(text), nil
    for _, known in ipairs(prints) do
        if type(known) == "string" then
            if vim.startswith(known, PRINT_V2) then
                if known == current then return true end
            else
                legacy = legacy or legacy_fingerprint(text)
                if known == legacy then return true end
            end
        end
    end
    return false
end

local function record_path()
    return config.storage.home:joinpath(RECORD)
end

---@class cw.SeededRecord
---@field prints string[] fingerprints of the starters that count as untouched
---@field name string? the kata's name when last opened (the catalogue lacks some kata)
---@field rank_id integer? its rank, likewise
---@field slug string? the kata's slug, for a file whose name does not give it (storage.path)

---@class cw.KataInfo
---@field name string?
---@field rank_id integer?
---@field slug string?

---@return table<string, cw.SeededRecord> by solution file name
local function load()
    local data = cache_utils.read_json(record_path())
    if type(data) ~= "table" then return {} end
    for file_name, rec in pairs(data) do
        -- Early records were a bare list of fingerprints.
        if type(rec) == "table" and rec.prints == nil then rec = { prints = rec } end
        -- Anything else but a file name with a list of starters (`[{}]`, a hand edit) is not on record.
        local usable = type(file_name) == "string" and type(rec) == "table" and type(rec.prints) == "table"
        data[file_name] = usable and rec or nil
    end
    return data
end

local function save(data)
    cache_utils.write_json(record_path(), data)
end

--- `rec` with `info`'s name, rank and slug, keeping its own where `info` has none.
---@param rec cw.SeededRecord
---@param info cw.KataInfo?
---@return cw.SeededRecord
local function with_info(rec, info)
    info = info or {}
    return {
        prints = rec.prints,
        name = info.name or rec.name,
        rank_id = info.rank_id or rec.rank_id,
        slug = info.slug or rec.slug,
    }
end

--- A fresh starter was just written to the file: REPLACES the starters on record.
---@param file_name string
---@param text string
---@param info cw.KataInfo?
function M.seeded(file_name, text, info)
    local data = load()
    local old = data[file_name] or {}
    data[file_name] = with_info(
        { prints = { M.fingerprint(text) }, name = old.name, rank_id = old.rank_id, slug = old.slug }, info)
    save(data)
end

--- :CW reset put a fresh starter in the buffer: ADDS it to the starters on record,
--- since the file keeps its old content until saved and must not then look started.
---@param file_name string
---@param text string
---@param info cw.KataInfo?
function M.reseeded(file_name, text, info)
    local data = load()
    local old = data[file_name] or { prints = {} }
    local fresh = M.fingerprint(text)
    local prints = old.prints
    if not vim.tbl_contains(prints, fresh) then
        prints = vim.list_extend(vim.list_slice(prints), { fresh })
    end
    data[file_name] = with_info({ prints = prints, name = old.name, rank_id = old.rank_id, slug = old.slug }, info)
    save(data)
end

--- A kata opened its existing file. With no record, today's starter is the best guess;
--- a file that differs is listed, which is the safe way to be wrong.
---@param file_name string
---@param starter string|fun(): string the starter, or a maker called only when nothing is on record
---@param info cw.KataInfo?
function M.opened(file_name, starter, info)
    local data = load()
    local rec = data[file_name]
    if rec and not info then return end
    if not rec then
        local text = type(starter) == "function" and starter() or starter
        rec = { prints = { M.fingerprint(text) } }
    end
    data[file_name] = with_info(rec, info)
    save(data)
end

--- A template toggle rewrote the buffer from `before` to `after`. If `before` was an
--- untouched starter, keep both on record: the file may be saved either way round.
---@param file_name string
---@param before string
---@param after string
function M.retemplated(file_name, before, after)
    local data = load()
    local rec = data[file_name]
    if not (rec and holds_starter(rec.prints, before)) then return end
    if holds_starter(rec.prints, after) then return end
    data[file_name] = with_info({
        prints = vim.list_extend(vim.list_slice(rec.prints, 1, #rec.prints), { M.fingerprint(after) }),
        name = rec.name,
        rank_id = rec.rank_id,
        slug = rec.slug,
    })
    save(data)
end

--- Slug and id, per language, of every completed kata.
---@param completed table[]
---@return table<string, true>
local function completed_index(completed)
    local done = {}
    for _, item in ipairs(completed) do
        for _, lang in ipairs(item.completedLanguages or {}) do
            if item.slug then done[item.slug .. "|" .. lang] = true end
            if item.id then done[item.id .. "|" .. lang] = true end
        end
    end
    return done
end

--- Whether a directory entry is a solution file (a regular file or a symlink to
--- one), and its stat. The stat follows links, so its time is the target's.
---@param path string
---@param kind string as vim.fs.dir reports it
---@return boolean is_solution
---@return table? stat
local function solution_file(path, kind)
    if kind ~= "file" and kind ~= "link" then return false end
    local stat = vim.loop.fs_stat(path)
    if kind == "link" then return stat ~= nil and stat.type == "file", stat end
    return true, stat
end

---@param path string
---@return string?
local function read(path)
    local ok, lines = pcall(vim.fn.readfile, path)
    return ok and table.concat(lines, "\n") or nil
end

---@class cw.UnfinishedEntry
---@field key string the kata's slug, or its id for files named that way
---@field lang string language slug
---@field file string file name in storage.home, or its path there when storage.path put it in a folder
---@field mtime integer last changed, in seconds since the epoch
---@field mtime_nsec integer nanoseconds past `mtime`, to order saves within a second
---@field checked boolean false when nothing was on record to check it against
---@field name string? the kata's name, when on record
---@field rank_id integer? its rank, likewise

--- Unfinished kata, most recently changed first.
---@param completed table[] completed kata, as cache.completed holds them
---@return cw.UnfinishedEntry[]
function M.list(completed)
    local home = config.storage.home:absolute()
    if not vim.loop.fs_stat(home) then return {} end

    local lang_of = {}
    for _, l in ipairs(config.langs) do lang_of[l.ft] = l.slug end
    local done = completed_index(completed)
    local record = load()

    local entries = {}
    --- Lists the file at `name` under home unless its kata is done in `lang` or it holds its starter.
    local function consider(name, kind, key, lang)
        if done[key .. "|" .. lang] then return end
        local path = home .. "/" .. name
        local is_solution, stat = solution_file(path, kind)
        if not is_solution then return end
        local rec = record[name]
        local text = rec and read(path)
        if text and holds_starter(rec.prints, text) then return end
        entries[#entries + 1] = {
            key = key,
            lang = lang,
            file = name,
            mtime = stat and stat.mtime.sec or 0,
            mtime_nsec = stat and stat.mtime.nsec or 0,
            checked = rec ~= nil,
            name = rec and rec.name,
            rank_id = rec and rec.rank_id,
        }
    end

    --- The slug on record for `name`, which beats one read off a name storage.path chose.
    local function recorded_slug(name)
        local rec = record[name]
        return type(rec) == "table" and safe_name.is_slug(rec.slug) and rec.slug or nil
    end

    for name, kind in vim.fs.dir(home) do
        local key, ext = name:match("^(.+)%.([^.]+)$")
        -- A cache backup (.seeded.json.bak) lies among the solutions; it is never one of them.
        local lang = ext and not backup.is_backup(name) and lang_of[ext]
        if lang then consider(name, kind, recorded_slug(name) or key, lang) end
    end

    -- A file storage.path put in a folder is known only from the record, so home is never walked.
    for name in pairs(record) do
        local ext = name:match("%.([A-Za-z0-9]+)$")
        local lang = ext and lang_of[ext]
        local slug = recorded_slug(name)
        if lang and slug and name:find("/", 1, true) and safe_name.is_solution_path(name, ext) then
            local stat = vim.loop.fs_lstat(home .. "/" .. name)
            if stat then consider(name, stat.type, slug, lang) end
        end
    end

    table.sort(entries, function(a, b)
        if a.mtime ~= b.mtime then return a.mtime > b.mtime end
        if a.mtime_nsec ~= b.mtime_nsec then return a.mtime_nsec > b.mtime_nsec end
        return a.file < b.file
    end)
    return entries
end

return M
