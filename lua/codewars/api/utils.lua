local curl = require("plenary.curl")
local safe_url = require("codewars.api.safe_url")
local log = require("codewars.logger")
local headers = require("codewars.api.headers")
local httpdate = require("codewars.api.httpdate")
local urls = require("codewars.api.urls")

---@class cw.err
---@field code? integer
---@field status? integer
---@field msg string
---@field lvl? integer

---@class cw.Api.Utils
local utils = {}

--- Lua pattern matching a Codewars id: 24 hex characters. Unanchored, so
--- callers can embed it (`"/kumite/(" .. HEX24 .. ")"`) or anchor it
--- themselves. Was typed out by hand in three modules; one copy means the
--- three cannot drift.
utils.HEX24 = ("%x"):rep(24)

---@param endpoint string
---@param opts? table
function utils.post(endpoint, opts)
    local options = vim.tbl_deep_extend("force", {
        endpoint = endpoint,
    }, opts or {})

    return utils.curl("post", options)
end

---@param endpoint string
---@param opts? table
function utils.get(endpoint, opts)
    local options = vim.tbl_deep_extend("force", {
        endpoint = endpoint,
    }, opts or {})

    return utils.curl("get", options)
end

---@param endpoint string
---@param opts? table
function utils.put(endpoint, opts)
    local options = vim.tbl_deep_extend("force", {
        endpoint = endpoint,
    }, opts or {})

    return utils.curl("put", options)
end

---@param endpoint string
---@param opts? table
function utils.delete(endpoint, opts)
    local options = vim.tbl_deep_extend("force", {
        endpoint = endpoint,
    }, opts or {})

    return utils.curl("delete", options)
end

--- Pull a header out of plenary's raw header list ("Key: value" strings).
---@param hdrs string[]?
---@param name string
---@return string?
function utils.header_value(hdrs, name)
    if type(hdrs) ~= "table" then return nil end
    local want = name:lower()
    for _, line in ipairs(hdrs) do
        local k, v = tostring(line):match("^([^:]+):%s*(.*)$")
        if k and k:lower() == want then
            return (v:gsub("%s+$", ""))
        end
    end
    -- Explicit: falling off the end returns ZERO values, and callers wrap
    -- this in tonumber(), which throws on no argument at all.
    return nil
end

--- Seconds to wait, from a `Retry-After` value: seconds or an HTTP-date (RFC 9110 10.2.3).
--- A date is counted from `now`; one already past is 0.
---@param raw string? the header value
---@param now? integer epoch seconds, default os.time()
---@return number? seconds nil when the value is neither form
function utils.parse_retry_after(raw, now)
    if type(raw) ~= "string" then return nil end
    local seconds = tonumber(raw)
    if seconds then return seconds end

    now = now or os.time()
    local at = httpdate.parse(raw, now)
    if not at then return nil end
    return math.max(0, at - now)
end

utils.MAX_BACKOFF_MS = 60000
utils.BASE_BACKOFF_MS = 500
utils.MAX_EXP_BACKOFF_MS = 8000
-- A synchronous retry blocks the editor outright, so it never honors a long
-- Retry-After in full. Async retries are free to wait the whole thing.
utils.MAX_SYNC_WAIT_MS = 5000

--- How long to wait before retrying. A 429 usually carries Retry-After and
--- the server knows its own limit better than we do; otherwise back off
--- exponentially rather than charging straight back into the same wall.
---
--- `attempt` is how many retries have ALREADY happened (0 on the first).
--- It is passed explicitly rather than derived from the remaining-tries
--- counter: that counter shrinks on every recursion, so deriving from it
--- made every wait the same 500ms and the backoff never actually grew.
---@param err table?
---@param attempt integer? retries already performed, 0-based
---@return integer milliseconds
function utils.retry_delay_ms(err, attempt)
    local after = tonumber(err and err.retry_after)
    if after and after > 0 then
        return math.min(math.floor(after * 1000), utils.MAX_BACKOFF_MS)
    end

    local base = math.min(
        utils.BASE_BACKOFF_MS * (2 ^ math.max(0, attempt or 0)),
        utils.MAX_EXP_BACKOFF_MS
    )

    -- Retry-After was unreadable but asked for a wait, so start from the
    -- longest backoff rather than the shortest.
    if err and err.retry_after_raw and not after then
        base = utils.MAX_EXP_BACKOFF_MS
    end

    -- Jitter. The cache build fires a batch of requests together, so without
    -- it every worker in a 429'd batch wakes at the identical moment and
    -- replays the same burst into the same limiter window.
    --
    -- Clamped AFTER jittering: applying the spread to an already-capped base
    -- let the result exceed the cap by 25%, which makes MAX_EXP_BACKOFF_MS
    -- not actually a maximum.
    local jittered = base * (0.75 + math.random() * 0.5)
    return math.floor(math.min(jittered, utils.MAX_EXP_BACKOFF_MS))
