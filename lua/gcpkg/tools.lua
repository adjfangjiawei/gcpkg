-- gcpkg.tools -- deterministic store-first resolution for core bootstrap tools
-- (tar, curl, unzip, git, patch, patchelf, xz, zstd, bzip2, cmake, ninja).
--
-- Policy: prefer gcpkg-managed binaries inside <store>/pkg/* over host OS tools
-- to maximize build determinism and minimize reliance on system packages.
-- Falls back to host PATH only during initial bootstrap before the tool port
-- has been installed into the active store.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local storeMod = require("gcpkg.store")

local M = {}

-- Maps tool executable name -> candidate port name prefixes in priority order.
local TOOL_PORTS = {
    tar      = { "tar", "libarchive" },
    curl     = { "curl", "curl-cli" },
    unzip    = { "unzip", "libarchive" },
    git      = { "git" },
    patch    = { "patch" },
    patchelf = { "patchelf" },
    xz       = { "xz" },
    zstd     = { "zstd" },
    bzip2    = { "bzip2", "bzip2-cli" },
    cmake    = { "cmake" },
    ninja    = { "ninja" },
}

local CORE_PATH_PORTS = {
    "tar", "curl", "xz", "zstd", "bzip2", "bzip2-cli",
    "patch", "patchelf", "unzip", "git", "libarchive",
}

local function active_store_root(storeRoot)
    if storeRoot and storeRoot ~= "" then return storeRoot end
    local envRoot = os.getenv("GCPKG_STORE")
    if envRoot and envRoot ~= "" then return envRoot end
    return nil
end

local function find_in_store(toolName, storeRoot)
    local root = active_store_root(storeRoot)
    if not root then return nil end
    local pkgDir = util.join(root, "pkg")
    if not fs.isdir(pkgDir) then return nil end

    -- First check configured default providers if present
    local portNames = TOOL_PORTS[toolName] or { toolName }
    local st = storeMod.new(root)
    local entries = fs.listdir(pkgDir) or {}
    table.sort(entries)

    for _, portName in ipairs(portNames) do
        local pat = "^" .. portName:gsub("%-", "%%-") .. "%-"
        for _, dirName in ipairs(entries) do
            if dirName:match(pat) then
                local cand = util.join(pkgDir, dirName, "bin", toolName)
                if fs.isfile(cand) then
                    return cand, dirName
                end
            end
        end
    end
    local _ = st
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
    table.sort(entries)
    local bindirs = {}
    for _, portName in ipairs(CORE_PATH_PORTS) do
        local pat = "^" .. portName:gsub("%-", "%%-") .. "%-"
        for _, dirName in ipairs(entries) do
            if dirName:match(pat) then
                local b = util.join(pkgDir, dirName, "bin")
                if fs.isdir(b) then
                    bindirs[#bindirs + 1] = b
                end
            end
        end
    end
    if #bindirs > 0 then
        bindirs = util.uniq(bindirs)
        local curPath = env.PATH or os.getenv("PATH") or ""
        env.PATH = table.concat(bindirs, ":") .. (curPath ~= "" and (":" .. curPath) or "")
    end
    return env
end

return M
