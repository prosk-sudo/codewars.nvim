--- Redirects are followed here, not by curl. curl's `-L` re-sends the request's
--- custom headers to wherever the reply points: the CSRF token always, and the
--- session cookie too before curl 7.83. Following by hand means every hop is
--- checked first, and a redirect that leaves the site is refused.
---@class cw.Api.Redirect
local M = {}

M.MAX_HOPS = 5

local FOLLOWED = { [301] = true, [302] = true, [303] = true, [307] = true, [308] = true }
-- curl re-sends the body only on these two; the others drop it.
local KEEPS_BODY = { [307] = true, [308] = true }

---@param status integer?
---@return boolean
function M.is_redirect(status)
    return FOLLOWED[status] == true
end

---@param status integer?
---@return boolean
function M.keeps_body(status)
    return KEEPS_BODY[status] == true
end

--- Scheme, host and port of an absolute URL, lowercased: `https://www.codewars.com`.
---@param url string
---@return string? origin
function M.origin(url)
    local scheme, authority = url:match("^(%a[%w+.-]*)://([^/?#]*)")
    if not scheme or authority == "" then return nil end
    -- `user@host` would let `https://www.codewars.com@evil.example/` pass for the site.
    if authority:find("@", 1, true) then return nil end
    return (scheme .. "://" .. authority):lower()
end

--- Where a `Location` header leads from `from`, if it stays on the same site.
--- Only an absolute URL with the same scheme, host and port, or a path starting
--- with one `/`, is followed.
---@param from string absolute URL of the request that was redirected
---@param location string? the Location header's value
---@return string? url, string? why not
function M.target(from, location)
    local origin = M.origin(from)
    if not origin then return nil, "the request had no site to stay on" end
    if type(location) ~= "string" then return nil, "the redirect named no address" end
    location = vim.trim(location)
    if location == "" or location:find("[%c%s\\]") then
        return nil, "the redirect's address is malformed"
    end

    if location:sub(1, 1) == "/" and location:sub(2, 2) ~= "/" then
        return origin .. location
    end
    local to = M.origin(location)
    if not to then return nil, "the redirect's address is malformed" end
    if to ~= origin then
        return nil, ("it leads to another site (%s)"):format(to)
    end
    return location
end

--- The error for a redirect that was not followed.
---@param status integer
---@param why string
---@return cw.err
function M.refused(status, why)
    return {
        status = status,
        redirect_refused = true,
        msg = ("Codewars answered with a redirect that was not followed: %s."):format(why),
    }
end

return M