end

function utils.curl(method, params)
    local params_cpy = vim.deepcopy(params)

    -- `compressed` is left to plenary's default (true off Windows): Codewars
    -- HTML compresses ~8x, and the cache build pulls hundreds of search
    -- pages through here. It was pinned to false with no recorded reason.
    params = vim.tbl_deep_extend("force", {
        headers = headers.get(),
        retry = 3,
        endpoint = "",
    }, params or {})

    -- `redirect_url` is set only by the redirect handling below.
    local url = params.redirect_url or (urls.base .. params.endpoint)

    if type(params.body) == "table" then
        params.body = vim.json.encode(params.body)
    end

    local tries = params.retry
    -- Carried across recursions so the backoff can actually grow. plenary
    -- ignores opt keys it does not know, same as the `endpoint` key above.
    local attempt = params.retry_attempt or 0
    -- A 429 means the request was REFUSED, so repeating it is normally safe.
    -- "Normally" is not good enough for a POST that registers a solve,
    -- publishes a kata or saves a draft: we cannot prove the server did no
    -- work before refusing, and a duplicate there is user-visible. Before
    -- this change nothing retried a 429 at all, so auto-retrying every
    -- mutating call would be new exposure introduced by a rate-limit fix.
    -- GET retries automatically; anything else must opt in explicitly with
    -- retry_rate_limited = true.
    local retry_rate_limited = params.retry_rate_limited
    if retry_rate_limited == nil then
        retry_rate_limited = (method == "get")
    end

    -- Optional cancellation hook: a caller that fires requests in batches
    -- (the cache build) sets this so that once it has given up, the other
    -- in-flight requests stop retrying instead of waiting out their backoffs
    -- and hammering a server that is already refusing us.
    local cancelled = params.cancelled

    local function should_retry(err)
        if not err or tries <= 0 then return false end
        if cancelled and cancelled() then return false end
        if err.rate_limited then return retry_rate_limited end
        return err.status ~= nil and err.status >= 500
    end

    -- plenary calls error() from the job's exit handler when curl itself
    -- fails (DNS, refused connection, timeout) unless on_error is given.
    -- Without it the `out.exit ~= 0` branch in handle_res was unreachable
    -- and async callers simply never heard back: spinners spun forever.
    local function failed_out(e)
        return { exit = e.exit or 1, status = 0, headers = {}, body = "", stderr = e.stderr }
    end

    -- The headers carry the session cookie, so curl reads them from a file
    -- rather than its command line (see api.header_file). plenary only knows
    -- how to pass headers as arguments, hence `raw`.
    local header_args, drop_headers, header_err = require("codewars.api.header_file").args(params.headers)
    params.headers = nil
    params.raw = vim.list_extend({}, params.raw or {})
    vim.list_extend(params.raw, header_args or {})
    -- plenary always passes -L, which re-sends these headers wherever a
    -- redirect points. Turned off again here; follow_redirect does it instead,
    -- one checked hop at a time (see api.redirect).
    table.insert(params.raw, "--no-location")
    -- curl must not read [] and {} in the address as patterns (`r[]=8`).
    table.insert(params.raw, "-g")

    --- The request to send next when `out` is a redirect that stays on the
    --- site, or an error when it is one that must not be followed.
    ---@return table? next_params, cw.err? refused
    local function follow_redirect(out)
        local redirect = require("codewars.api.redirect")
        if type(out) ~= "table" or out.exit ~= 0 or not redirect.is_redirect(out.status) then
            return nil
        end
        local location = utils.header_value(out.headers, "location")
        if not location then return nil end

        local hops = params.redirect_hops or 0
        local target, why = redirect.target(url, location)
        if target and hops >= redirect.MAX_HOPS then
            target, why = nil, "there were too many in a row"
        end
        if not target then
            return nil, redirect.refused(out.status, why)
        end

        local next_params = vim.deepcopy(params_cpy)
        next_params.redirect_url = target
        next_params.redirect_hops = hops + 1
        -- As curl does with -L and an explicit method: the method is kept,
        -- the body is dropped unless the status says to repeat it.
        if not redirect.keeps_body(out.status) then next_params.body = nil end
        return next_params
    end

    -- Checked last, so a redirect target goes through it too.
    local url_problem = safe_url.problem(url)
    if url_problem then
        drop_headers()
        local unsafe = { msg = "Request not sent, its address is unsafe: " .. url_problem, unsafe_url = true }
        if params.callback then
            vim.schedule_wrap(params.callback)(nil, unsafe)
            return
        end
        return nil, unsafe
    end

    if params.callback then
        local cb = vim.schedule_wrap(params.callback)
        params.callback = function(out, _)
            drop_headers()
            local next_params, refused = follow_redirect(out)
            if refused then return cb(out.body, refused) end
            -- plenary calls back from curl's exit handler, a fast event: the next hop writes its
            -- header file with vim.fn.tempname, which may only run from the main loop.
            if next_params then return vim.schedule(function() utils.curl(method, next_params) end) end
            local res, err = utils.handle_res(out)

            if should_retry(err) then
                local wait = utils.retry_delay_ms(err, attempt)
                log.debug(("retry %d in %dms"):format(tries, wait))
                params_cpy.retry = tries - 1
                params_cpy.retry_attempt = attempt + 1
                vim.defer_fn(function()
                    -- Re-checked after the wait: the caller may have given
                    -- up while we were backing off.
                    if cancelled and cancelled() then return cb(res, err) end
                    utils.curl(method, params_cpy)
                end, wait)
            else
                cb(res, err)
            end
        end
        params.on_error = function(e)
            params.callback(failed_out(e))
        end

        -- plenary's Job:new raises ("Executable not found") BEFORE the job
        -- runs, so on_error never sees a missing curl; route that through
        -- the same callback rather than letting it propagate into the UI.
        if not header_args then
            return params.callback(failed_out({ exit = 1, stderr = header_err }))
        end
        local ok, spawn_err = pcall(curl[method], url, params)
        if not ok then
            params.callback(failed_out({ exit = 127, stderr = tostring(spawn_err) }))
        end
    else
        local failure
        params.on_error = function(e) failure = e end
        local ok, out
        if header_args then
            ok, out = pcall(curl[method], url, params)
            if not ok then failure = { exit = 127, stderr = tostring(out) } end
        else
            failure = { exit = 1, stderr = header_err }
        end
        drop_headers()
        if failure then out = failed_out(failure) end
        local next_params, refused = follow_redirect(out)
        if refused then return out.body, refused end
        if next_params then return utils.curl(method, next_params) end
        local res, err = utils.handle_res(out)

        if should_retry(err) then
            -- Clamped: this blocks the UI thread, and Retry-After is
            -- server-controlled, so an unclamped wait would let the remote
            -- freeze the editor for a minute at a time.
            local wait = math.min(utils.retry_delay_ms(err, attempt), utils.MAX_SYNC_WAIT_MS)
            log.debug(("retry %d in %dms (sync)"):format(tries, wait))
            vim.wait(wait)
            params_cpy.retry = tries - 1
            params_cpy.retry_attempt = attempt + 1
            return utils.curl(method, params_cpy)
        else
            return res, err
        end
    end
