-- gcpkg.proxy -- Pure microkernel abstract proxy policy & plugin dispatcher.
--
-- Microkernel contract:
--   Contains ZERO tool-specific or platform-specific proxy formats (no `.curlrc`,
--   no `CURL_HOME`, no `GIT_CONFIG_*`, no `HTTP_PROXY` quirks, no `curl` exit
--   codes, no OS null-device paths).
--   Owns ONLY:
--     1. Abstract precedence (`--no-proxy` > `--proxy` > `GCPKG_PROXY` >
--        project/store `gcpkg.yaml` > active platform `system_proxy_sources()`).
--     2. Generic proxy URL parsing, validation, credential redaction, and
--        `no_proxy` bypass matching.
--     3. Managed block read/write in `gcpkg.yaml`.
--     4. Dispatching `proxy_env(p)` and `proxy_probe(host, port, timeout)` to
--        registered platform & provider plugins.
local util = require("gcpkg.util")
local fs = require("gcpkg.fs")
local yaml = require("gcpkg.yaml")
local paths = require("gcpkg.paths")
local platform = require("gcpkg.platform")

local M = { current = nil }

local PORT_DIR = _G.GCPKG_PORT_DIR or ""
local FMETA = (PORT_DIR ~= "" and yaml.parse_file(util.join(PORT_DIR, "features.yaml"))) or {}
local PMETA = (type(FMETA.plugin) == "table" and type(FMETA.plugin.proxy) == "table") and FMETA.plugin.proxy or {}

M.BLOCK_START = PMETA.block_start or "# --- gcpkg managed proxy (use `gcpkg proxy`) ---"
M.BLOCK_END = PMETA.block_end or "# --- end gcpkg managed proxy ---"

local EXPLICIT_SOURCES = {}
for _, src in ipairs(PMETA.explicit_sources or {}) do EXPLICIT_SOURCES[tostring(src)] = true end

local DEFAULT_PORT = {}
for k, v in pairs(PMETA.default_ports or {}) do DEFAULT_PORT[tostring(k)] = tonumber(v) end

local reachCache = {}
local checkCache = {}

local function getenv(k)
    return gcpkg.sys.getenv(k)
end

function M.redact(s)
    if type(s) ~= "string" then return s end
    return (s:gsub("([%w][%w+%.%-]*://)[^/%s]+@", "%1***@"))
end

function M.home()
    return paths.state_root()
end

function M.global_yaml()
    local ok, h = pcall(M.home)
    if not ok or not h then return nil end
    return util.join(h, "gcpkg.yaml")
end

local function read_yaml(path)
    local text = fs.read(path)
    if not text then return nil end
    local ok, value = pcall(yaml.parse, text)
    if ok and type(value) == "table" then return value end
    return nil
end

local function config_val(path, key)
    local y = read_yaml(path)
    local v = y and y[key]
    if type(v) == "table" then v = v.url end
    if type(v) == "string" and v ~= "" then return v end
    return nil
end

local function split_url(url)
    local scheme, rest = tostring(url or ""):match("^([%w+%.%-]+)://(.*)$")
    if not scheme or not rest or rest == "" then return nil end
    local slash = rest:find("/", 1, true)
    local authorityRaw = slash and rest:sub(1, slash - 1) or rest
    local pathTail = slash and rest:sub(slash) or ""
    if authorityRaw == "" then return nil end
    local lastAt = authorityRaw:match("^.*()@")
    local auth, authority = "", authorityRaw
    if lastAt then
        auth = authorityRaw:sub(1, lastAt)
        authority = authorityRaw:sub(lastAt + 1)
    end
    local host, portPart
    if authority:sub(1, 1) == "[" then
        host, portPart = authority:match("^(%[[^%]]+%])(.*)$")
    else
        host, portPart = authority:match("^([^:/]+)(.*)$")
    end
    if not host or host == "" then return nil end
    portPart = portPart or ""
    local port = DEFAULT_PORT[scheme:lower()]
    if portPart ~= "" then
        local p = portPart:match("^:(%d+)$")
        if not p then return nil end
        port = tonumber(p)
        if not port or port < 1 or port > 65535 then return nil end
    end
    return scheme, auth, host, port, portPart .. pathTail
end

local function valid(url)
    if type(url) ~= "string" or url == "" then return false end
    local scheme, _, host = split_url(url)
    return scheme ~= nil and host ~= nil
end

local function first(list)
    for _, v in ipairs(list or {}) do
        if v and v ~= "" then return v end
    end
    return nil
end

local function host_of(url)
    local _, _, host = split_url(url)
    return host
end

