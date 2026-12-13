-- R20 hard write boundary.
--
-- gcpkg may only CREATE files inside the package store or the directory
-- that holds the gcpkg BINARY (dirname(gcpkg.exe)).  Every implicit state
-- config, user config, toolchain state, proxy yaml) lives under the store.
-- There are NO exceptions: not even directories named by the user on the
-- command line.  The check is fail-closed: a write before the boundary is
-- configured, or a write outside these two roots, raises an error instead
-- of creating a file.
local util = require("gcpkg.util")

local M = { roots = {}, configured = false }

local function norm(p)
    local abs = util.abs(util.join(tostring(p or "")))
    if gcpkg and gcpkg.sys and type(gcpkg.sys.realpath) == "function" then
        local ok, can = pcall(gcpkg.sys.realpath, abs)
        if ok and type(can) == "string" and can ~= "" then
            return can
        end
    end
    return abs
end

local function program_root()
    -- C++ registers gcpkg.exe as the absolute, canonicalized binary path.
    -- Its directory is the ONLY second writable root.
    local e = gcpkg and gcpkg.exe
    if type(e) == "string" and e ~= "" and util.isabs(e) then
        return norm(util.dirname(e))
    end
    -- Fallback for standalone Lua tooling (no embedded engine).
    for entry in tostring(package.path or ""):gmatch("([^;]+)") do
        local normE = entry:gsub("\\", "/")
        local d = normE:match("^(.*)/lua/%?/init%.lua$")
               or normE:match("^(.*)/lua/%?%.lua$")
        if d and d ~= "" then
            return norm(d)
        end
    end
    return nil
end

-- Directory that holds the gcpkg program/lua modules (writable root #2).
function M.program_root()
    return program_root()
end

function M.store_root()
    return M.roots[1] or error("gcpkg.paths: store root is not configured")
end

-- All implicit state lives in <store>/.gcpkg, never in $HOME.
function M.state_root()
    return util.join(M.store_root(), ".gcpkg")
end

function M.configure(store_root)
    local list = { norm(store_root) }
    local pr = program_root()
    if pr then list[#list + 1] = pr end
    local seen, out = {}, {}
    for _, r in ipairs(list) do
        if not seen[r] then
            seen[r] = true
            out[#out + 1] = r
        end
    end
    M.roots = out
    M.base_roots = { table.unpack(out) }
    M.configured = true
    return M.roots
end

-- Allow an explicit user-targeted project/workspace directory as writable
-- during project/workspace CLI commands (`new`, `add`, `build`, `inject`, ...).
-- Port builds still run under `store_only()` so ports can never write outside
-- the store / program directory.
function M.allow_root(dir)
    if not M.configured or not dir or tostring(dir) == "" then
        return
    end
    local r = norm(dir)
    for _, existing in ipairs(M.roots) do
        if existing == r then return end
    end
    M.roots[#M.roots + 1] = r
end

-- Run `fn` with writes strictly confined to the store + program directory.
function M.store_only(fn)
    if not M.configured or not M.base_roots then
        return fn()
    end
    local saved = M.roots
    -- Shallow copy so any allow_root() inside fn() cannot mutate M.base_roots.
    M.roots = { table.unpack(M.base_roots) }
    local res = table.pack(pcall(fn))
    M.roots = saved
    if not res[1] then error(res[2], 0) end
    return table.unpack(res, 2, res.n)
end

local function inside(path, root)
    local okB, bus = pcall(require, "gcpkg.bus")
    local pl = (okB and bus and not bus._activating) and bus.select_service("platform") or nil
    if pl and type(pl.is_inside) == "function" then
        return pl.is_inside(path, root) == true
    end
    local sep = (pl and pl.sep) or "/"
    if root == sep then return path:sub(1, #sep) == sep end
    return path == root or path:sub(1, #root + #sep) == root .. sep
end

function M.assert_write(path)
    if not M.configured then
        error("gcpkg: write attempted before the store boundary was configured: "
              .. tostring(path))
    end
    local p = norm(path)
    for _, r in ipairs(M.roots) do
        if inside(p, r) then return true end
    end
    error("gcpkg: refusing to write outside the store / program directory: "
          .. p .. " (allowed: " .. table.concat(M.roots, ", ") .. ")")
end

return M