end

--- Decode-option policy for every Codewars JSON boundary: null object
--- fields become plain nil (never vim.NIL — the "compare userdata with
--- number" bug class); array nulls stay vim.NIL so sequences keep their
--- length. cache/utils.read_json mirrors these options inline (the cache
--- layer stays free of api dependencies).
utils.DECODE_OPTS = { luanil = { object = true } }

--- pcall-wrapped vim.json.decode with the shared option policy.
---@param str string
---@return boolean ok, any decoded_or_err
function utils.decode_json(str)
    return pcall(vim.json.decode, str, utils.DECODE_OPTS)
end

local SECRET_HEADERS = {
    ["set-cookie"] = true,
    ["cookie"] = true,
    ["authorization"] = true,
    ["x-csrf-token"] = true,
}

--- A copy of a response that is safe to show in the debug log. A reply can
--- carry a fresh session cookie (Set-Cookie), a CSRF token (the page's meta
--- tag) or a runner token (the authorize reply), and the debug log ends up in
--- notifications, `:messages` and pasted bug reports.
---@param out any a plenary response
---@return any
function utils.redacted(out)
    if type(out) ~= "table" then return out end
    local copy = vim.tbl_extend("force", {}, out)

    if type(out.headers) == "table" then
        copy.headers = {}
        for i, line in ipairs(out.headers) do
            local name = tostring(line):match("^([^:]+):")
            if name and SECRET_HEADERS[vim.trim(name):lower()] then
                line = name .. ": [hidden]"
            end
            copy.headers[i] = line
        end
    end

    if type(out.body) == "string" then
        local body = out.body
        -- <meta name="csrf-token" content="...">, either attribute order.
        body = body:gsub('(<meta[^>]-csrf%-token[^>]-content=["\'])[^"\']*', "%1[hidden]")
        body = body:gsub('(<meta[^>]-content=["\'])[^"\']*(["\'][^>]-csrf%-token)', "%1[hidden]%2")
        -- {"token":"..."} from /api/v1/runner/authorize, and anything named like it.
        body = body:gsub('("[%w_]-[Tt]oken"%s*:%s*")[^"]*', "%1[hidden]")
        copy.body = body
    end
    return copy
end

---@private
---@return table?, cw.err?
function utils.handle_res(out)
    local res, err

    -- Only built when it will be shown: this runs for every response.
    if require("codewars.config").debug then
        log.debug(utils.redacted(out))
    end

    if not out then
        return nil, { msg = "No response received" }
    end

    if out.exit ~= 0 then
        err = {
            code = out.exit,
            msg = "curl failed",
        }
    elseif out.status == 429 then
        -- Rate limited. Codewars publishes no limit, so the only reliable
        -- signal is this response; carry Retry-After through so the retry
        -- waits the amount the server asked for.
        local retry_after = utils.header_value(out.headers, "retry-after")
        err = {
            code = 0,
            status = 429,
            rate_limited = true,
            retry_after = utils.parse_retry_after(retry_after),
            -- Kept even when unparseable: the backoff tells an unreadable wait from none.
            retry_after_raw = retry_after,
            -- This text is only ever SEEN once retrying is over (budget
            -- exhausted, or a mutating request that does not retry), so it
            -- must not promise a retry that is not coming.
            msg = "Codewars is rate limiting requests. Wait a minute and try again.",
        }
    elseif out.status == 401 or out.status == 403 then
        err = {
            code = 0,
            status = out.status,
            msg = "Session expired or invalid. Run :CW cookie to re-authenticate.",
            auth = true,
        }
    elseif out.status >= 300 then
        local ok, msg = pcall(function()
            local dec = vim.json.decode(out.body, utils.DECODE_OPTS)
            if dec.reason then
                return dec.reason
            end
            if dec.error then
                return dec.error
            end
            return "unknown error"
        end)

        -- `reason` / `error` are not always strings (a 422 can carry
        -- {"reason": {"field": "title"}}); concatenating a table raised
        -- inside the callback instead of returning an error.
        if ok and type(msg) ~= "string" then
            msg = vim.inspect(msg)
        end
        res = out.body
        err = {
            code = 0,
            status = out.status,
            msg = "http error " .. out.status .. (ok and ("\n\n" .. msg) or ""),
        }
    else
        local ok, decoded = utils.decode_json(out.body)
        if ok then
            res = decoded
        else
            res = out.body
        end
    end

    return res, err
end

return utils