local function collect_proxy_plugins()
    local list = {}
    local plat = platform.current()
    if plat then list[#list + 1] = plat end
    local okP, prov = pcall(require, "gcpkg.providers")
    if okP and prov and type(prov.with_hook) == "function" then
        for _, mod in ipairs(prov.with_hook("proxy_env")) do
            list[#list + 1] = mod
        end
    end
    return list
end

local function reachable(url, timeout)
    local key = tostring(url) .. "|" .. tostring(timeout)
    local hit = reachCache[key]
    if hit then return hit.ok, hit.reason end
    local scheme, _, host, port = split_url(url)
    if not scheme or not host or not port then
        return false, "invalid proxy URL"
    end
    local okP, prov = pcall(require, "gcpkg.providers")
    if okP and prov and type(prov.with_hook) == "function" then
        for _, mod in ipairs(prov.with_hook("proxy_probe")) do
            local okCall, res, reason = pcall(mod.proxy_probe, host, port, timeout)
            if okCall and res ~= nil then
                local result = { ok = res == true, reason = tostring(reason or "") }
                reachCache[key] = result
                return result.ok, result.reason
            end
        end
    end
    local result = { ok = true, reason = "no external proxy probe plugin available; skipping pre-probe" }
    reachCache[key] = result
    return result.ok, result.reason
end
M.reachable = reachable

function M.sources(o)
    o = o or {}
    local proj = o.project_dir and util.join(o.project_dir, "gcpkg.yaml") or nil
    local gy = M.global_yaml()
    local out = {
        { name = "--no-proxy", value = o.no_proxy and "__disabled__" or nil },
        { name = "--proxy", value = o.proxy },
        { name = "GCPKG_PROXY", value = getenv("GCPKG_PROXY") },
        { name = "project gcpkg.yaml", value = proj and config_val(proj, "proxy") or nil },
        { name = "store gcpkg.yaml", value = gy and config_val(gy, "proxy") or nil },
    }
    local platSources = platform.call("system_proxy_sources")
    for _, s in ipairs(type(platSources) == "table" and platSources or {}) do
        out[#out + 1] = s
    end
    return out
end

local function no_proxy_list(o, projectDir, inheritStandard)
    local proj = projectDir and util.join(projectDir, "gcpkg.yaml") or nil
    local gy = M.global_yaml()
    local standard = ""
    if inheritStandard then
        standard = tostring(platform.call("system_no_proxy") or "")
    end
    return first({
        o.no_proxy_list or "",
        getenv("GCPKG_NO_PROXY") or "",
        proj and config_val(proj, "no_proxy") or "",
        gy and config_val(gy, "no_proxy") or "",
        standard,
    }) or ""
end

function M.resolve(o)
    o = o or {}
    for _, s in ipairs(M.sources(o)) do
        if s.value == "__disabled__" then
            return { disabled = true, source = "--no-proxy",
                     no_proxy = no_proxy_list(o, o.project_dir, false) }
        end
        if s.value and s.value ~= "" then
            if not valid(s.value) then
                error("invalid proxy URL from " .. s.name ..
                      " (expected scheme://host:port, got '" .. M.redact(s.value) .. "')")
            end
            return { url = s.value, origin = s.value, source = s.name,
                     no_proxy = no_proxy_list(o, o.project_dir, not EXPLICIT_SOURCES[s.name]) }
        end
    end
    return { no_proxy = no_proxy_list(o, o.project_dir, true) }
end

function M.configure(o)
    M.current = M.resolve(o or {})
    return M.current
end

function M.active()
    return M.current or M.resolve({})
end

function M.reset()
    M.current = nil
    reachCache = {}
    checkCache = {}
    for _, mod in ipairs(collect_proxy_plugins()) do
        if type(mod.reset_proxy_cache) == "function" then
            pcall(mod.reset_proxy_cache)
        end
    end
end

-- Build effective child environment strictly by dispatching to registered
-- platform & provider proxy-format plugins.
function M.env(o)
    local p = o and M.resolve(o) or M.active()
    local out = {}
    for _, mod in ipairs(collect_proxy_plugins()) do
        if type(mod.proxy_env) == "function" then
            local ok, extra = pcall(mod.proxy_env, p)
            if ok and type(extra) == "table" then
                for k, v in pairs(extra) do out[k] = v end
            end
        end
    end
    return out
end

function M.bypass(url, list)
    if not list or list == "" then return false end
    local host = host_of(url)
    if not host then return false end
    for _, raw in ipairs(util.split(list, ",")) do
        local item = util.trim(raw)
        if item == "*" then
            return true
        elseif item ~= "" then
            if host == item or util.endswith(host, "." .. item) then return true end
            if item:sub(1, 1) == "." and util.endswith(host, item) then return true end
        end
    end
    return false
end

function M.summary(p)
    p = p or M.active()
    if p.disabled then return "disabled (--no-proxy / direct)" end
    if not p.url then return "none (direct)" end
    return M.redact(p.url) .. " [" .. p.source .. "]" ..
           (p.no_proxy and p.no_proxy ~= "" and (" no_proxy=" .. p.no_proxy) or "")
end

function M.check(p)
    p = p or M.active()
    if getenv("GCPKG_PROXY_CHECK") == "0" then
        return true, "proxy check disabled (GCPKG_PROXY_CHECK=0)"
    end
    if p.disabled or not p.url then
        return true, "direct (no proxy configured)"
    end
    if p.no_proxy and M.bypass("https://gcpkg.invalid", p.no_proxy) then
        return true, "all destinations bypass the proxy (no_proxy=*)"
    end
    local key = tostring(p.url) .. "|" .. tostring(p.no_proxy or "")
    local hit = checkCache[key]
    if hit then return hit.ok, hit.reason end
    local ok, reason = reachable(p.url, 2)
    local result = { ok = ok, reason = reason }
    if ok then
        result.reason = "proxy listener reachable at " .. M.redact(p.url) .. " (" .. reason .. ")"
    else
        result.reason = table.concat({
            "cannot connect to effective proxy " .. M.redact(p.url),
            "configured as " .. M.redact(p.origin or p.url) .. " from " .. tostring(p.source or "configuration"),
            reason,
            "check that the proxy app is running and listening on this host:port; use `gcpkg proxy --check` to retest",
        }, "; ")
    end
    checkCache[key] = result
    return result.ok, result.reason
end

function M.assert_reachable(operation, p)
    local ok, reason = M.check(p)
    if not ok then
        error("cannot " .. tostring(operation or "use network") .. ": " .. reason)
    end
    return true
end

function M.describe(o)
    local log = require("gcpkg.log")
    local p = o and M.resolve(o) or M.active()
    log.step("proxy configuration (highest priority wins):")
    for _, s in ipairs(M.sources(o or {})) do
        local v = s.value
        if v == "__disabled__" then v = "disabled"
        elseif v then v = M.redact(v)
        else v = "(unset)" end
        log.info(string.format("  %-28s %s", s.name, v))
    end
    log.info("  noproxy candidates        : " ..
             (p.no_proxy and p.no_proxy ~= "" and p.no_proxy or "(none)"))
    log.step("effective: " .. M.summary(p))
    if p.url and not p.disabled then
        log.info("  sample https://example.org: " ..
                 (M.bypass("https://example.org", p.no_proxy) and "bypassed" or "via proxy"))
    end
    return p
end

local function block(url, noProxy)
    local function q(s)
        return '"' .. tostring(s or ""):gsub("\\", "\\\\"):gsub('"', '\\"')
               :gsub("\r", "\\r"):gsub("\n", "\\n") .. '"'
    end
    return {
        M.BLOCK_START,
        "proxy: " .. q(url or ""),
        "no_proxy: " .. q(noProxy or ""),
        M.BLOCK_END,
    }
end

function M.set_block(path, url, noProxy)
    local text = fs.read(path)
    local lines = text and util.split(text, "\n") or {
        "schema: 1",
        "# gcpkg project/user configuration",
    }
    local s, e
    local out = {}
    for i, line in ipairs(lines) do
        if util.trim(line) == M.BLOCK_START then s = i
        elseif util.trim(line) == M.BLOCK_END then e = i end
    end
    if s and e and e > s then
        for i = 1, s - 1 do out[#out + 1] = lines[i] end
        for _, l in ipairs(block(url, noProxy)) do out[#out + 1] = l end
        for i = e + 1, #lines do out[#out + 1] = lines[i] end
    else
        for _, line in ipairs(lines) do
            if not line:match("^proxy%s*:") and not line:match("^no_proxy%s*:") then
                out[#out + 1] = line
            end
        end
        for _, l in ipairs(block(url, noProxy)) do out[#out + 1] = l end
    end
    while #out > 0 and out[#out] == "" do table.remove(out) end
    fs.mkdirs(util.dirname(path))
    fs.write(path, table.concat(out, "\n") .. "\n")
    return path
end

function M.target(o)
    o = o or {}
    if o.global then return M.global_yaml() end
    if o.project_dir then return util.join(o.project_dir, "gcpkg.yaml") end
    return M.global_yaml()
end

function M.set(o)
    if o.url and o.url ~= "" and not valid(o.url) then
        error("invalid proxy URL (expected scheme://host:port, got '" .. M.redact(o.url) .. "')")
    end
    local path = M.target(o)
    M.set_block(path, o.url, o.no_proxy_list)
    return path
end

function M.unset(o)
    local path = M.target(o)
    M.set_block(path, "", "")
    return path
end

return M
