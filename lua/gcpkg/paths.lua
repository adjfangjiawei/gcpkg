-- gcpkg.paths -- Fail-closed write boundary with symlink-escape protection (Boundary #57).
--
-- Writes are permitted ONLY inside the configured store root, the program root,
-- or explicitly allowed project/workspace roots. For nonexistent target paths,
-- `norm()` walks upward to the nearest existing ancestor and calls `realpath()`
-- BEFORE re-appending remaining segments so a symlinked parent directory can
-- NEVER escape the write boundary.
local util = require("gcpkg.util")
local sys = gcpkg.sys

local M = { roots = {}, base_roots = nil, configured = false }

local function canonicalize(p)
    local abs = util.abs(util.join(tostring(p or "")))
    if not sys or type(sys.realpath) ~= "function" then
        return abs
    end
    -- Walk up to the nearest existing ancestor so symlinked ancestors are always resolved.
    local cur = abs
    local tail = {}
    while true do
        if sys.exists and sys.exists(cur) then
            local ok, can = pcall(sys.realpath, cur)
            local base = (ok and type(can) == "string" and can ~= "") and can or cur
            if #tail == 0 then
                return util.join(base)
            end
            local rev = {}
            for i = #tail, 1, -1 do rev[#rev + 1] = tail[i] end
            return util.join(base, table.concat(rev, "/"))
        end
        local parent = util.dirname(cur)
        if parent == cur or parent == "" then
            return abs
        end
        local base = util.basename(cur)
        if base ~= "" then tail[#tail + 1] = base end
        cur = parent
    end
end

M.norm = canonicalize

-- Canonicalize ONLY the parent directory of `p`, preserving the final path component
-- without following a final-component symlink (Boundary #79: safe symlink unlink/replace).
function M.norm_parent(p)
    local abs = util.abs(util.join(tostring(p or "")))
    local parent = util.dirname(abs)
    local base = util.basename(abs)
    if parent == abs or parent == "" or base == "" then
        return canonicalize(abs)
    end
    return util.join(canonicalize(parent), base)
end

local function program_root()
    local e = gcpkg and gcpkg.exe
    if type(e) == "string" and e ~= "" and util.isabs(e) then
        return canonicalize(util.dirname(e))
    end
    return nil
end

function M.program_root()
    return program_root()
end

function M.store_root()
    return M.roots[1] or error("gcpkg.paths: store root is not configured")
end

function M.state_root()
    return util.join(M.store_root(), ".gcpkg")
end

function M.configure(store_root)
    -- Security invariant: NEVER grant blanket write permission to `program_root()`!
    -- Only the configured Store root is writable by default.
    local out = { canonicalize(store_root) }
    M.roots = out
    M.base_roots = { table.unpack(out) }
    M.configured = true
    return M.roots
end

-- Execute `fn` with a temporary write allowance strictly for `dir` (e.g. bootstrap
-- `.gcpkg/config.yaml` next to executable) without widening global `M.roots`.
function M.with_temp_root(dir, fn)
    local r = canonicalize(dir)
    local saved = M.roots
    local savedConfigured = M.configured
    local nextRoots = {}
    for _, x in ipairs(saved or {}) do nextRoots[#nextRoots + 1] = x end
    local found = false
    for _, x in ipairs(nextRoots) do if x == r then found = true; break end end
    if not found then nextRoots[#nextRoots + 1] = r end
    M.roots = nextRoots
    M.configured = true
    local res = table.pack(pcall(fn))
    M.roots = saved
    M.configured = savedConfigured
    if not res[1] then error(res[2], 0) end
    return table.unpack(res, 2, res.n)
end

function M.allow_root(dir)
    if not M.configured or not dir or tostring(dir) == "" then return end
    local r = canonicalize(dir)
    for _, existing in ipairs(M.roots) do
        if existing == r then return end
    end
    M.roots[#M.roots + 1] = r
end

function M.store_only(fn)
    if not M.configured or not M.base_roots then return fn() end
    local saved = M.roots
    M.roots = { table.unpack(M.base_roots) }
    local res = table.pack(pcall(fn))
    M.roots = saved
    if not res[1] then error(res[2], 0) end
    return table.unpack(res, 2, res.n)
end

local function is_windows_host()
    return sys and sys.path_sep and sys.path_sep() == ";"
end

local function path_within_canon(p, r)
    if is_windows_host() then
        p = p:lower()
        r = r:lower()
    end
    if r == "/" or r:match("^%a:/$") then
        return p:sub(1, #r) == r
    end
    return p == r or p:sub(1, #r + 1) == r .. "/"
end

function M.is_inside(path, root)
    return path_within_canon(canonicalize(path), canonicalize(root))
end

function M.assert_write(path)
    if not M.configured then
        error("gcpkg: write attempted before the store boundary was configured: " .. tostring(path))
    end
    local p = canonicalize(path)
    for _, r in ipairs(M.roots) do
        if path_within_canon(p, r) then return true end
    end
    error("E_SANDBOX_VIOLATION: refusing to write outside allowed roots: "
          .. p .. " (allowed: " .. table.concat(M.roots, ", ") .. ")")
end

-- Safe check for unlinking/replacing `path` (Boundary #79): verifies the canonical parent
-- directory is inside allowed roots WITHOUT following a final-component symlink, so
-- removing `<store>/pkg/<key>/include/foo.h -> /usr/include/foo.h` unlinks ONLY the
-- symlink itself while still blocking any symlinked ancestor escape!
function M.assert_unlink_safe(path)
    if not M.configured then
        error("gcpkg: unlink attempted before the store boundary was configured: " .. tostring(path))
    end
    local p = M.norm_parent(path)
    for _, r in ipairs(M.roots) do
        if path_within_canon(p, r) then return true end
    end
    error("E_SANDBOX_VIOLATION: refusing to unlink outside allowed roots: "
          .. p .. " (allowed: " .. table.concat(M.roots, ", ") .. ")")
end

-- 4-tier symlink boundary check (Boundary #57 / #79):
--   Tier 1: slot-internal (inside `opts.slot_root` or `M.roots`) -> allowed
--   Tier 2: declared dependency prefix (`opts.allowed_target_roots`) -> allowed
--   Tier 3: authorized host-projection (`opts.allow_external_target == true`, ONLY set by microkernel policy) -> allowed
--   Tier 4: arbitrary external target -> denied (`E_SANDBOX_VIOLATION`)
function M.assert_symlink_safe(target, link, opts)
    M.assert_unlink_safe(link)
    if opts and opts.allow_external_target == true then
        return true
    end
    local resolvedTarget
    if util.isabs(target) then
        resolvedTarget = canonicalize(target)
    else
        resolvedTarget = canonicalize(util.join(util.dirname(link), target))
    end
    if opts and opts.slot_root and M.is_inside(resolvedTarget, opts.slot_root) then
        return true
    end
    if opts and type(opts.allowed_target_roots) == "table" then
        for _, r in ipairs(opts.allowed_target_roots) do
            if type(r) == "string" and r ~= "" and M.is_inside(resolvedTarget, r) then
                return true
            end
        end
        -- When explicit `allowed_target_roots` is supplied by sandbox, do NOT fall back
        -- to the entire Store `M.roots` (prevents symlinking into undeclared Store packages!).
        error("E_SANDBOX_VIOLATION: refusing symlink escaping slot & declared dependency roots: "
              .. tostring(link) .. " -> " .. tostring(target))
    end
    for _, r in ipairs(M.roots) do
        if M.is_inside(resolvedTarget, r) then return true end
    end
    error("E_SANDBOX_VIOLATION: refusing symlink escaping allowed roots: "
          .. tostring(link) .. " -> " .. tostring(target))
end

return M
