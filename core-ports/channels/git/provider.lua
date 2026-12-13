-- Git VCS capability provider & GIT_CONFIG proxy-env adapter (`core-ports/channels/git/provider.lua`).
-- Replaces hardcoded Git commands in `lua/gcpkg/git.lua` and `lua/gcpkg/net.lua`.
-- Can be swapped with `jj` / `hg` / `libgit2` (including a compiled `.so` plugin)
-- without modifying a single line of the microkernel.
local fs = require("gcpkg.fs")
local util = require("gcpkg.util")
local proxy = require("gcpkg.proxy")
local exec = require("gcpkg.exec")
local platform = require("gcpkg.platform")
local yaml = require("gcpkg.yaml")

local _pmeta = {}
if _G.GCPKG_PORT_DIR then
    local fp = util.join(_G.GCPKG_PORT_DIR, "features.yaml")
    if fs.isfile(fp) then
        local ok, parsed = pcall(yaml.parse, fs.read(fp) or "")
        if ok and type(parsed) == "table" and type(parsed.provider) == "table" then
            _pmeta = parsed.provider
        end
    end
end

local M = { name = _pmeta.name or "git", priority = tonumber(_pmeta.priority) or 100 }

-- Proxy adapter hook: force git http.proxy via GIT_CONFIG_* env vars (credentials never in argv).
function M.proxy_env(p)
    local gitValue = (p and not p.disabled and p.url) and p.url or ""
    return {
        GIT_CONFIG_COUNT = "1",
        GIT_CONFIG_KEY_0 = "http.proxy",
        GIT_CONFIG_VALUE_0 = gitValue,
    }
end

local function env()
    local e = util.merge(proxy.env(), { GIT_TERMINAL_PROMPT = "0" })
    local noop = platform.call("noop_program")
    if noop and noop ~= "" then e.GIT_ASKPASS = noop end
    return e
end

local function argv(args)
    return util.concat({ "git", "-c", "protocol.file.allow=always" }, args)
end

function M.available()
    return exec.have("git")
end

function M.capture(repo, args, opts)
    opts = opts or {}
    local out, code = exec.capture(argv(args), {
        cwd = repo, env = util.merge(env(), opts.env or {}), toolchain = false,
    })
    return (out or ""):gsub("%s+$", ""), code or 1
end

function M.run(repo, args, opts)
    opts = opts or {}
    return exec.run(argv(args), {
        cwd = repo, env = util.merge(env(), opts.env or {}),
        log = opts.log, quiet = opts.quiet, check = opts.check, toolchain = false,
    })
end

function M.is_repo(repo)
    return fs.isdir(util.join(repo, ".git")) or fs.isfile(util.join(repo, ".git"))
end

function M.remote(repo)
    local out, code = M.capture(repo, { "remote", "get-url", "origin" })
    if code ~= 0 or out == "" then return nil end
    return out
end

