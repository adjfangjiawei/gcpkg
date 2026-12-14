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
function M.is_executable(p) return sys.is_executable and sys.is_executable(p) or M.isfile(p) end
function M.readlink(p) return sys.readlink and sys.readlink(p) or nil end
function M.stat(p) return sys.stat and sys.stat(p) or nil end
function M.lstat(p) return sys.lstat and sys.lstat(p) or nil end
function M.listdir(p) return sys.listdir(p) end
function M.walk_files(p) return sys.walk_files(p) end
function M.walk_tree(p) return sys.walk_tree and sys.walk_tree(p) or {} end
function M.mtime(p) return sys.mtime and sys.mtime(p) or 0 end
function M.size(p) return sys.size and sys.size(p) or 0 end
function M.cwd() return sys.cwd() end
function M.realpath(p) return sys.realpath(p) end
function M.sha256_file(p) return sys.sha256_file(p) end
function M.fsync_file(p) return sys.fsync_file and sys.fsync_file(p) or true end
function M.fsync_dir(p) return sys.fsync_dir and sys.fsync_dir(p) or true end

function M.copy(src, dst)
    paths.assert_write(dst)
    M.mkdirs(util.dirname(dst))
    local ok = sys.copy(src, dst)
    if ok and sys.lstat and sys.chmod then
        local st = sys.lstat(src)
        if st and st.type == "file" and st.mode and st.mode > 0 then
            pcall(sys.chmod, dst, st.mode)
        end
    end
    return ok
end

-- Faithful tree copy preserving empty directories, symlinks (without following), and file modes.
function M.copy_tree(src, dst, opts)
    paths.assert_write(dst)
    M.mkdirs(dst)
    if sys.walk_tree then
        for _, item in ipairs(sys.walk_tree(src) or {}) do
            local sPath = util.join(src, item.path)
            local dPath = util.join(dst, item.path)
            if item.type == "dir" then
                M.mkdirs(dPath)
            elseif item.type == "symlink" then
                M.mkdirs(util.dirname(dPath))
                -- Preserve relative/declared symlinks safely
                local tgt = item.target or ""
                if tgt ~= "" then
                    M.symlink(tgt, dPath, opts)
                end
            elseif item.type == "file" then
                M.copy(sPath, dPath)
            end
        end
        return true
    end
    for _, rel in ipairs(M.walk_files(src) or {}) do
        M.copy(util.join(src, rel), util.join(dst, rel))
    end
    return true
end

-- Strict atomic rename (NO silent non-atomic copy fallback unless `opts.allow_copy_fallback == true`).
function M.rename(src, dst, opts)
    paths.assert_write(src)
    paths.assert_write(dst)
    M.mkdirs(util.dirname(dst))
    if sys.rename(src, dst) then return true end
    if opts and opts.allow_copy_fallback and M.isfile(src) and M.copy(src, dst) then
        M.rm(src)
        return true
    end
    return false
end

-- Power-loss durable atomic write: write tmp -> fsync file -> atomic rename -> fsync parent dir.
function M.atomic_write(target, data)
    paths.assert_write(target)
    local dir = util.dirname(target)
    M.mkdirs(dir)
    local pid = (sys.pid and sys.pid()) or 0
    local tmp = target .. ".tmp." .. tostring(pid) .. "." .. tostring(math.random(100000, 999999))
    local okW, errW = pcall(sys.write, tmp, tostring(data))
    if not okW then
        pcall(sys.rm, tmp)
        error(errW, 0)
    end
    M.fsync_file(tmp)
    if not sys.rename(tmp, target) then
        pcall(sys.rm, tmp)
        error("gcpkg.fs: atomic rename failed for " .. tostring(target))
    end
    M.fsync_dir(dir)
    return true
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
