-- gcpkg.fs -- Write-boundary-checked filesystem primitives + OS advisory locks.
local sys = gcpkg.sys
local util = require("gcpkg.util")
local paths = require("gcpkg.paths")
local M = {}

function M.mkdirs(p)
    if p and p ~= "" then
        paths.assert_write(p)
        return sys.mkdir(p)
    end
end

function M.read(p) return sys.read(p) end

function M.read_head(p, maxBytes)
    if sys.read_head then return sys.read_head(p, maxBytes or 64) end
    local s = sys.read(p)
    return s and s:sub(1, maxBytes or 64) or nil
end

function M.write(p, data)
    paths.assert_write(p)
    M.mkdirs(util.dirname(p))
    return sys.write(p, tostring(data))
end

function M.append(p, data)
    paths.assert_write(p)
    M.mkdirs(util.dirname(p))
    return sys.append(p, tostring(data))
end

function M.lines(p)
    local s = sys.read(p)
    return s and util.lines(s) or {}
end

function M.isfile(p) return sys.isfile(p) end
function M.isdir(p) return sys.isdir(p) end
function M.exists(p) return sys.exists(p) end
function M.is_symlink(p) return sys.is_symlink and sys.is_symlink(p) or false end
function M.listdir(p) return sys.listdir(p) end
function M.walk_files(p) return sys.walk_files(p) end
function M.mtime(p) return sys.mtime and sys.mtime(p) or 0 end
function M.size(p) return sys.size and sys.size(p) or 0 end
function M.cwd() return sys.cwd() end
function M.realpath(p) return sys.realpath(p) end
function M.sha256_file(p) return sys.sha256_file(p) end

function M.copy(src, dst)
    paths.assert_write(dst)
    M.mkdirs(util.dirname(dst))
    return sys.copy(src, dst)
end

function M.copy_tree(src, dst)
    paths.assert_write(dst)
    M.mkdirs(dst)
    for _, rel in ipairs(M.walk_files(src) or {}) do
        M.copy(util.join(src, rel), util.join(dst, rel))
    end
    return true
end

function M.rename(src, dst)
    paths.assert_write(src)
    paths.assert_write(dst)
    M.mkdirs(util.dirname(dst))
    if sys.rename(src, dst) then return true end
    if M.isfile(src) and M.copy(src, dst) then
        M.rm(src)
        return true
    end
    return false
end

function M.chmod(p, mode)
    paths.assert_write(p)
    return sys.chmod(p, mode)
end

function M.rm(p)
    paths.assert_unlink_safe(p)
    return sys.rm(p) and 0 or 1
end

function M.symlink(target, link, opts)
    paths.assert_symlink_safe(target, link, opts)
    M.mkdirs(util.dirname(link))
    return sys.symlink(target, link)
end

-- Cross-platform OS advisory lock wrapper (`flock` / `LockFileEx`).
function M.with_lock(lockPath, fn, opts)
    opts = opts or {}
    paths.assert_write(lockPath)
    M.mkdirs(util.dirname(lockPath))
    local exclusive = (opts.exclusive ~= false)
    local blocking = (opts.blocking ~= false)
    local id = sys.lock_file(lockPath, exclusive, blocking)
    if not id then
        error("E_LOCK_BUSY: failed to acquire lock " .. tostring(lockPath))
    end
    local res = table.pack(pcall(fn))
    sys.unlock_file(id)
    if not res[1] then error(res[2], 0) end
    return table.unpack(res, 2, res.n)
end

return M