function M.clone(url, dest, opts)
    opts = opts or {}
    if not M.available() then error("git not found in PATH") end
    if M.is_repo(dest) then return false end
    if fs.isdir(dest) then
        local entries = fs.listdir(dest) or {}
        if #entries > 0 then
            error("cannot clone into non-empty directory without a git checkout: " .. dest)
        end
        fs.rm(dest)
    end
    fs.mkdirs(util.dirname(dest))
    local source = tostring(url)
    if source:sub(1, 1) == "-" then
        error("git.clone: invalid repository URL starting with '-': " .. source)
    end
    local isRemoteUrl = source:match("^%a[%w+%.%-]*://") ~= nil
                        or source:match("^[^/]+@[^/:]+:") ~= nil
    if opts.base and not isRemoteUrl and not util.isabs(source) then
        source = util.abs(source, opts.base)
    end
    local cmd = { "clone" }
    if opts.quiet then cmd[#cmd + 1] = "--quiet" end
    cmd[#cmd + 1] = "--"
    cmd[#cmd + 1] = source
    cmd[#cmd + 1] = dest
    return M.run(util.dirname(dest), cmd, opts)
end

-- Shallow source clone used by `gcpkg.net.git_clone` / `prepare()`.
function M.clone_source(url, ref, dest, opts)
    opts = opts or {}
    if tostring(url or ""):sub(1, 1) == "-" then
        error("git_clone: invalid repository URL starting with '-': " .. tostring(url))
    end
    fs.mkdirs(util.dirname(dest))
    local commit = opts.commit
    local submodules = opts.submodules
    local e = env()
    if commit and commit ~= "" then
        if tostring(commit):sub(1, 1) == "-" then
            error("git_clone: invalid commit starting with '-': " .. tostring(commit))
        end
        fs.mkdirs(dest)
        exec.run({ "git", "init", dest }, { log = opts.log, env = e, toolchain = false })
        exec.run({ "git", "-C", dest, "remote", "add", "--", "origin", url },
                 { log = opts.log, env = e, toolchain = false })
        local rc = exec.run({ "git", "-C", dest, "fetch", "--depth", "1", "origin", commit },
                            { log = opts.log, env = e, check = false, toolchain = false })
        if rc ~= 0 then
            exec.run({ "git", "-C", dest, "fetch", "origin" }, { log = opts.log, env = e, toolchain = false })
            exec.run({ "git", "-C", dest, "checkout", commit }, { log = opts.log, env = e, toolchain = false })
        else
            exec.run({ "git", "-C", dest, "checkout", "FETCH_HEAD" }, { log = opts.log, env = e, toolchain = false })
        end
        if submodules == true or submodules == "recursive" then
            exec.run({ "git", "-C", dest, "submodule", "update", "--init", "--recursive" },
                     { log = opts.log, env = e, toolchain = false })
        end
    else
        local cmd = { "git", "clone", "--depth", "1" }
        if submodules == true or submodules == "recursive" then
            cmd[#cmd + 1] = "--recurse-submodules"
        end
        if ref and ref ~= "" then
            cmd[#cmd + 1] = "--branch"
            cmd[#cmd + 1] = ref
        end
        cmd[#cmd + 1] = "--"
        cmd[#cmd + 1] = url
        cmd[#cmd + 1] = dest
        exec.run(cmd, { log = opts.log, env = e, toolchain = false })
    end
end

function M.fetch(repo, opts)
    opts = opts or {}
    if not M.remote(repo) then return false end
    local code = M.run(repo, { "fetch", "--tags", "--prune", "origin" }, opts)
    if opts.ref and opts.ref ~= "" then
        M.run(repo, { "fetch", "origin", opts.ref },
              { check = false, log = opts.log, quiet = opts.quiet, env = opts.env })
    end
    if opts.sha and opts.sha ~= "" then
        M.run(repo, { "fetch", "origin", opts.sha },
              { check = false, log = opts.log, quiet = opts.quiet, env = opts.env })
    end
    return code
end

function M.rev_parse(repo, rev)
    local out, code = M.capture(repo, { "rev-parse", "--verify", tostring(rev) .. "^{commit}" })
    if code ~= 0 then return nil end
    return out:match("^([0-9a-fA-F]+)")
end

function M.head(repo) return M.rev_parse(repo, "HEAD") end

function M.has_commit(repo, sha)
    if not sha or sha == "" then return false end
    local _, code = M.capture(repo, { "cat-file", "-e", tostring(sha) .. "^{commit}" })
    return code == 0
end

function M.branch(repo)
    local out, code = M.capture(repo, { "rev-parse", "--abbrev-ref", "HEAD" })
    if code ~= 0 then return "unknown" end
    return out
end

function M.dirty(repo)
    local out, code = M.capture(repo, {
        "status", "--porcelain", "--untracked-files=no", "--ignore-submodules=all",
    })
    if code ~= 0 then return true end
    return out ~= ""
end

function M.checkout(repo, rev, opts)
    opts = opts or {}
    if M.dirty(repo) and not opts.force then
        error("repository has local tracked changes: " .. repo ..
              " (commit them, or pass --force to discard)")
    end
    local revStr = tostring(rev or "")
    if revStr == "" or revStr:sub(1, 1) == "-" then
        error("git.checkout: invalid revision: " .. revStr)
    end
    local cmd = { "checkout" }
    if opts.force then cmd[#cmd + 1] = "--force" end
    cmd[#cmd + 1] = "--detach"
    cmd[#cmd + 1] = revStr
    return M.run(repo, cmd, opts)
end

function M.resolve_latest(repo, ref)
    local candidates = {}
    if ref and ref ~= "" then
        for _, pfx in ipairs(_pmeta.ref_prefixes or { "origin/", "refs/remotes/origin/", "refs/tags/", "" }) do
            candidates[#candidates + 1] = tostring(pfx) .. ref
        end
    end
    for _, fb in ipairs(_pmeta.fallback_refs or { "origin/HEAD", "FETCH_HEAD", "HEAD" }) do
        candidates[#candidates + 1] = fb
    end
    for _, candidate in ipairs(candidates) do
        local sha = M.rev_parse(repo, candidate)
        if sha then return sha end
    end
    return nil
end

function M.submodule_sync(repo, opts)
    return M.run(repo, { "submodule", "sync", "--recursive" }, opts or {})
end

function M.submodule_update(repo, mode, opts)
    opts = opts or {}
    M.submodule_sync(repo, opts)
    local cmd = { "submodule", "update", "--init" }
    if mode == "recursive" or mode == "shallow" then cmd[#cmd + 1] = "--recursive" end
    if mode == "shallow" then cmd[#cmd + 1] = "--depth"; cmd[#cmd + 1] = "1" end
    if opts.force then cmd[#cmd + 1] = "--force" end
    return M.run(repo, cmd, opts)
end

function M.submodule_pins(repo)
    local out, code = M.capture(repo, { "submodule", "status", "--recursive" })
    local pins = {}
    if code ~= 0 then return pins end
    for _, line in ipairs(util.lines(out)) do
        local mark, sha, path = line:match("^%s*([%-+ U])([0-9a-fA-F]+)%s+([^%s]+)")
        if sha and path then
            pins[#pins + 1] = {
                path = path, commit = sha,
                initialized = mark ~= "-",
                status = (mark == " " and "clean" or mark),
            }
        end
    end
    table.sort(pins, function(a, b) return a.path < b.path end)
    return pins
end

function M.submodule_status(repo)
    local out, code = M.capture(repo, { "submodule", "status", "--recursive" })
    if code ~= 0 then return "" end
    return out
end

function M.submodule_add(repo, url, path, opts)
    opts = opts or {}
    path = tostring(path or "")
    local normPath = util.join(path)
    if path == "" or util.isabs(path) or normPath == "" or normPath == "." or normPath == ".." or normPath:match("^%.%./") then
        error("submodule path must be relative and inside the repository: " .. path)
    end
    if tostring(url or ""):sub(1, 1) == "-" then
        error("submodule_add: invalid repository URL starting with '-': " .. tostring(url))
    end
    fs.mkdirs(repo)
    local cmd = { "submodule", "add" }
    if opts.ref and opts.ref ~= "" then cmd[#cmd + 1] = "--branch"; cmd[#cmd + 1] = opts.ref end
    cmd[#cmd + 1] = "--"; cmd[#cmd + 1] = url; cmd[#cmd + 1] = path
    M.run(repo, cmd, opts)
    local child = util.join(repo, path)
    if opts.sha and opts.sha ~= "" then
        M.run(child, { "checkout", "--detach", opts.sha }, opts)
        M.run(repo, { "add", "--", ".gitmodules", path }, opts)
    end
    if opts.commit then
        M.run(repo, { "add", "--", ".gitmodules", path }, opts)
        M.commit_paths(repo, { ".gitmodules", path },
                       opts.message or ("gcpkg: add submodule " .. path), opts)
    end
    return child
end

function M.commit_paths(repo, paths, message, opts)
    opts = opts or {}
    local cmd = {
        "-c", "user.name=" .. tostring(_pmeta.default_author_name or "gcpkg"),
        "-c", "user.email=" .. tostring(_pmeta.default_author_email or "gcpkg@localhost"),
        "commit", "-m", message or _pmeta.default_commit_message or "gcpkg: update managed workspace", "--",
    }
    for _, p in ipairs(paths) do cmd[#cmd + 1] = p end
    return M.run(repo, cmd, opts)
end

function M.status(repo)
    local isRepo = M.is_repo(repo)
    return {
        path = repo, repo = isRepo,
        head = isRepo and M.head(repo) or "untracked",
        branch = isRepo and M.branch(repo) or "-",
        dirty = isRepo and M.dirty(repo) or false,
        remote = isRepo and M.remote(repo) or nil,
        submodules = isRepo and M.submodule_pins(repo) or {},
    }
end

return M
