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

function M.read(p)
    return sys.read(p)
end

function M.read_head(p, maxBytes)
    if sys.read_head then
        return sys.read_head(p, maxBytes or 64)
    end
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
    if not s then
        return {}
    end
    return util.lines(s)
end

function M.isfile(p)
    return sys.isfile(p)
end

function M.isdir(p)
    return sys.isdir(p)
end

function M.exists(p)
    return sys.exists(p)
end

function M.listdir(p)
    return sys.listdir(p)
end

function M.walk_files(p)
    if sys.walk_files then
        return sys.walk_files(p)
    end
    local out = {}
    local function rec(dir, prefix)
        for _, name in ipairs(sys.listdir(dir) or {}) do
            local full = util.join(dir, name)
            local rel = prefix ~= "" and (prefix .. "/" .. name) or name
            if sys.isdir(full) then
                rec(full, rel)
            elseif sys.isfile(full) then
                out[#out + 1] = rel
            end
        end
    end
    rec(p, "")
    table.sort(out)
    return out
end

function M.mtime(p)
    if sys.mtime then
        return sys.mtime(p)
    end
    return 0
end

function M.cwd()
    return sys.cwd()
end

function M.realpath(p)
    return sys.realpath(p)
end

function M.copy(src, dst)
    paths.assert_write(dst)
    M.mkdirs(util.dirname(dst))
    if sys.copy then
        return sys.copy(src, dst)
    end
    local data = sys.read(src)
    if not data then
        return false
    end
    M.write(dst, data)
    return true
end

function M.rename(src, dst)
    paths.assert_write(src)
    paths.assert_write(dst)
    M.mkdirs(util.dirname(dst))
    if sys.rename then
        return sys.rename(src, dst)
    end
    if M.copy(src, dst) then
        M.rm(src)
        return true
    end
    return false
end

function M.chmod(p, mode)
    paths.assert_write(p)
    if sys.chmod then
        return sys.chmod(p, mode)
    end
    return false
end

function M.rm(p)
    paths.assert_write(p)
    if sys.rm then
        return sys.rm(p) and 0 or 1
    end
    return sys.exec({ cmd = { "rm", "-rf", p }, quiet = true })
end

function M.symlink(target, link)
    paths.assert_write(link)
    M.mkdirs(util.dirname(link))
    return sys.symlink(target, link)
end

return M
