-- gcpkg.util -- Pure generic helpers (ZERO platform/domain bus coupling).
-- Internal path representation uses `/` uniformly (supported natively on POSIX & Win32).
local U = {}

function U.path_sep()
    if gcpkg and gcpkg.sys and type(gcpkg.sys.path_sep) == "function" then
        return gcpkg.sys.path_sep()
    end
    return ":"
end

function U.isabs(p)
    local s = tostring(p or "")
    return s:sub(1, 1) == "/" or s:match("^%a:[/\\]") ~= nil
end

function U.join(...)
    local n = select("#", ...)
    local parts = {}
    local isAbs = false
    local drivePrefix = nil
    local sawNonEmpty = false
    for i = 1, n do
        local raw = tostring(select(i, ...) or ""):gsub("\\", "/")
        if raw ~= "" then
            if not sawNonEmpty then
                sawNonEmpty = true
                local drv, rest = raw:match("^(%a:)(.*)$")
                if drv then
                    drivePrefix = drv
                    isAbs = rest:sub(1, 1) == "/"
                    raw = rest
                else
                    isAbs = raw:sub(1, 1) == "/"
                end
            end
            for seg in raw:gmatch("[^/]+") do
                if seg == ".." then
                    if #parts > 0 and parts[#parts] ~= ".." then
                        table.remove(parts)
                    elseif not isAbs then
                        parts[#parts + 1] = seg
                    end
                elseif seg ~= "." then
                    parts[#parts + 1] = seg
                end
            end
        end
    end
    local prefix = (drivePrefix or "") .. (isAbs and "/" or "")
    if not isAbs and not drivePrefix and #parts == 0 and sawNonEmpty then
        return "."
    end
    return prefix .. table.concat(parts, "/")
end

function U.abs(p, base)
    if U.isabs(p) then
        return U.join(p)
    end
    return U.join(base or gcpkg.sys.cwd(), p)
end

-- Pure lexical path normalizer (slashes -> '/', collapses '//', resolves '.' & '..', strips trailing '/').
function U.norm_path(p)
    if type(p) ~= "string" or p == "" then return "" end
    local s = p:gsub("\\", "/"):gsub("/+", "/")
    local drive = s:match("^([A-Za-z]:)/")
    local isAbs = (s:sub(1, 1) == "/")
    local rest = drive and s:sub(4) or (isAbs and s:sub(2) or s)
    local segs = {}
    for seg in rest:gmatch("[^/]+") do
        if seg == ".." then
            if #segs > 0 and segs[#segs] ~= ".." then
                segs[#segs] = nil
            elseif not isAbs and not drive then
                segs[#segs + 1] = ".."
            end
        elseif seg ~= "." and seg ~= "" then
            segs[#segs + 1] = seg
        end
    end
    local out
    if drive then
        out = drive .. "/" .. table.concat(segs, "/")
    elseif isAbs then
        out = "/" .. table.concat(segs, "/")
    else
        out = table.concat(segs, "/")
    end
    if #out > 1 and out:sub(-1) == "/" and not out:match("^[A-Za-z]:/$") then
        out = out:sub(1, -2)
    end
    return out
end

function U.is_within(childPath, rootPath)
    if not childPath or not rootPath or rootPath == "" then return false end
    local c = U.norm_path(tostring(childPath))
    local r = U.norm_path(tostring(rootPath))
    if U.path_sep() == ";" then c = c:lower(); r = r:lower() end
    return c == r or U.startswith(c, r .. "/")
end

function U.rel_path(childPath, rootPath)
    local c = U.norm_path(tostring(childPath or ""))
    local r = U.norm_path(tostring(rootPath or ""))
    if c == r then return "." end
    if U.startswith(c, r .. "/") then return c:sub(#r + 2) end
    return c
end

function U.shquote(s)
    return "'" .. tostring(s or ""):gsub("'", "'\\''") .. "'"
end

function U.basename(p)
    local s = tostring(p or ""):gsub("\\", "/"):gsub("/+$", "")
    return s:match("([^/]+)$") or ""
end

function U.dirname(p)
    local s = tostring(p or ""):gsub("\\", "/"):gsub("/+", "/"):gsub("/$", "")
    if s == "" then
        return U.isabs(p) and "/" or "."
    end
    if s:match("^%a:$") then
        return s .. "/"
    end
    local d = s:match("^(.*)/[^/]+$")
    if not d or d == "" then
        return U.isabs(p) and "/" or "."
    end
    if d:match("^%a:$") then
        return d .. "/"
    end
    return d
end

function U.ext(p)
    return tostring(p):match("%.([%w]+)$") or ""
end

function U.stem(p)
    local b = U.basename(p)
    local e = U.ext(b)
    if e == "" then return b end
    return b:sub(1, #b - #e - 1)
end

function U.split(s, sep)
    s = tostring(s or "")
    local out = {}
    if not sep or sep == "%s+" then
        for piece in s:gmatch("%S+") do out[#out + 1] = piece end
    else
        local start = 1
        while true do
            local a, b = s:find(sep, start, true)
            if not a then
                out[#out + 1] = s:sub(start)
                break
            end
            out[#out + 1] = s:sub(start, a - 1)
            start = b + 1
        end
    end
    return out
end

-- Return true if `s` is a URI (`scheme://...`), never misclassifying Windows `C:\...` drive paths.
function U.is_uri(s)
    s = tostring(s or "")
    if s:match("^[A-Za-z]:[/\\]") then return false end
    return s:match("^[a-z][a-z0-9+%.%-]+://") ~= nil
end

function U.uri_scheme(s)
    if not U.is_uri(s) then return nil end
    return tostring(s):match("^([a-z][a-z0-9+%.%-]+)://")
end

-- Split a PATH / --ports style list safely on both POSIX (`:`) and Windows (`;`),
-- without splitting `scheme://host:port/path` URIs on POSIX `:` (Boundaries #27 & #80).
function U.split_path_list(s)
    s = tostring(s or "")
    if s == "" then return {} end
    local sep = U.path_sep()
    if sep ~= ":" then
        local out = {}
        for _, part in ipairs(U.split(s, sep)) do
            if part ~= "" then out[#out + 1] = part end
        end
        return out
    end
    local out = {}
    local cur = ""
    local inUri = false
    local inAuth = false
    local i = 1
    local len = #s
    while i <= len do
        if not inUri and s:sub(i, i + 2) == "://" and cur:match("^[a-z][a-z0-9+%.%-]+$") then
            cur = cur .. "://"
            inUri = true
            inAuth = true
            i = i + 3
        else
            local ch = s:sub(i, i)
            if inUri and inAuth and ch == "/" then
                inAuth = false
                cur = cur .. ch
                i = i + 1
            elseif ch == ":" and not (inUri and inAuth) then
                if cur ~= "" then out[#out + 1] = cur end
                cur = ""
                inUri = false
                inAuth = false
                i = i + 1
            else
                cur = cur .. ch
                i = i + 1
            end
        end
    end
    if cur ~= "" then out[#out + 1] = cur end
    return out
end

function U.lines(s)
    local out = {}
    for line in tostring(s or ""):gmatch("[^\r\n]+") do
        out[#out + 1] = line
    end
    return out
end

function U.trim(s)
    return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

function U.startswith(s, p)
    return tostring(s or ""):sub(1, #p) == p
end

function U.endswith(s, p)
    p = tostring(p or "")
    if p == "" then return true end
    return tostring(s or ""):sub(-#p) == p
end

function U.contains(list, value)
    if type(list) ~= "table" then return false end
    for _, v in ipairs(list) do
        if v == value then return true end
    end
    return false
end

function U.map(list, fn)
    local out = {}
    for i, v in ipairs(list or {}) do out[i] = fn(v, i) end
    return out
end

function U.filter(list, fn)
    local out = {}
    for _, v in ipairs(list or {}) do
        if fn(v) then out[#out + 1] = v end
    end
    return out
end

function U.concat(...)
    local out = {}
    for i = 1, select("#", ...) do
        for _, v in ipairs(select(i, ...) or {}) do
            out[#out + 1] = v
        end
    end
    return out
end

function U.keys(t)
    local out = {}
    for k in pairs(t or {}) do out[#out + 1] = k end
    table.sort(out, function(a, b) return tostring(a) < tostring(b) end)
    return out
end

function U.sorted_list(t)
    local out = {}
    for _, v in pairs(t or {}) do out[#out + 1] = tostring(v) end
    table.sort(out)
    return out
end

function U.uniq(list)
    local seen, out = {}, {}
    for _, v in ipairs(list or {}) do
        if not seen[v] then
            seen[v] = true
            out[#out + 1] = v
        end
    end
    return out
end

function U.merge(...)
    local out = {}
    for i = 1, select("#", ...) do
        for k, v in pairs(select(i, ...) or {}) do out[k] = v end
    end
    return out
end

function U.reverse(list)
    local out = {}
    for i = #(list or {}), 1, -1 do out[#out + 1] = list[i] end
    return out
end

function U.deepcopy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[U.deepcopy(k)] = U.deepcopy(x) end
    return out
end

function U.sha256(s)
    return gcpkg.sys.sha256_str(tostring(s or ""))
end

function U.short_hash(s, n)
    return U.sha256(s):sub(1, n or 16)
end

-- §9.4 unified canonical encoding & domain-separated SHA-256 (`H(domain, value)`).
function U.canonical_encode(domainOrVal, maybeVal)
    if maybeVal ~= nil then
        return gcpkg.sys.canonical_encode_v1(tostring(domainOrVal)) .. gcpkg.sys.canonical_encode_v1(maybeVal)
    end
    return gcpkg.sys.canonical_encode_v1(domainOrVal)
end

function U.canonical_hash(domain, v)
    return gcpkg.sys.canonical_hash_v1(tostring(domain), v)
end

function U.empty_array(t)
    return gcpkg.sys.empty_array(t)
end

-- Tag a Lua list table as an explicit array (preserves `[]` when empty).
function U.as_array(t)
    if type(t) ~= "table" then return gcpkg.sys.empty_array() end
    return gcpkg.sys.empty_array(t)
end

function U.shellsplit(s)
    local out, cur, quote = {}, "", nil
    local i = 1
    s = tostring(s or "")
    while i <= #s do
        local ch = s:sub(i, i)
        if quote then
            if ch == quote then
                quote = nil
            elseif ch == "\\" and quote == '"' and i < #s then
                i = i + 1
                cur = cur .. s:sub(i, i)
            else
                cur = cur .. ch
            end
        elseif ch == '"' or ch == "'" then
            quote = ch
        elseif ch:match("%s") then
            if cur ~= "" then out[#out + 1] = cur; cur = "" end
        elseif ch == "\\" and i < #s then
            i = i + 1
            cur = cur .. s:sub(i, i)
        else
            cur = cur .. ch
        end
        i = i + 1
    end
    if cur ~= "" then out[#out + 1] = cur end
    return out
end

-- Prepend a non-empty string (or ordered list of strings) onto `env[key]` using `U.path_sep()`.
function U.prepend(env, key, val)
    if type(env) ~= "table" or not key or val == nil then return end
    local sep = U.path_sep()
    if type(val) == "table" then
        for _, item in ipairs(val) do
            if type(item) == "string" and item ~= "" then
                local cur = env[key]
                env[key] = (cur and cur ~= "") and (item .. sep .. cur) or item
            end
        end
        return
    end
    local s = tostring(val)
    if s == "" then return end
    local cur = env[key]
    env[key] = (cur and cur ~= "") and (s .. sep .. cur) or s
end

-- Copy non-empty string key/value entries from `src` into `dst`.
function U.merge_into(dst, src)
    if type(dst) ~= "table" or type(src) ~= "table" then return end
    for k, v in pairs(src) do
        if type(v) == "string" and v ~= "" then dst[k] = v end
    end
end

-- Structured `env` helper supporting §9.2 conflict policies (`exclusive|append|prepend|merge_unique|replace_if_absent`).
function U.make_env_helper(envTbl, opts)
    local sep = U.path_sep()
    local label = (opts and opts.label) or "environment variable"
    local owners = {}
    local helper = {}
    function helper.set(k, v, policy, owner)
        k = tostring(k)
        v = tostring(v)
        policy = policy or "exclusive"
        local cur = envTbl[k]
        if policy == "replace_if_absent" then
            if cur == nil or cur == "" then
                envTbl[k] = v
                owners[k] = owner
            end
        elseif policy == "append" then
            envTbl[k] = (cur and cur ~= "") and (cur .. sep .. v) or v
        elseif policy == "prepend" then
            envTbl[k] = (cur and cur ~= "") and (v .. sep .. cur) or v
        elseif policy == "merge_unique" then
            if not cur or cur == "" then
                envTbl[k] = v
            else
                local parts = U.split_path_list(cur)
                if not U.contains(parts, v) then
                    envTbl[k] = cur .. sep .. v
                end
            end
        elseif policy == "exclusive" then
            if cur ~= nil and cur ~= "" and cur ~= v then
                error("E_ENV_CONFLICT: " .. label .. " '" .. k .. "' conflict between '"
                      .. tostring(owners[k] or "existing") .. "' (" .. tostring(cur)
                      .. ") and '" .. tostring(owner or "provider") .. "' (" .. v .. ")")
            end
            envTbl[k] = v
            owners[k] = owner
        else
            error("E_ENV_CONFLICT: unknown env merge policy '" .. tostring(policy) .. "' for '" .. k .. "'")
        end
    end
    return helper
end

return U
