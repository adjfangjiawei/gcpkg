-- gcpkg.tools -- deterministic store-first resolution for core bootstrap tools
-- (tar, curl, unzip, git, patch, patchelf, xz, zstd, bzip2, cmake, ninja).
--
-- Policy: prefer gcpkg-managed binaries inside <store>/pkg/* over host OS tools
-- to maximize build determinism and minimize reliance on system packages.
-- Falls back to host PATH only during initial bootstrap before the tool port
-- has been installed into the active store.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")

local M = {}

-- Maps tool executable name -> candidate port name stems in priority order.
local TOOL_PORTS = {
    tar          = { "tar--gnu", "tar", "libarchive--libarchive", "libarchive" },
    curl         = { "curl--curl", "curl", "curl-cli" },
    unzip        = { "unzip--info-zip", "unzip", "libarchive--libarchive", "libarchive" },
    git          = { "git--git", "git" },
    patch        = { "patch--gnu", "patch" },
    patchelf     = { "patchelf--nixos", "patchelf" },
    xz           = { "xz--tukaani-project", "xz" },
    zstd         = { "zstd--facebook", "zstd" },
    bzip2        = { "bzip2--sourceware", "bzip2", "bzip2-cli" },
    cmake        = { "cmake--kitware", "cmake" },
    ninja        = { "ninja--ninja-build", "ninja" },
    ["pkg-config"] = { "pkgconf__cli", "pkgconf--pkgconf", "pkgconf" },
    pkgconf      = { "pkgconf__cli", "pkgconf--pkgconf", "pkgconf" },
}

local TOOL_BIN_NAMES = {
    ["pkg-config"] = { "pkg-config", "pkgconf" },
    pkgconf        = { "pkgconf", "pkg-config" },
    tar            = { "tar", "bsdtar" },
}

local CORE_PATH_PORTS = {
    "tar", "curl", "xz", "zstd", "bzip2", "bzip2-cli",
    "patch", "patchelf", "unzip", "git", "libarchive", "pkgconf",
}

local function matches_port_key(dirName, portName)
    local esc = portName:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
    -- Match bare `<port>-<ver>`, namespaced `toolchains__<port>-<ver>`,
    -- owner-qualified `<port>--<owner>-<ver>`, or subport `...__<port>-<ver>`.
    if dirName:match("^" .. esc .. "%-") then return true end
    if dirName:match("__" .. esc .. "%-") then return true end
    if dirName:match("^" .. esc .. "__") then return true end
    if dirName:match("__" .. esc .. "__") then return true end
    return false
end

local function active_store_root(storeRoot)
    if storeRoot and storeRoot ~= "" then return storeRoot end
    local envRoot = gcpkg.sys.getenv("GCPKG_STORE")
    if envRoot and envRoot ~= "" then return envRoot end
    return nil
end

local function find_in_store(toolName, storeRoot)
    local root = active_store_root(storeRoot)
    if not root then return nil end
    local pkgDir = util.join(root, "pkg")
    if not fs.isdir(pkgDir) then return nil end

    local portNames = TOOL_PORTS[toolName] or { toolName }
    local entries = fs.listdir(pkgDir) or {}
    -- Prefer newest version first (reverse lexicographical sort).
    table.sort(entries, function(a, b) return a > b end)

    local isWin = (gcpkg.sys.os() == "windows")
    local binNames = TOOL_BIN_NAMES[toolName] or { toolName }
    for _, portName in ipairs(portNames) do
        for _, dirName in ipairs(entries) do
            if matches_port_key(dirName, portName) then
                for _, binName in ipairs(binNames) do
                    local cand = util.join(pkgDir, dirName, "bin", binName)
                    if fs.isfile(cand) then
                        return cand, dirName
                    end
                    if isWin and fs.isfile(cand .. ".exe") then
                        return cand .. ".exe", dirName
                    end
                end
            end
        end
    end
    return nil
end

--- Resolve a core tool executable path, preferring gcpkg store-managed ports
-- over host OS tools. Returns `(executable, source)` where `source` is either
-- `"store:<pkg>"` or `"host"`.
function M.resolve(toolName, storeRoot)
    local storeBin, pkgKey = find_in_store(toolName, storeRoot)
    if storeBin then
        return storeBin, "store:" .. pkgKey
    end
    return toolName, "host"
end

--- Build an environment table whose PATH prepends all installed gcpkg core
-- tool bin/ directories (tar, xz, zstd, bzip2, curl, patch, patchelf, ...),
-- ensuring subprocesses (e.g. tar spawning xz/zstd/bzip2) also use
-- deterministic store-managed binaries.
function M.env(storeRoot, baseEnv)
    local env = util.deepcopy(baseEnv or {})
    local root = active_store_root(storeRoot)
    if not root then return env end
    local pkgDir = util.join(root, "pkg")
    if not fs.isdir(pkgDir) then return env end

    local entries = fs.listdir(pkgDir) or {}
    table.sort(entries, function(a, b) return a > b end)
    local bindirs = {}
    for _, portName in ipairs(CORE_PATH_PORTS) do
        for _, dirName in ipairs(entries) do
            if matches_port_key(dirName, portName) then
                local b = util.join(pkgDir, dirName, "bin")
                if fs.isdir(b) then
                    bindirs[#bindirs + 1] = b
                end
            end
        end
    end
    if #bindirs > 0 then
        bindirs = util.uniq(bindirs)
        local sep = (gcpkg.sys.os() == "windows") and ";" or ":"
        local curPath = env.PATH or gcpkg.sys.getenv("PATH") or ""
        env.PATH = table.concat(bindirs, sep) .. (curPath ~= "" and (sep .. curPath) or "")
    end
    return env
end

return M
