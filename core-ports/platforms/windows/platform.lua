-- Windows OS platform plugin (pure behavior over sibling `features.yaml` `platform:` data).
local PORT_DIR = _G.GCPKG_PORT_DIR or ""
local fdoc = (gcpkg and gcpkg.sys and gcpkg.sys.yaml_parse_file and PORT_DIR ~= "")
    and gcpkg.sys.yaml_parse_file(PORT_DIR .. "/features.yaml") or {}
local META = (type(fdoc) == "table" and type(fdoc.platform) == "table") and fdoc.platform or {}

local M = {}
for k, v in pairs(META) do M[k] = v end

local function norm_slashes(p) return (tostring(p or ""):gsub("\\", "/")) end

function M.is_abs(p)
    local s = norm_slashes(p)
    return s:match("^%a:/") ~= nil or s:match("^//[^/]+") ~= nil or s:sub(1, 1) == "/"
end

function M.join(...)
    local n, parts, prefix, isAbs, saw = select("#", ...), {}, "", false, false
    for i = 1, n do
        local raw = norm_slashes(select(i, ...) or "")
        if raw ~= "" then
            local rest = raw
            if not saw then
                saw = true
                local drv, tail = raw:match("^(%a:)(.*)$")
                if drv then prefix = drv .. "/"; isAbs = true; rest = tail
                elseif raw:sub(1, 2) == "//" then prefix = "//"; isAbs = true; rest = raw:sub(3)
                elseif raw:sub(1, 1) == "/" then prefix = "/"; isAbs = true; rest = raw:sub(2) end
            end
            for seg in rest:gmatch("[^/]+") do
                if seg == ".." then
                    if #parts > 0 and parts[#parts] ~= ".." then table.remove(parts)
                    elseif not isAbs then parts[#parts + 1] = seg end
                elseif seg ~= "." then parts[#parts + 1] = seg end
            end
        end
    end
    if not isAbs and #parts == 0 and saw then return "." end
    return prefix .. table.concat(parts, "/")
end

function M.basename(p) return norm_slashes(p):match("([^/]+)/?$") or "" end

function M.dirname(p)
    local s = norm_slashes(p):gsub("/+", "/"):gsub("/$", "")
    if s == "" then return M.is_abs(p) and "/" or "." end
    if s:match("^%a:$") then return s .. "/" end
    local d = s:match("^(.*)/[^/]+$")
    if not d or d == "" then return M.is_abs(p) and "/" or "." end
    if d:match("^%a:$") then return d .. "/" end
    return d
end

function M.is_inside(path, root)
    local pl = norm_slashes(path):lower():gsub("/+$", "")
    local rl = norm_slashes(root):lower():gsub("/+$", "")
    if rl == "" or rl == "/" then return pl:sub(1, 1) == "/" end
    return pl == rl or pl:sub(1, #rl + 1) == rl .. "/"
end

function M.has_path_sep(p)
    local s = tostring(p or "")
    return s:find("/", 1, true) ~= nil or s:find("\\", 1, true) ~= nil
end

function M.noop_program() return nil end
function M.sanitize_host_path(p) return tostring(p or "") end

function M.write_wrapper(path, body)
    local fs = require("gcpkg.fs")
    fs.write(path, (META.wrapper_header or "@echo off") .. "\r\n" .. tostring(body or ""))
end

function M.write_env_script(path, exports, prependVars, appendLines)
    local fs = require("gcpkg.fs")
    local lines = { META.env_script_header or "# gcpkg dependency environment" }
    for _, item in ipairs(exports or {}) do
        local q = tostring(item.value or ""):gsub("'", "''")
        lines[#lines + 1] = "$env:" .. item.key .. " = '" .. q .. "'"
    end
    for _, item in ipairs(prependVars or {}) do
        if item.value and item.value ~= "" then
            local q = tostring(item.value):gsub("'", "''")
            lines[#lines + 1] = "$env:" .. item.key .. " = '" .. q .. ";' + $env:" .. item.key
        end
    end
    for _, line in ipairs(appendLines or {}) do lines[#lines + 1] = line end
    fs.write(path, table.concat(lines, "\r\n") .. "\r\n")
end

function M.write_activate_script(path, lines)
    local fs = require("gcpkg.fs")
    fs.write(path, table.concat(lines or {}, "\r\n") .. "\r\n")
end

local function first_env(vars)
    local getenv = gcpkg.sys.getenv
    for _, k in ipairs(vars or {}) do
        local v = getenv(k)
        if type(v) == "string" and v ~= "" then return v end
    end
    return nil
end

function M.system_proxy_sources()
    local out = {}
    for _, src in ipairs(META.proxy_sources or {}) do
        out[#out + 1] = { name = src.name, value = first_env(src.vars) }
    end
    return out
end

function M.system_no_proxy() return first_env(META.no_proxy_vars) or "" end

function M.proxy_env(p)
    local out = {}
    local pkeys, nkeys = META.proxy_env_keys or {}, META.no_proxy_env_keys or {}
    if p and not p.disabled and p.url then
        for _, k in ipairs(pkeys) do out[k] = p.url end
        for _, k in ipairs(nkeys) do out[k] = p.no_proxy or "" end
    else
        for _, k in ipairs(pkeys) do out[k] = "" end
        for _, k in ipairs(nkeys) do out[k] = "*" end
    end
    return out
end

return M
