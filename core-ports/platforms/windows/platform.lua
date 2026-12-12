-- Windows OS platform plugin: drive-letter & UNC paths, case-insensitive
-- containment, .exe/.cmd/.bat executable lookup, PowerShell/Batch wrappers,
-- and Windows env/system proxy adapter.
local M = {
    id = "windows",
    sep = "/",
    list_sep = ";",
    list_sep_pattern = "[^;]+",
    case_insensitive = true,
    exe_suffixes = { ".exe", ".cmd", ".bat" },
    default_search_path = "",
    null_device = "NUL",
    env_script_ext = ".ps1",
    os_title = "Windows",
    triple_suffix = "-pc-windows-msvc",
}

local function norm_slashes(p)
    return (tostring(p or ""):gsub("\\", "/"))
end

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
                if drv then
                    prefix = drv .. "/"
                    isAbs = true
                    rest = tail
                elseif raw:sub(1, 2) == "//" then
                    prefix = "//"
                    isAbs = true
                    rest = raw:sub(3)
                elseif raw:sub(1, 1) == "/" then
                    prefix = "/"
                    isAbs = true
                    rest = raw:sub(2)
                end
            end
            for seg in rest:gmatch("[^/]+") do
                if seg == ".." then
                    if #parts > 0 and parts[#parts] ~= ".." then table.remove(parts)
                    elseif not isAbs then parts[#parts + 1] = seg end
                elseif seg ~= "." then
                    parts[#parts + 1] = seg
                end
            end
        end
    end
    if not isAbs and #parts == 0 and saw then return "." end
    return prefix .. table.concat(parts, "/")
end

function M.basename(p)
    local s = norm_slashes(p)
    return s:match("([^/]+)/?$") or ""
end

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
    fs.write(path, "@echo off\r\n" .. tostring(body or ""))
end

function M.write_env_script(path, exports, prependVars, appendLines)
    local fs = require("gcpkg.fs")
    local lines = { "# Source this file in PowerShell to load the gcpkg dependency environment." }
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

local PROXY_KEYS = { "http_proxy", "HTTP_PROXY", "https_proxy", "HTTPS_PROXY", "all_proxy", "ALL_PROXY" }
local NOPROXY_KEYS = { "no_proxy", "NO_PROXY" }
local function first_nonempty(list)
    for _, v in ipairs(list) do if type(v) == "string" and v ~= "" then return v end end
    return nil
end

function M.system_proxy_sources()
    local getenv = gcpkg.sys.getenv
    return {
        { name = "HTTPS_PROXY/https_proxy", value = first_nonempty({ getenv("HTTPS_PROXY") or "", getenv("https_proxy") or "" }) },
        { name = "HTTP_PROXY/http_proxy", value = first_nonempty({ getenv("HTTP_PROXY") or "", getenv("http_proxy") or "" }) },
        { name = "ALL_PROXY/all_proxy", value = first_nonempty({ getenv("ALL_PROXY") or "", getenv("all_proxy") or "" }) },
    }
end

function M.system_no_proxy()
    local getenv = gcpkg.sys.getenv
    return first_nonempty({ getenv("NO_PROXY") or "", getenv("no_proxy") or "" }) or ""
end

function M.proxy_env(p)
    local out = {}
    if p and not p.disabled and p.url then
        for _, k in ipairs(PROXY_KEYS) do out[k] = p.url end
        for _, k in ipairs(NOPROXY_KEYS) do out[k] = p.no_proxy or "" end
    else
        for _, k in ipairs(PROXY_KEYS) do out[k] = "" end
        for _, k in ipairs(NOPROXY_KEYS) do out[k] = "*" end
    end
    return out
end

return M
