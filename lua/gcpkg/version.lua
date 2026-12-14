-- gcpkg.version -- Deterministic multi-segment numeric+lexical version comparator
-- and range evaluator (Boundary #62).
-- Handles semver (`1.2.3`), OpenSSL letter suffixes (`1.1.1w`), date versions
-- (`20240722.0`), dashed versions (`76-1`), prefixed tags (`vulkan-sdk-1.3.296.0`),
-- and pre-releases (`2.0.0-rc1 < 2.0.0`).
local M = {}

local function strip_prefix(s)
    s = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")
    -- Strip common non-numeric tag prefixes like "v1.2.3" or "vulkan-sdk-1.3.296.0"
    local numStart = s:find("%d")
    if numStart and numStart > 1 then
        local pre = s:sub(1, numStart - 1)
        if pre == "v" or pre == "V" or pre:sub(-1) == "-" or pre:sub(-1) == "_" then
            s = s:sub(numStart)
        end
    end
    return s
end

-- Tokenize into alternating numeric/alpha segments plus pre-release flag.
-- Pre-release identifiers (`-alpha`, `-beta`, `-rc`, `~rc`) sort BEFORE the
-- corresponding release; letter patch suffixes directly attached to digits
-- (`1.1.1w`) sort AFTER `1.1.1` and BEFORE `1.1.2`.
local function tokenize(raw)
    local s = strip_prefix(raw)
    -- Drop build metadata `+...`
    s = s:gsub("%+.*$", "")
    local mainPart, prePart = s:match("^([^~%-]+)[~%-](.+)$")
    local isPrerelease = false
    if mainPart and prePart then
        -- Distinguish `76-1` (numeric patch) from `2.0.0-rc1` (prerelease)
        if prePart:match("^%a") then
            s = mainPart
            isPrerelease = true
        end
    end
    local toks = {}
    local i = 1
    while i <= #s do
        local a, b = s:find("^%d+", i)
        if a then
            toks[#toks + 1] = { kind = "num", val = tonumber(s:sub(a, b)) or 0 }
            i = b + 1
        else
            local c, d = s:find("^%a+", i)
            if c then
                toks[#toks + 1] = { kind = "str", val = s:sub(c, d):lower() }
                i = d + 1
            else
                i = i + 1
            end
        end
    end
    return toks, isPrerelease and prePart:lower() or nil
end

function M.compare(a, b)
    local sa, sb = tostring(a or ""), tostring(b or "")
    if sa == sb then return 0 end
    local ta, pa = tokenize(sa)
    local tb, pb = tokenize(sb)
    local n = math.max(#ta, #tb)
    for i = 1, n do
        local x, y = ta[i], tb[i]
        if not x and y then
            if y.kind == "num" and y.val == 0 then
                -- 1.2 == 1.2.0
            else
                return -1
            end
        elseif x and not y then
            if x.kind == "num" and x.val == 0 then
                -- 1.2.0 == 1.2
            else
                return 1
            end
        elseif x and y then
            if x.kind == y.kind then
                if x.val ~= y.val then return x.val < y.val and -1 or 1 end
            else
                -- Numbers sort before attached alpha patch suffix (wait: 1.1.1 vs 1.1.1w handled by length)
                return x.kind == "num" and 1 or -1
            end
        end
    end
    -- Main segments equal: compare pre-release tags (release > prerelease)
    if pa and not pb then return -1 end
    if not pa and pb then return 1 end
    if pa and pb and pa ~= pb then
        return M.compare(pa, pb)
    end
    return 0
end

function M.eq(a, b) return M.compare(a, b) == 0 end
function M.lt(a, b) return M.compare(a, b) < 0 end
function M.lte(a, b) return M.compare(a, b) <= 0 end
function M.gt(a, b) return M.compare(a, b) > 0 end
function M.gte(a, b) return M.compare(a, b) >= 0 end

-- Supports:
--   "1.0.0..2.99.99" (inclusive interval)
--   ">=1.0.0 <2.0.0" or ">=1.0.0, <2.0.0"
--   "=1.2.3" / "==1.2.3" / "1.2.3"
--   "^1.2.3" (semver-accurate caret: ^0.2.3 => <0.3.0, ^0.0.3 => <0.0.4, ^1.2.3 => <2.0.0)
--   "~1.2.3" (>=1.2.3 and <1.3.0)
--   "*" (any)
-- `scheme`: "natural" (default) | "semver"
function M.satisfies(ver, rangeSpec, scheme)
    if rangeSpec == nil or rangeSpec == "" or rangeSpec == "*" then return true end
    local s = tostring(rangeSpec):gsub("^%s+", ""):gsub("%s+$", "")
    local lo, hi = s:match("^(.-)%.%.(.+)$")
    if lo and hi then
        lo = lo:gsub("%s+$", "")
        hi = hi:gsub("^%s+", "")
        if lo ~= "" and M.compare(ver, lo) < 0 then return false end
        if hi ~= "" and M.compare(ver, hi) > 0 then return false end
        return true
    end
    for part in s:gmatch("[^,%s]+") do
        local op, bound = part:match("^([><=~^]+)(.+)$")
        if not op then
            if M.compare(ver, part) ~= 0 then return false end
        elseif op == ">=" then
            if M.compare(ver, bound) < 0 then return false end
        elseif op == "<=" then
            if M.compare(ver, bound) > 0 then return false end
        elseif op == ">" then
            if M.compare(ver, bound) <= 0 then return false end
        elseif op == "<" then
            if M.compare(ver, bound) >= 0 then return false end
        elseif op == "=" or op == "==" then
            if M.compare(ver, bound) ~= 0 then return false end
        elseif op == "~" then
            if M.compare(ver, bound) < 0 then return false end
            local maj, min = strip_prefix(bound):match("^(%d+)%.(%d+)")
            if maj and min then
                if M.compare(ver, maj .. "." .. tostring(tonumber(min) + 1) .. ".0") >= 0 then return false end
            else
                local m0 = tonumber((strip_prefix(bound):match("^(%d+)"))) or 0
                if M.compare(ver, tostring(m0 + 1) .. ".0.0") >= 0 then return false end
            end
        elseif op == "^" then
            if M.compare(ver, bound) < 0 then return false end
            local cleaned = strip_prefix(bound)
            local maj, min, pat = cleaned:match("^(%d+)%.(%d+)%.(%d+)")
            local majN = tonumber(maj or cleaned:match("^(%d+)")) or 0
            local minN = tonumber(min or cleaned:match("^%d+%.(%d+)"))
            local patN = tonumber(pat)
            local upper
            if majN > 0 or (scheme ~= "semver" and minN == nil) then
                upper = tostring(majN + 1) .. ".0.0"
            elseif minN and minN > 0 then
                upper = "0." .. tostring(minN + 1) .. ".0"
            elseif patN then
                upper = "0.0." .. tostring(patN + 1)
            else
                upper = "1.0.0"
            end
            if M.compare(ver, upper) >= 0 then return false end
        end
    end
    return true
end

function M.max(list)
    local best = nil
    for _, v in ipairs(list or {}) do
        if best == nil or M.compare(v, best) > 0 then best = v end
    end
    return best
end

-- Return exact version string if `rangeSpec` pins a single concrete version
-- (e.g. `"1.2.13"`, `"=1.2.13"`, `"==1.2.13"`), otherwise nil.
function M.is_exact(rangeSpec)
    if type(rangeSpec) ~= "string" then return nil end
    local s = rangeSpec:gsub("^%s+", ""):gsub("%s+$", "")
    if s == "" or s == "*" or s:find("%.%.", 1, false) or s:find("[,%s]") then
        return nil
    end
    local eq = s:match("^==?(.+)$")
    if eq then
        eq = eq:gsub("^%s+", "")
        return eq ~= "" and eq or nil
    end
    if s:match("^[><~^]") then return nil end
    return s
end

-- Check whether `ver` satisfies ALL constraints in list `constraints`.
function M.satisfies_all(ver, constraints)
    for _, c in ipairs(constraints or {}) do
        if c and c ~= "" and c ~= "*" and not M.satisfies(ver, c) then
            return false
        end
    end
    return true
end

-- Deterministically select the best version from `candidates` satisfying ALL `constraints`.
-- Prefers `defaultVer` if it satisfies all constraints (ensuring reproducibility independent
-- of Store installation history); otherwise picks the highest version by `M.compare`.
function M.select(candidates, constraints, defaultVer)
    local uniq, seen = {}, {}
    local function push(v)
        if type(v) == "string" and v ~= "" and not seen[v] then
            seen[v] = true
            uniq[#uniq + 1] = v
        end
    end
    if defaultVer then push(tostring(defaultVer)) end
    for _, v in ipairs(candidates or {}) do push(tostring(v)) end

    if defaultVer and seen[tostring(defaultVer)] and M.satisfies_all(tostring(defaultVer), constraints) then
        return tostring(defaultVer)
    end
    table.sort(uniq, function(a, b)
        local c = M.compare(a, b)
        if c ~= 0 then return c > 0 end
        return a > b
    end)
    for _, v in ipairs(uniq) do
        if M.satisfies_all(v, constraints) then
            return v
        end
    end
    return nil
end

return M
